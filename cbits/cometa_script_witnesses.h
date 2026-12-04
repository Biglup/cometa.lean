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

#ifndef COMETA_SCRIPT_WITNESSES_H
#define COMETA_SCRIPT_WITNESSES_H

/* SCRIPT COLLECTION SNAPSHOTS ***********************************************/

/* Every getter/new wrapper owns a reference. Copy envelopes before release. */
static cardano_error_t
read_witness_native(cardano_witness_set_t* witnesses, lean_object** fields)
{
  cardano_native_script_set_t* collection = cardano_witness_set_get_native_scripts(witnesses);
  cardano_native_script_t*     child      = NULL;
  cardano_script_t*            script     = NULL;
  lean_object*                 children   = lean_box(0);
  lean_object*                 bytes      = NULL;
  cardano_error_t              code       = CARDANO_SUCCESS;
  if (collection == NULL)
    return CARDANO_SUCCESS;
  for (size_t i = 0; i < cardano_native_script_set_get_length(collection); ++i)
  {
    TRY(cardano_native_script_set_get(collection, i, &child));
    TRY(cardano_script_new_native(child, &script));
    TRY(serialize_script(script, &bytes));
    children = component_cons(component_leaf(0, 0, bytes), children);
    bytes    = NULL;
    cardano_script_unref(&script);
    script = NULL;
    cardano_native_script_unref(&child);
    child = NULL;
  }
  *fields  = component_cons(component_node(0, cardano_native_script_set_get_use_tag(collection), copy_bytes(NULL, 0), copy_bytes(NULL, 0), lean_mk_string(""), component_reverse(children)), *fields);
  children = lean_box(0);
cleanup:
  if (bytes != NULL)
    lean_dec(bytes);
  lean_dec(children);
  cardano_script_unref(&script);
  cardano_native_script_unref(&child);
  cardano_native_script_set_unref(&collection);
  return code;
}

/* Retain an existing collection's tagging; initialize only a missing family. */
static cardano_error_t
prepare_witness_native(cardano_witness_set_t* witnesses, bool tagged)
{
  cardano_native_script_set_t* collection = cardano_witness_set_get_native_scripts(witnesses);
  cardano_error_t              code       = CARDANO_SUCCESS;
  if (collection == NULL)
  {
    TRY(cardano_native_script_set_new(&collection));
    TRY(cardano_native_script_set_set_use_tag(collection, tagged));
    TRY(cardano_witness_set_set_native_scripts(witnesses, collection));
  }
cleanup:
  cardano_native_script_set_unref(&collection);
  return code;
}

/* Every getter/new wrapper owns a reference. Copy envelopes before release. */
static cardano_error_t
read_witness_plutus_v1(cardano_witness_set_t* witnesses, lean_object** fields)
{
  cardano_plutus_v1_script_set_t* collection = cardano_witness_set_get_plutus_v1_scripts(witnesses);
  cardano_plutus_v1_script_t*     child      = NULL;
  cardano_script_t*               script     = NULL;
  lean_object*                    children   = lean_box(0);
  lean_object*                    bytes      = NULL;
  cardano_error_t                 code       = CARDANO_SUCCESS;
  if (collection == NULL)
    return CARDANO_SUCCESS;
  for (size_t i = 0; i < cardano_plutus_v1_script_set_get_length(collection); ++i)
  {
    TRY(cardano_plutus_v1_script_set_get(collection, i, &child));
    TRY(cardano_script_new_plutus_v1(child, &script));
    TRY(serialize_script(script, &bytes));
    children = component_cons(component_leaf(0, 0, bytes), children);
    bytes    = NULL;
    cardano_script_unref(&script);
    script = NULL;
    cardano_plutus_v1_script_unref(&child);
    child = NULL;
  }
  *fields  = component_cons(component_node(1, cardano_plutus_v1_script_set_get_use_tag(collection), copy_bytes(NULL, 0), copy_bytes(NULL, 0), lean_mk_string(""), component_reverse(children)), *fields);
  children = lean_box(0);
cleanup:
  if (bytes != NULL)
    lean_dec(bytes);
  lean_dec(children);
  cardano_script_unref(&script);
  cardano_plutus_v1_script_unref(&child);
  cardano_plutus_v1_script_set_unref(&collection);
  return code;
}

