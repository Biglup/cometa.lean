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

#ifndef COMETA_WALLET_H
#define COMETA_WALLET_H

#include <stdatomic.h>
#include <stdbool.h>
#include <stdio.h>

/* SCOPED PLAINTEXT **********************************************************/

/* Native external object owns the only persistent plaintext copy. The lock
 * protects copy/revoke against concurrent aliases; close never frees the object.
 * No Lean pointers are stored. Finalization only frees already-revoked storage. */
typedef struct
{
    atomic_bool locked;
    size_t      size;
    byte_t      bytes[128];
} cometa_secret;

static void
secret_wipe(void* memory, size_t size)
{
  volatile byte_t* bytes = memory;
  while (size-- != 0)
    *bytes++ = 0;
}

static void
secret_lock(cometa_secret* secret)
{
  while (atomic_exchange_explicit(&secret->locked, true, memory_order_acquire))
  {
  }
}

static void
secret_revoke(cometa_secret* secret)
{
  secret_lock(secret);
  secret_wipe(secret->bytes, sizeof(secret->bytes));
  secret->size = 0;
  atomic_store_explicit(&secret->locked, false, memory_order_release);
}

static void
secret_finalize(void* data)
{
  cometa_secret* secret = data;
  secret_revoke(secret);
  free(secret);
}

static void
secret_foreach(void* data, b_lean_obj_arg visitor)
{
  (void)data;
  (void)visitor;
}

static atomic_bool          secret_class_locked = ATOMIC_VAR_INIT(false);
static lean_external_class* secret_class        = NULL;

static lean_external_class*
get_secret_class(void)
{
  while (atomic_exchange_explicit(&secret_class_locked, true, memory_order_acquire))
  {
  }
  if (secret_class == NULL)
    secret_class = lean_register_external_class(secret_finalize, secret_foreach);
  lean_external_class* result = secret_class;
  atomic_store_explicit(&secret_class_locked, false, memory_order_release);
  return result;
}

/* Borrow path, reject embedded NULs. Unbuffered reads avoid a second plaintext
 * stdio buffer. Detect oversize input without retaining its extra byte. */
LEAN_EXPORT lean_obj_res
cometa_lean_secret_open(b_lean_obj_arg path)
{
  if (strlen(lean_string_cstr(path)) != lean_string_size(path) - 1)
    return native_error(CARDANO_ERROR_INVALID_ARGUMENT);
  FILE* file = fopen(lean_string_cstr(path), "rb");
  if (file == NULL)
    return native_error(CARDANO_ERROR_INVALID_ARGUMENT);
  if (setvbuf(file, NULL, _IONBF, 0) != 0)
  {
    fclose(file);
    return native_error(CARDANO_ERROR_INVALID_ARGUMENT);
  }
  cometa_secret* secret = calloc(1, sizeof(*secret));
  if (secret == NULL)
  {
    fclose(file);
    return native_error(CARDANO_ERROR_MEMORY_ALLOCATION_FAILED);
  }
  atomic_init(&secret->locked, false);
  secret->size = fread(secret->bytes, 1, sizeof(secret->bytes), file);
  bool valid   = secret->size > 0 && !ferror(file) && fgetc(file) == EOF && !ferror(file);
  if (fclose(file) != 0)
    valid = false;
  if (!valid)
  {
    secret_finalize(secret);
    return native_error(CARDANO_ERROR_INVALID_ARGUMENT);
  }
  return lean_io_result_mk_ok(lean_alloc_external(get_secret_class(), secret));
}

LEAN_EXPORT lean_obj_res
cometa_lean_secret_close(b_lean_obj_arg handle)
{
  secret_revoke(lean_get_external_data(handle));
  return lean_io_result_mk_ok(lean_box(0));
}

static cardano_error_t
secret_copy(lean_object* handle, byte_t bytes[128], size_t* size)
{
  cometa_secret* secret = lean_get_external_data(handle);
  secret_lock(secret);
  *size = secret->size;
  memcpy(bytes, secret->bytes, *size);
  atomic_store_explicit(&secret->locked, false, memory_order_release);
  return *size == 0 ? CARDANO_ERROR_INVALID_PASSPHRASE : CARDANO_SUCCESS;
}

