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

#ifndef COMETA_BALANCING_H
#define COMETA_BALANCING_H

/* BOUNDED SCOPED SELECTOR ***************************************************/
/* The first member is the existing owned selector context. Its destructor also
 * frees this allocation. The native loop calls selection once per iteration. */
typedef struct
{
    selection_context selection;
    uint64_t          calls;
    uint64_t          maximum;
} balancing_context;

static cardano_error_t
balancing_select(cardano_coin_selector_impl_t* impl, const cardano_coin_selection_request_t* request, cardano_utxo_list_t** selected, cardano_utxo_list_t** remaining, cardano_transaction_output_list_t** change)
{
  balancing_context* context = (balancing_context*)impl->context;
  if (context->calls >= context->maximum)
  {
    lean_object* error = lean_alloc_ctor(0, 1, 0);
    lean_ctor_set(error, 0, lean_mk_string("Native balancing exceeded the selection iteration limit"));
    context->selection.error = lean_io_result_mk_error(error);
    return CARDANO_ERROR_INVALID_ARGUMENT;
  }
  ++context->calls;
  return selection_callback(impl, request, selected, remaining, change);
}

/* DECLARED-BUDGET PASS ******************************************************/
/* This evaluator returns retained declared budgets unchanged. The public builder
 * evaluates the final batch outside this pass and repeats until bytes stabilize.
 * It is never exposed as an execution backend. */
static cardano_error_t
balancing_declared_evaluate(cardano_tx_evaluator_impl_t* impl, cardano_transaction_t* tx, cardano_utxo_list_t* inputs, cardano_redeemer_list_t** redeemers)
{
  (void)impl;
  (void)inputs;
  cardano_witness_set_t* witnesses = cardano_transaction_get_witness_set(tx);
  *redeemers                       = cardano_witness_set_get_redeemers(witnesses);
  cardano_witness_set_unref(&witnesses);
  return *redeemers == NULL ? CARDANO_ERROR_POINTER_IS_NULL : CARDANO_SUCCESS;
}

/* FOREIGN ENTRY POINT ******************************************************/
/* Parsed state is private to this call. Pool state and closures survive the
 * entire native loop, including reentrant selection; partial mutations never
 * escape on error. This entry point supplies no Plutus/deferred evaluator. */
