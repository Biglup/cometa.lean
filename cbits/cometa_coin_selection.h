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

#ifndef COMETA_COIN_SELECTION_H
#define COMETA_COIN_SELECTION_H

#include <stdlib.h>

/* COPIED COLLECTIONS ********************************************************/

static cardano_error_t
selection_outputs(lean_object* fields, cardano_transaction_output_list_t** result)
{
  cardano_transaction_output_t* item = NULL;
  cardano_error_t               code;
  TRY(cardano_transaction_output_list_new(result));
  for (lean_object* list = FIELD_CHILDREN(fields); !lean_is_scalar(list); list = lean_ctor_get(list, 1))
  {
    TRY(parse_output(FIELD_BYTES(lean_ctor_get(list, 0)), &item));
    TRY(cardano_transaction_output_list_add(*result, item));
    cardano_transaction_output_unref(&item);
    item = NULL;
  }
cleanup:
  cardano_transaction_output_unref(&item);
  return code;
}

static cardano_error_t
selection_utxos(lean_object* fields, cardano_utxo_list_t** result)
{
  cardano_utxo_t* item = NULL;
  cardano_error_t code;
  TRY(cardano_utxo_list_new(result));
  for (lean_object* list = FIELD_CHILDREN(fields); !lean_is_scalar(list); list = lean_ctor_get(list, 1))
  {
    TRY(parse_utxo(FIELD_BYTES(lean_ctor_get(list, 0)), &item));
    TRY(cardano_utxo_list_add(*result, item));
    cardano_utxo_unref(&item);
    item = NULL;
  }
cleanup:
  cardano_utxo_unref(&item);
  return code;
}

static cardano_error_t
selection_read_utxos(cardano_utxo_list_t* list, lean_object** result)
{
  cardano_utxo_t* item     = NULL;
  lean_object*    bytes    = NULL;
  lean_object*    children = lean_box(0);
  cardano_error_t code     = CARDANO_SUCCESS;
  for (size_t i = 0; i < cardano_utxo_list_get_length(list); ++i)
  {
    TRY(cardano_utxo_list_get(list, i, &item));
    TRY(serialize_utxo(item, &bytes));
    children = component_cons(component_leaf(0, 0, bytes), children);
    bytes    = NULL;
    cardano_utxo_unref(&item);
    item = NULL;
  }
  *result  = component_node(0, 0, copy_bytes(NULL, 0), copy_bytes(NULL, 0), lean_mk_string(""), component_reverse(children));
  children = lean_box(0);
cleanup:
  lean_dec(children);
  if (bytes != NULL)
    lean_dec(bytes);
  cardano_utxo_unref(&item);
  return code;
}

static cardano_error_t
selection_read_outputs(cardano_transaction_output_list_t* list, lean_object** result)
{
  cardano_transaction_output_t* item     = NULL;
  lean_object*                  bytes    = NULL;
  lean_object*                  children = lean_box(0);
  cardano_error_t               code     = CARDANO_SUCCESS;
  for (size_t i = 0; i < cardano_transaction_output_list_get_length(list); ++i)
  {
    TRY(cardano_transaction_output_list_get(list, i, &item));
    TRY(serialize_output(item, &bytes));
    children = component_cons(component_leaf(0, 0, bytes), children);
    bytes    = NULL;
    cardano_transaction_output_unref(&item);
    item = NULL;
  }
  *result  = component_node(0, 0, copy_bytes(NULL, 0), copy_bytes(NULL, 0), lean_mk_string(""), component_reverse(children));
  children = lean_box(0);
cleanup:
  lean_dec(children);
  if (bytes != NULL)
    lean_dec(bytes);
  cardano_transaction_output_unref(&item);
  return code;
}

