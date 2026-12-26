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

#ifndef COMETA_PROVIDER_H
#define COMETA_PROVIDER_H

/* SCOPED CALLBACK CONTEXT ***************************************************/
typedef struct
{
    cardano_object_t base;
    lean_object*     callback;
    lean_object*     error;
} provider_context;

static void
provider_context_free(void* object)
{
  provider_context* context = object;
  lean_dec(context->callback);
  if (context->error != NULL)
    lean_dec(context->error);
  free(context);
}

/* Consumes request; response is owned by the caller. The context owns a domain
 * error until the outer entry point transfers it before native destruction. */
static cardano_error_t
provider_invoke(cardano_provider_impl_t* impl, lean_object* request, lean_object** response)
{
  provider_context* context = (provider_context*)impl->context;
  lean_inc(context->callback);
  lean_object* result = lean_apply_2(context->callback, request, lean_io_mk_world());
  if (lean_io_result_is_error(result))
  {
    if (context->error != NULL)
      lean_dec(context->error);
    context->error = result;
    return CARDANO_ERROR_INVALID_ARGUMENT;
  }
  *response = lean_io_result_get_value(result);
  lean_inc(*response);
  lean_dec(result);
  return CARDANO_SUCCESS;
}

/* NATIVE OBJECT SNAPSHOTS ***************************************************/
static cardano_error_t
provider_asset(lean_object* fields, cardano_asset_id_t** result)
{
  if (FIELD_KIND(fields) == 0)
    return cardano_asset_id_new_lovelace(result);
  cardano_blake2b_hash_t* policy = NULL;
  cardano_asset_name_t*   name   = NULL;
  cardano_error_t         code;
  TRY(cardano_blake2b_hash_from_bytes(lean_sarray_cptr(FIELD_BYTES(fields)), lean_sarray_size(FIELD_BYTES(fields)), &policy));
  TRY(cardano_asset_name_from_bytes(lean_sarray_cptr(FIELD_EXTRA(fields)), lean_sarray_size(FIELD_EXTRA(fields)), &name));
  TRY(cardano_asset_id_new(policy, name, result));
cleanup:
  cardano_asset_name_unref(&name);
  cardano_blake2b_hash_unref(&policy);
  return code;
}

static lean_object*
provider_read_asset(cardano_asset_id_t* asset)
{
  if (cardano_asset_id_is_lovelace(asset))
    return component_leaf(0, 0, copy_bytes(NULL, 0));
  cardano_blake2b_hash_t* policy = cardano_asset_id_get_policy_id(asset);
  cardano_asset_name_t*   name   = cardano_asset_id_get_asset_name(asset);
  lean_object*            result = component_node(1, 0, copy_bytes(cardano_blake2b_hash_get_data(policy), cardano_blake2b_hash_get_bytes_size(policy)), copy_bytes(cardano_asset_name_get_bytes(name), cardano_asset_name_get_bytes_size(name)), lean_mk_string(""), lean_box(0));
  cardano_asset_name_unref(&name);
  cardano_blake2b_hash_unref(&policy);
  return result;
}

static lean_object*
provider_hash_bytes(cardano_blake2b_hash_t* hash)
{
  return copy_bytes(cardano_blake2b_hash_get_data(hash), cardano_blake2b_hash_get_bytes_size(hash));
}

/* PROVIDER IMPLEMENTATION CALLBACKS *****************************************/
static cardano_error_t
provider_parameters(cardano_provider_impl_t* impl, cardano_protocol_parameters_t** output)
{
  lean_object*    response = NULL;
  cardano_error_t code     = provider_invoke(impl, component_leaf(1, 0, copy_bytes(NULL, 0)), &response);
  if (code == CARDANO_SUCCESS)
  {
    code = build_protocol_parameters(response, output);
  }
  if (response != NULL)
    lean_dec(response);
  return code;
}

static cardano_error_t
provider_utxos(cardano_provider_impl_t* impl, cardano_address_t* address, cardano_utxo_list_t** output)
{
  lean_object*    response = NULL;
  cardano_error_t code     = provider_invoke(impl, component_leaf(2, 0, copy_bytes(cardano_address_get_bytes(address), cardano_address_get_bytes_size(address))), &response);
  if (code == CARDANO_SUCCESS)
  {
    code = selection_utxos(response, output);
  }
  if (response != NULL)
    lean_dec(response);
  return code;
}

static cardano_error_t
provider_rewards(cardano_provider_impl_t* impl, cardano_reward_address_t* address, uint64_t* output)
{
  lean_object*    response = NULL;
  cardano_error_t code     = provider_invoke(impl, component_leaf(3, 0, copy_bytes(cardano_reward_address_get_bytes(address), cardano_reward_address_get_bytes_size(address))), &response);
  if (code == CARDANO_SUCCESS)
  {
    *output = FIELD_NUMBER(response);
  }
  if (response != NULL)
    lean_dec(response);
  return code;
}

