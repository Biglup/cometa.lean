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

#ifndef COMETA_REDEEMER_PREPARATION_H
#define COMETA_REDEEMER_PREPARATION_H

/* DRAFT POSITION LOOKUPS ****************************************************/
LEAN_EXPORT lean_obj_res
cometa_lean_transaction_index(uint8_t mode, b_lean_obj_arg fields)
{
  cardano_transaction_t*        tx         = NULL;
  cardano_blake2b_hash_t*       hash       = NULL;
  cardano_address_t*            address    = NULL;
  cardano_reward_address_t*     reward     = NULL;
  cardano_certificate_t*        cert       = NULL;
  cardano_proposal_procedure_t* proposal   = NULL;
  cardano_voter_t*              voter      = NULL;
  cardano_credential_t*         credential = NULL;
  uint64_t                      index      = 0;
  cardano_error_t               code;
  TRY(parse_witness_transaction(FIELD_BYTES(fields), &tx));
  switch (mode)
  {
    case 0:
    case 1:
      TRY(cardano_blake2b_hash_from_bytes(lean_sarray_cptr(FIELD_EXTRA(fields)), lean_sarray_size(FIELD_EXTRA(fields)), &hash));
      code = mode == 0 ? cardano_transaction_find_input_index(tx, hash, FIELD_NUMBER(fields), &index) : cardano_transaction_find_reference_input_index(tx, hash, FIELD_NUMBER(fields), &index);
      break;
    case 2:
      TRY(cardano_address_from_bytes(lean_sarray_cptr(FIELD_EXTRA(fields)), lean_sarray_size(FIELD_EXTRA(fields)), &address));
      code = cardano_transaction_find_output_index(tx, address, FIELD_NUMBER(fields), &index);
      break;
    case 3:
      TRY(cardano_blake2b_hash_from_bytes(lean_sarray_cptr(FIELD_EXTRA(fields)), lean_sarray_size(FIELD_EXTRA(fields)), &hash));
      code = cardano_transaction_find_mint_policy_index(tx, hash, &index);
      break;
    case 4:
      TRY(parse_reward(FIELD_EXTRA(fields), &reward));
      code = cardano_transaction_find_withdrawal_index(tx, reward, &index);
      break;
    case 5:
      TRY(parse_certificate(FIELD_EXTRA(fields), &cert));
      code = cardano_transaction_find_certificate_index(tx, cert, &index);
      break;
    case 6:
      TRY(parse_proposal_procedure(FIELD_EXTRA(fields), &proposal));
      code = cardano_transaction_find_proposal_index(tx, proposal, &index);
      break;
    case 7:
      TRY(cardano_blake2b_hash_from_bytes(lean_sarray_cptr(FIELD_EXTRA(fields)), lean_sarray_size(FIELD_EXTRA(fields)), &hash));
      TRY(cardano_credential_new(hash, FIELD_KIND(fields) == 1 || FIELD_KIND(fields) == 3 ? CARDANO_CREDENTIAL_TYPE_SCRIPT_HASH : CARDANO_CREDENTIAL_TYPE_KEY_HASH, &credential));
      TRY(cardano_voter_new((cardano_voter_type_t)FIELD_KIND(fields), credential, &voter));
      code = cardano_transaction_find_vote_index(tx, voter, &index);
      break;
    case 8:
      code = cardano_transaction_find_redeemer_index(tx, (cardano_redeemer_tag_t)FIELD_KIND(fields), FIELD_NUMBER(fields), &index);
      break;
    default:
      code = CARDANO_ERROR_INVALID_ARGUMENT;
  }
cleanup:
  cardano_voter_unref(&voter);
  cardano_credential_unref(&credential);
  cardano_proposal_procedure_unref(&proposal);
  cardano_certificate_unref(&cert);
  cardano_reward_address_unref(&reward);
  cardano_address_unref(&address);
  cardano_blake2b_hash_unref(&hash);
  cardano_transaction_unref(&tx);
  if (code == CARDANO_SUCCESS || code == CARDANO_ERROR_ELEMENT_NOT_FOUND)
    return lean_io_result_mk_ok(component_leaf(code == CARDANO_SUCCESS ? 1 : 0, index, copy_bytes(NULL, 0)));
  return native_error(code);
}

/* SCOPED CALLBACKS *********************************************************/
/* The native list retains redeemers, but does not own callback contexts. This
 * call owns a stable context array until after list destruction. Detached entries
 * keep the draft immutable and hide partial mutations when a callback fails. */
typedef struct
{
    lean_object* callback;
    lean_object* error;
    uint64_t     index;
} preparation_context;

static cardano_error_t
preparation_callback(void* raw, cardano_transaction_t* tx, cardano_utxo_list_t* inputs, cardano_plutus_data_t** payload)
{
  preparation_context* context  = raw;
  lean_object*         bytes    = NULL;
  lean_object*         utxos    = NULL;
  lean_object*         response = NULL;
  cardano_error_t      code;
  TRY(evaluation_transaction_bytes(tx, &bytes));
  TRY(selection_read_utxos(inputs, &utxos));
  lean_object* fields = component_node(0, context->index, bytes, copy_bytes(NULL, 0), lean_mk_string(""), component_cons(utxos, lean_box(0)));
  bytes               = NULL;
  utxos               = NULL;
  lean_inc(context->callback);
  response = lean_apply_2(context->callback, fields, lean_io_mk_world());
  if (lean_io_result_is_error(response))
  {
    context->error = response;
    response       = NULL;
    code           = CARDANO_ERROR_INVALID_ARGUMENT;
    goto cleanup;
  }
  TRY(parse_data(FIELD_BYTES(lean_io_result_get_value(response)), payload));
cleanup:
  if (bytes != NULL)
    lean_dec(bytes);
  if (utxos != NULL)
    lean_dec(utxos);
  if (response != NULL)
    lean_dec(response);
  return code;
}