/* The native passphrase callback has no context parameter. Native software
 * handlers invoke it synchronously. A thread-local stack scope handles nesting
 * and parallel callers; the pointer is restored before any return. */
typedef struct
{
    byte_t bytes[128];
    size_t size;
} cometa_passphrase;

static _Thread_local const cometa_passphrase* active_passphrase = NULL;

static int32_t
wallet_passphrase(byte_t* buffer, size_t size)
{
  if (active_passphrase == NULL || size < active_passphrase->size)
    return -1;
  memcpy(buffer, active_passphrase->bytes, active_passphrase->size);
  return (int32_t)active_passphrase->size;
}

#define WTRY(call)               \
  do                             \
  {                              \
    code = (call);               \
    if (code != CARDANO_SUCCESS) \
      goto cleanup;              \
  }                              \
  while (0)

/* ENCRYPTED HANDLERS ********************************************************/

static cardano_error_t
wallet_deserialize(lean_object* bytes, cardano_secure_key_handler_t** handler)
{
  if (lean_sarray_size(bytes) > 4096)
    return CARDANO_ERROR_INVALID_ARGUMENT;
  return cardano_software_secure_key_handler_deserialize(lean_sarray_cptr(bytes), lean_sarray_size(bytes), wallet_passphrase, handler);
}

static cardano_error_t
wallet_serialize(cardano_secure_key_handler_t* handler, lean_object** result)
{
  cardano_buffer_t* buffer = NULL;
  cardano_error_t   code   = cardano_secure_key_handler_serialize(handler, &buffer);
  if (code == CARDANO_SUCCESS && buffer == NULL)
    code = CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  if (code == CARDANO_SUCCESS)
    *result = copy_bytes(cardano_buffer_get_data(buffer), cardano_buffer_get_size(buffer));
  cardano_buffer_unref(&buffer);
  return code;
}

/* All arguments borrowed. Destruction wipes key material in pinned native code;
 * stack copies are wiped on every exit. Only encrypted serialization is copied. */
LEAN_EXPORT lean_obj_res
cometa_lean_wallet_create(uint8_t kind, b_lean_obj_arg material, b_lean_obj_arg password)
{
  byte_t                         secret[128] = { 0 };
  size_t                         size        = 0;
  cometa_passphrase              pass        = { { 0 }, 0 };
  cardano_secure_key_handler_t*  handler     = NULL;
  cardano_ed25519_private_key_t* key         = NULL;
  lean_object*                   result      = NULL;
  cardano_error_t                code        = CARDANO_SUCCESS;
  WTRY(secret_copy(material, secret, &size));
  WTRY(secret_copy(password, pass.bytes, &pass.size));
  if (kind == 0)
  {
    if (size < 16 || size > 32 || size % 4 != 0)
    {
      code = CARDANO_ERROR_INVALID_ARGUMENT;
      goto cleanup;
    }
    WTRY(cardano_software_secure_key_handler_new(secret, size, pass.bytes, pass.size, wallet_passphrase, &handler));
  }
  else
  {
    if (kind == 1)
      WTRY(cardano_ed25519_private_key_from_normal_bytes(secret, size, &key));
    else if (kind == 2)
      WTRY(cardano_ed25519_private_key_from_extended_bytes(secret, size, &key));
    else
    {
      code = CARDANO_ERROR_INVALID_ARGUMENT;
      goto cleanup;
    }
    WTRY(cardano_software_secure_key_handler_ed25519_new(key, pass.bytes, pass.size, wallet_passphrase, &handler));
  }
  WTRY(wallet_serialize(handler, &result));
cleanup:
  cardano_ed25519_private_key_unref(&key);
  cardano_secure_key_handler_unref(&handler);
  secret_wipe(secret, sizeof(secret));
  secret_wipe(&pass, sizeof(pass));
  return code == CARDANO_SUCCESS ? lean_io_result_mk_ok(result) : native_error(code);
}

/* Borrow three scoped handles, copy under their locks, and wipe every local
 * plaintext buffer after the native factory has encrypted the derived root. */