/* Retain an existing collection's tagging; initialize only a missing family. */
static cardano_error_t
prepare_witness_plutus_v1(cardano_witness_set_t* witnesses, bool tagged)
{
  cardano_plutus_v1_script_set_t* collection = cardano_witness_set_get_plutus_v1_scripts(witnesses);
  cardano_error_t                 code       = CARDANO_SUCCESS;
  if (collection == NULL)
  {
    TRY(cardano_plutus_v1_script_set_new(&collection));
    TRY(cardano_plutus_v1_script_set_set_use_tag(collection, tagged));
    TRY(cardano_witness_set_set_plutus_v1_scripts(witnesses, collection));
  }
cleanup:
  cardano_plutus_v1_script_set_unref(&collection);
  return code;
}

/* Every getter/new wrapper owns a reference. Copy envelopes before release. */
static cardano_error_t
read_witness_plutus_v2(cardano_witness_set_t* witnesses, lean_object** fields)
{
  cardano_plutus_v2_script_set_t* collection = cardano_witness_set_get_plutus_v2_scripts(witnesses);
  cardano_plutus_v2_script_t*     child      = NULL;
  cardano_script_t*               script     = NULL;
  lean_object*                    children   = lean_box(0);
  lean_object*                    bytes      = NULL;
  cardano_error_t                 code       = CARDANO_SUCCESS;
  if (collection == NULL)
    return CARDANO_SUCCESS;
  for (size_t i = 0; i < cardano_plutus_v2_script_set_get_length(collection); ++i)
  {
    TRY(cardano_plutus_v2_script_set_get(collection, i, &child));
    TRY(cardano_script_new_plutus_v2(child, &script));
    TRY(serialize_script(script, &bytes));
    children = component_cons(component_leaf(0, 0, bytes), children);
    bytes    = NULL;
    cardano_script_unref(&script);
    script = NULL;
    cardano_plutus_v2_script_unref(&child);
    child = NULL;
  }
  *fields  = component_cons(component_node(2, cardano_plutus_v2_script_set_get_use_tag(collection), copy_bytes(NULL, 0), copy_bytes(NULL, 0), lean_mk_string(""), component_reverse(children)), *fields);
  children = lean_box(0);
cleanup:
  if (bytes != NULL)
    lean_dec(bytes);
  lean_dec(children);
  cardano_script_unref(&script);
  cardano_plutus_v2_script_unref(&child);
  cardano_plutus_v2_script_set_unref(&collection);
  return code;
}

/* Retain an existing collection's tagging; initialize only a missing family. */
static cardano_error_t
prepare_witness_plutus_v2(cardano_witness_set_t* witnesses, bool tagged)
{
  cardano_plutus_v2_script_set_t* collection = cardano_witness_set_get_plutus_v2_scripts(witnesses);
  cardano_error_t                 code       = CARDANO_SUCCESS;
  if (collection == NULL)
  {
    TRY(cardano_plutus_v2_script_set_new(&collection));
    TRY(cardano_plutus_v2_script_set_set_use_tag(collection, tagged));
    TRY(cardano_witness_set_set_plutus_v2_scripts(witnesses, collection));
  }
cleanup:
  cardano_plutus_v2_script_set_unref(&collection);
  return code;
}

/* Every getter/new wrapper owns a reference. Copy envelopes before release. */
static cardano_error_t
read_witness_plutus_v3(cardano_witness_set_t* witnesses, lean_object** fields)
{
  cardano_plutus_v3_script_set_t* collection = cardano_witness_set_get_plutus_v3_scripts(witnesses);
  cardano_plutus_v3_script_t*     child      = NULL;
  cardano_script_t*               script     = NULL;
  lean_object*                    children   = lean_box(0);
  lean_object*                    bytes      = NULL;
  cardano_error_t                 code       = CARDANO_SUCCESS;
  if (collection == NULL)
    return CARDANO_SUCCESS;
  for (size_t i = 0; i < cardano_plutus_v3_script_set_get_length(collection); ++i)
  {
    TRY(cardano_plutus_v3_script_set_get(collection, i, &child));
    TRY(cardano_script_new_plutus_v3(child, &script));
    TRY(serialize_script(script, &bytes));
    children = component_cons(component_leaf(0, 0, bytes), children);
    bytes    = NULL;
    cardano_script_unref(&script);
    script = NULL;
    cardano_plutus_v3_script_unref(&child);
    child = NULL;
  }
  *fields  = component_cons(component_node(3, cardano_plutus_v3_script_set_get_use_tag(collection), copy_bytes(NULL, 0), copy_bytes(NULL, 0), lean_mk_string(""), component_reverse(children)), *fields);
  children = lean_box(0);
cleanup:
  if (bytes != NULL)
    lean_dec(bytes);
  lean_dec(children);
  cardano_script_unref(&script);
  cardano_plutus_v3_script_unref(&child);
  cardano_plutus_v3_script_set_unref(&collection);
  return code;
}