static cardano_error_t
provider_asset_utxos(cardano_provider_impl_t* impl, cardano_address_t* address, cardano_asset_id_t* asset, cardano_utxo_list_t** output)
{
  lean_object*    response = NULL;
  cardano_error_t code     = provider_invoke(impl, component_node(4, 0, copy_bytes(cardano_address_get_bytes(address), cardano_address_get_bytes_size(address)), copy_bytes(NULL, 0), lean_mk_string(""), component_cons(provider_read_asset(asset), lean_box(0))), &response);
  if (code == CARDANO_SUCCESS)
  {
    code = selection_utxos(response, output);
  }
  if (response != NULL)
    lean_dec(response);
  return code;
}

static cardano_error_t
provider_nft(cardano_provider_impl_t* impl, cardano_asset_id_t* asset, cardano_utxo_t** output)
{
  lean_object*    response = NULL;
  cardano_error_t code     = provider_invoke(impl, component_node(5, 0, copy_bytes(NULL, 0), copy_bytes(NULL, 0), lean_mk_string(""), component_cons(provider_read_asset(asset), lean_box(0))), &response);
  if (code == CARDANO_SUCCESS)
  {
    code = FIELD_KIND(response) == 0 ? CARDANO_SUCCESS : parse_utxo(FIELD_BYTES(response), output);
  }
  if (response != NULL)
    lean_dec(response);
  return code;
}

static cardano_error_t
provider_datum(cardano_provider_impl_t* impl, cardano_blake2b_hash_t* hash, cardano_plutus_data_t** output)
{
  lean_object*    response = NULL;
  cardano_error_t code     = provider_invoke(impl, component_leaf(7, 0, provider_hash_bytes(hash)), &response);
  if (code == CARDANO_SUCCESS)
  {
    code = FIELD_KIND(response) == 0 ? CARDANO_SUCCESS : parse_data(FIELD_BYTES(response), output);
  }
  if (response != NULL)
    lean_dec(response);
  return code;
}

static cardano_error_t
provider_confirm(cardano_provider_impl_t* impl, cardano_blake2b_hash_t* hash, uint64_t timeout, bool* output)
{
  lean_object*    response = NULL;
  cardano_error_t code     = provider_invoke(impl, component_leaf(8, timeout, provider_hash_bytes(hash)), &response);
  if (code == CARDANO_SUCCESS)
  {
    *output = FIELD_NUMBER(response) != 0;
  }
  if (response != NULL)
    lean_dec(response);
  return code;
}

static cardano_error_t
provider_resolve(cardano_provider_impl_t* impl, cardano_transaction_input_set_t* inputs, cardano_utxo_list_t** output)
{
  lean_object*    bytes    = NULL;
  lean_object*    response = NULL;
  cardano_error_t code;
  TRY(serialize_input_set(inputs, &bytes));
  lean_object* request = component_leaf(6, 0, bytes);
  bytes                = NULL;
  TRY(provider_invoke(impl, request, &response));
  TRY(selection_utxos(response, output));
cleanup:
  if (bytes != NULL)
    lean_dec(bytes);
  if (response != NULL)
    lean_dec(response);
  return code;
}

static cardano_error_t
provider_submit(cardano_provider_impl_t* impl, cardano_transaction_t* tx, cardano_blake2b_hash_t** output)
{
  lean_object*    bytes    = NULL;
  lean_object*    response = NULL;
  cardano_error_t code;
  TRY(evaluation_transaction_bytes(tx, &bytes));
  lean_object* request = component_leaf(9, 0, bytes);
  bytes                = NULL;
  TRY(provider_invoke(impl, request, &response));
  TRY(cardano_blake2b_hash_from_bytes(lean_sarray_cptr(FIELD_BYTES(response)), lean_sarray_size(FIELD_BYTES(response)), output));
cleanup:
  if (bytes != NULL)
    lean_dec(bytes);
  if (response != NULL)
    lean_dec(response);
  return code;
}