LEAN_EXPORT lean_obj_res
cometa_lean_wallet_create_with_derivation(b_lean_obj_arg entropy, b_lean_obj_arg derivation, b_lean_obj_arg password)
{
  byte_t                        material[128] = { 0 };
  byte_t                        phrase[128]   = { 0 };
  size_t                        material_size = 0;
  size_t                        phrase_size   = 0;
  cometa_passphrase             pass          = { { 0 }, 0 };
  cardano_secure_key_handler_t* handler       = NULL;
  lean_object*                  result        = NULL;
  cardano_error_t               code          = CARDANO_SUCCESS;

  WTRY(secret_copy(entropy, material, &material_size));
  WTRY(secret_copy(derivation, phrase, &phrase_size));
  WTRY(secret_copy(password, pass.bytes, &pass.size));
  if (material_size < 16 || material_size > 32 || material_size % 4 != 0)
  {
    code = CARDANO_ERROR_INVALID_ARGUMENT;
    goto cleanup;
  }

  WTRY(cardano_software_secure_key_handler_new_with_bip39_passphrase(
    material, material_size, phrase, phrase_size, pass.bytes, pass.size, wallet_passphrase, &handler));
  WTRY(wallet_serialize(handler, &result));

cleanup:
  cardano_secure_key_handler_unref(&handler);
  secret_wipe(material, sizeof(material));
  secret_wipe(phrase, sizeof(phrase));
  secret_wipe(&pass, sizeof(pass));
  return code == CARDANO_SUCCESS ? lean_io_result_mk_ok(result) : native_error(code);
}

LEAN_EXPORT lean_obj_res
cometa_lean_wallet_import(b_lean_obj_arg bytes)
{
  cardano_secure_key_handler_t* handler = NULL;
  lean_object*                  result  = NULL;
  cardano_error_t               code    = CARDANO_SUCCESS;
  WTRY(wallet_deserialize(bytes, &handler));
  WTRY(wallet_serialize(handler, &result));
  /* Exact native roundtrip rejects trailing bytes and noncanonical envelopes. */
  if (lean_sarray_size(bytes) != lean_sarray_size(result) || memcmp(lean_sarray_cptr(bytes), lean_sarray_cptr(result), lean_sarray_size(bytes)) != 0)
  {
    lean_dec(result);
    result = NULL;
    code   = CARDANO_ERROR_INVALID_ARGUMENT;
  }
cleanup:
  cardano_secure_key_handler_unref(&handler);
  return code == CARDANO_SUCCESS ? lean_io_result_mk_ok(result) : native_error(code);
}

/* Array UInt32 uses boxed elements, as confirmed by generated Lean C. */
static cardano_error_t
wallet_indices(lean_object* path, uint32_t* indices, size_t count)
{
  if (lean_array_size(path) != count)
    return CARDANO_ERROR_INVALID_ARGUMENT;
  for (size_t i = 0; i < count; ++i)
  {
    indices[i] = lean_unbox_uint32(lean_array_get_core(path, i));
    if (indices[i] >= UINT32_C(0x80000000))
      return CARDANO_ERROR_INVALID_ARGUMENT;
  }
  return CARDANO_SUCCESS;
}

LEAN_EXPORT lean_obj_res
cometa_lean_wallet_public(b_lean_obj_arg bytes, b_lean_obj_arg password, b_lean_obj_arg path)
{
  cometa_passphrase             pass     = { { 0 }, 0 };
  const cometa_passphrase*      previous = active_passphrase;
  cardano_secure_key_handler_t* handler  = NULL;
  cardano_ed25519_public_key_t* key      = NULL;
  cardano_bip32_public_key_t*   extended = NULL;
  lean_object*                  result   = NULL;
  cardano_error_t               code     = CARDANO_SUCCESS;
  WTRY(secret_copy(password, pass.bytes, &pass.size));
  active_passphrase = &pass;
  WTRY(wallet_deserialize(bytes, &handler));
  if (lean_array_size(path) == 0)
  {
    WTRY(cardano_secure_key_handler_ed25519_get_public_key(handler, &key));
    result = copy_bytes(cardano_ed25519_public_key_get_data(key), cardano_ed25519_public_key_get_bytes_size(key));
  }
  else
  {
    uint32_t indices[3];
    WTRY(wallet_indices(path, indices, 3));
    cardano_account_derivation_path_t account = { indices[0], indices[1], indices[2] };
    WTRY(cardano_secure_key_handler_bip32_get_extended_account_public_key(handler, account, &extended));
    result = copy_bytes(cardano_bip32_public_key_get_data(extended), cardano_bip32_public_key_get_bytes_size(extended));
  }
cleanup:
  cardano_ed25519_public_key_unref(&key);
  cardano_bip32_public_key_unref(&extended);
  cardano_secure_key_handler_unref(&handler);
  active_passphrase = previous;
  secret_wipe(&pass, sizeof(pass));
  return code == CARDANO_SUCCESS ? lean_io_result_mk_ok(result) : native_error(code);
}

