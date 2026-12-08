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

#ifndef COMETA_CONTEXT_H
#define COMETA_CONTEXT_H

/* CONTEXTUAL MAP CODECS *****************************************************/
static cardano_error_t
parse_direct_deposits(lean_object* bytes, cardano_direct_deposit_map_t** result)
{
  cardano_cbor_reader_t* reader = cardano_cbor_reader_new(lean_sarray_cptr(bytes), lean_sarray_size(bytes));
  if (reader == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_error_t code;
  TRY(check_withdrawal_keys(reader));
  TRY(require_end(reader));
  cardano_cbor_reader_unref(&reader);
  reader = cardano_cbor_reader_new(lean_sarray_cptr(bytes), lean_sarray_size(bytes));
  if (reader == NULL)
  {
    code = CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
    goto cleanup;
  }
  TRY(cardano_direct_deposit_map_from_cbor(reader, result));
  TRY(require_end(reader));
cleanup:
  cardano_cbor_reader_unref(&reader);
  return code;
}

static cardano_error_t
serialize_direct_deposits(cardano_direct_deposit_map_t* map, lean_object** result)
{
  cardano_cbor_writer_t* writer = cardano_cbor_writer_new();
  if (writer == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_error_t code = cardano_direct_deposit_map_to_cbor(map, writer);
  if (code == CARDANO_SUCCESS)
    code = component_writer_bytes(writer, result);
  cardano_cbor_writer_unref(&writer);
  return code;
}

static cardano_error_t
build_direct_deposits(lean_object* fields, cardano_direct_deposit_map_t** result)
{
  cardano_direct_deposit_map_t* map     = NULL;
  cardano_reward_address_t*     account = NULL;
  cardano_error_t               code;
  TRY(cardano_direct_deposit_map_new(&map));
  for (lean_object* list = FIELD_CHILDREN(fields); !lean_is_scalar(list); list = lean_ctor_get(list, 1))
  {
    lean_object* entry = lean_ctor_get(list, 0);
    TRY(parse_reward(FIELD_BYTES(entry), &account));
    TRY(cardano_direct_deposit_map_insert(map, account, FIELD_NUMBER(entry)));
    cardano_reward_address_unref(&account);
    account = NULL;
  }
  *result = map;
  map     = NULL;
cleanup:
  cardano_reward_address_unref(&account);
  cardano_direct_deposit_map_unref(&map);
  return code;
}

static cardano_error_t
read_direct_deposits(cardano_direct_deposit_map_t* map, lean_object** result)
{
  cardano_reward_address_t* account = NULL;
  lean_object*              entries = lean_box(0);
  cardano_error_t           code    = CARDANO_SUCCESS;
  for (size_t i = 0; i < cardano_direct_deposit_map_get_length(map); ++i)
  {
    uint64_t amount;
    TRY(cardano_direct_deposit_map_get_key_value_at(map, i, &account, &amount));
    entries = component_cons(component_leaf(0, amount, copy_bytes(cardano_reward_address_get_bytes(account), cardano_reward_address_get_bytes_size(account))), entries);
    cardano_reward_address_unref(&account);
    account = NULL;
  }
  *result = component_node(0, 0, copy_bytes(NULL, 0), copy_bytes(NULL, 0), lean_mk_string(""), component_reverse(entries));
  entries = lean_box(0);
cleanup:
  lean_dec(entries);
  cardano_reward_address_unref(&account);
  return code;
}

static cardano_error_t
parse_account_balance_interval(lean_object* bytes, cardano_account_balance_interval_t** result)
{
  cardano_cbor_reader_t* reader = cardano_cbor_reader_new(lean_sarray_cptr(bytes), lean_sarray_size(bytes));
  if (reader == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_error_t code;
  TRY(cardano_account_balance_interval_from_cbor(reader, result));
  TRY(require_end(reader));
cleanup:
  cardano_cbor_reader_unref(&reader);
  return code;
}

static cardano_error_t
serialize_account_balance_interval(cardano_account_balance_interval_t* value, lean_object** result)
{
  cardano_cbor_writer_t* writer = cardano_cbor_writer_new();
  if (writer == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_error_t code = cardano_account_balance_interval_to_cbor(value, writer);
  if (code == CARDANO_SUCCESS)
    code = component_writer_bytes(writer, result);
  cardano_cbor_writer_unref(&writer);
  return code;
}

static cardano_error_t
parse_account_balance_intervals_map(lean_object* bytes, cardano_account_balance_intervals_map_t** result)
{
  cardano_cbor_reader_t* reader = cardano_cbor_reader_new(lean_sarray_cptr(bytes), lean_sarray_size(bytes));
  if (reader == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_error_t code;
  TRY(check_withdrawal_keys(reader));
  TRY(require_end(reader));
  cardano_cbor_reader_unref(&reader);
  reader = cardano_cbor_reader_new(lean_sarray_cptr(bytes), lean_sarray_size(bytes));
  if (reader == NULL)
  {
    code = CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
    goto cleanup;
  }
  TRY(cardano_account_balance_intervals_map_from_cbor(reader, result));
  TRY(require_end(reader));
cleanup:
  cardano_cbor_reader_unref(&reader);
  return code;
}

static cardano_error_t
serialize_account_balance_intervals_map(cardano_account_balance_intervals_map_t* value, lean_object** result)
{
  cardano_cbor_writer_t* writer = cardano_cbor_writer_new();
  if (writer == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_error_t code = cardano_account_balance_intervals_map_to_cbor(value, writer);
  if (code == CARDANO_SUCCESS)
    code = component_writer_bytes(writer, result);
  cardano_cbor_writer_unref(&writer);
  return code;
}

static cardano_error_t
parse_required_guards_map(lean_object* bytes, cardano_required_guards_map_t** result)
{
  cardano_cbor_reader_t* reader = cardano_cbor_reader_new(lean_sarray_cptr(bytes), lean_sarray_size(bytes));
  if (reader == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_error_t code;
  TRY(cardano_required_guards_map_from_cbor(reader, result));
  TRY(require_end(reader));
cleanup:
  cardano_cbor_reader_unref(&reader);
  return code;
}

static cardano_error_t
serialize_required_guards_map(cardano_required_guards_map_t* value, lean_object** result)
{
  cardano_cbor_writer_t* writer = cardano_cbor_writer_new();
  if (writer == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_error_t code = cardano_required_guards_map_to_cbor(value, writer);
  if (code == CARDANO_SUCCESS)
    code = component_writer_bytes(writer, result);
  cardano_cbor_writer_unref(&writer);
  return code;
}

/* Bounds are borrowed scalar pointers; copy them before releasing the parent. */
static cardano_error_t
build_account_balance_interval(lean_object* fields, cardano_account_balance_interval_t** result)
{
  uint64_t     lower = FIELD_NUMBER(fields), upper = 0;
  lean_object* children = FIELD_CHILDREN(fields);
  if (FIELD_KIND(fields) == 0)
    return cardano_account_balance_interval_new_exact(lower, result);
  if (FIELD_KIND(fields) > 3)
    return CARDANO_ERROR_INVALID_ARGUMENT;
  if (!lean_is_scalar(children))
    upper = FIELD_NUMBER(lean_ctor_get(children, 0));
  return cardano_account_balance_interval_new((FIELD_KIND(fields) & 1) ? &lower : NULL, (FIELD_KIND(fields) & 2) ? &upper : NULL, result);
}

static cardano_error_t
read_account_balance_interval(cardano_account_balance_interval_t* value, lean_object** result)
{
  const uint64_t* exact    = cardano_account_balance_interval_get_exact_balance(value);
  const uint64_t* lower    = cardano_account_balance_interval_get_inclusive_lower_bound(value);
  const uint64_t* upper    = cardano_account_balance_interval_get_exclusive_upper_bound(value);
  uint64_t        kind     = exact ? 0 : (lower ? 1 : 0) + (upper ? 2 : 0);
  lean_object*    children = upper ? component_cons(component_leaf(0, *upper, copy_bytes(NULL, 0)), lean_box(0)) : lean_box(0);
  *result                  = component_node(kind, exact ? *exact : lower ? *lower
                                                                         : 0,
                           copy_bytes(NULL, 0),
                           copy_bytes(NULL, 0),
                           lean_mk_string(""),
                           children);
  return CARDANO_SUCCESS;
}

/* Indexed getters return owned references, including optional datum values. */
static cardano_error_t
build_account_balance_intervals_map(lean_object* fields, cardano_account_balance_intervals_map_t** result)
{
  cardano_account_balance_intervals_map_t* map   = NULL;
  cardano_reward_address_t*                key   = NULL;
  cardano_account_balance_interval_t*      value = NULL;
  cardano_error_t                          code;
  TRY(cardano_account_balance_intervals_map_new(&map));
  for (lean_object* list = FIELD_CHILDREN(fields); !lean_is_scalar(list); list = lean_ctor_get(list, 1))
  {
    lean_object* entry = lean_ctor_get(list, 0);

    TRY(parse_reward(FIELD_BYTES(entry), &key));

    TRY(parse_account_balance_interval(FIELD_EXTRA(entry), &value));
    TRY(cardano_account_balance_intervals_map_insert(map, key, value));
    cardano_reward_address_unref(&key);
    key = NULL;
    cardano_account_balance_interval_unref(&value);
    value = NULL;
  }
  *result = map;
  map     = NULL;
cleanup:
  cardano_reward_address_unref(&key);
  cardano_account_balance_interval_unref(&value);
  cardano_account_balance_intervals_map_unref(&map);
  return code;
}

static cardano_error_t
read_account_balance_intervals_map(cardano_account_balance_intervals_map_t* map, lean_object** result)
{
  cardano_reward_address_t*           key      = NULL;
  cardano_account_balance_interval_t* value    = NULL;
  lean_object*                        entries  = lean_box(0);
  lean_object*                        key_node = NULL;
  lean_object*                        bytes    = NULL;
  cardano_error_t                     code     = CARDANO_SUCCESS;
  for (size_t i = 0; i < cardano_account_balance_intervals_map_get_length(map); ++i)
  {
    TRY(cardano_account_balance_intervals_map_get_key_value_at(map, i, &key, &value));
    key_node = copy_bytes(cardano_reward_address_get_bytes(key), cardano_reward_address_get_bytes_size(key));
    if (value != NULL)
      TRY(serialize_account_balance_interval(value, &bytes));
    else
      bytes = copy_bytes(NULL, 0);
    entries  = component_cons(component_node(0, 0, key_node, bytes, lean_mk_string(""), lean_box(0)), entries);
    key_node = NULL;
    bytes    = NULL;
    cardano_reward_address_unref(&key);
    key = NULL;
    cardano_account_balance_interval_unref(&value);
    value = NULL;
  }
  *result = component_node(0, 0, copy_bytes(NULL, 0), copy_bytes(NULL, 0), lean_mk_string(""), component_reverse(entries));
  entries = lean_box(0);
cleanup:
  lean_dec(entries);
  if (key_node != NULL)
    lean_dec(key_node);
  if (bytes != NULL)
    lean_dec(bytes);
  cardano_reward_address_unref(&key);
  cardano_account_balance_interval_unref(&value);
  return code;
}

/* Indexed getters return owned references, including optional datum values. */
static cardano_error_t
build_required_guards_map(lean_object* fields, cardano_required_guards_map_t** result)
{
  cardano_required_guards_map_t* map   = NULL;
  cardano_credential_t*          key   = NULL;
  cardano_plutus_data_t*         value = NULL;
  cardano_error_t                code;
  TRY(cardano_required_guards_map_new(&map));
  for (lean_object* list = FIELD_CHILDREN(fields); !lean_is_scalar(list); list = lean_ctor_get(list, 1))
  {
    lean_object* entry = lean_ctor_get(list, 0);
    if (lean_is_scalar(FIELD_CHILDREN(entry)))
    {
      code = CARDANO_ERROR_INVALID_ARGUMENT;
      goto cleanup;
    }
    TRY(build_credential(lean_ctor_get(FIELD_CHILDREN(entry), 0), &key));
    if (lean_sarray_size(FIELD_EXTRA(entry)) != 0)
      TRY(parse_data(FIELD_EXTRA(entry), &value));
    TRY(cardano_required_guards_map_insert(map, key, value));
    cardano_credential_unref(&key);
    key = NULL;
    cardano_plutus_data_unref(&value);
    value = NULL;
  }
  *result = map;
  map     = NULL;
cleanup:
  cardano_credential_unref(&key);
  cardano_plutus_data_unref(&value);
  cardano_required_guards_map_unref(&map);
  return code;
}

static cardano_error_t
read_required_guards_map(cardano_required_guards_map_t* map, lean_object** result)
{
  cardano_credential_t*  key      = NULL;
  cardano_plutus_data_t* value    = NULL;
  lean_object*           entries  = lean_box(0);
  lean_object*           key_node = NULL;
  lean_object*           bytes    = NULL;
  cardano_error_t        code     = CARDANO_SUCCESS;
  for (size_t i = 0; i < cardano_required_guards_map_get_length(map); ++i)
  {
    TRY(cardano_required_guards_map_get_key_value_at(map, i, &key, &value));
    TRY(read_credential(key, &key_node));
    if (value != NULL)
      TRY(serialize_data(value, &bytes));
    else
      bytes = copy_bytes(NULL, 0);
    entries  = component_cons(component_node(0, 0, copy_bytes(NULL, 0), bytes, lean_mk_string(""), component_cons(key_node, lean_box(0))), entries);
    key_node = NULL;
    bytes    = NULL;
    cardano_credential_unref(&key);
    key = NULL;
    cardano_plutus_data_unref(&value);
    value = NULL;
  }
  *result = component_node(0, 0, copy_bytes(NULL, 0), copy_bytes(NULL, 0), lean_mk_string(""), component_reverse(entries));
  entries = lean_box(0);
cleanup:
  lean_dec(entries);
  if (key_node != NULL)
    lean_dec(key_node);
  if (bytes != NULL)
    lean_dec(bytes);
  cardano_credential_unref(&key);
  cardano_plutus_data_unref(&value);
  return code;
}

/* Forward declarations break the body/subtransaction codec dependency. */
static cardano_error_t check_sub_transaction(lean_object* bytes);
static cardano_error_t check_sub_transaction_set(lean_object* bytes);
static cardano_error_t check_sub_transaction_set_reader(cardano_cbor_reader_t* reader);
static cardano_error_t parse_sub_transaction_set(lean_object* bytes, cardano_sub_transaction_set_t** result);
static cardano_error_t serialize_sub_transaction_set(cardano_sub_transaction_set_t* value, lean_object** result);
#endif
