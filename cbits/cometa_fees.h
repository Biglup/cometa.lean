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

#ifndef COMETA_FEES_H
#define COMETA_FEES_H

/* NATIVE PREFLIGHT *********************************************************/
/* The pinned aggregate-redeemer helper uses unchecked uint64 addition. Check
 * every sum before invoking it. No fee is computed by this preflight. */
static cardano_error_t
add_fee_redeemers(cardano_redeemer_list_t* redeemers, uint64_t* memory, uint64_t* steps)
{
  cardano_redeemer_t* redeemer = NULL;
  cardano_ex_units_t* units    = NULL;
  cardano_error_t     code     = CARDANO_SUCCESS;
  for (size_t i = 0; i < cardano_redeemer_list_get_length(redeemers); ++i)
  {
    TRY(cardano_redeemer_list_get(redeemers, i, &redeemer));
    units = cardano_redeemer_get_ex_units(redeemer);
    if (units == NULL)
    {
      code = CARDANO_ERROR_POINTER_IS_NULL;
      goto cleanup;
    }
    uint64_t m = cardano_ex_units_get_memory(units), s = cardano_ex_units_get_cpu_steps(units);
    if (m > UINT64_MAX - *memory || s > UINT64_MAX - *steps)
    {
      code = CARDANO_ERROR_INTEGER_OVERFLOW;
      goto cleanup;
    }
    *memory += m;
    *steps  += s;
    cardano_ex_units_unref(&units);
    units = NULL;
    cardano_redeemer_unref(&redeemer);
    redeemer = NULL;
  }
cleanup:
  cardano_ex_units_unref(&units);
  cardano_redeemer_unref(&redeemer);
  return code;
}

static cardano_error_t
check_fee_redeemers(cardano_redeemer_list_t* redeemers)
{
  uint64_t memory = 0, steps = 0;
  return add_fee_redeemers(redeemers, &memory, &steps);
}

/* Guard both within-level and across-batch sums before rc.7's unchecked helper.
 * Every getter acquires a reference; retain each parent until its child is freed. */
static cardano_error_t
check_fee_batch(cardano_transaction_t* tx, uint64_t* memory, uint64_t* steps)
{
  cardano_transaction_body_t*    body      = cardano_transaction_get_body(tx);
  cardano_sub_transaction_set_t* subs      = cardano_transaction_body_get_sub_transactions(body);
  cardano_witness_set_t*         witnesses = cardano_transaction_get_witness_set(tx);
  cardano_redeemer_list_t*       redeemers = cardano_witness_set_get_redeemers(witnesses);
  cardano_sub_transaction_t*     sub       = NULL;
  cardano_error_t                code;
  *memory = 0;
  *steps  = 0;
  TRY(add_fee_redeemers(redeemers, memory, steps));
  cardano_redeemer_list_unref(&redeemers);
  redeemers = NULL;
  cardano_witness_set_unref(&witnesses);
  witnesses = NULL;
  for (size_t i = 0; i < cardano_sub_transaction_set_get_length(subs); ++i)
  {
    TRY(cardano_sub_transaction_set_get(subs, i, &sub));
    witnesses = cardano_sub_transaction_get_witness_set(sub);
    redeemers = cardano_witness_set_get_redeemers(witnesses);
    TRY(add_fee_redeemers(redeemers, memory, steps));
    cardano_redeemer_list_unref(&redeemers);
    redeemers = NULL;
    cardano_witness_set_unref(&witnesses);
    witnesses = NULL;
    cardano_sub_transaction_unref(&sub);
    sub = NULL;
  }
cleanup:
  cardano_redeemer_list_unref(&redeemers);
  cardano_witness_set_unref(&witnesses);
  cardano_sub_transaction_unref(&sub);
  cardano_sub_transaction_set_unref(&subs);
  cardano_transaction_body_unref(&body);
  return code;
}

static cardano_error_t
check_fee_transaction(cardano_transaction_t* transaction)
{
  cardano_transaction_body_t*    body      = cardano_transaction_get_body(transaction);
  cardano_sub_transaction_set_t* subs      = cardano_transaction_body_get_sub_transactions(body);
  cardano_witness_set_t*         witnesses = cardano_transaction_get_witness_set(transaction);
  cardano_redeemer_list_t*       redeemers = cardano_witness_set_get_redeemers(witnesses);
  /* Contextual reference resolution and whole-batch overflow validation belong
   * to the contextual transaction adapter, not a top-level-only quotation. */
  cardano_error_t code = subs != NULL ? CARDANO_ERROR_INVALID_ARGUMENT : check_fee_redeemers(redeemers);
  cardano_redeemer_list_unref(&redeemers);
  cardano_witness_set_unref(&witnesses);
  cardano_sub_transaction_set_unref(&subs);
  cardano_transaction_body_unref(&body);
  return code;
}