LEAN_EXPORT lean_obj_res
cometa_lean_wallet_derive(b_lean_obj_arg bytes, b_lean_obj_arg path)
{
  cardano_bip32_public_key_t*   root   = NULL;
  cardano_bip32_public_key_t*   child  = NULL;
  cardano_ed25519_public_key_t* key    = NULL;
  lean_object*                  result = NULL;
  cardano_error_t               code   = CARDANO_SUCCESS;
  uint32_t                      indices[2];
  WTRY(wallet_indices(path, indices, 2));
  WTRY(cardano_bip32_public_key_from_bytes(lean_sarray_cptr(bytes), lean_sarray_size(bytes), &root));
  WTRY(cardano_bip32_public_key_derive(root, indices, 2, &child));
  WTRY(cardano_bip32_public_key_to_ed25519_key(child, &key));
  result = lean_alloc_ctor(0, 2, 0);
  lean_ctor_set(result, 0, copy_bytes(cardano_bip32_public_key_get_data(child), cardano_bip32_public_key_get_bytes_size(child)));
  lean_ctor_set(result, 1, copy_bytes(cardano_ed25519_public_key_get_data(key), cardano_ed25519_public_key_get_bytes_size(key)));
cleanup:
  cardano_bip32_public_key_unref(&root);
  cardano_bip32_public_key_unref(&child);
  cardano_ed25519_public_key_unref(&key);
  return code == CARDANO_SUCCESS ? lean_io_result_mk_ok(result) : native_error(code);
}

/* Sign exact native transaction/subtransaction ID. No native object survives
 * this synchronous scope. Flattened paths are bounded before allocation. */
LEAN_EXPORT lean_obj_res
cometa_lean_wallet_sign(b_lean_obj_arg bytes, b_lean_obj_arg password, b_lean_obj_arg target, uint8_t sub, b_lean_obj_arg paths)
{
  cometa_passphrase             pass           = { { 0 }, 0 };
  const cometa_passphrase*      previous       = active_passphrase;
  cardano_secure_key_handler_t* handler        = NULL;
  cardano_transaction_t*        transaction    = NULL;
  cardano_sub_transaction_t*    subtransaction = NULL;
  cardano_vkey_witness_set_t*   witnesses      = NULL;
  cardano_derivation_path_t*    native_paths   = NULL;
  lean_object*                  result         = NULL;
  cardano_error_t               code           = CARDANO_SUCCESS;
  size_t                        count          = lean_array_size(paths);
  if (count > 1280 || count % 5 != 0)
    return native_error(CARDANO_ERROR_INVALID_ARGUMENT);
  if (count != 0)
  {
    uint32_t indices[1280];
    WTRY(wallet_indices(paths, indices, count));
    native_paths = calloc(count / 5, sizeof(*native_paths));
    if (native_paths == NULL)
    {
      code = CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
      goto cleanup;
    }
    for (size_t i = 0; i < count / 5; ++i)
      native_paths[i] = (cardano_derivation_path_t) { indices[i * 5], indices[i * 5 + 1], indices[i * 5 + 2], indices[i * 5 + 3], indices[i * 5 + 4] };
  }
  WTRY(secret_copy(password, pass.bytes, &pass.size));
  active_passphrase = &pass;
  WTRY(wallet_deserialize(bytes, &handler));
  if (sub)
  {
    WTRY(parse_sub_transaction(target, &subtransaction));
    if (count == 0)
      WTRY(cardano_secure_key_handler_ed25519_sign_sub_transaction(handler, subtransaction, &witnesses));
    else
      WTRY(cardano_secure_key_handler_bip32_sign_sub_transaction(handler, subtransaction, native_paths, count / 5, &witnesses));
  }
  else
  {
    WTRY(parse_witness_transaction(target, &transaction));
    if (count == 0)
      WTRY(cardano_secure_key_handler_ed25519_sign_transaction(handler, transaction, &witnesses));
    else
      WTRY(cardano_secure_key_handler_bip32_sign_transaction(handler, transaction, native_paths, count / 5, &witnesses));
  }
  WTRY(serialize_vkey_set(witnesses, &result));
cleanup:
  free(native_paths);
  cardano_vkey_witness_set_unref(&witnesses);
  cardano_transaction_unref(&transaction);
  cardano_sub_transaction_unref(&subtransaction);
  cardano_secure_key_handler_unref(&handler);
  active_passphrase = previous;
  secret_wipe(&pass, sizeof(pass));
  return code == CARDANO_SUCCESS ? lean_io_result_mk_ok(result) : native_error(code);
}

