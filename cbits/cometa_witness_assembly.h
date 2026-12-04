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

#ifndef COMETA_WITNESS_ASSEMBLY_H
#define COMETA_WITNESS_ASSEMBLY_H

#include <errno.h>
#include <inttypes.h>
#include <stdio.h>

/* NATIVE CODECS *************************************************************/

/* Bootstrap readers can allocate their result before rejecting an indefinite
 * ending. Preflight each child with the native reader and release its out-pointer. */
static cardano_error_t
check_bootstrap_set_reader(cardano_cbor_reader_t* reader)
{
  cardano_bootstrap_witness_t* child = NULL;
  cardano_cbor_reader_state_t  state;
  cardano_error_t              code;
  int64_t                      length;
  TRY(cardano_cbor_reader_peek_state(reader, &state));
  if (state == CARDANO_CBOR_READER_STATE_TAG)
  {
    cardano_cbor_tag_t tag;
    TRY(cardano_cbor_reader_read_tag(reader, &tag));
    if (tag != CARDANO_CBOR_TAG_SET)
    {
      code = CARDANO_ERROR_INVALID_CBOR_VALUE;
      goto cleanup;
    }
  }
  TRY(cardano_cbor_reader_read_start_array(reader, &length));
  for (;;)
  {
    TRY(cardano_cbor_reader_peek_state(reader, &state));
    if (state == CARDANO_CBOR_READER_STATE_END_ARRAY)
      break;
    TRY(cardano_bootstrap_witness_from_cbor(reader, &child));
    cardano_bootstrap_witness_unref(&child);
    child = NULL;
  }
  TRY(cardano_cbor_reader_read_end_array(reader));
cleanup:
  cardano_bootstrap_witness_unref(&child);
  return code;
}

/* Native model insertion replaces repeated language IDs. Reject them before
 * insertion, including unknown IDs, so no requested model is silently lost. */
static cardano_error_t
check_cost_model_map(cardano_cbor_reader_t* reader)
{
  bool                        seen[256] = { false };
  cardano_cbor_reader_state_t state;
  cardano_error_t             code;
  int64_t                     length;
  TRY(cardano_cbor_reader_read_start_map(reader, &length));
  for (;;)
  {
    TRY(cardano_cbor_reader_peek_state(reader, &state));
    if (state == CARDANO_CBOR_READER_STATE_END_MAP)
      break;
    uint64_t language;
    TRY(cardano_cbor_reader_read_uint(reader, &language));
    if (language > 255 || seen[language])
    {
      code = CARDANO_ERROR_INVALID_CBOR_VALUE;
      goto cleanup;
    }
    seen[language] = true;
    TRY(cardano_cbor_reader_skip_value(reader));
  }
  TRY(cardano_cbor_reader_read_end_map(reader));
cleanup:
  return code;
}