static cardano_error_t
provider_evaluate(cardano_provider_impl_t* impl, cardano_transaction_t* tx, cardano_utxo_list_t* inputs, cardano_redeemer_list_t** output)
{
  lean_object*    bytes    = NULL;
  lean_object*    utxos    = NULL;
  lean_object*    response = NULL;
  cardano_error_t code;
  TRY(evaluation_transaction_bytes(tx, &bytes));
  TRY(selection_read_utxos(inputs, &utxos));
  lean_object* request = component_node(10, 0, bytes, copy_bytes(NULL, 0), lean_mk_string(""), component_cons(utxos, lean_box(0)));
  bytes                = NULL;
  utxos                = NULL;
  TRY(provider_invoke(impl, request, &response));
  TRY(parse_redeemers(FIELD_BYTES(response), output));
cleanup:
  if (bytes != NULL)
    lean_dec(bytes);
  if (utxos != NULL)
    lean_dec(utxos);
  if (response != NULL)
    lean_dec(response);
  return code;
}

/* FOREIGN ENTRY POINT ******************************************************/
/* provider_new adopts context; every object and Lean closure lives only until
 * this synchronous call completes. Object outputs are released even on failure. */
/* Borrow provider/request. All native arguments and outputs are call-local. */
static cardano_error_t
provider_dispatch(cardano_provider_t* provider, lean_object* request, lean_object** output)
{
  cardano_address_t*               address    = NULL;
  cardano_reward_address_t*        reward     = NULL;
  cardano_asset_id_t*              asset      = NULL;
  cardano_transaction_input_set_t* inputs     = NULL;
  cardano_blake2b_hash_t*          hash       = NULL;
  cardano_transaction_t*           tx         = NULL;
  cardano_utxo_list_t*             additional = NULL;
  cardano_protocol_parameters_t*   parameters = NULL;
  cardano_utxo_list_t*             utxos      = NULL;
  cardano_utxo_t*                  utxo       = NULL;
  cardano_plutus_data_t*           datum      = NULL;
  cardano_blake2b_hash_t*          tx_id      = NULL;
  cardano_redeemer_list_t*         redeemers  = NULL;
  lean_object*                     child[1];
  lean_object*                     result    = NULL;
  lean_object*                     bytes     = NULL;
  uint64_t                         rewards   = 0;
  bool                             confirmed = false;
  cardano_error_t                  code      = CARDANO_SUCCESS;
  switch (FIELD_KIND(request))
  {
    case 0:
      result = component_node(0, (uint64_t)cardano_provider_get_network_magic(provider), copy_bytes(NULL, 0), copy_bytes(NULL, 0), lean_mk_string(cardano_provider_get_name(provider)), lean_box(0));
      break;
    case 1:
      TRY(cardano_provider_get_parameters(provider, &parameters));
      TRY(read_protocol_parameters(parameters, &result));
      break;
    case 2:
      TRY(cardano_address_from_bytes(lean_sarray_cptr(FIELD_BYTES(request)), lean_sarray_size(FIELD_BYTES(request)), &address));
      TRY(cardano_provider_get_unspent_outputs(provider, address, &utxos));
      TRY(selection_read_utxos(utxos, &result));
      break;
    case 3:
      TRY(parse_reward(FIELD_BYTES(request), &reward));
      TRY(cardano_provider_get_rewards_available(provider, reward, &rewards));
      result = component_leaf(0, rewards, copy_bytes(NULL, 0));
      break;
    case 4:
      TRY(ledger_children(request, 1, child));
      TRY(provider_asset(child[0], &asset));
      TRY(cardano_address_from_bytes(lean_sarray_cptr(FIELD_BYTES(request)), lean_sarray_size(FIELD_BYTES(request)), &address));
      TRY(cardano_provider_get_unspent_outputs_with_asset(provider, address, asset, &utxos));
      TRY(selection_read_utxos(utxos, &result));
      break;
    case 5:
      TRY(ledger_children(request, 1, child));
      TRY(provider_asset(child[0], &asset));
      TRY(cardano_provider_get_unspent_output_by_nft(provider, asset, &utxo));
      if (utxo != NULL)
        TRY(serialize_utxo(utxo, &bytes));
      result = component_leaf(utxo == NULL ? 0 : 1, 0, bytes == NULL ? copy_bytes(NULL, 0) : bytes);
      bytes  = NULL;
      break;
    case 6:
      TRY(parse_input_set(FIELD_BYTES(request), &inputs));
      TRY(cardano_provider_resolve_unspent_outputs(provider, inputs, &utxos));
      TRY(selection_read_utxos(utxos, &result));
      break;
    case 7:
      TRY(cardano_blake2b_hash_from_bytes(lean_sarray_cptr(FIELD_BYTES(request)), lean_sarray_size(FIELD_BYTES(request)), &hash));
      TRY(cardano_provider_resolve_datum(provider, hash, &datum));
      if (datum != NULL)
        TRY(serialize_data(datum, &bytes));
      result = component_leaf(datum == NULL ? 0 : 1, 0, bytes == NULL ? copy_bytes(NULL, 0) : bytes);
      bytes  = NULL;
      break;
    case 8:
      TRY(cardano_blake2b_hash_from_bytes(lean_sarray_cptr(FIELD_BYTES(request)), lean_sarray_size(FIELD_BYTES(request)), &hash));
      TRY(cardano_provider_confirm_transaction(provider, hash, FIELD_NUMBER(request), &confirmed));
      result = component_leaf(0, confirmed ? 1 : 0, copy_bytes(NULL, 0));
      break;
    case 9:
      TRY(parse_witness_transaction(FIELD_BYTES(request), &tx));
      TRY(cardano_provider_submit_transaction(provider, tx, &tx_id));
      if (tx_id == NULL)
      {
        code = CARDANO_ERROR_POINTER_IS_NULL;
        goto cleanup;
      }
      result = component_leaf(0, 0, provider_hash_bytes(tx_id));
      break;
    case 10:
      TRY(parse_witness_transaction(FIELD_BYTES(request), &tx));
      TRY(ledger_children(request, 1, child));
      TRY(selection_utxos(child[0], &additional));
      TRY(cardano_provider_evaluate_transaction(provider, tx, additional, &redeemers));
      TRY(serialize_redeemers(redeemers, &bytes));
      result = component_leaf(0, 0, bytes);
      bytes  = NULL;
      break;
    default:
      code = CARDANO_ERROR_INVALID_ARGUMENT;
      break;
  }
cleanup:
  cardano_redeemer_list_unref(&redeemers);
  cardano_blake2b_hash_unref(&tx_id);
  cardano_plutus_data_unref(&datum);
  cardano_utxo_unref(&utxo);
  cardano_utxo_list_unref(&utxos);
  cardano_protocol_parameters_unref(&parameters);
  cardano_utxo_list_unref(&additional);
  cardano_transaction_unref(&tx);
  cardano_blake2b_hash_unref(&hash);
  cardano_transaction_input_set_unref(&inputs);
  cardano_asset_id_unref(&asset);
  cardano_reward_address_unref(&reward);
  cardano_address_unref(&address);
  if (bytes != NULL)
    lean_dec(bytes);
  if (code == CARDANO_SUCCESS)
    *output = result;
  else if (result != NULL)
    lean_dec(result);
  return code;
}

