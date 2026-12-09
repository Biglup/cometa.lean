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

#ifndef COMETA_ACCOUNTING_H
#define COMETA_ACCOUNTING_H

/* SIGNED VALUE SNAPSHOTS ****************************************************/
/* Output codecs use unsigned coin; an imbalance must instead copy signed coin.
 * Native assets use the existing signed-quantity snapshot, with coin set to zero. */
static cardano_error_t
accounting_signed_value(cardano_value_t* value, lean_object** result)
{
  cardano_multi_asset_t* assets = cardano_value_get_multi_asset(value);
  lean_object*           fields = NULL;
  cardano_error_t        code   = read_assets(assets, 0, &fields);
  cardano_multi_asset_unref(&assets);
  if (code != CARDANO_SUCCESS)
    return code;
  char coin[32];
  snprintf(coin, sizeof(coin), "%" PRId64, cardano_value_get_coin(value));
  *result = component_node(0, 0, copy_bytes(NULL, 0), copy_bytes(NULL, 0), lean_mk_string(coin), component_cons(fields, lean_box(0)));
  return CARDANO_SUCCESS;
}

/* FOREIGN ENTRY POINT ******************************************************/
/* All object getters acquire references or copy scalars; no native handle or
 * borrowed buffer escapes. Partial pool-state arrays are released on all paths. */
LEAN_EXPORT lean_obj_res
cometa_lean_accounting(uint8_t mode, b_lean_obj_arg fields)
{
  cardano_transaction_t*         tx         = NULL;
  cardano_sub_transaction_t*     sub        = NULL;
  cardano_protocol_parameters_t* parameters = NULL;
  cardano_utxo_list_t*           utxos      = NULL;
  cardano_value_t*               value      = NULL;
  cardano_blake2b_hash_set_t*    signers    = NULL;
  cardano_blake2b_hash_t*        hash       = NULL;
  cardano_pool_params_t*         proposed   = NULL;
  cardano_pool_params_t*         latest     = NULL;
  cardano_pool_params_t**        pools      = NULL;
  size_t                         pool_count = 0;
  cardano_implicit_coin_t        implicit   = { 0 };
  lean_object*                   nodes[3];
  lean_object*                   result = NULL;
  lean_object*                   items  = lean_box(0);
  bool                           flag   = false;
  cardano_error_t                code;
  TRY(ledger_children(fields, 3, nodes));
  if (mode <= 5)
    TRY(build_protocol_parameters(nodes[0], &parameters));
  if (mode == 1 || mode == 3)
    TRY(parse_sub_transaction(FIELD_BYTES(fields), &sub));
  else if (mode <= 7)
    TRY(parse_witness_transaction(FIELD_BYTES(fields), &tx));
  if (mode >= 2 && mode <= 7)
    TRY(selection_utxos(nodes[1], &utxos));
  switch (mode)
  {
    case 0:
      TRY(cardano_compute_implicit_coin(tx, parameters, &implicit));
      break;
    case 1:
      TRY(cardano_compute_sub_transaction_implicit_coin(sub, parameters, &implicit));
      break;
    case 2:
      TRY(cardano_compute_transaction_imbalance(tx, utxos, parameters, &value));
      break;
    case 3:
      TRY(cardano_compute_sub_transaction_imbalance(sub, utxos, parameters, &value));
      break;
    case 4:
      TRY(cardano_compute_transaction_batch_imbalance(tx, utxos, parameters, &value));
      break;
    case 5:
      TRY(cardano_is_transaction_balanced(tx, utxos, parameters, &flag));
      break;
    case 6:
      TRY(cardano_transaction_get_unique_signers(tx, utxos, &signers));
      break;
    case 7:
    {
      for (lean_object* list = FIELD_CHILDREN(nodes[2]); !lean_is_scalar(list); list = lean_ctor_get(list, 1))
        ++pool_count;
      if (pool_count > SIZE_MAX / sizeof(*pools))
      {
        code = CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
        goto cleanup;
      }
      if (pool_count != 0)
      {
        pools = calloc(pool_count, sizeof(*pools));
        if (pools == NULL)
        {
          code = CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
          goto cleanup;
        }
      }
      size_t i = 0;
      for (lean_object* list = FIELD_CHILDREN(nodes[2]); !lean_is_scalar(list); list = lean_ctor_get(list, 1), ++i)
        TRY(parse_pool_params(FIELD_BYTES(lean_ctor_get(list, 0)), &pools[i]));
      TRY(cardano_transaction_get_unique_signers_with_pool_state(tx, utxos, FIELD_NUMBER(fields), pools, pool_count, &signers));
      break;
    }
    case 8:
      TRY(parse_pool_params(FIELD_BYTES(fields), &proposed));
      if (lean_sarray_size(FIELD_EXTRA(fields)) != 0)
        TRY(parse_pool_params(FIELD_EXTRA(fields), &latest));
      TRY(cardano_pool_params_requires_owner_witnesses(proposed, latest, &flag));
      break;
    default:
      code = CARDANO_ERROR_INVALID_ARGUMENT;
      goto cleanup;
  }
  if (mode <= 1)
  {
    result = component_node(0, 0, copy_bytes(NULL, 0), copy_bytes(NULL, 0), lean_mk_string(""), component_cons(component_leaf(0, implicit.withdrawals, copy_bytes(NULL, 0)), component_cons(component_leaf(0, implicit.deposits, copy_bytes(NULL, 0)), component_cons(component_leaf(0, implicit.reclaim_deposits, copy_bytes(NULL, 0)), lean_box(0)))));
  }
  else if (mode <= 4)
    TRY(accounting_signed_value(value, &result));
  else if (mode == 5 || mode == 8)
    result = component_leaf(0, flag ? 1 : 0, copy_bytes(NULL, 0));
  else
  {
    size_t length = cardano_blake2b_hash_set_get_length(signers);
    for (size_t i = length; i > 0; --i)
    {
      TRY(cardano_blake2b_hash_set_get(signers, i - 1, &hash));
      items = component_cons(component_leaf(0, 0, copy_bytes(cardano_blake2b_hash_get_data(hash), cardano_blake2b_hash_get_bytes_size(hash))), items);
      cardano_blake2b_hash_unref(&hash);
      hash = NULL;
    }
    result = component_node(0, 0, copy_bytes(NULL, 0), copy_bytes(NULL, 0), lean_mk_string(""), items);
    items  = lean_box(0);
  }
cleanup:
  lean_dec(items);
  if (pools != NULL)
    for (size_t i = 0; i < pool_count; ++i)
      cardano_pool_params_unref(&pools[i]);
  free(pools);
  cardano_pool_params_unref(&proposed);
  cardano_pool_params_unref(&latest);
  cardano_blake2b_hash_unref(&hash);
  cardano_blake2b_hash_set_unref(&signers);
  cardano_value_unref(&value);
  cardano_utxo_list_unref(&utxos);
  cardano_protocol_parameters_unref(&parameters);
  cardano_sub_transaction_unref(&sub);
  cardano_transaction_unref(&tx);
  if (code == CARDANO_SUCCESS)
    return lean_io_result_mk_ok(result);
  if (result != NULL)
    lean_dec(result);
  return native_error(code);
}
#endif