/* Retain an existing collection's tagging; initialize only a missing family. */
static cardano_error_t
prepare_witness_plutus_v3(cardano_witness_set_t* witnesses, bool tagged)
{
  cardano_plutus_v3_script_set_t* collection = cardano_witness_set_get_plutus_v3_scripts(witnesses);
  cardano_error_t                 code       = CARDANO_SUCCESS;
  if (collection == NULL)
  {
    TRY(cardano_plutus_v3_script_set_new(&collection));
    TRY(cardano_plutus_v3_script_set_set_use_tag(collection, tagged));
    TRY(cardano_witness_set_set_plutus_v3_scripts(witnesses, collection));
  }
cleanup:
  cardano_plutus_v3_script_set_unref(&collection);
  return code;
}

/* Every getter/new wrapper owns a reference. Copy envelopes before release. */
static cardano_error_t
read_witness_plutus_v4(cardano_witness_set_t* witnesses, lean_object** fields)
{
  cardano_plutus_v4_script_set_t* collection = cardano_witness_set_get_plutus_v4_scripts(witnesses);
  cardano_plutus_v4_script_t*     child      = NULL;
  cardano_script_t*               script     = NULL;
  lean_object*                    children   = lean_box(0);
  lean_object*                    bytes      = NULL;
  cardano_error_t                 code       = CARDANO_SUCCESS;
  if (collection == NULL)
    return CARDANO_SUCCESS;
  for (size_t i = 0; i < cardano_plutus_v4_script_set_get_length(collection); ++i)
  {
    TRY(cardano_plutus_v4_script_set_get(collection, i, &child));
    TRY(cardano_script_new_plutus_v4(child, &script));
    TRY(serialize_script(script, &bytes));
    children = component_cons(component_leaf(0, 0, bytes), children);
    bytes    = NULL;
    cardano_script_unref(&script);
    script = NULL;
    cardano_plutus_v4_script_unref(&child);
    child = NULL;
  }
  *fields  = component_cons(component_node(4, cardano_plutus_v4_script_set_get_use_tag(collection), copy_bytes(NULL, 0), copy_bytes(NULL, 0), lean_mk_string(""), component_reverse(children)), *fields);
  children = lean_box(0);
cleanup:
  if (bytes != NULL)
    lean_dec(bytes);
  lean_dec(children);
  cardano_script_unref(&script);
  cardano_plutus_v4_script_unref(&child);
  cardano_plutus_v4_script_set_unref(&collection);
  return code;
}

/* Retain an existing collection's tagging; initialize only a missing family. */
static cardano_error_t
prepare_witness_plutus_v4(cardano_witness_set_t* witnesses, bool tagged)
{
  cardano_plutus_v4_script_set_t* collection = cardano_witness_set_get_plutus_v4_scripts(witnesses);
  cardano_error_t                 code       = CARDANO_SUCCESS;
  if (collection == NULL)
  {
    TRY(cardano_plutus_v4_script_set_new(&collection));
    TRY(cardano_plutus_v4_script_set_set_use_tag(collection, tagged));
    TRY(cardano_witness_set_set_plutus_v4_scripts(witnesses, collection));
  }
cleanup:
  cardano_plutus_v4_script_set_unref(&collection);
  return code;
}