static cardano_error_t
selection_read_request(const cardano_coin_selection_request_t* request, lean_object** result)
{
  lean_object*    parts[5] = { NULL, NULL, NULL, NULL, NULL };
  cardano_error_t code;
  TRY(selection_read_utxos(request->pre_selected_utxo, &parts[0]));
  TRY(selection_read_utxos(request->available_utxo, &parts[1]));
  TRY(read_value(request->target, &parts[2]));
  TRY(selection_read_outputs(request->outputs_to_cover, &parts[3]));
  TRY(read_protocol_parameters(request->protocol_params, &parts[4]));
  lean_object* children = lean_box(0);
  for (int i = 4; i >= 0; --i)
  {
    children = component_cons(parts[i], children);
    parts[i] = NULL;
  }
  *result = component_node(request->outputs_to_cover != NULL ? 1 : 0, 0, copy_bytes(cardano_address_get_bytes(request->change_address), cardano_address_get_bytes_size(request->change_address)), copy_bytes(NULL, 0), lean_mk_string(""), children);
cleanup:
  for (size_t i = 0; i < 5; ++i)
    if (parts[i] != NULL)
      lean_dec(parts[i]);
  return code;
}

static cardano_error_t
selection_read_result(cardano_utxo_list_t* selected, cardano_utxo_list_t* remaining, cardano_transaction_output_list_t* change, lean_object** result)
{
  lean_object*    parts[3] = { NULL, NULL, NULL };
  cardano_error_t code;
  TRY(selection_read_utxos(selected, &parts[0]));
  TRY(selection_read_utxos(remaining, &parts[1]));
  TRY(selection_read_outputs(change, &parts[2]));
  *result = component_node(0, 0, copy_bytes(NULL, 0), copy_bytes(NULL, 0), lean_mk_string(""), component_cons(parts[0], component_cons(parts[1], component_cons(parts[2], lean_box(0)))));
  for (size_t i = 0; i < 3; ++i)
    parts[i] = NULL;
cleanup:
  for (size_t i = 0; i < 3; ++i)
    if (parts[i] != NULL)
      lean_dec(parts[i]);
  return code;
}

/* SCOPED CALLBACK CONTEXT ***************************************************/

/* The native constructor adopts impl.context without incrementing it. This
 * context owns one closure reference until selector destruction. Calls are
 * synchronous on the originating Lean thread; no callback is stored globally. */
typedef struct
{
    cardano_object_t base;
    lean_object*     callback;
    lean_object*     error;
} selection_context;

static void
selection_context_free(void* object)
{
  selection_context* context = object;
  lean_dec(context->callback);
  if (context->error != NULL)
    lean_dec(context->error);
  free(context);
}

static cardano_error_t
selection_callback(cardano_coin_selector_impl_t* impl, const cardano_coin_selection_request_t* request, cardano_utxo_list_t** selected, cardano_utxo_list_t** remaining, cardano_transaction_output_list_t** change)
{
  selection_context* context  = (selection_context*)impl->context;
  lean_object*       snapshot = NULL;
  lean_object*       response = NULL;
  lean_object*       nodes[3];
  cardano_error_t    code;
  TRY(selection_read_request(request, &snapshot));
  lean_inc(context->callback);
  response = lean_apply_2(context->callback, snapshot, lean_io_mk_world());
  snapshot = NULL;
  if (lean_io_result_is_error(response))
  {
    context->error = response;
    response       = NULL;
    code           = CARDANO_ERROR_INVALID_ARGUMENT;
    goto cleanup;
  }
  TRY(ledger_children(lean_io_result_get_value(response), 3, nodes));
  TRY(selection_utxos(nodes[0], selected));
  TRY(selection_utxos(nodes[1], remaining));
  TRY(selection_outputs(nodes[2], change));
cleanup:
  if (snapshot != NULL)
    lean_dec(snapshot);
  if (response != NULL)
    lean_dec(response);
  return code;
}

/* FOREIGN ENTRY POINT ******************************************************/

/* ABI checked against Internal/CoinSelection.c: UInt8, UInt64, UInt8 and two
 * borrowed objects, no world argument. Boxed callbacks take snapshot plus world. Native Error layout is tag 1, one object
 * plus UInt32 at sizeof(void*); EIO error/success use the runtime constructors. */
static lean_object*
selection_native_error(cardano_error_t code)
{
  lean_object* error = lean_alloc_ctor(1, 1, 4);
  lean_ctor_set(error, 0, lean_mk_string("CoinSelector.select"));
  lean_ctor_set_uint32(error, sizeof(void*), (uint32_t)code);
  return lean_io_result_mk_error(error);
}