static cardano_error_t
build_fee_utxos(lean_object* fields, cardano_utxo_list_t** result)
{
  cardano_utxo_list_t*          list   = NULL;
  cardano_utxo_t*               item   = NULL;
  cardano_transaction_output_t* output = NULL;
  cardano_script_t*             script = NULL;
  cardano_error_t               code;
  size_t                        total = 0;
  TRY(cardano_utxo_list_new(&list));
  for (lean_object* nodes = FIELD_CHILDREN(fields); !lean_is_scalar(nodes); nodes = lean_ctor_get(nodes, 1))
  {
    TRY(parse_utxo(FIELD_BYTES(lean_ctor_get(nodes, 0)), &item));
    output = cardano_utxo_get_output(item);
    script = cardano_transaction_output_get_script_ref(output);
    if (script != NULL)
    {
      size_t size;
      TRY(cardano_get_serialized_script_size(script, &size));
      if (size > SIZE_MAX - total)
      {
        code = CARDANO_ERROR_INTEGER_OVERFLOW;
        goto cleanup;
      }
      total += size;
    }
    TRY(cardano_utxo_list_add(list, item));
    cardano_script_unref(&script);
    script = NULL;
    cardano_transaction_output_unref(&output);
    output = NULL;
    cardano_utxo_unref(&item);
    item = NULL;
  }
  *result = list;
  list    = NULL;
cleanup:
  cardano_script_unref(&script);
  cardano_transaction_output_unref(&output);
  cardano_utxo_unref(&item);
  cardano_utxo_list_unref(&list);
  return code;
}

/* FOREIGN ENTRY POINT *****************************************************/
/* Borrow snapshots for the duration of this call. Every parsed or acquired
 * object is owned here and released on success and error; only copies escape. */
