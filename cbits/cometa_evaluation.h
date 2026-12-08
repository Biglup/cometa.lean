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

#ifndef COMETA_EVALUATION_H
#define COMETA_EVALUATION_H

/* NATIVE SNAPSHOTS **********************************************************/
static cardano_error_t
evaluation_transaction_bytes(cardano_transaction_t* tx, lean_object** result)
{
  cardano_cbor_writer_t* writer = cardano_cbor_writer_new();
  if (writer == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_error_t code = cardano_transaction_to_cbor(tx, writer);
  if (code == CARDANO_SUCCESS)
    code = component_writer_bytes(writer, result);
  cardano_cbor_writer_unref(&writer);
  return code;
}

/* Both native factories adopt an implementation context; from_provider retains
 * the provider. Each call owns all references and releases them after callbacks. */
typedef struct
{
    cardano_object_t base;
    lean_object*     callback;
    lean_object*     error;
} evaluation_context;

static void
evaluation_context_free(void* object)
{
  evaluation_context* context = object;
  lean_dec(context->callback);
  if (context->error != NULL)
    lean_dec(context->error);
  free(context);
}

static cardano_error_t
evaluation_callback(evaluation_context* context, cardano_transaction_t* tx, cardano_utxo_list_t* inputs, cardano_redeemer_list_t** redeemers)
{
  lean_object*    bytes    = NULL;
  lean_object*    utxos    = NULL;
  lean_object*    response = NULL;
  cardano_error_t code;
  TRY(evaluation_transaction_bytes(tx, &bytes));
  TRY(selection_read_utxos(inputs, &utxos));
  lean_object* fields = component_node(0, 0, bytes, copy_bytes(NULL, 0), lean_mk_string(""), component_cons(utxos, lean_box(0)));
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
  TRY(parse_redeemers(FIELD_BYTES(lean_io_result_get_value(response)), redeemers));
cleanup:
  if (bytes != NULL)
    lean_dec(bytes);
  if (utxos != NULL)
    lean_dec(utxos);
  if (response != NULL)
    lean_dec(response);
  return code;
}

static cardano_error_t
evaluation_direct_callback(cardano_tx_evaluator_impl_t* impl, cardano_transaction_t* tx, cardano_utxo_list_t* inputs, cardano_redeemer_list_t** redeemers)
{
  return evaluation_callback((evaluation_context*)impl->context, tx, inputs, redeemers);
}

static cardano_error_t
evaluation_provider_callback(cardano_provider_impl_t* impl, cardano_transaction_t* tx, cardano_utxo_list_t* inputs, cardano_redeemer_list_t** redeemers)
{
  return evaluation_callback((evaluation_context*)impl->context, tx, inputs, redeemers);
}

/* FOREIGN ENTRY POINT ******************************************************/
LEAN_EXPORT lean_obj_res
cometa_lean_evaluate(uint8_t mode, b_lean_obj_arg fields, b_lean_obj_arg callback)
{
  cardano_transaction_t*   tx        = NULL;
  cardano_utxo_list_t*     utxos     = NULL;
  cardano_costmdls_t*      models    = NULL;
  cardano_tx_evaluator_t*  evaluator = NULL;
  cardano_provider_t*      provider  = NULL;
  cardano_redeemer_list_t* redeemers = NULL;
  evaluation_context*      context   = NULL;
  lean_object*             nodes[3];
  lean_object*             timing[2];
  lean_object*             result = NULL;
  lean_object*             error  = NULL;
  cardano_error_t          code;
  char                     message[1200] = "TxEvaluator.evaluate";
  TRY(ledger_children(fields, 3, nodes));
  TRY(ledger_children(nodes[1], 2, timing));
  TRY(parse_witness_transaction(FIELD_BYTES(fields), &tx));
  TRY(selection_utxos(nodes[0], &utxos));
  TRY(parse_cost_models(FIELD_EXTRA(fields), &models));
  cardano_slot_config_t slots = { FIELD_NUMBER(nodes[1]), FIELD_NUMBER(timing[0]), FIELD_NUMBER(timing[1]) };
  if (mode == 0)
  {
    if (FIELD_KIND(fields) == 0)
      TRY(cardano_tx_evaluator_new_native(&slots, models, FIELD_NUMBER(nodes[2]), &evaluator));
    else
      TRY(cardano_tx_evaluator_new_native_sub_transaction(&slots, models, FIELD_NUMBER(nodes[2]), FIELD_NUMBER(fields), &evaluator));
  }
  else if (mode == 1 || mode == 2)
  {
    context = calloc(1, sizeof(evaluation_context));
    if (context == NULL)
    {
      code = CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
      goto cleanup;
    }
    context->base.ref_count   = 1;
    context->base.deallocator = evaluation_context_free;
    lean_inc(callback);
    context->callback = callback;
    if (mode == 1)
    {
      cardano_tx_evaluator_impl_t impl = { 0 };
      memcpy(impl.name, "Lean evaluator", sizeof("Lean evaluator"));
      impl.context  = &context->base;
      impl.evaluate = evaluation_direct_callback;
      code          = cardano_tx_evaluator_new(impl, &evaluator);
      if (code != CARDANO_SUCCESS)
      {
        evaluation_context_free(context);
        context = NULL;
        goto cleanup;
      }
    }
    else
    {
      cardano_provider_impl_t impl = { 0 };
      memcpy(impl.name, "Lean evaluation provider", sizeof("Lean evaluation provider"));
      impl.context              = &context->base;
      impl.evaluate_transaction = evaluation_provider_callback;
      code                      = cardano_provider_new(impl, &provider);
      if (code != CARDANO_SUCCESS)
      {
        evaluation_context_free(context);
        context = NULL;
        goto cleanup;
      }
      TRY(cardano_tx_evaluator_from_provider(provider, &evaluator));
    }
  }
  else
  {
    code = CARDANO_ERROR_INVALID_ARGUMENT;
    goto cleanup;
  }
  code = cardano_tx_evaluator_evaluate(evaluator, tx, utxos, &redeemers);
  if (context != NULL && context->error != NULL)
  {
    error          = context->error;
    context->error = NULL;
  }
  if (code == CARDANO_SUCCESS)
    code = serialize_redeemers(redeemers, &result);
  else
    snprintf(message, sizeof(message), "TxEvaluator.evaluate: %s", cardano_tx_evaluator_get_last_error(evaluator));
cleanup:
  cardano_redeemer_list_unref(&redeemers);
  cardano_tx_evaluator_unref(&evaluator);
  cardano_provider_unref(&provider);
  cardano_costmdls_unref(&models);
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
  lean_object* failure = lean_alloc_ctor(1, 1, 4);
  lean_ctor_set(failure, 0, lean_mk_string(message));
  lean_ctor_set_uint32(failure, sizeof(void*), (uint32_t)code);
  return lean_io_result_mk_error(failure);
}
#endif