/* Borrow transaction bytes; return only Lean-owned native snapshots. */
LEAN_EXPORT lean_obj_res
cometa_lean_transaction_scripts(b_lean_obj_arg bytes)
{
  cardano_transaction_t* transaction = NULL;
  cardano_witness_set_t* witnesses   = NULL;
  lean_object*           fields      = lean_box(0);
  cardano_error_t        code;
  TRY(parse_witness_transaction(bytes, &transaction));
  witnesses = cardano_transaction_get_witness_set(transaction);
  TRY(read_witness_native(witnesses, &fields));
  TRY(read_witness_plutus_v1(witnesses, &fields));
  TRY(read_witness_plutus_v2(witnesses, &fields));
  TRY(read_witness_plutus_v3(witnesses, &fields));
  TRY(read_witness_plutus_v4(witnesses, &fields));

cleanup:
  cardano_witness_set_unref(&witnesses);
  cardano_transaction_unref(&transaction);
  if (code == CARDANO_SUCCESS)
    return lean_io_result_mk_ok(component_node(0, 0, copy_bytes(NULL, 0), copy_bytes(NULL, 0), lean_mk_string(""), component_reverse(fields)));
  lean_dec(fields);
  return native_error(code);
}

/* PRESERVATION AND ATTACHMENT ***********************************************/

/* Detach scripts only on a call-local object. Owned references keep each field
 * alive, and every field is restored on every recoverable path. Native writing
 * preserves all other modeled witness families, including their ordering. */
static cardano_error_t
serialize_non_script_witnesses(cardano_witness_set_t* witnesses, lean_object** result)
{
  cardano_native_script_set_t*    native    = cardano_witness_set_get_native_scripts(witnesses);
  cardano_plutus_v1_script_set_t* plutus_v1 = cardano_witness_set_get_plutus_v1_scripts(witnesses);
  cardano_plutus_v2_script_set_t* plutus_v2 = cardano_witness_set_get_plutus_v2_scripts(witnesses);
  cardano_plutus_v3_script_set_t* plutus_v3 = cardano_witness_set_get_plutus_v3_scripts(witnesses);
  cardano_plutus_v4_script_set_t* plutus_v4 = cardano_witness_set_get_plutus_v4_scripts(witnesses);

  cardano_cbor_writer_t* writer = NULL;
  cardano_error_t        code;
  TRY(cardano_witness_set_set_native_scripts(witnesses, NULL));
  TRY(cardano_witness_set_set_plutus_v1_scripts(witnesses, NULL));
  TRY(cardano_witness_set_set_plutus_v2_scripts(witnesses, NULL));
  TRY(cardano_witness_set_set_plutus_v3_scripts(witnesses, NULL));
  TRY(cardano_witness_set_set_plutus_v4_scripts(witnesses, NULL));

  writer = cardano_cbor_writer_new();
  if (writer == NULL)
  {
    code = CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
    goto cleanup;
  }
  TRY(cardano_witness_set_to_cbor(witnesses, writer));
  TRY(component_writer_bytes(writer, result));
cleanup:
{
  cardano_error_t restored = cardano_witness_set_set_native_scripts(witnesses, native);
  if (code == CARDANO_SUCCESS)
    code = restored;
  cardano_native_script_set_unref(&native);
}
  {
    cardano_error_t restored = cardano_witness_set_set_plutus_v1_scripts(witnesses, plutus_v1);
    if (code == CARDANO_SUCCESS)
      code = restored;
    cardano_plutus_v1_script_set_unref(&plutus_v1);
  }
  {
    cardano_error_t restored = cardano_witness_set_set_plutus_v2_scripts(witnesses, plutus_v2);
    if (code == CARDANO_SUCCESS)
      code = restored;
    cardano_plutus_v2_script_set_unref(&plutus_v2);
  }
  {
    cardano_error_t restored = cardano_witness_set_set_plutus_v3_scripts(witnesses, plutus_v3);
    if (code == CARDANO_SUCCESS)
      code = restored;
    cardano_plutus_v3_script_set_unref(&plutus_v3);
  }
  {
    cardano_error_t restored = cardano_witness_set_set_plutus_v4_scripts(witnesses, plutus_v4);
    if (code == CARDANO_SUCCESS)
      code = restored;
    cardano_plutus_v4_script_set_unref(&plutus_v4);
  }

  cardano_cbor_writer_unref(&writer);
  return code;
}