LEAN_EXPORT lean_obj_res
cometa_lean_coin_select(uint8_t mode, uint64_t seed, uint8_t strategy, b_lean_obj_arg fields, b_lean_obj_arg callback)
{
  cardano_coin_selection_request_t   request   = { 0 };
  cardano_coin_selector_t*           selector  = NULL;
  selection_context*                 context   = NULL;
  cardano_utxo_list_t*               selected  = NULL;
  cardano_utxo_list_t*               remaining = NULL;
  cardano_transaction_output_list_t* change    = NULL;
  lean_object*                       nodes[5];
  lean_object*                       result = NULL;
  lean_object*                       error  = NULL;
  cardano_error_t                    code;
  TRY(ledger_children(fields, 5, nodes));
  TRY(selection_utxos(nodes[0], &request.pre_selected_utxo));
  TRY(selection_utxos(nodes[1], &request.available_utxo));
  TRY(build_value(nodes[2], &request.target));
  if (FIELD_KIND(fields) != 0)
    TRY(selection_outputs(nodes[3], &request.outputs_to_cover));
  TRY(cardano_address_from_bytes(lean_sarray_cptr(FIELD_BYTES(fields)), lean_sarray_size(FIELD_BYTES(fields)), &request.change_address));
  TRY(build_protocol_parameters(nodes[4], &request.protocol_params));
  switch (mode)
  {
    case 0:
      TRY(cardano_large_first_coin_selector_new(&selector));
      break;
    case 1:
      TRY(cardano_random_improve_coin_selector_new(&selector));
      break;
    case 2:
      TRY(cardano_random_improve_coin_selector_new_with_seed(seed, &selector));
      break;
    case 3:
      if (strategy > 1)
      {
        code = CARDANO_ERROR_INVALID_ARGUMENT;
        goto cleanup;
      }
      TRY(cardano_random_improve_coin_selector_new_with_options(seed, (cardano_selection_strategy_t)strategy, &selector));
      break;
    case 4:
    {
      context = calloc(1, sizeof(selection_context));
      if (context == NULL)
      {
        code = CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
        goto cleanup;
      }
      context->base.ref_count   = 1;
      context->base.deallocator = selection_context_free;
      lean_inc(callback);
      context->callback                 = callback;
      cardano_coin_selector_impl_t impl = { 0 };
      memcpy(impl.name, "Lean callback", sizeof("Lean callback"));
      impl.context = &context->base;
      impl.select  = selection_callback;
      code         = cardano_coin_selector_new(impl, &selector);
      if (code != CARDANO_SUCCESS)
      {
        selection_context_free(context);
        context = NULL;
        goto cleanup;
      }
      break;
    }
    default:
      code = CARDANO_ERROR_INVALID_ARGUMENT;
      goto cleanup;
  }
  code = cardano_coin_selector_select(selector, &request, &selected, &remaining, &change);
  if (context != NULL && context->error != NULL)
  {
    error          = context->error;
    context->error = NULL;
  }
  if (code == CARDANO_SUCCESS)
    code = selection_read_result(selected, remaining, change, &result);
cleanup:
  cardano_coin_selector_unref(&selector);
  cardano_utxo_list_unref(&selected);
  cardano_utxo_list_unref(&remaining);
  cardano_transaction_output_list_unref(&change);
  cardano_utxo_list_unref(&request.pre_selected_utxo);
  cardano_utxo_list_unref(&request.available_utxo);
  cardano_value_unref(&request.target);
  cardano_transaction_output_list_unref(&request.outputs_to_cover);
  cardano_address_unref(&request.change_address);
  cardano_protocol_parameters_unref(&request.protocol_params);
  if (error != NULL)
  {
    if (result != NULL)
      lean_dec(result);
    return error;
  }
  if (code == CARDANO_SUCCESS)
    return lean_io_result_mk_ok(result);
  if (result != NULL)
    lean_dec(result);
  return selection_native_error(code);
}
#endif