static lean_obj_res
balance_common(bool declared, b_lean_obj_arg fields, b_lean_obj_arg callback)
{
  cardano_transaction_body_t*    body        = NULL;
  cardano_transaction_t*         tx          = NULL;
  cardano_protocol_parameters_t* parameters  = NULL;
  cardano_utxo_list_t*           available   = NULL;
  cardano_utxo_list_t*           preselected = NULL;
  cardano_utxo_list_t*           references  = NULL;
  cardano_utxo_list_t*           collateral  = NULL;
  cardano_tx_evaluator_t*        evaluator   = NULL;
  cardano_address_t*             address     = NULL;
  cardano_coin_selector_t*       selector    = NULL;
  cardano_pool_params_t**        pools       = NULL;
  balancing_context*             context     = NULL;
  size_t                         pool_count  = 0;
  uint64_t                       calls       = 0;
  lean_object*                   nodes[6];
  lean_object*                   result        = NULL;
  lean_object*                   error         = NULL;
  char                           message[1200] = "Balancing.native";
  cardano_error_t                code;
  TRY(ledger_children(fields, declared ? 6 : 5, nodes));
  TRY(parse_witness_transaction(FIELD_BYTES(fields), &tx));
  body = cardano_transaction_get_body(tx);
  /* Setters retain imported body CBOR; clear only this unsigned working body. */
  cardano_transaction_body_clear_cbor_cache(body);
  TRY(build_protocol_parameters(nodes[0], &parameters));
  TRY(selection_utxos(nodes[1], &available));
  TRY(selection_utxos(nodes[2], &preselected));
  TRY(selection_utxos(nodes[3], &references));
  TRY(cardano_address_from_bytes(lean_sarray_cptr(FIELD_EXTRA(fields)), lean_sarray_size(FIELD_EXTRA(fields)), &address));
  for (lean_object* list = FIELD_CHILDREN(nodes[4]); !lean_is_scalar(list); list = lean_ctor_get(list, 1))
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
  for (lean_object* list = FIELD_CHILDREN(nodes[4]); !lean_is_scalar(list); list = lean_ctor_get(list, 1), ++i)
    TRY(parse_pool_params(FIELD_BYTES(lean_ctor_get(list, 0)), &pools[i]));
  context = calloc(1, sizeof(*context));
  if (context == NULL)
  {
    code = CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
    goto cleanup;
  }
  context->selection.base.ref_count   = 1;
  context->selection.base.deallocator = selection_context_free;
  lean_inc(callback);
  context->selection.callback       = callback;
  context->maximum                  = FIELD_KIND(fields);
  cardano_coin_selector_impl_t impl = { 0 };
  memcpy(impl.name, "Checked balancing selection", sizeof("Checked balancing selection"));
  impl.context = &context->selection.base;
  impl.select  = balancing_select;
  code         = cardano_coin_selector_new(impl, &selector);
  if (code != CARDANO_SUCCESS)
  {
    selection_context_free(context);
    context = NULL;
    goto cleanup;
  }
  if (declared)
  {
    uint64_t memory = 0, steps = 0;
    TRY(check_fee_batch(tx, &memory, &steps));
    TRY(selection_utxos(nodes[5], &collateral));
    cardano_tx_evaluator_impl_t evaluation = { 0 };
    memcpy(evaluation.name, "Declared budgets only", sizeof("Declared budgets only"));
    evaluation.evaluate = balancing_declared_evaluate;
    TRY(cardano_tx_evaluator_new(evaluation, &evaluator));
  }
  code  = cardano_balance_transaction_with_pool_state(tx, FIELD_NUMBER(fields), parameters, references, preselected, NULL, available, selector, address, collateral, address, evaluator, NULL, pools, pool_count);
  calls = context->calls;
  if (context->selection.error != NULL)
  {
    error                    = context->selection.error;
    context->selection.error = NULL;
  }
  if (code == CARDANO_SUCCESS)
    code = evaluation_transaction_bytes(tx, &result);
  else
    snprintf(message, sizeof(message), "Balancing.native: %s", cardano_transaction_get_last_error(tx));
cleanup:
  cardano_tx_evaluator_unref(&evaluator);
  cardano_utxo_list_unref(&collateral);
  cardano_coin_selector_unref(&selector);
  if (pools != NULL)
    for (size_t j = 0; j < pool_count; ++j)
      cardano_pool_params_unref(&pools[j]);
  free(pools);
  cardano_address_unref(&address);
  cardano_utxo_list_unref(&references);
  cardano_utxo_list_unref(&preselected);
  cardano_utxo_list_unref(&available);
  cardano_protocol_parameters_unref(&parameters);
  cardano_transaction_body_unref(&body);
  cardano_transaction_unref(&tx);
  if (error != NULL)
  {
    if (result != NULL)
      lean_dec(result);
    return error;
  }
  if (code == CARDANO_SUCCESS)
    return lean_io_result_mk_ok(component_leaf(0, calls, result));
  if (result != NULL)
    lean_dec(result);
  lean_object* failure = lean_alloc_ctor(1, 1, 4);
  lean_ctor_set(failure, 0, lean_mk_string(message));
  lean_ctor_set_uint32(failure, sizeof(void*), (uint32_t)code);
  return lean_io_result_mk_error(failure);
}

LEAN_EXPORT lean_obj_res
cometa_lean_balance(b_lean_obj_arg fields, b_lean_obj_arg callback)
{
  return balance_common(false, fields, callback);
}

LEAN_EXPORT lean_obj_res
cometa_lean_balance_declared(b_lean_obj_arg fields, b_lean_obj_arg callback)
{
  return balance_common(true, fields, callback);
}
#endif