static cardano_error_t
snapshot_script_preserved_fields(cardano_transaction_t* transaction, lean_object** body_bytes, lean_object** auxiliary_bytes, lean_object** other_witnesses)
{
  cardano_transaction_body_t* body      = cardano_transaction_get_body(transaction);
  cardano_auxiliary_data_t*   auxiliary = cardano_transaction_get_auxiliary_data(transaction);
  cardano_witness_set_t*      witnesses = cardano_transaction_get_witness_set(transaction);
  cardano_error_t             code;
  TRY(serialize_body(body, body_bytes));
  if (auxiliary == NULL)
    *auxiliary_bytes = copy_bytes(NULL, 0);
  else
    TRY(serialize_auxiliary(auxiliary, auxiliary_bytes));
  TRY(serialize_non_script_witnesses(witnesses, other_witnesses));
cleanup:
  cardano_transaction_body_unref(&body);
  cardano_auxiliary_data_unref(&auxiliary);
  cardano_witness_set_unref(&witnesses);
  return code;
}

/* Borrow encodings and the Lean list for this call. Lean filters existing hashes
 * before native append (native script sets do not deduplicate). Never clear body
 * or auxiliary CBOR caches. Reparse the final bytes before preservation checks. */
LEAN_EXPORT lean_obj_res
cometa_lean_transaction_apply_scripts(b_lean_obj_arg bytes, b_lean_obj_arg additions, uint8_t tagged)
{
  cardano_transaction_t* transaction = NULL;
  cardano_transaction_t* observed    = NULL;
  cardano_witness_set_t* witnesses   = NULL;
  cardano_script_t*      script      = NULL;
  cardano_cbor_writer_t* writer      = NULL;
  lean_object*           before[3]   = { NULL, NULL, NULL };
  lean_object*           after[3]    = { NULL, NULL, NULL };
  lean_object*           result      = NULL;
  cardano_error_t        code;
  TRY(parse_witness_transaction(bytes, &transaction));
  TRY(snapshot_script_preserved_fields(transaction, &before[0], &before[1], &before[2]));
  witnesses = cardano_transaction_get_witness_set(transaction);
  for (lean_object* items = additions; !lean_is_scalar(items); items = lean_ctor_get(items, 1))
  {
    cardano_script_language_t language;
    TRY(parse_script(lean_ctor_get(items, 0), &script));
    TRY(cardano_script_get_language(script, &language));
    switch (language)
    {
      case CARDANO_SCRIPT_LANGUAGE_NATIVE:
        TRY(prepare_witness_native(witnesses, tagged != 0));
        break;
      case CARDANO_SCRIPT_LANGUAGE_PLUTUS_V1:
        TRY(prepare_witness_plutus_v1(witnesses, tagged != 0));
        break;
      case CARDANO_SCRIPT_LANGUAGE_PLUTUS_V2:
        TRY(prepare_witness_plutus_v2(witnesses, tagged != 0));
        break;
      case CARDANO_SCRIPT_LANGUAGE_PLUTUS_V3:
        TRY(prepare_witness_plutus_v3(witnesses, tagged != 0));
        break;
      case CARDANO_SCRIPT_LANGUAGE_PLUTUS_V4:
        TRY(prepare_witness_plutus_v4(witnesses, tagged != 0));
        break;

      default:
        code = CARDANO_ERROR_INVALID_SCRIPT_LANGUAGE;
        goto cleanup;
    }
    TRY(cardano_witness_set_add_script(witnesses, script));
    cardano_script_unref(&script);
    script = NULL;
  }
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
  if (cardano_transaction_get_is_valid(transaction) != cardano_transaction_get_is_valid(observed) || !same_witness_bytes(before[0], after[0]) || !same_witness_bytes(before[1], after[1]) || !same_witness_bytes(before[2], after[2]))
    code = CARDANO_ERROR_INVALID_ARGUMENT;
cleanup:
  for (size_t i = 0; i < 3; ++i)
  {
    if (before[i] != NULL)
      lean_dec(before[i]);
    if (after[i] != NULL)
      lean_dec(after[i]);
  }
  cardano_cbor_writer_unref(&writer);
  cardano_script_unref(&script);
  cardano_witness_set_unref(&witnesses);
  cardano_transaction_unref(&transaction);
  cardano_transaction_unref(&observed);
  if (code == CARDANO_SUCCESS)
    return lean_io_result_mk_ok(result);
  if (result != NULL)
    lean_dec(result);
  return native_error(code);
}

#endif