/* Sign exact bytes through an encrypted handler. The password copy and every
 * native key reference are scoped to this call; only public bytes reach Lean. */
LEAN_EXPORT lean_obj_res
cometa_lean_wallet_sign_message(b_lean_obj_arg bytes, b_lean_obj_arg password, b_lean_obj_arg message, b_lean_obj_arg path)
{
  cometa_passphrase                pass          = { { 0 }, 0 };
  const cometa_passphrase*         previous      = active_passphrase;
  cardano_secure_key_handler_t*    handler       = NULL;
  cardano_ed25519_public_key_t*    key           = NULL;
  cardano_ed25519_signature_t*     signature     = NULL;
  cardano_derivation_path_t        native_path   = { 0 };
  const cardano_derivation_path_t* selected_path = NULL;
  lean_object*                     result        = NULL;
  cardano_error_t                  code          = CARDANO_SUCCESS;
  size_t                           path_size     = lean_array_size(path);
  size_t                           message_size  = lean_sarray_size(message);
  static const byte_t              empty_message = 0;
  const byte_t*                    message_data  = message_size == 0 ? &empty_message : lean_sarray_cptr(message);

  if (message_size > 1048576 || (path_size != 0 && path_size != 5))
    return native_error(CARDANO_ERROR_INVALID_ARGUMENT);

  if (path_size == 5)
  {
    uint32_t indices[5];
    code = wallet_indices(path, indices, 5);
    if (code != CARDANO_SUCCESS)
      return native_error(code);

    native_path   = (cardano_derivation_path_t) { indices[0], indices[1], indices[2], indices[3], indices[4] };
    selected_path = &native_path;
  }

  code = secret_copy(password, pass.bytes, &pass.size);

  if (code == CARDANO_SUCCESS)
  {
    active_passphrase = &pass;
    code              = wallet_deserialize(bytes, &handler);
  }

  if (code == CARDANO_SUCCESS)
    code = cardano_secure_key_handler_sign_data(handler, message_data, message_size, selected_path, &key, &signature);

  if (code == CARDANO_SUCCESS)
  {
    if (key == NULL || signature == NULL)
      code = CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
    else
      result = owned_pair(
        copy_bytes(cardano_ed25519_public_key_get_data(key), cardano_ed25519_public_key_get_bytes_size(key)),
        copy_bytes(cardano_ed25519_signature_get_data(signature), cardano_ed25519_signature_get_bytes_size(signature)));
  }

  cardano_ed25519_signature_unref(&signature);
  cardano_ed25519_public_key_unref(&key);
  cardano_secure_key_handler_unref(&handler);
  active_passphrase = previous;
  secret_wipe(&pass, sizeof(pass));

  return code == CARDANO_SUCCESS ? lean_io_result_mk_ok(result) : native_error(code);
}

/* PUBLIC KEYS AND SUBTRANSACTION ATTACHMENT *********************************/