LEAN_EXPORT lean_obj_res
cometa_lean_fee(uint8_t family, b_lean_obj_arg fields)
{
  cardano_transaction_t*         transaction = NULL;
  cardano_transaction_output_t*  output      = NULL;
  cardano_script_t*              script      = NULL;
  cardano_utxo_list_t*           utxos       = NULL;
  cardano_utxo_list_t*           empty       = NULL;
  cardano_protocol_parameters_t* parameters  = NULL;
  cardano_ex_unit_prices_t*      prices      = NULL;
  cardano_unit_interval_t*       rate        = NULL;
  cardano_redeemer_list_t*       redeemers   = NULL;
  cardano_ex_units_t*            units       = NULL;
  lean_object*                   nodes[3];
  lean_object*                   result = NULL;
  uint64_t                       amount = 0;
  size_t                         size   = 0;
  cardano_error_t                code   = CARDANO_ERROR_INVALID_ARGUMENT;
  switch (family)
  {
    case 0:
      TRY(cardano_get_serialized_coin_size(FIELD_NUMBER(fields), &size));
      break;
    case 1:
      TRY(parse_output(FIELD_BYTES(fields), &output));
      TRY(cardano_get_serialized_output_size(output, &size));
      break;
    case 2:
      TRY(parse_script(FIELD_BYTES(fields), &script));
      TRY(cardano_get_serialized_script_size(script, &size));
      break;
    case 3:
      TRY(parse_witness_transaction(FIELD_BYTES(fields), &transaction));
      TRY(cardano_get_serialized_transaction_size(transaction, &size));
      break;
    case 4:
      TRY(parse_output(FIELD_BYTES(fields), &output));
      TRY(cardano_get_serialized_output_size(output, &size));
      /* At most eight extra CBOR bytes can be needed for the coin. Guard the
       * entire native fixed-point loop, which multiplies without checking. */
      if (size > UINT64_MAX - 168 || (FIELD_NUMBER(fields) != 0 && (uint64_t)size + 168 > UINT64_MAX / FIELD_NUMBER(fields)))
      {
        code = CARDANO_ERROR_INTEGER_OVERFLOW;
        goto cleanup;
      }
      TRY(cardano_compute_min_ada_required(output, FIELD_NUMBER(fields), &amount));
      break;
    case 5:
      TRY(parse_witness_transaction(FIELD_BYTES(fields), &transaction));
      TRY(cardano_compute_min_fee_without_scripts(transaction, FIELD_KIND(fields), FIELD_NUMBER(fields), &amount));
      break;
    case 6:
      TRY(ledger_children(fields, 1, nodes));
      TRY(build_fee_utxos(nodes[0], &utxos));
      TRY(parse_unit_interval(FIELD_BYTES(fields), &rate));
      TRY(cardano_compute_script_ref_fee(utxos, rate, &amount));
      break;
    case 7:
      TRY(ledger_children(fields, 2, nodes));
      TRY(build_fee_utxos(nodes[0], &utxos));
      TRY(build_protocol_parameters(nodes[1], &parameters));
      TRY(cardano_compute_script_ref_fee_with_params(utxos, parameters, &amount));
      break;
    case 8:
      TRY(ledger_children(fields, 2, nodes));
      TRY(parse_witness_transaction(FIELD_BYTES(fields), &transaction));
      TRY(check_fee_transaction(transaction));
      TRY(build_fee_utxos(nodes[0], &utxos));
      TRY(parse_ex_unit_prices(FIELD_EXTRA(fields), &prices));
      TRY(parse_unit_interval(FIELD_BYTES(nodes[1]), &rate));
      TRY(cardano_compute_min_script_fee(transaction, prices, utxos, rate, &amount));
      break;
    case 9:
      TRY(ledger_children(fields, 2, nodes));
      TRY(parse_witness_transaction(FIELD_BYTES(fields), &transaction));
      TRY(check_fee_transaction(transaction));
      TRY(build_fee_utxos(nodes[0], &utxos));
      TRY(build_protocol_parameters(nodes[1], &parameters));
      TRY(cardano_compute_transaction_fee(transaction, utxos, parameters, &amount));
      break;
    case 10:
      TRY(parse_redeemers(FIELD_BYTES(fields), &redeemers));
      TRY(check_fee_redeemers(redeemers));
      TRY(cardano_get_total_ex_units_in_redeemers(redeemers, &units));
      TRY(read_ex_units(units, &result));
      break;
    case 11:
    {
      uint64_t memory = 0, steps = 0, linear = 0, execution = 0, reference = 0;
      TRY(ledger_children(fields, 2, nodes));
      TRY(parse_witness_transaction(FIELD_BYTES(fields), &transaction));
      TRY(check_fee_batch(transaction, &memory, &steps));
      /* Repetition across levels is intentional; Lean checks per-level membership. */
      TRY(build_fee_utxos(nodes[0], &utxos));
      TRY(build_protocol_parameters(nodes[1], &parameters));
      TRY(cardano_utxo_list_new(&empty));
      prices = cardano_protocol_parameters_get_execution_costs(parameters);
      rate   = cardano_protocol_parameters_get_ref_script_cost_per_byte(parameters);
      TRY(cardano_compute_min_fee_without_scripts(transaction, cardano_protocol_parameters_get_min_fee_b(parameters), cardano_protocol_parameters_get_min_fee_a(parameters), &linear));
      TRY(cardano_compute_min_script_fee(transaction, prices, empty, rate, &execution));
      TRY(cardano_compute_script_ref_fee_with_params(utxos, parameters, &reference));
      TRY(cardano_compute_transaction_fee(transaction, utxos, parameters, &amount));
      result = component_node(memory, steps, copy_bytes(NULL, 0), copy_bytes(NULL, 0), lean_mk_string(""), component_cons(component_leaf(0, linear, copy_bytes(NULL, 0)), component_cons(component_leaf(0, execution, copy_bytes(NULL, 0)), component_cons(component_leaf(0, reference, copy_bytes(NULL, 0)), component_cons(component_leaf(0, amount, copy_bytes(NULL, 0)), lean_box(0))))));
      break;
    }
    default:
      break;
  }
  if (code == CARDANO_SUCCESS && result == NULL)
    result = component_leaf(0, family <= 3 ? (uint64_t)size : amount, copy_bytes(NULL, 0));
cleanup:
  cardano_transaction_unref(&transaction);
  cardano_transaction_output_unref(&output);
  cardano_script_unref(&script);
  cardano_utxo_list_unref(&utxos);
  cardano_utxo_list_unref(&empty);
  cardano_protocol_parameters_unref(&parameters);
  cardano_ex_unit_prices_unref(&prices);
  cardano_unit_interval_unref(&rate);
  cardano_redeemer_list_unref(&redeemers);
  cardano_ex_units_unref(&units);
  if (code == CARDANO_SUCCESS)
    return lean_io_result_mk_ok(result);
  if (result != NULL)
    lean_dec(result);
  return native_error(code);
}
#endif