static cardano_error_t
parse_bootstrap(lean_object* bytes, cardano_bootstrap_witness_t** result)
{
  cardano_cbor_reader_t* reader = cardano_cbor_reader_new(lean_sarray_cptr(bytes), lean_sarray_size(bytes));
  if (reader == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_error_t code = cardano_bootstrap_witness_from_cbor(reader, result);
  if (code == CARDANO_SUCCESS)
    code = require_end(reader);
  cardano_cbor_reader_unref(&reader);
  return code;
}

static cardano_error_t
serialize_bootstrap(cardano_bootstrap_witness_t* value, lean_object** result)
{
  cardano_cbor_writer_t* writer = cardano_cbor_writer_new();
  if (writer == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_error_t code = cardano_bootstrap_witness_to_cbor(value, writer);
  if (code == CARDANO_SUCCESS)
    code = component_writer_bytes(writer, result);
  cardano_cbor_writer_unref(&writer);
  return code;
}

static cardano_error_t
parse_bootstrap_set(lean_object* bytes, cardano_bootstrap_witness_set_t** result)
{
  cardano_cbor_reader_t* reader = cardano_cbor_reader_new(lean_sarray_cptr(bytes), lean_sarray_size(bytes));
  if (reader == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_error_t code = check_bootstrap_set_reader(reader);
  if (code == CARDANO_SUCCESS)
    code = require_end(reader);
  cardano_cbor_reader_unref(&reader);
  if (code != CARDANO_SUCCESS)
    return code;
  reader = cardano_cbor_reader_new(lean_sarray_cptr(bytes), lean_sarray_size(bytes));
  if (reader == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  code = cardano_bootstrap_witness_set_from_cbor(reader, result);
  if (code == CARDANO_SUCCESS)
    code = require_end(reader);
  cardano_cbor_reader_unref(&reader);
  return code;
}

static cardano_error_t
serialize_bootstrap_set(cardano_bootstrap_witness_set_t* value, lean_object** result)
{
  cardano_cbor_writer_t* writer = cardano_cbor_writer_new();
  if (writer == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_error_t code = cardano_bootstrap_witness_set_to_cbor(value, writer);
  if (code == CARDANO_SUCCESS)
    code = component_writer_bytes(writer, result);
  cardano_cbor_writer_unref(&writer);
  return code;
}

static cardano_error_t
parse_datum_set(lean_object* bytes, cardano_plutus_data_set_t** result)
{
  cardano_cbor_reader_t* reader = cardano_cbor_reader_new(lean_sarray_cptr(bytes), lean_sarray_size(bytes));
  if (reader == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_error_t code = cardano_plutus_data_set_from_cbor(reader, result);
  if (code == CARDANO_SUCCESS)
    code = require_end(reader);
  cardano_cbor_reader_unref(&reader);
  return code;
}

static cardano_error_t
serialize_datum_set(cardano_plutus_data_set_t* value, lean_object** result)
{
  cardano_cbor_writer_t* writer = cardano_cbor_writer_new();
  if (writer == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_error_t code = cardano_plutus_data_set_to_cbor(value, writer);
  if (code == CARDANO_SUCCESS)
    code = component_writer_bytes(writer, result);
  cardano_cbor_writer_unref(&writer);
  return code;
}

static cardano_error_t
parse_redeemer(lean_object* bytes, cardano_redeemer_t** result)
{
  cardano_cbor_reader_t* reader = cardano_cbor_reader_new(lean_sarray_cptr(bytes), lean_sarray_size(bytes));
  if (reader == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_error_t code = cardano_redeemer_from_cbor(reader, result);
  if (code == CARDANO_SUCCESS)
    code = require_end(reader);
  cardano_cbor_reader_unref(&reader);
  return code;
}

static cardano_error_t
serialize_redeemer(cardano_redeemer_t* value, lean_object** result)
{
  cardano_cbor_writer_t* writer = cardano_cbor_writer_new();
  if (writer == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_error_t code = cardano_redeemer_to_cbor(value, writer);
  if (code == CARDANO_SUCCESS)
    code = component_writer_bytes(writer, result);
  cardano_cbor_writer_unref(&writer);
  return code;
}

static cardano_error_t
parse_redeemers(lean_object* bytes, cardano_redeemer_list_t** result)
{
  cardano_cbor_reader_t* reader = cardano_cbor_reader_new(lean_sarray_cptr(bytes), lean_sarray_size(bytes));
  if (reader == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_error_t code = cardano_redeemer_list_from_cbor(reader, result);
  if (code == CARDANO_SUCCESS)
    code = require_end(reader);
  cardano_cbor_reader_unref(&reader);
  return code;
}

static cardano_error_t
serialize_redeemers(cardano_redeemer_list_t* value, lean_object** result)
{
  cardano_cbor_writer_t* writer = cardano_cbor_writer_new();
  if (writer == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_error_t code = cardano_redeemer_list_to_cbor(value, writer);
  if (code == CARDANO_SUCCESS)
    code = component_writer_bytes(writer, result);
  cardano_cbor_writer_unref(&writer);
  return code;
}

static cardano_error_t
parse_cost_models(lean_object* bytes, cardano_costmdls_t** result)
{
  cardano_cbor_reader_t* reader = cardano_cbor_reader_new(lean_sarray_cptr(bytes), lean_sarray_size(bytes));
  if (reader == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_error_t code = check_cost_model_map(reader);
  if (code == CARDANO_SUCCESS)
    code = require_end(reader);
  cardano_cbor_reader_unref(&reader);
  if (code != CARDANO_SUCCESS)
    return code;
  reader = cardano_cbor_reader_new(lean_sarray_cptr(bytes), lean_sarray_size(bytes));
  if (reader == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  code = cardano_costmdls_from_cbor(reader, result);
  if (code == CARDANO_SUCCESS)
    code = require_end(reader);
  cardano_cbor_reader_unref(&reader);
  return code;
}

static cardano_error_t
serialize_cost_models(cardano_costmdls_t* value, lean_object** result)
{
  cardano_cbor_writer_t* writer = cardano_cbor_writer_new();
  if (writer == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_error_t code = cardano_costmdls_to_cbor(value, writer);
  if (code == CARDANO_SUCCESS)
    code = component_writer_bytes(writer, result);
  cardano_cbor_writer_unref(&writer);
  return code;
}

static cardano_error_t
parse_witnesses(lean_object* bytes, cardano_witness_set_t** result)
{
  cardano_cbor_reader_t* reader = cardano_cbor_reader_new(lean_sarray_cptr(bytes), lean_sarray_size(bytes));
  if (reader == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_error_t code = check_witness_map_reader(reader);
  if (code == CARDANO_SUCCESS)
    code = require_end(reader);
  cardano_cbor_reader_unref(&reader);
  if (code != CARDANO_SUCCESS)
    return code;
  reader = cardano_cbor_reader_new(lean_sarray_cptr(bytes), lean_sarray_size(bytes));
  if (reader == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  code = cardano_witness_set_from_cbor(reader, result);
  if (code == CARDANO_SUCCESS)
    code = require_end(reader);
  cardano_cbor_reader_unref(&reader);
  return code;
}

static cardano_error_t
serialize_witnesses(cardano_witness_set_t* value, lean_object** result)
{
  cardano_cbor_writer_t* writer = cardano_cbor_writer_new();
  if (writer == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_error_t code = cardano_witness_set_to_cbor(value, writer);
  if (code == CARDANO_SUCCESS)
    code = component_writer_bytes(writer, result);
  cardano_cbor_writer_unref(&writer);
  return code;
}

/* BOOTSTRAP WITNESSES *******************************************************/

static cardano_error_t
build_bootstrap(lean_object* fields, cardano_bootstrap_witness_t** result)
{
  cardano_ed25519_public_key_t* key        = NULL;
  cardano_ed25519_signature_t*  signature  = NULL;
  cardano_buffer_t*             chain      = NULL;
  cardano_buffer_t*             attributes = NULL;
  cardano_error_t               code;
  lean_object*                  children = FIELD_CHILDREN(fields);
  if (lean_is_scalar(children) || !lean_is_scalar(lean_ctor_get(children, 1)))
    return CARDANO_ERROR_INVALID_ARGUMENT;
  lean_object* buffers = lean_ctor_get(children, 0);
  if (lean_sarray_size(FIELD_BYTES(buffers)) != 32)
    return CARDANO_ERROR_INVALID_ARGUMENT;
  TRY(cardano_ed25519_public_key_from_bytes(lean_sarray_cptr(FIELD_BYTES(fields)), lean_sarray_size(FIELD_BYTES(fields)), &key));
  TRY(cardano_ed25519_signature_from_bytes(lean_sarray_cptr(FIELD_EXTRA(fields)), lean_sarray_size(FIELD_EXTRA(fields)), &signature));
  chain      = cardano_buffer_new(32);
  attributes = cardano_buffer_new(lean_sarray_size(FIELD_EXTRA(buffers)));
  if (chain == NULL || attributes == NULL)
  {
    code = CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
    goto cleanup;
  }
  TRY(cardano_buffer_write(chain, lean_sarray_cptr(FIELD_BYTES(buffers)), lean_sarray_size(FIELD_BYTES(buffers))));
  TRY(cardano_buffer_write(attributes, lean_sarray_cptr(FIELD_EXTRA(buffers)), lean_sarray_size(FIELD_EXTRA(buffers))));
  TRY(cardano_bootstrap_witness_new(key, signature, chain, attributes, result));
cleanup:
  cardano_ed25519_public_key_unref(&key);
  cardano_ed25519_signature_unref(&signature);
  cardano_buffer_unref(&chain);
  cardano_buffer_unref(&attributes);
  return code;
}

static cardano_error_t
read_bootstrap(cardano_bootstrap_witness_t* value, lean_object** result)
{
  cardano_ed25519_public_key_t* key        = cardano_bootstrap_witness_get_vkey(value);
  cardano_ed25519_signature_t*  signature  = cardano_bootstrap_witness_get_signature(value);
  cardano_buffer_t*             chain      = cardano_bootstrap_witness_get_chain_code(value);
  cardano_buffer_t*             attributes = cardano_bootstrap_witness_get_attributes(value);
  cardano_error_t               code       = CARDANO_SUCCESS;
  if (key == NULL || signature == NULL || chain == NULL || attributes == NULL)
  {
    code = CARDANO_ERROR_POINTER_IS_NULL;
    goto cleanup;
  }
  *result = component_node(0, 0, copy_bytes(cardano_ed25519_public_key_get_data(key), cardano_ed25519_public_key_get_bytes_size(key)), copy_bytes(cardano_ed25519_signature_get_data(signature), cardano_ed25519_signature_get_bytes_size(signature)), lean_mk_string(""), component_cons(component_node(0, 0, copy_bytes(cardano_buffer_get_data(chain), cardano_buffer_get_size(chain)), copy_bytes(cardano_buffer_get_data(attributes), cardano_buffer_get_size(attributes)), lean_mk_string(""), lean_box(0)), lean_box(0)));
cleanup:
  cardano_ed25519_public_key_unref(&key);
  cardano_ed25519_signature_unref(&signature);
  cardano_buffer_unref(&chain);
  cardano_buffer_unref(&attributes);
  return code;
}

/* REDEEMERS AND DECLARED BUDGETS *********************************************/

static cardano_error_t
build_redeemer(lean_object* fields, cardano_redeemer_t** result)
{
  cardano_plutus_data_t* data  = NULL;
  cardano_ex_units_t*    units = NULL;
  cardano_error_t        code;
  lean_object*           children = FIELD_CHILDREN(fields);
  if (FIELD_KIND(fields) > 6 || lean_is_scalar(children) || !lean_is_scalar(lean_ctor_get(children, 1)))
    return CARDANO_ERROR_INVALID_ARGUMENT;
  lean_object* budget = lean_ctor_get(children, 0);
  TRY(parse_data(FIELD_BYTES(fields), &data));
  TRY(cardano_ex_units_new(FIELD_KIND(budget), FIELD_NUMBER(budget), &units));
  TRY(cardano_redeemer_new((cardano_redeemer_tag_t)FIELD_KIND(fields), FIELD_NUMBER(fields), data, units, result));
cleanup:
  cardano_plutus_data_unref(&data);
  cardano_ex_units_unref(&units);
  return code;
}

static cardano_error_t
read_redeemer(cardano_redeemer_t* value, lean_object** result)
{
  cardano_plutus_data_t* data  = cardano_redeemer_get_data(value);
  cardano_ex_units_t*    units = cardano_redeemer_get_ex_units(value);
  lean_object*           bytes = NULL;
  cardano_error_t        code;
  TRY(serialize_data(data, &bytes));
  *result = component_node(cardano_redeemer_get_tag(value), cardano_redeemer_get_index(value), bytes, copy_bytes(NULL, 0), lean_mk_string(""), component_cons(component_leaf(cardano_ex_units_get_memory(units), cardano_ex_units_get_cpu_steps(units), copy_bytes(NULL, 0)), lean_box(0)));
  bytes   = NULL;
cleanup:
  if (bytes != NULL)
    lean_dec(bytes);
  cardano_plutus_data_unref(&data);
  cardano_ex_units_unref(&units);
  return code;
}

/* COLLECTIONS **************************************************************/

static cardano_error_t
build_bootstrap_set(lean_object* fields, cardano_bootstrap_witness_set_t** result)
{
  cardano_bootstrap_witness_set_t* collection = NULL;
  cardano_bootstrap_witness_t*     child      = NULL;
  cardano_error_t                  code;
  TRY(cardano_bootstrap_witness_set_new(&collection));
  TRY(cardano_bootstrap_witness_set_set_use_tag(collection, FIELD_KIND(fields) != 0));
  for (lean_object* items = FIELD_CHILDREN(fields); !lean_is_scalar(items); items = lean_ctor_get(items, 1))
  {
    TRY(parse_bootstrap(FIELD_BYTES(lean_ctor_get(items, 0)), &child));
    TRY(cardano_bootstrap_witness_set_add(collection, child));
    cardano_bootstrap_witness_unref(&child);
    child = NULL;
  }
  *result    = collection;
  collection = NULL;
cleanup:
  cardano_bootstrap_witness_unref(&child);
  cardano_bootstrap_witness_set_unref(&collection);
  return code;
}

static cardano_error_t
read_bootstrap_set(cardano_bootstrap_witness_set_t* value, lean_object** result)
{
  cardano_bootstrap_witness_t* child    = NULL;
  lean_object*                 children = lean_box(0);
  lean_object*                 bytes    = NULL;
  cardano_error_t              code     = CARDANO_SUCCESS;
  for (size_t i = 0; i < cardano_bootstrap_witness_set_get_length(value); ++i)
  {
    TRY(cardano_bootstrap_witness_set_get(value, i, &child));
    TRY(serialize_bootstrap(child, &bytes));
    children = component_cons(component_leaf(0, 0, bytes), children);
    bytes    = NULL;
    cardano_bootstrap_witness_unref(&child);
    child = NULL;
  }
  *result  = component_node(cardano_bootstrap_witness_set_get_use_tag(value), 0, copy_bytes(NULL, 0), copy_bytes(NULL, 0), lean_mk_string(""), component_reverse(children));
  children = lean_box(0);
cleanup:
  if (bytes != NULL)
    lean_dec(bytes);
  lean_dec(children);
  cardano_bootstrap_witness_unref(&child);
  return code;
}

static cardano_error_t
build_datum_set(lean_object* fields, cardano_plutus_data_set_t** result)
{
  cardano_plutus_data_set_t* collection = NULL;
  cardano_plutus_data_t*     child      = NULL;
  cardano_error_t            code;
  TRY(cardano_plutus_data_set_new(&collection));
  TRY(cardano_plutus_data_set_set_use_tag(collection, FIELD_KIND(fields) != 0));
  for (lean_object* items = FIELD_CHILDREN(fields); !lean_is_scalar(items); items = lean_ctor_get(items, 1))
  {
    TRY(parse_data(FIELD_BYTES(lean_ctor_get(items, 0)), &child));
    TRY(cardano_plutus_data_set_add(collection, child));
    cardano_plutus_data_unref(&child);
    child = NULL;
  }
  *result    = collection;
  collection = NULL;
cleanup:
  cardano_plutus_data_unref(&child);
  cardano_plutus_data_set_unref(&collection);
  return code;
}

static cardano_error_t
read_datum_set(cardano_plutus_data_set_t* value, lean_object** result)
{
  cardano_plutus_data_t* child    = NULL;
  lean_object*           children = lean_box(0);
  lean_object*           bytes    = NULL;
  cardano_error_t        code     = CARDANO_SUCCESS;
  for (size_t i = 0; i < cardano_plutus_data_set_get_length(value); ++i)
  {
    TRY(cardano_plutus_data_set_get(value, i, &child));
    TRY(serialize_data(child, &bytes));
    children = component_cons(component_leaf(0, 0, bytes), children);
    bytes    = NULL;
    cardano_plutus_data_unref(&child);
    child = NULL;
  }
  *result  = component_node(cardano_plutus_data_set_get_use_tag(value), 0, copy_bytes(NULL, 0), copy_bytes(NULL, 0), lean_mk_string(""), component_reverse(children));
  children = lean_box(0);
cleanup:
  if (bytes != NULL)
    lean_dec(bytes);
  lean_dec(children);
  cardano_plutus_data_unref(&child);
  return code;
}

static cardano_error_t
build_redeemers(lean_object* fields, cardano_redeemer_list_t** result)
{
  cardano_redeemer_list_t* collection = NULL;
  cardano_redeemer_t*      child      = NULL;
  cardano_error_t          code;
  TRY(cardano_redeemer_list_new(&collection));
  for (lean_object* items = FIELD_CHILDREN(fields); !lean_is_scalar(items); items = lean_ctor_get(items, 1))
  {
    TRY(parse_redeemer(FIELD_BYTES(lean_ctor_get(items, 0)), &child));
    TRY(cardano_redeemer_list_add(collection, child));
    cardano_redeemer_unref(&child);
    child = NULL;
  }
  *result    = collection;
  collection = NULL;
cleanup:
  cardano_redeemer_unref(&child);
  cardano_redeemer_list_unref(&collection);
  return code;
}

static cardano_error_t
read_redeemers(cardano_redeemer_list_t* value, lean_object** result)
{
  cardano_redeemer_t* child    = NULL;
  lean_object*        children = lean_box(0);
  lean_object*        bytes    = NULL;
  cardano_error_t     code     = CARDANO_SUCCESS;
  for (size_t i = 0; i < cardano_redeemer_list_get_length(value); ++i)
  {
    TRY(cardano_redeemer_list_get(value, i, &child));
    TRY(serialize_redeemer(child, &bytes));
    children = component_cons(component_leaf(0, 0, bytes), children);
    bytes    = NULL;
    cardano_redeemer_unref(&child);
    child = NULL;
  }
  *result  = component_node(0, 0, copy_bytes(NULL, 0), copy_bytes(NULL, 0), lean_mk_string(""), component_reverse(children));
  children = lean_box(0);
cleanup:
  if (bytes != NULL)
    lean_dec(bytes);
  lean_dec(children);
  cardano_redeemer_unref(&child);
  return code;
}

/* COST MODELS **************************************************************/

static cardano_error_t
build_cost_models(lean_object* fields, cardano_costmdls_t** result)
{
  cardano_costmdls_t*   models = NULL;
  cardano_cost_model_t* model  = NULL;
  int64_t               costs[2048];
  cardano_error_t       code;
  TRY(cardano_costmdls_new(&models));
  for (lean_object* items = FIELD_CHILDREN(fields); !lean_is_scalar(items); items = lean_ctor_get(items, 1))
  {
    lean_object* entry = lean_ctor_get(items, 0);
    size_t       size  = 0;
    if (FIELD_KIND(entry) > 3)
    {
      code = CARDANO_ERROR_INVALID_ARGUMENT;
      goto cleanup;
    }
    for (lean_object* values = FIELD_CHILDREN(entry); !lean_is_scalar(values); values = lean_ctor_get(values, 1))
    {
      if (size == 2048)
      {
        code = CARDANO_ERROR_INVALID_ARGUMENT;
        goto cleanup;
      }
      const char* text = lean_string_cstr(FIELD_TEXT(lean_ctor_get(values, 0)));
      char*       end  = NULL;
      errno            = 0;
      intmax_t value   = strtoimax(text, &end, 10);
      if (errno != 0 || end == text || *end != '\0' || value < INT64_MIN || value > INT64_MAX)
      {
        code = CARDANO_ERROR_INVALID_ARGUMENT;
        goto cleanup;
      }
      costs[size++] = (int64_t)value;
    }
    TRY(cardano_cost_model_new((cardano_plutus_language_version_t)FIELD_KIND(entry), costs, size, &model));
    TRY(cardano_costmdls_insert(models, model));
    cardano_cost_model_unref(&model);
    model = NULL;
  }
  *result = models;
  models  = NULL;
cleanup:
  cardano_cost_model_unref(&model);
  cardano_costmdls_unref(&models);
  return code;
}

static cardano_error_t
read_cost_models(cardano_costmdls_t* value, lean_object** result)
{
  cardano_cost_model_t* model   = NULL;
  lean_object*          entries = lean_box(0);
  lean_object*          costs   = lean_box(0);
  cardano_error_t       code;
  for (size_t language = 0; language < 256; ++language)
  {
    TRY(cardano_costmdls_get_by_language_id(value, (uint8_t)language, &model));
    if (model == NULL)
      continue;
    for (size_t i = 0; i < cardano_cost_model_get_costs_size(model); ++i)
    {
      int64_t cost;
      char    text[32];
      TRY(cardano_cost_model_get_cost(model, i, &cost));
      snprintf(text, sizeof(text), "%" PRId64, cost);
      costs = component_cons(component_node(0, 0, copy_bytes(NULL, 0), copy_bytes(NULL, 0), lean_mk_string(text), lean_box(0)), costs);
    }
    entries = component_cons(component_node(language, 0, copy_bytes(NULL, 0), copy_bytes(NULL, 0), lean_mk_string(""), component_reverse(costs)), entries);
    costs   = lean_box(0);
    cardano_cost_model_unref(&model);
    model = NULL;
  }
  *result = component_node(0, 0, copy_bytes(NULL, 0), copy_bytes(NULL, 0), lean_mk_string(""), component_reverse(entries));
  entries = lean_box(0);
cleanup:
  lean_dec(entries);
  lean_dec(costs);
  cardano_cost_model_unref(&model);
  return code;
}

/* COMPLETE WITNESS SETS *****************************************************/

static cardano_error_t
build_witnesses(lean_object* fields, cardano_witness_set_t** result)
{
  cardano_witness_set_t* witnesses = NULL;
  cardano_script_t*      script    = NULL;

  cardano_vkey_witness_set_t*      vkey_set      = NULL;
  cardano_bootstrap_witness_set_t* bootstrap_set = NULL;
  cardano_plutus_data_set_t*       datum_set     = NULL;
  cardano_redeemer_list_t*         redeemers     = NULL;
  cardano_error_t                  code;
  TRY(cardano_witness_set_new(&witnesses));
  for (lean_object* items = FIELD_CHILDREN(fields); !lean_is_scalar(items); items = lean_ctor_get(items, 1))
  {
    lean_object* field = lean_ctor_get(items, 0);
    switch (FIELD_KIND(field))
    {
      case 0:
        TRY(parse_vkey_set(FIELD_BYTES(field), &vkey_set));
        TRY(cardano_witness_set_set_vkeys(witnesses, vkey_set));
        cardano_vkey_witness_set_unref(&vkey_set);
        vkey_set = NULL;
        break;
      case 2:
        TRY(parse_bootstrap_set(FIELD_BYTES(field), &bootstrap_set));
        TRY(cardano_witness_set_set_bootstrap(witnesses, bootstrap_set));
        cardano_bootstrap_witness_set_unref(&bootstrap_set);
        bootstrap_set = NULL;
        break;
      case 4:
        TRY(parse_datum_set(FIELD_BYTES(field), &datum_set));
        TRY(cardano_witness_set_set_plutus_data(witnesses, datum_set));
        cardano_plutus_data_set_unref(&datum_set);
        datum_set = NULL;
        break;
      case 5:
        TRY(parse_redeemers(FIELD_BYTES(field), &redeemers));
        TRY(cardano_witness_set_set_redeemers(witnesses, redeemers));
        cardano_redeemer_list_unref(&redeemers);
        redeemers = NULL;
        break;
      case 9:
        for (lean_object* scripts = FIELD_CHILDREN(field); !lean_is_scalar(scripts); scripts = lean_ctor_get(scripts, 1))
        {
          cardano_script_language_t language;
          TRY(parse_script(FIELD_BYTES(lean_ctor_get(scripts, 0)), &script));
          TRY(cardano_script_get_language(script, &language));
          switch (language)
          {
            case CARDANO_SCRIPT_LANGUAGE_NATIVE:
              TRY(prepare_witness_native(witnesses, FIELD_NUMBER(field) != 0));
              break;
            case CARDANO_SCRIPT_LANGUAGE_PLUTUS_V1:
              TRY(prepare_witness_plutus_v1(witnesses, FIELD_NUMBER(field) != 0));
              break;
            case CARDANO_SCRIPT_LANGUAGE_PLUTUS_V2:
              TRY(prepare_witness_plutus_v2(witnesses, FIELD_NUMBER(field) != 0));
              break;
            case CARDANO_SCRIPT_LANGUAGE_PLUTUS_V3:
              TRY(prepare_witness_plutus_v3(witnesses, FIELD_NUMBER(field) != 0));
              break;
            case CARDANO_SCRIPT_LANGUAGE_PLUTUS_V4:
              TRY(prepare_witness_plutus_v4(witnesses, FIELD_NUMBER(field) != 0));
              break;
            default:
              code = CARDANO_ERROR_INVALID_SCRIPT_LANGUAGE;
              goto cleanup;
          }
          TRY(cardano_witness_set_add_script(witnesses, script));
          cardano_script_unref(&script);
          script = NULL;
        }
        break;
      default:
        code = CARDANO_ERROR_INVALID_ARGUMENT;
        goto cleanup;
    }
  }
  *result   = witnesses;
  witnesses = NULL;
cleanup:
  cardano_vkey_witness_set_unref(&vkey_set);
  cardano_bootstrap_witness_set_unref(&bootstrap_set);
  cardano_plutus_data_set_unref(&datum_set);
  cardano_redeemer_list_unref(&redeemers);
  cardano_script_unref(&script);
  cardano_witness_set_unref(&witnesses);
  return code;
}

static cardano_error_t
read_witnesses(cardano_witness_set_t* value, lean_object** result)
{
  cardano_vkey_witness_set_t*      vkey_set      = cardano_witness_set_get_vkeys(value);
  cardano_bootstrap_witness_set_t* bootstrap_set = cardano_witness_set_get_bootstrap(value);
  cardano_plutus_data_set_t*       datum_set     = cardano_witness_set_get_plutus_data(value);
  cardano_redeemer_list_t*         redeemers     = cardano_witness_set_get_redeemers(value);
  lean_object*                     fields        = lean_box(0);
  lean_object*                     scripts       = lean_box(0);
  lean_object*                     bytes         = NULL;
  cardano_error_t                  code;
  if (vkey_set != NULL)
  {
    TRY(serialize_vkey_set(vkey_set, &bytes));
    fields = component_cons(component_leaf(0, 0, bytes), fields);
    bytes  = NULL;
  }
  if (bootstrap_set != NULL)
  {
    TRY(serialize_bootstrap_set(bootstrap_set, &bytes));
    fields = component_cons(component_leaf(2, 0, bytes), fields);
    bytes  = NULL;
  }
  if (datum_set != NULL)
  {
    TRY(serialize_datum_set(datum_set, &bytes));
    fields = component_cons(component_leaf(4, 0, bytes), fields);
    bytes  = NULL;
  }
  if (redeemers != NULL)
  {
    TRY(serialize_redeemers(redeemers, &bytes));
    fields = component_cons(component_leaf(5, 0, bytes), fields);
    bytes  = NULL;
  }
  TRY(read_witness_native(value, &scripts));
  TRY(read_witness_plutus_v1(value, &scripts));
  TRY(read_witness_plutus_v2(value, &scripts));
  TRY(read_witness_plutus_v3(value, &scripts));
  TRY(read_witness_plutus_v4(value, &scripts));
  fields  = component_cons(component_node(9, 0, copy_bytes(NULL, 0), copy_bytes(NULL, 0), lean_mk_string(""), component_reverse(scripts)), fields);
  scripts = lean_box(0);
  *result = component_node(0, 0, copy_bytes(NULL, 0), copy_bytes(NULL, 0), lean_mk_string(""), component_reverse(fields));
  fields  = lean_box(0);
cleanup:
  if (bytes != NULL)
    lean_dec(bytes);
  lean_dec(fields);
  lean_dec(scripts);
  cardano_vkey_witness_set_unref(&vkey_set);
  cardano_bootstrap_witness_set_unref(&bootstrap_set);
  cardano_plutus_data_set_unref(&datum_set);
  cardano_redeemer_list_unref(&redeemers);
  return code;
}

/* FOREIGN OPERATIONS *******************************************************/

/* Borrow both encodings. Native computation preserves redeemer/datum caches. */
LEAN_EXPORT lean_obj_res
cometa_lean_script_data_hash(b_lean_obj_arg witness_bytes, b_lean_obj_arg model_bytes)
{
  cardano_witness_set_t*     witnesses = NULL;
  cardano_costmdls_t*        models    = NULL;
  cardano_plutus_data_set_t* datums    = NULL;
  cardano_redeemer_list_t*   redeemers = NULL;
  cardano_blake2b_hash_t*    hash      = NULL;
  lean_object*               result    = NULL;
  cardano_error_t            code;
  TRY(parse_witnesses(witness_bytes, &witnesses));
  TRY(parse_cost_models(model_bytes, &models));
  datums    = cardano_witness_set_get_plutus_data(witnesses);
  redeemers = cardano_witness_set_get_redeemers(witnesses);
  TRY(cardano_compute_script_data_hash(models, redeemers, datums, &hash));
  result = hash == NULL ? copy_bytes(NULL, 0) : copy_bytes(cardano_blake2b_hash_get_data(hash), cardano_blake2b_hash_get_bytes_size(hash));
cleanup:
  cardano_blake2b_hash_unref(&hash);
  cardano_plutus_data_set_unref(&datums);
  cardano_redeemer_list_unref(&redeemers);
  cardano_costmdls_unref(&models);
  cardano_witness_set_unref(&witnesses);
  if (code == CARDANO_SUCCESS)
    return lean_io_result_mk_ok(result);
  return native_error(code);
}

/* Extract a native-serialized complete witness set, retaining cached data. */
LEAN_EXPORT lean_obj_res
cometa_lean_transaction_witnesses(b_lean_obj_arg bytes)
{
  cardano_transaction_t* transaction = NULL;
  cardano_witness_set_t* witnesses   = NULL;
  lean_object*           result      = NULL;
  cardano_error_t        code;
  TRY(parse_witness_transaction(bytes, &transaction));
  witnesses = cardano_transaction_get_witness_set(transaction);
  TRY(serialize_witnesses(witnesses, &result));
cleanup:
  cardano_witness_set_unref(&witnesses);
  cardano_transaction_unref(&transaction);
  if (code == CARDANO_SUCCESS)
    return lean_io_result_mk_ok(result);
  if (result != NULL)
    lean_dec(result);
  return native_error(code);
}

/* Borrow all encodings; constructors/getters own references. Validate the final
 * serialized transaction's body, auxiliary payload, validity and witness bytes. */
LEAN_EXPORT lean_obj_res
cometa_lean_assemble_transaction(b_lean_obj_arg body_bytes, b_lean_obj_arg witness_bytes, b_lean_obj_arg auxiliary_bytes, uint8_t valid)
{
  cardano_transaction_body_t* body               = NULL;
  cardano_witness_set_t*      witnesses          = NULL;
  cardano_witness_set_t*      observed_witnesses = NULL;
  cardano_auxiliary_data_t*   auxiliary          = NULL;
  cardano_transaction_t*      transaction        = NULL;
  cardano_transaction_t*      observed           = NULL;
  cardano_cbor_writer_t*      writer             = NULL;
  lean_object*                expected_witnesses = NULL;
  lean_object*                actual_witnesses   = NULL;
  lean_object*                after[3]           = { NULL, NULL, NULL };
  lean_object*                result             = NULL;
  cardano_error_t             code;
  TRY(parse_body(body_bytes, &body));
  TRY(parse_witnesses(witness_bytes, &witnesses));
  if (lean_sarray_size(auxiliary_bytes) != 0)
    TRY(parse_auxiliary(auxiliary_bytes, &auxiliary));
  TRY(serialize_witnesses(witnesses, &expected_witnesses));
  TRY(cardano_transaction_new(body, witnesses, auxiliary, &transaction));
  TRY(cardano_transaction_set_is_valid(transaction, valid != 0));
  writer = cardano_cbor_writer_new();
  if (writer == NULL)
  {
    code = CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
    goto cleanup;
  }
  TRY(cardano_transaction_to_cbor(transaction, writer));
  TRY(component_writer_bytes(writer, &result));
  TRY(parse_witness_transaction(result, &observed));
  TRY(snapshot_script_preserved_fields(observed, &after[0], &after[1], &after[2]));
  observed_witnesses = cardano_transaction_get_witness_set(observed);
  TRY(serialize_witnesses(observed_witnesses, &actual_witnesses));
  if (!same_witness_bytes(body_bytes, after[0]) || !same_witness_bytes(auxiliary_bytes, after[1]) || !same_witness_bytes(expected_witnesses, actual_witnesses) || cardano_transaction_get_is_valid(observed) != (valid != 0))
    code = CARDANO_ERROR_INVALID_ARGUMENT;
cleanup:
  for (size_t i = 0; i < 3; ++i)
    if (after[i] != NULL)
      lean_dec(after[i]);
  if (expected_witnesses != NULL)
    lean_dec(expected_witnesses);
  if (actual_witnesses != NULL)
    lean_dec(actual_witnesses);
  cardano_cbor_writer_unref(&writer);
  cardano_transaction_body_unref(&body);
  cardano_witness_set_unref(&witnesses);
  cardano_witness_set_unref(&observed_witnesses);
  cardano_auxiliary_data_unref(&auxiliary);
  cardano_transaction_unref(&transaction);
  cardano_transaction_unref(&observed);
  if (code == CARDANO_SUCCESS)
    return lean_io_result_mk_ok(result);
  if (result != NULL)
    lean_dec(result);
  return native_error(code);
}

/* Body getter retains its original native cache, including unmodeled fields. */
LEAN_EXPORT lean_obj_res
cometa_lean_transaction_body(b_lean_obj_arg bytes)
{
  cardano_transaction_t*      transaction = NULL;
  cardano_transaction_body_t* body        = NULL;
  lean_object*                result      = NULL;
  cardano_error_t             code;
  TRY(parse_witness_transaction(bytes, &transaction));
  body = cardano_transaction_get_body(transaction);
  TRY(serialize_body(body, &result));
cleanup:
  cardano_transaction_body_unref(&body);
  cardano_transaction_unref(&transaction);
  if (code == CARDANO_SUCCESS)
    return lean_io_result_mk_ok(result);
  if (result != NULL)
    lean_dec(result);
  return native_error(code);
}

/* Native canonical redeemer position; absent pointers remain domain errors. */
LEAN_EXPORT lean_obj_res
cometa_lean_redeemer_index(b_lean_obj_arg bytes, uint8_t tag, uint64_t purpose_index)
{
  cardano_transaction_t* transaction = NULL;
  uint64_t               index       = 0;
  cardano_error_t        code;
  if (tag > 6)
    return native_error(CARDANO_ERROR_INVALID_ARGUMENT);
  TRY(parse_witness_transaction(bytes, &transaction));
  TRY(cardano_transaction_find_redeemer_index(transaction, (cardano_redeemer_tag_t)tag, purpose_index, &index));
cleanup:
  cardano_transaction_unref(&transaction);
  if (code == CARDANO_SUCCESS)
    return lean_io_result_mk_ok(lean_box_uint64(index));
  return native_error(code);
}

/* Borrow two encodings. Native transaction lookup defines purpose order. */
LEAN_EXPORT lean_obj_res
cometa_lean_certificate_index(b_lean_obj_arg bytes, b_lean_obj_arg certificate_bytes)
{
  cardano_transaction_t* transaction = NULL;
  cardano_certificate_t* certificate = NULL;
  cardano_error_t        code;
  uint64_t               index = 0;
  TRY(parse_witness_transaction(bytes, &transaction));
  TRY(parse_certificate(certificate_bytes, &certificate));
  TRY(cardano_transaction_find_certificate_index(transaction, certificate, &index));
cleanup:
  cardano_transaction_unref(&transaction);
  cardano_certificate_unref(&certificate);
  if (code == CARDANO_SUCCESS)
    return lean_io_result_mk_ok(lean_box_uint64(index));
  return native_error(code);
}

/* Borrow two encodings. Native transaction lookup defines purpose order. */
LEAN_EXPORT lean_obj_res
cometa_lean_proposal_index(b_lean_obj_arg bytes, b_lean_obj_arg proposal_bytes)
{
  cardano_transaction_t*        transaction = NULL;
  cardano_proposal_procedure_t* proposal    = NULL;
  cardano_error_t               code;
  uint64_t                      index = 0;
  TRY(parse_witness_transaction(bytes, &transaction));
  TRY(parse_proposal_procedure(proposal_bytes, &proposal));
  TRY(cardano_transaction_find_proposal_index(transaction, proposal, &index));
cleanup:
  cardano_transaction_unref(&transaction);
  cardano_proposal_procedure_unref(&proposal);
  if (code == CARDANO_SUCCESS)
    return lean_io_result_mk_ok(lean_box_uint64(index));
  return native_error(code);
}

LEAN_EXPORT lean_obj_res
cometa_lean_vote_index(b_lean_obj_arg bytes, uint8_t kind, b_lean_obj_arg hash)
{
  cardano_transaction_t* transaction = NULL;
  cardano_credential_t*  credential  = NULL;
  cardano_voter_t*       voter       = NULL;
  cardano_error_t        code;
  uint64_t               index = 0;
  if (kind > 4)
    return native_error(CARDANO_ERROR_INVALID_ARGUMENT);
  lean_object* fields = component_leaf(kind == 1 || kind == 3 ? 1 : 0, 0, copy_bytes(lean_sarray_cptr(hash), lean_sarray_size(hash)));
  code                = build_credential(fields, &credential);
  lean_dec(fields);
  if (code != CARDANO_SUCCESS)
    goto cleanup;
  TRY(cardano_voter_new((cardano_voter_type_t)kind, credential, &voter));
  TRY(parse_witness_transaction(bytes, &transaction));
  TRY(cardano_transaction_find_vote_index(transaction, voter, &index));
cleanup:
  cardano_transaction_unref(&transaction);
  cardano_credential_unref(&credential);
  cardano_voter_unref(&voter);
  if (code == CARDANO_SUCCESS)
    return lean_io_result_mk_ok(lean_box_uint64(index));
  return native_error(code);
}
#endif
