/*
 * Copyright 2026 Biglup Labs
 * SPDX-License-Identifier: Apache-2.0
 *
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *     https://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 */

#ifndef COMETA_PROVIDER_FACTORY_H
#define COMETA_PROVIDER_FACTORY_H
#include "cometa_provider_plugin.h"
#include <dlfcn.h>

/* REVOCABLE FACTORY OWNERSHIP ***********************************************/
typedef struct
{
    atomic_bool         locked;
    bool                closed;
    bool                busy;
    void*               library;
    cardano_provider_t* provider;
    uint32_t            capabilities;
} cometa_provider_owner;

static void
factory_lock(cometa_provider_owner* owner)
{
  while (atomic_exchange_explicit(&owner->locked, true, memory_order_acquire))
  {
  }
}

static void
factory_unlock(cometa_provider_owner* owner)
{
  atomic_store_explicit(&owner->locked, false, memory_order_release);
}

/* Called under lock, only after the last in-flight native operation. */
static void
factory_destroy(cometa_provider_owner* owner)
{
  cardano_provider_unref(&owner->provider);
  if (owner->library != NULL)
    dlclose(owner->library);
  owner->library = NULL;
}

static void
factory_revoke(cometa_provider_owner* owner)
{
  factory_lock(owner);
  owner->closed = true;
  if (!owner->busy)
    factory_destroy(owner);
  factory_unlock(owner);
}

static void
factory_finalize(void* value)
{
  cometa_provider_owner* owner = value;
  factory_revoke(owner);
  free(owner);
}

static atomic_bool          factory_class_locked = ATOMIC_VAR_INIT(false);
static lean_external_class* factory_class        = NULL;

static lean_external_class*
factory_get_class(void)
{
  while (atomic_exchange_explicit(&factory_class_locked, true, memory_order_acquire))
  {
  }
  if (factory_class == NULL)
    factory_class = lean_register_external_class(factory_finalize, secret_foreach);
  lean_external_class* result = factory_class;
  atomic_store_explicit(&factory_class_locked, false, memory_order_release);
  return result;
}

/* Borrow path/config/credential; adopt exactly one factory result. Paths must be
 * explicit absolute paths, not loader search names. Never disclose loader or
 * provider diagnostics: a third-party error string may contain a credential. */
LEAN_EXPORT lean_obj_res
cometa_lean_provider_open(b_lean_obj_arg path, uint32_t magic, b_lean_obj_arg config, b_lean_obj_arg credential)
{
  byte_t          bytes[128] = { 0 };
  size_t          size       = 0;
  cardano_error_t code       = CARDANO_ERROR_INVALID_ARGUMENT;
  if (lean_string_cstr(path)[0] != '/' || strlen(lean_string_cstr(path)) != lean_string_size(path) - 1 || lean_sarray_size(config) > 65536)
    return native_error(code);
  cometa_provider_owner* owner = calloc(1, sizeof(*owner));
  if (owner == NULL)
    return native_error(CARDANO_ERROR_MEMORY_ALLOCATION_FAILED);
  atomic_init(&owner->locked, false);
  code = secret_copy(credential, bytes, &size);
  if (code != CARDANO_SUCCESS)
    goto cleanup;
  owner->library = dlopen(lean_string_cstr(path), RTLD_NOW | RTLD_LOCAL);
  if (owner->library == NULL)
  {
    code = CARDANO_ERROR_INVALID_ARGUMENT;
    goto cleanup;
  }
  cometa_provider_abi_fn    abi    = (cometa_provider_abi_fn)dlsym(owner->library, "cometa_provider_abi");
  cometa_provider_create_fn create = (cometa_provider_create_fn)dlsym(owner->library, "cometa_provider_create");
  if (abi == NULL || create == NULL || abi() != 1)
  {
    code = CARDANO_ERROR_INVALID_ARGUMENT;
    goto cleanup;
  }
  code = create(magic, lean_sarray_cptr(config), lean_sarray_size(config), bytes, size, &owner->provider, &owner->capabilities);
  if (code == CARDANO_SUCCESS && (owner->provider == NULL || owner->capabilities > 1023 || (uint32_t)cardano_provider_get_network_magic(owner->provider) != magic))
    code = CARDANO_ERROR_INVALID_ARGUMENT;
cleanup:
  secret_wipe(bytes, sizeof(bytes));
  if (code != CARDANO_SUCCESS)
  {
    factory_finalize(owner);
    return native_error(code);
  }
  return lean_io_result_mk_ok(lean_alloc_external(factory_get_class(), owner));
}

LEAN_EXPORT lean_obj_res
cometa_lean_provider_close(b_lean_obj_arg handle)
{
  factory_revoke(lean_get_external_data(handle));
  return lean_io_result_mk_ok(lean_box(0));
}

/* A busy owner rejects concurrent/reentrant calls, rather than racing native
 * refcounts or blocking callbacks. Close revokes new calls immediately; an
 * already-active call finishes and destroys the closed owner before returning.
 * The borrowed Lean handle keeps the external allocation alive throughout. */
LEAN_EXPORT lean_obj_res
cometa_lean_provider_owned_call(b_lean_obj_arg handle, b_lean_obj_arg request)
{
  cometa_provider_owner* owner = lean_get_external_data(handle);
  factory_lock(owner);
  uint64_t operation = lean_ctor_get_uint64(request, sizeof(void*) * 4);
  if (owner->closed || owner->busy || operation > 10 || (operation != 0 && (owner->capabilities & (1U << (operation - 1))) == 0))
  {
    factory_unlock(owner);
    return native_error(CARDANO_ERROR_INVALID_ARGUMENT);
  }
  owner->busy = true;
  factory_unlock(owner);
  lean_object*    result = NULL;
  cardano_error_t code   = provider_dispatch(owner->provider, request, &result);
  if (code == CARDANO_SUCCESS && operation == 0)
    lean_ctor_set_uint64(result, sizeof(void*) * 4, owner->capabilities);
  factory_lock(owner);
  owner->busy = false;
  if (owner->closed)
    factory_destroy(owner);
  factory_unlock(owner);
  return code == CARDANO_SUCCESS ? lean_io_result_mk_ok(result) : native_error(code);
}
#endif