extern lean_object* cometa_lean_preparation_failure(uint32_t);

/* FOREIGN PREPARATION ******************************************************/
/* Mode 0 uses the actual input association map and index updater. Mode 1 uses
 * the actual deferred list and invokes each callback in registration order. */
LEAN_EXPORT lean_obj_res
cometa_lean_prepare_redeemers(uint8_t mode, b_lean_obj_arg fields, b_lean_obj_arg callback)
{
  cardano_transaction_t*            tx       = NULL;
  cardano_utxo_list_t*              utxos    = NULL;
  cardano_input_to_redeemer_map_t*  map      = NULL;
  cardano_deferred_redeemer_list_t* deferred = NULL;
  cardano_redeemer_list_t*          values   = NULL;
  cardano_redeemer_t*               redeemer = NULL;
  cardano_transaction_input_t*      input    = NULL;
  cardano_blake2b_hash_t*           hash     = NULL;
  preparation_context*              contexts = NULL;
  size_t                            count    = 0;
  lean_object*                      nodes[2];
  lean_object*                      result = NULL;
  lean_object*                      error  = NULL;
  cardano_error_t                   code;
  TRY(ledger_children(fields, 2, nodes));
  TRY(parse_witness_transaction(FIELD_BYTES(fields), &tx));
  TRY(cardano_redeemer_list_new(&values));
  if (mode == 0)
    TRY(cardano_input_to_redeemer_map_new(&map));
  else if (mode == 1)
  {
    TRY(selection_utxos(nodes[0], &utxos));
    TRY(cardano_deferred_redeemer_list_new(&deferred));
    for (lean_object* list = FIELD_CHILDREN(nodes[1]); !lean_is_scalar(list); list = lean_ctor_get(list, 1))
      ++count;
    if (count > SIZE_MAX / sizeof(*contexts))
    {
      code = CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
      goto cleanup;
    }
    if (count != 0)
    {
      contexts = calloc(count, sizeof(*contexts));
      if (contexts == NULL)
      {
        code = CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
        goto cleanup;
      }
    }
  }
  else
  {
    code = CARDANO_ERROR_INVALID_ARGUMENT;
    goto cleanup;
  }
  size_t i = 0;
  for (lean_object* list = FIELD_CHILDREN(nodes[1]); !lean_is_scalar(list); list = lean_ctor_get(list, 1), ++i)
  {
    lean_object* entry = lean_ctor_get(list, 0);
    TRY(parse_redeemer(FIELD_BYTES(entry), &redeemer));
    if (mode == 0)
    {
      TRY(parse_input(FIELD_EXTRA(entry), &input));
      TRY(cardano_input_to_redeemer_map_insert(map, input, redeemer));
      hash           = cardano_transaction_input_get_id(input);
      uint64_t index = 0;
      TRY(cardano_transaction_find_input_index(tx, hash, cardano_transaction_input_get_index(input), &index));
      TRY(cardano_input_to_redeemer_map_update_redeemer_index(map, input, index));
      cardano_blake2b_hash_unref(&hash);
      hash = NULL;
      cardano_transaction_input_unref(&input);
      input = NULL;
    }
    else
    {
      contexts[i].callback = callback;
      lean_inc(callback);
      contexts[i].index = i;
      TRY(cardano_deferred_redeemer_list_add(deferred, redeemer, preparation_callback, &contexts[i]));
    }
    TRY(cardano_redeemer_list_add(values, redeemer));
    cardano_redeemer_unref(&redeemer);
    redeemer = NULL;
  }
  if (mode == 1)
    TRY(cardano_deferred_redeemer_list_resolve(deferred, tx, utxos));
  TRY(serialize_redeemers(values, &result));
cleanup:
  cardano_deferred_redeemer_list_unref(&deferred);
  if (contexts != NULL)
  {
    for (size_t j = 0; j < count; ++j)
    {
      if (contexts[j].callback != NULL)
        lean_dec(contexts[j].callback);
      if (contexts[j].error != NULL)
      {
        if (error == NULL)
          error = contexts[j].error;
        else
          lean_dec(contexts[j].error);
      }
    }
  }
  free(contexts);
  cardano_blake2b_hash_unref(&hash);
  cardano_transaction_input_unref(&input);
  cardano_redeemer_unref(&redeemer);
  cardano_redeemer_list_unref(&values);
  cardano_input_to_redeemer_map_unref(&map);
  cardano_utxo_list_unref(&utxos);
  cardano_transaction_unref(&tx);
  if (error != NULL)
  {
    if (result != NULL)
      lean_dec(result);
    return error;
  }
  if (code == CARDANO_SUCCESS)
    return lean_io_result_mk_ok(component_leaf(0, 0, result));
  if (result != NULL)
    lean_dec(result);
  return cometa_lean_preparation_failure((uint32_t)code);
}
#endif