LEAN_EXPORT lean_obj_res
cometa_lean_provider_call(uint32_t magic, b_lean_obj_arg name, b_lean_obj_arg request, b_lean_obj_arg callback)
{
  cardano_provider_t* provider      = NULL;
  provider_context*   context       = NULL;
  lean_object*        result        = NULL;
  lean_object*        error         = NULL;
  cardano_error_t     code          = CARDANO_ERROR_INVALID_ARGUMENT;
  char                message[1200] = "Provider.call";
  if (lean_string_size(name) > 256)
    goto cleanup;
  context = calloc(1, sizeof(provider_context));
  if (context == NULL)
  {
    code = CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
    goto cleanup;
  }
  context->base.ref_count   = 1;
  context->base.deallocator = provider_context_free;
  lean_inc(callback);
  context->callback            = callback;
  cardano_provider_impl_t impl = { 0 };
  memcpy(impl.name, lean_string_cstr(name), lean_string_size(name));
  impl.network_magic                  = (cardano_network_magic_t)magic;
  impl.context                        = &context->base;
  impl.get_parameters                 = provider_parameters;
  impl.get_unspent_outputs            = provider_utxos;
  impl.get_rewards_balance            = provider_rewards;
  impl.get_unspent_outputs_with_asset = provider_asset_utxos;
  impl.get_unspent_output_by_nft      = provider_nft;
  impl.resolve_unspent_outputs        = provider_resolve;
  impl.resolve_datum                  = provider_datum;
  impl.await_transaction_confirmation = provider_confirm;
  impl.post_transaction_to_chain      = provider_submit;
  impl.evaluate_transaction           = provider_evaluate;
  code                                = cardano_provider_new(impl, &provider);
  if (code != CARDANO_SUCCESS)
  {
    provider_context_free(context);
    context = NULL;
    goto cleanup;
  }
  code = provider_dispatch(provider, request, &result);
cleanup:
  if (provider != NULL && code != CARDANO_SUCCESS)
    snprintf(message, sizeof(message), "Provider.call: %s", cardano_provider_get_last_error(provider));
  if (context != NULL && context->error != NULL)
  {
    error          = context->error;
    context->error = NULL;
  }
  cardano_provider_unref(&provider);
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
  lean_object* failure = lean_alloc_ctor(1, 1, 4);
  lean_ctor_set(failure, 0, lean_mk_string(message));
  lean_ctor_set_uint32(failure, sizeof(void*), (uint32_t)code);
  return lean_io_result_mk_error(failure);
}
#endif