LEAN_EXPORT lean_obj_res
cometa_lean_wallet_key_hash(b_lean_obj_arg bytes)
{
  cardano_ed25519_public_key_t* key    = NULL;
  cardano_blake2b_hash_t*       hash   = NULL;
  lean_object*                  result = NULL;
  cardano_error_t               code   = CARDANO_SUCCESS;
  WTRY(cardano_ed25519_public_key_from_bytes(lean_sarray_cptr(bytes), lean_sarray_size(bytes), &key));
  WTRY(cardano_ed25519_public_key_to_hash(key, &hash));
  result = copy_bytes(cardano_blake2b_hash_get_data(hash), cardano_blake2b_hash_get_bytes_size(hash));
cleanup:
  cardano_ed25519_public_key_unref(&key);
  cardano_blake2b_hash_unref(&hash);
  return code == CARDANO_SUCCESS ? lean_io_result_mk_ok(result) : native_error(code);
}

static cardano_error_t
snapshot_sub_preserved(cardano_sub_transaction_t* transaction, lean_object** body_bytes, lean_object** auxiliary_bytes, lean_object** other_witnesses)
{
  cardano_sub_transaction_body_t* body      = cardano_sub_transaction_get_body(transaction);
  cardano_auxiliary_data_t*       auxiliary = cardano_sub_transaction_get_auxiliary_data(transaction);
  cardano_witness_set_t*          witnesses = cardano_sub_transaction_get_witness_set(transaction);
  cardano_error_t                 code      = CARDANO_SUCCESS;
  WTRY(serialize_sub_body(body, body_bytes));
  if (auxiliary == NULL)
    *auxiliary_bytes = copy_bytes(NULL, 0);
  else
    WTRY(serialize_auxiliary(auxiliary, auxiliary_bytes));
  WTRY(serialize_other_witnesses(witnesses, other_witnesses));
cleanup:
  cardano_sub_transaction_body_unref(&body);
  cardano_auxiliary_data_unref(&auxiliary);
  cardano_witness_set_unref(&witnesses);
  return code;
}

/* Exact analogue of the top-level native merge: keep body caches, compare all
 * non-key fields, and preserve the existing/new key set tagging. */
LEAN_EXPORT lean_obj_res
cometa_lean_sub_apply_vkeys(b_lean_obj_arg bytes, b_lean_obj_arg additions)
{
  cardano_sub_transaction_t*  transaction = NULL;
  cardano_witness_set_t*      witnesses   = NULL;
  cardano_vkey_witness_set_t* incoming    = NULL;
  cardano_vkey_witness_set_t* current     = NULL;
  lean_object*                before[3]   = { NULL, NULL, NULL };
  lean_object*                after[3]    = { NULL, NULL, NULL };
  lean_object*                result      = NULL;
  cardano_error_t             code        = CARDANO_SUCCESS;
  WTRY(parse_sub_transaction(bytes, &transaction));
  WTRY(parse_vkey_set(additions, &incoming));
  WTRY(snapshot_sub_preserved(transaction, &before[0], &before[1], &before[2]));
  witnesses = cardano_sub_transaction_get_witness_set(transaction);
  current   = cardano_witness_set_get_vkeys(witnesses);
  if (current == NULL)
  {
    WTRY(cardano_vkey_witness_set_new(&current));
    WTRY(cardano_vkey_witness_set_set_use_tag(current, cardano_vkey_witness_set_get_use_tag(incoming)));
    WTRY(cardano_witness_set_set_vkeys(witnesses, current));
  }
  WTRY(cardano_sub_transaction_apply_vkey_witnesses(transaction, incoming));
  WTRY(snapshot_sub_preserved(transaction, &after[0], &after[1], &after[2]));
  if (!same_witness_bytes(before[0], after[0]) || !same_witness_bytes(before[1], after[1]) || !same_witness_bytes(before[2], after[2]))
  {
    code = CARDANO_ERROR_INVALID_ARGUMENT;
    goto cleanup;
  }
  WTRY(serialize_sub_transaction(transaction, &result));
cleanup:
  for (size_t i = 0; i < 3; ++i)
  {
    if (before[i] != NULL)
      lean_dec(before[i]);
    if (after[i] != NULL)
      lean_dec(after[i]);
  }
  cardano_vkey_witness_set_unref(&current);
  cardano_vkey_witness_set_unref(&incoming);
  cardano_witness_set_unref(&witnesses);
  cardano_sub_transaction_unref(&transaction);
  if (code == CARDANO_SUCCESS)
    return lean_io_result_mk_ok(result);
  if (result != NULL)
    lean_dec(result);
  return native_error(code);
}

#undef WTRY
#endif
