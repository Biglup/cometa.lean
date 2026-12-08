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

#ifndef COMETA_PARAMETERS_H
#define COMETA_PARAMETERS_H

/* FULL SNAPSHOTS ***********************************************************/
/* All object getters acquire a reference in rc.7. Scalars and the optional
 * bootstrap-round pointer are copied while their owning parameter object lives.
 * No CBOR format is invented for protocol_parameters, which has no native codec. */
static cardano_error_t
build_protocol_parameters(lean_object* fields, cardano_protocol_parameters_t** result)
{
  cardano_protocol_parameters_t* value = NULL;
  cardano_error_t                code  = cardano_protocol_parameters_new(&value);
  if (code != CARDANO_SUCCESS)
    return code;
  uint64_t seen = 0;
  for (lean_object* list = FIELD_CHILDREN(fields); !lean_is_scalar(list); list = lean_ctor_get(list, 1))
  {
    lean_object* field  = lean_ctor_get(list, 0);
    uint64_t     key    = FIELD_KIND(field);
    uint64_t     number = FIELD_NUMBER(field);
    lean_object* bytes  = FIELD_BYTES(field);
    if (key > 56 || key == 15 || (seen & (UINT64_C(1) << key)) != 0)
    {
      code = CARDANO_ERROR_INVALID_ARGUMENT;
      goto cleanup;
    }
    seen |= UINT64_C(1) << key;
    switch (key)
    {
      case 0:
      {
        code = cardano_protocol_parameters_set_min_fee_a(value, number);
        break;
      }
      case 1:
      {
        code = cardano_protocol_parameters_set_min_fee_b(value, number);
        break;
      }
      case 2:
      {
        code = cardano_protocol_parameters_set_max_block_body_size(value, number);
        break;
      }
      case 3:
      {
        code = cardano_protocol_parameters_set_max_tx_size(value, number);
        break;
      }
      case 4:
      {
        code = cardano_protocol_parameters_set_max_block_header_size(value, number);
        break;
      }
      case 5:
      {
        code = cardano_protocol_parameters_set_key_deposit(value, number);
        break;
      }
      case 6:
      {
        code = cardano_protocol_parameters_set_pool_deposit(value, number);
        break;
      }
      case 7:
      {
        code = cardano_protocol_parameters_set_max_epoch(value, number);
        break;
      }
      case 8:
      {
        code = cardano_protocol_parameters_set_n_opt(value, number);
        break;
      }
      case 9:
      {
        cardano_unit_interval_t* item = NULL;
        code                          = parse_unit_interval(bytes, &item);
        if (code == CARDANO_SUCCESS)
          code = cardano_protocol_parameters_set_pool_pledge_influence(value, item);
        cardano_unit_interval_unref(&item);
        break;
      }
      case 10:
      {
        cardano_unit_interval_t* item = NULL;
        code                          = parse_unit_interval(bytes, &item);
        if (code == CARDANO_SUCCESS)
          code = cardano_protocol_parameters_set_expansion_rate(value, item);
        cardano_unit_interval_unref(&item);
        break;
      }
      case 11:
      {
        cardano_unit_interval_t* item = NULL;
        code                          = parse_unit_interval(bytes, &item);
        if (code == CARDANO_SUCCESS)
          code = cardano_protocol_parameters_set_treasury_growth_rate(value, item);
        cardano_unit_interval_unref(&item);
        break;
      }
      case 12:
      {
        cardano_unit_interval_t* item = NULL;
        code                          = parse_unit_interval(bytes, &item);
        if (code == CARDANO_SUCCESS)
          code = cardano_protocol_parameters_set_d(value, item);
        cardano_unit_interval_unref(&item);
        break;
      }
      case 13:
      {
        cardano_buffer_t* item = cardano_buffer_new(lean_sarray_size(bytes) == 0 ? 1 : lean_sarray_size(bytes));
        if (item == NULL)
        {
          code = CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
          goto cleanup;
        }
        code = CARDANO_SUCCESS;
        if (lean_sarray_size(bytes) != 0)
          code = cardano_buffer_write(item, lean_sarray_cptr(bytes), lean_sarray_size(bytes));
        if (code == CARDANO_SUCCESS)
          code = cardano_protocol_parameters_set_extra_entropy(value, item);
        cardano_buffer_unref(&item);
        break;
      }
      case 14:
      {
        cardano_protocol_version_t* item = NULL;
        code                             = parse_protocol_version(bytes, &item);
        if (code == CARDANO_SUCCESS)
          code = cardano_protocol_parameters_set_protocol_version(value, item);
        cardano_protocol_version_unref(&item);
        break;
      }
      case 16:
      {
        code = cardano_protocol_parameters_set_min_pool_cost(value, number);
        break;
      }
      case 17:
      {
        code = cardano_protocol_parameters_set_ada_per_utxo_byte(value, number);
        break;
      }
      case 18:
      {
        cardano_costmdls_t* item = NULL;
        code                     = parse_cost_models(bytes, &item);
        if (code == CARDANO_SUCCESS)
          code = cardano_protocol_parameters_set_cost_models(value, item);
        cardano_costmdls_unref(&item);
        break;
      }
      case 19:
      {
        cardano_ex_unit_prices_t* item = NULL;
        code                           = parse_ex_unit_prices(bytes, &item);
        if (code == CARDANO_SUCCESS)
          code = cardano_protocol_parameters_set_execution_costs(value, item);
        cardano_ex_unit_prices_unref(&item);
        break;
      }
      case 20:
      {
        cardano_ex_units_t* item = NULL;
        code                     = parse_ex_units(bytes, &item);
        if (code == CARDANO_SUCCESS)
          code = cardano_protocol_parameters_set_max_tx_ex_units(value, item);
        cardano_ex_units_unref(&item);
        break;
      }
      case 21:
      {
        cardano_ex_units_t* item = NULL;
        code                     = parse_ex_units(bytes, &item);
        if (code == CARDANO_SUCCESS)
          code = cardano_protocol_parameters_set_max_block_ex_units(value, item);
        cardano_ex_units_unref(&item);
        break;
      }
      case 22:
      {
        if (number > INT64_MAX)
        {
          code = CARDANO_ERROR_INVALID_ARGUMENT;
          goto cleanup;
        }
        code = cardano_protocol_parameters_set_max_value_size(value, (int64_t)number);
        break;
      }
      case 23:
      {
        code = cardano_protocol_parameters_set_collateral_percentage(value, number);
        break;
      }
      case 24:
      {
        code = cardano_protocol_parameters_set_max_collateral_inputs(value, number);
        break;
      }
      case 25:
      {
        cardano_pool_voting_thresholds_t* item = NULL;
        code                                   = parse_pool_voting_thresholds(bytes, &item);
        if (code == CARDANO_SUCCESS)
          code = cardano_protocol_parameters_set_pool_voting_thresholds(value, item);
        cardano_pool_voting_thresholds_unref(&item);
        break;
      }
      case 26:
      {
        cardano_drep_voting_thresholds_t* item = NULL;
        code                                   = parse_drep_voting_thresholds(bytes, &item);
        if (code == CARDANO_SUCCESS)
          code = cardano_protocol_parameters_set_drep_voting_thresholds(value, item);
        cardano_drep_voting_thresholds_unref(&item);
        break;
      }
      case 27:
      {
        code = cardano_protocol_parameters_set_min_committee_size(value, number);
        break;
      }
      case 28:
      {
        code = cardano_protocol_parameters_set_committee_term_limit(value, number);
        break;
      }
      case 29:
      {
        code = cardano_protocol_parameters_set_governance_action_validity_period(value, number);
        break;
      }
      case 30:
      {
        code = cardano_protocol_parameters_set_governance_action_deposit(value, number);
        break;
      }
      case 31:
      {
        code = cardano_protocol_parameters_set_drep_deposit(value, number);
        break;
      }
      case 32:
      {
        code = cardano_protocol_parameters_set_drep_inactivity_period(value, number);
        break;
      }
      case 33:
      {
        cardano_unit_interval_t* item = NULL;
        code                          = parse_unit_interval(bytes, &item);
        if (code == CARDANO_SUCCESS)
          code = cardano_protocol_parameters_set_ref_script_cost_per_byte(value, item);
        cardano_unit_interval_unref(&item);
        break;
      }
      case 34:
      {
        code = cardano_protocol_parameters_set_max_ref_script_size_per_block(value, number);
        break;
      }
      case 35:
      {
        code = cardano_protocol_parameters_set_max_ref_script_size_per_tx(value, number);
        break;
      }
      case 36:
      {
        /* Zero is the native constructor sentinel for default tiers, although
         * the public native setter only accepts positive explicit strides. */
        code = number == 0 ? CARDANO_SUCCESS : cardano_protocol_parameters_set_ref_script_cost_stride(value, number);
        break;
      }
      case 37:
      {
        cardano_unit_interval_t* item = NULL;
        code                          = CARDANO_SUCCESS;
        if (number != 0)
          code = parse_unit_interval(bytes, &item);
        if (code == CARDANO_SUCCESS)
          code = cardano_protocol_parameters_set_ref_script_cost_multiplier(value, item);
        cardano_unit_interval_unref(&item);
        break;
      }
      case 38:
      {
        cardano_unit_interval_t* item = NULL;
        code                          = CARDANO_SUCCESS;
        if (number != 0)
          code = parse_unit_interval(bytes, &item);
        if (code == CARDANO_SUCCESS)
          code = cardano_protocol_parameters_set_max_pledge_leverage(value, item);
        cardano_unit_interval_unref(&item);
        break;
      }
      case 39:
      {
        cardano_unit_interval_t* item = NULL;
        code                          = parse_unit_interval(bytes, &item);
        if (code == CARDANO_SUCCESS)
          code = cardano_protocol_parameters_set_min_pool_margin(value, item);
        cardano_unit_interval_unref(&item);
        break;
      }
      case 40:
      {
        code = cardano_protocol_parameters_set_leios_announcement_period_length(value, number);
        break;
      }
      case 41:
      {
        code = cardano_protocol_parameters_set_leios_vote_period_length(value, number);
        break;
      }
      case 42:
      {
        code = cardano_protocol_parameters_set_leios_diffusion_period_length(value, number);
        break;
      }
      case 43:
      {
        code = cardano_protocol_parameters_set_leios_committee_size(value, number);
        break;
      }
      case 44:
      {
        cardano_unit_interval_t* item = NULL;
        code                          = parse_unit_interval(bytes, &item);
        if (code == CARDANO_SUCCESS)
          code = cardano_protocol_parameters_set_leios_quorum_stake_threshold(value, item);
        cardano_unit_interval_unref(&item);
        break;
      }
      case 45:
      {
        code = cardano_protocol_parameters_set_max_endorser_block_references_size(value, number);
        break;
      }
      case 46:
      {
        code = cardano_protocol_parameters_set_max_endorser_block_txs_size(value, number);
        break;
      }
      case 47:
      {
        cardano_ex_units_t* item = NULL;
        code                     = parse_ex_units(bytes, &item);
        if (code == CARDANO_SUCCESS)
          code = cardano_protocol_parameters_set_max_endorser_block_execution_units(value, item);
        cardano_ex_units_unref(&item);
        break;
      }
      case 48:
      {
        code = cardano_protocol_parameters_set_max_ref_script_size_per_endorser_block(value, number);
        break;
      }
      case 49:
      {
        code = cardano_protocol_parameters_set_peras_min_candidate_block_age(value, number);
        break;
      }
      case 50:
      {
        cardano_unit_interval_t* item = NULL;
        code                          = CARDANO_SUCCESS;
        if (number != 0)
          code = parse_unit_interval(bytes, &item);
        if (code == CARDANO_SUCCESS)
          code = cardano_protocol_parameters_set_peras_healing_factor(value, item);
        cardano_unit_interval_unref(&item);
        break;
      }
      case 51:
      {
        code = cardano_protocol_parameters_set_peras_cert_boost(value, number);
        break;
      }
      case 52:
      {
        code = cardano_protocol_parameters_set_peras_target_committee_size(value, number);
        break;
      }
      case 53:
      {
        code = cardano_protocol_parameters_set_peras_bootstrap_round(value, lean_sarray_size(bytes) == 0 ? NULL : &number);
        break;
      }
      case 54:
      {
        cardano_unit_interval_t* item = NULL;
        code                          = parse_unit_interval(bytes, &item);
        if (code == CARDANO_SUCCESS)
          code = cardano_protocol_parameters_set_peras_quorum_threshold_safety_margin(value, item);
        cardano_unit_interval_unref(&item);
        break;
      }
      case 55:
      {
        code = cardano_protocol_parameters_set_ref_inputs_cost_per_multi_asset_byte(value, number);
        break;
      }
      case 56:
      {
        code = cardano_protocol_parameters_set_ref_inputs_cost_per_datum_byte(value, number);
        break;
      }
    }
    if (code != CARDANO_SUCCESS)
      goto cleanup;
  }
  /* Construction uses a complete transport; only the explicit defaults entry
   * point accepts the empty node. */
  if (FIELD_KIND(fields) != 0 && seen != ((UINT64_C(1) << 57) - 1 - (UINT64_C(1) << 15)))
  {
    code = CARDANO_ERROR_INVALID_ARGUMENT;
    goto cleanup;
  }
  *result = value;
  value   = NULL;
cleanup:
  cardano_protocol_parameters_unref(&value);
  return code;
}

static cardano_error_t
read_protocol_parameters(cardano_protocol_parameters_t* value, lean_object** result)
{
  cardano_error_t code     = CARDANO_SUCCESS;
  lean_object*    children = lean_box(0);
  {
    lean_object* bytes  = NULL;
    uint64_t     number = 0;
    number              = cardano_protocol_parameters_get_min_fee_a(value);
    bytes               = copy_bytes(NULL, 0);
    if (code != CARDANO_SUCCESS)
    {
      if (bytes != NULL)
        lean_dec(bytes);
      goto cleanup;
    }
    children = component_cons(component_leaf(0, number, bytes), children);
  }
  {
    lean_object* bytes  = NULL;
    uint64_t     number = 0;
    number              = cardano_protocol_parameters_get_min_fee_b(value);
    bytes               = copy_bytes(NULL, 0);
    if (code != CARDANO_SUCCESS)
    {
      if (bytes != NULL)
        lean_dec(bytes);
      goto cleanup;
    }
    children = component_cons(component_leaf(1, number, bytes), children);
  }
  {
    lean_object* bytes  = NULL;
    uint64_t     number = 0;
    number              = cardano_protocol_parameters_get_max_block_body_size(value);
    bytes               = copy_bytes(NULL, 0);
    if (code != CARDANO_SUCCESS)
    {
      if (bytes != NULL)
        lean_dec(bytes);
      goto cleanup;
    }
    children = component_cons(component_leaf(2, number, bytes), children);
  }
  {
    lean_object* bytes  = NULL;
    uint64_t     number = 0;
    number              = cardano_protocol_parameters_get_max_tx_size(value);
    bytes               = copy_bytes(NULL, 0);
    if (code != CARDANO_SUCCESS)
    {
      if (bytes != NULL)
        lean_dec(bytes);
      goto cleanup;
    }
    children = component_cons(component_leaf(3, number, bytes), children);
  }
  {
    lean_object* bytes  = NULL;
    uint64_t     number = 0;
    number              = cardano_protocol_parameters_get_max_block_header_size(value);
    bytes               = copy_bytes(NULL, 0);
    if (code != CARDANO_SUCCESS)
    {
      if (bytes != NULL)
        lean_dec(bytes);
      goto cleanup;
    }
    children = component_cons(component_leaf(4, number, bytes), children);
  }
  {
    lean_object* bytes  = NULL;
    uint64_t     number = 0;
    number              = cardano_protocol_parameters_get_key_deposit(value);
    bytes               = copy_bytes(NULL, 0);
    if (code != CARDANO_SUCCESS)
    {
      if (bytes != NULL)
        lean_dec(bytes);
      goto cleanup;
    }
    children = component_cons(component_leaf(5, number, bytes), children);
  }
  {
    lean_object* bytes  = NULL;
    uint64_t     number = 0;
    number              = cardano_protocol_parameters_get_pool_deposit(value);
    bytes               = copy_bytes(NULL, 0);
    if (code != CARDANO_SUCCESS)
    {
      if (bytes != NULL)
        lean_dec(bytes);
      goto cleanup;
    }
    children = component_cons(component_leaf(6, number, bytes), children);
  }
  {
    lean_object* bytes  = NULL;
    uint64_t     number = 0;
    number              = cardano_protocol_parameters_get_max_epoch(value);
    bytes               = copy_bytes(NULL, 0);
    if (code != CARDANO_SUCCESS)
    {
      if (bytes != NULL)
        lean_dec(bytes);
      goto cleanup;
    }
    children = component_cons(component_leaf(7, number, bytes), children);
  }
  {
    lean_object* bytes  = NULL;
    uint64_t     number = 0;
    number              = cardano_protocol_parameters_get_n_opt(value);
    bytes               = copy_bytes(NULL, 0);
    if (code != CARDANO_SUCCESS)
    {
      if (bytes != NULL)
        lean_dec(bytes);
      goto cleanup;
    }
    children = component_cons(component_leaf(8, number, bytes), children);
  }
  {
    lean_object*             bytes  = NULL;
    uint64_t                 number = 0;
    cardano_unit_interval_t* item   = cardano_protocol_parameters_get_pool_pledge_influence(value);
    code                            = serialize_unit_interval(item, &bytes);
    cardano_unit_interval_unref(&item);
    if (code != CARDANO_SUCCESS)
    {
      if (bytes != NULL)
        lean_dec(bytes);
      goto cleanup;
    }
    children = component_cons(component_leaf(9, number, bytes), children);
  }
  {
    lean_object*             bytes  = NULL;
    uint64_t                 number = 0;
    cardano_unit_interval_t* item   = cardano_protocol_parameters_get_expansion_rate(value);
    code                            = serialize_unit_interval(item, &bytes);
    cardano_unit_interval_unref(&item);
    if (code != CARDANO_SUCCESS)
    {
      if (bytes != NULL)
        lean_dec(bytes);
      goto cleanup;
    }
    children = component_cons(component_leaf(10, number, bytes), children);
  }
  {
    lean_object*             bytes  = NULL;
    uint64_t                 number = 0;
    cardano_unit_interval_t* item   = cardano_protocol_parameters_get_treasury_growth_rate(value);
    code                            = serialize_unit_interval(item, &bytes);
    cardano_unit_interval_unref(&item);
    if (code != CARDANO_SUCCESS)
    {
      if (bytes != NULL)
        lean_dec(bytes);
      goto cleanup;
    }
    children = component_cons(component_leaf(11, number, bytes), children);
  }
  {
    lean_object*             bytes  = NULL;
    uint64_t                 number = 0;
    cardano_unit_interval_t* item   = cardano_protocol_parameters_get_d(value);
    code                            = serialize_unit_interval(item, &bytes);
    cardano_unit_interval_unref(&item);
    if (code != CARDANO_SUCCESS)
    {
      if (bytes != NULL)
        lean_dec(bytes);
      goto cleanup;
    }
    children = component_cons(component_leaf(12, number, bytes), children);
  }
  {
    lean_object*      bytes  = NULL;
    uint64_t          number = 0;
    cardano_buffer_t* item   = cardano_protocol_parameters_get_extra_entropy(value);
    if (item == NULL)
      code = CARDANO_ERROR_POINTER_IS_NULL;
    else
      bytes = copy_bytes(cardano_buffer_get_data(item), cardano_buffer_get_size(item));
    cardano_buffer_unref(&item);
    if (code != CARDANO_SUCCESS)
    {
      if (bytes != NULL)
        lean_dec(bytes);
      goto cleanup;
    }
    children = component_cons(component_leaf(13, number, bytes), children);
  }
  {
    lean_object*                bytes  = NULL;
    uint64_t                    number = 0;
    cardano_protocol_version_t* item   = cardano_protocol_parameters_get_protocol_version(value);
    code                               = serialize_protocol_version(item, &bytes);
    cardano_protocol_version_unref(&item);
    if (code != CARDANO_SUCCESS)
    {
      if (bytes != NULL)
        lean_dec(bytes);
      goto cleanup;
    }
    children = component_cons(component_leaf(14, number, bytes), children);
  }
  {
    lean_object* bytes  = NULL;
    uint64_t     number = 0;
    number              = cardano_protocol_parameters_get_min_pool_cost(value);
    bytes               = copy_bytes(NULL, 0);
    if (code != CARDANO_SUCCESS)
    {
      if (bytes != NULL)
        lean_dec(bytes);
      goto cleanup;
    }
    children = component_cons(component_leaf(16, number, bytes), children);
  }
  {
    lean_object* bytes  = NULL;
    uint64_t     number = 0;
    number              = cardano_protocol_parameters_get_ada_per_utxo_byte(value);
    bytes               = copy_bytes(NULL, 0);
    if (code != CARDANO_SUCCESS)
    {
      if (bytes != NULL)
        lean_dec(bytes);
      goto cleanup;
    }
    children = component_cons(component_leaf(17, number, bytes), children);
  }
  {
    lean_object*        bytes  = NULL;
    uint64_t            number = 0;
    cardano_costmdls_t* item   = cardano_protocol_parameters_get_cost_models(value);
    code                       = serialize_cost_models(item, &bytes);
    cardano_costmdls_unref(&item);
    if (code != CARDANO_SUCCESS)
    {
      if (bytes != NULL)
        lean_dec(bytes);
      goto cleanup;
    }
    children = component_cons(component_leaf(18, number, bytes), children);
  }
  {
    lean_object*              bytes  = NULL;
    uint64_t                  number = 0;
    cardano_ex_unit_prices_t* item   = cardano_protocol_parameters_get_execution_costs(value);
    code                             = serialize_ex_unit_prices(item, &bytes);
    cardano_ex_unit_prices_unref(&item);
    if (code != CARDANO_SUCCESS)
    {
      if (bytes != NULL)
        lean_dec(bytes);
      goto cleanup;
    }
    children = component_cons(component_leaf(19, number, bytes), children);
  }
  {
    lean_object*        bytes  = NULL;
    uint64_t            number = 0;
    cardano_ex_units_t* item   = cardano_protocol_parameters_get_max_tx_ex_units(value);
    code                       = serialize_ex_units(item, &bytes);
    cardano_ex_units_unref(&item);
    if (code != CARDANO_SUCCESS)
    {
      if (bytes != NULL)
        lean_dec(bytes);
      goto cleanup;
    }
    children = component_cons(component_leaf(20, number, bytes), children);
  }
  {
    lean_object*        bytes  = NULL;
    uint64_t            number = 0;
    cardano_ex_units_t* item   = cardano_protocol_parameters_get_max_block_ex_units(value);
    code                       = serialize_ex_units(item, &bytes);
    cardano_ex_units_unref(&item);
    if (code != CARDANO_SUCCESS)
    {
      if (bytes != NULL)
        lean_dec(bytes);
      goto cleanup;
    }
    children = component_cons(component_leaf(21, number, bytes), children);
  }
  {
    lean_object* bytes  = NULL;
    uint64_t     number = 0;
    number              = cardano_protocol_parameters_get_max_value_size(value);
    bytes               = copy_bytes(NULL, 0);
    if (code != CARDANO_SUCCESS)
    {
      if (bytes != NULL)
        lean_dec(bytes);
      goto cleanup;
    }
    children = component_cons(component_leaf(22, number, bytes), children);
  }
  {
    lean_object* bytes  = NULL;
    uint64_t     number = 0;
    number              = cardano_protocol_parameters_get_collateral_percentage(value);
    bytes               = copy_bytes(NULL, 0);
    if (code != CARDANO_SUCCESS)
    {
      if (bytes != NULL)
        lean_dec(bytes);
      goto cleanup;
    }
    children = component_cons(component_leaf(23, number, bytes), children);
  }
  {
    lean_object* bytes  = NULL;
    uint64_t     number = 0;
    number              = cardano_protocol_parameters_get_max_collateral_inputs(value);
    bytes               = copy_bytes(NULL, 0);
    if (code != CARDANO_SUCCESS)
    {
      if (bytes != NULL)
        lean_dec(bytes);
      goto cleanup;
    }
    children = component_cons(component_leaf(24, number, bytes), children);
  }
  {
    lean_object*                      bytes  = NULL;
    uint64_t                          number = 0;
    cardano_pool_voting_thresholds_t* item   = cardano_protocol_parameters_get_pool_voting_thresholds(value);
    code                                     = serialize_pool_voting_thresholds(item, &bytes);
    cardano_pool_voting_thresholds_unref(&item);
    if (code != CARDANO_SUCCESS)
    {
      if (bytes != NULL)
        lean_dec(bytes);
      goto cleanup;
    }
    children = component_cons(component_leaf(25, number, bytes), children);
  }
  {
    lean_object*                      bytes  = NULL;
    uint64_t                          number = 0;
    cardano_drep_voting_thresholds_t* item   = cardano_protocol_parameters_get_drep_voting_thresholds(value);
    code                                     = serialize_drep_voting_thresholds(item, &bytes);
    cardano_drep_voting_thresholds_unref(&item);
    if (code != CARDANO_SUCCESS)
    {
      if (bytes != NULL)
        lean_dec(bytes);
      goto cleanup;
    }
    children = component_cons(component_leaf(26, number, bytes), children);
  }
  {
    lean_object* bytes  = NULL;
    uint64_t     number = 0;
    number              = cardano_protocol_parameters_get_min_committee_size(value);
    bytes               = copy_bytes(NULL, 0);
    if (code != CARDANO_SUCCESS)
    {
      if (bytes != NULL)
        lean_dec(bytes);
      goto cleanup;
    }
    children = component_cons(component_leaf(27, number, bytes), children);
  }
  {
    lean_object* bytes  = NULL;
    uint64_t     number = 0;
    number              = cardano_protocol_parameters_get_committee_term_limit(value);
    bytes               = copy_bytes(NULL, 0);
    if (code != CARDANO_SUCCESS)
    {
      if (bytes != NULL)
        lean_dec(bytes);
      goto cleanup;
    }
    children = component_cons(component_leaf(28, number, bytes), children);
  }
  {
    lean_object* bytes  = NULL;
    uint64_t     number = 0;
    number              = cardano_protocol_parameters_get_governance_action_validity_period(value);
    bytes               = copy_bytes(NULL, 0);
    if (code != CARDANO_SUCCESS)
    {
      if (bytes != NULL)
        lean_dec(bytes);
      goto cleanup;
    }
    children = component_cons(component_leaf(29, number, bytes), children);
  }
  {
    lean_object* bytes  = NULL;
    uint64_t     number = 0;
    number              = cardano_protocol_parameters_get_governance_action_deposit(value);
    bytes               = copy_bytes(NULL, 0);
    if (code != CARDANO_SUCCESS)
    {
      if (bytes != NULL)
        lean_dec(bytes);
      goto cleanup;
    }
    children = component_cons(component_leaf(30, number, bytes), children);
  }
  {
    lean_object* bytes  = NULL;
    uint64_t     number = 0;
    number              = cardano_protocol_parameters_get_drep_deposit(value);
    bytes               = copy_bytes(NULL, 0);
    if (code != CARDANO_SUCCESS)
    {
      if (bytes != NULL)
        lean_dec(bytes);
      goto cleanup;
    }
    children = component_cons(component_leaf(31, number, bytes), children);
  }
  {
    lean_object* bytes  = NULL;
    uint64_t     number = 0;
    number              = cardano_protocol_parameters_get_drep_inactivity_period(value);
    bytes               = copy_bytes(NULL, 0);
    if (code != CARDANO_SUCCESS)
    {
      if (bytes != NULL)
        lean_dec(bytes);
      goto cleanup;
    }
    children = component_cons(component_leaf(32, number, bytes), children);
  }
  {
    lean_object*             bytes  = NULL;
    uint64_t                 number = 0;
    cardano_unit_interval_t* item   = cardano_protocol_parameters_get_ref_script_cost_per_byte(value);
    code                            = serialize_unit_interval(item, &bytes);
    cardano_unit_interval_unref(&item);
    if (code != CARDANO_SUCCESS)
    {
      if (bytes != NULL)
        lean_dec(bytes);
      goto cleanup;
    }
    children = component_cons(component_leaf(33, number, bytes), children);
  }
  {
    lean_object* bytes  = NULL;
    uint64_t     number = 0;
    number              = cardano_protocol_parameters_get_max_ref_script_size_per_block(value);
    bytes               = copy_bytes(NULL, 0);
    if (code != CARDANO_SUCCESS)
    {
      if (bytes != NULL)
        lean_dec(bytes);
      goto cleanup;
    }
    children = component_cons(component_leaf(34, number, bytes), children);
  }
  {
    lean_object* bytes  = NULL;
    uint64_t     number = 0;
    number              = cardano_protocol_parameters_get_max_ref_script_size_per_tx(value);
    bytes               = copy_bytes(NULL, 0);
    if (code != CARDANO_SUCCESS)
    {
      if (bytes != NULL)
        lean_dec(bytes);
      goto cleanup;
    }
    children = component_cons(component_leaf(35, number, bytes), children);
  }
  {
    lean_object* bytes  = NULL;
    uint64_t     number = 0;
    number              = cardano_protocol_parameters_get_ref_script_cost_stride(value);
    bytes               = copy_bytes(NULL, 0);
    if (code != CARDANO_SUCCESS)
    {
      if (bytes != NULL)
        lean_dec(bytes);
      goto cleanup;
    }
    children = component_cons(component_leaf(36, number, bytes), children);
  }
  {
    lean_object*             bytes  = NULL;
    uint64_t                 number = 0;
    cardano_unit_interval_t* item   = cardano_protocol_parameters_get_ref_script_cost_multiplier(value);
    number                          = item == NULL ? 0 : 1;
    if (item == NULL)
      bytes = copy_bytes(NULL, 0);
    else
      code = serialize_unit_interval(item, &bytes);
    cardano_unit_interval_unref(&item);
    if (code != CARDANO_SUCCESS)
    {
      if (bytes != NULL)
        lean_dec(bytes);
      goto cleanup;
    }
    children = component_cons(component_leaf(37, number, bytes), children);
  }
  {
    lean_object*             bytes  = NULL;
    uint64_t                 number = 0;
    cardano_unit_interval_t* item   = cardano_protocol_parameters_get_max_pledge_leverage(value);
    number                          = item == NULL ? 0 : 1;
    if (item == NULL)
      bytes = copy_bytes(NULL, 0);
    else
      code = serialize_unit_interval(item, &bytes);
    cardano_unit_interval_unref(&item);
    if (code != CARDANO_SUCCESS)
    {
      if (bytes != NULL)
        lean_dec(bytes);
      goto cleanup;
    }
    children = component_cons(component_leaf(38, number, bytes), children);
  }
  {
    lean_object*             bytes  = NULL;
    uint64_t                 number = 0;
    cardano_unit_interval_t* item   = cardano_protocol_parameters_get_min_pool_margin(value);
    code                            = serialize_unit_interval(item, &bytes);
    cardano_unit_interval_unref(&item);
    if (code != CARDANO_SUCCESS)
    {
      if (bytes != NULL)
        lean_dec(bytes);
      goto cleanup;
    }
    children = component_cons(component_leaf(39, number, bytes), children);
  }
  {
    lean_object* bytes  = NULL;
    uint64_t     number = 0;
    number              = cardano_protocol_parameters_get_leios_announcement_period_length(value);
    bytes               = copy_bytes(NULL, 0);
    if (code != CARDANO_SUCCESS)
    {
      if (bytes != NULL)
        lean_dec(bytes);
      goto cleanup;
    }
    children = component_cons(component_leaf(40, number, bytes), children);
  }
  {
    lean_object* bytes  = NULL;
    uint64_t     number = 0;
    number              = cardano_protocol_parameters_get_leios_vote_period_length(value);
    bytes               = copy_bytes(NULL, 0);
    if (code != CARDANO_SUCCESS)
    {
      if (bytes != NULL)
        lean_dec(bytes);
      goto cleanup;
    }
    children = component_cons(component_leaf(41, number, bytes), children);
  }
  {
    lean_object* bytes  = NULL;
    uint64_t     number = 0;
    number              = cardano_protocol_parameters_get_leios_diffusion_period_length(value);
    bytes               = copy_bytes(NULL, 0);
    if (code != CARDANO_SUCCESS)
    {
      if (bytes != NULL)
        lean_dec(bytes);
      goto cleanup;
    }
    children = component_cons(component_leaf(42, number, bytes), children);
  }
  {
    lean_object* bytes  = NULL;
    uint64_t     number = 0;
    number              = cardano_protocol_parameters_get_leios_committee_size(value);
    bytes               = copy_bytes(NULL, 0);
    if (code != CARDANO_SUCCESS)
    {
      if (bytes != NULL)
        lean_dec(bytes);
      goto cleanup;
    }
    children = component_cons(component_leaf(43, number, bytes), children);
  }
  {
    lean_object*             bytes  = NULL;
    uint64_t                 number = 0;
    cardano_unit_interval_t* item   = cardano_protocol_parameters_get_leios_quorum_stake_threshold(value);
    code                            = serialize_unit_interval(item, &bytes);
    cardano_unit_interval_unref(&item);
    if (code != CARDANO_SUCCESS)
    {
      if (bytes != NULL)
        lean_dec(bytes);
      goto cleanup;
    }
    children = component_cons(component_leaf(44, number, bytes), children);
  }
  {
    lean_object* bytes  = NULL;
    uint64_t     number = 0;
    number              = cardano_protocol_parameters_get_max_endorser_block_references_size(value);
    bytes               = copy_bytes(NULL, 0);
    if (code != CARDANO_SUCCESS)
    {
      if (bytes != NULL)
        lean_dec(bytes);
      goto cleanup;
    }
    children = component_cons(component_leaf(45, number, bytes), children);
  }
  {
    lean_object* bytes  = NULL;
    uint64_t     number = 0;
    number              = cardano_protocol_parameters_get_max_endorser_block_txs_size(value);
    bytes               = copy_bytes(NULL, 0);
    if (code != CARDANO_SUCCESS)
    {
      if (bytes != NULL)
        lean_dec(bytes);
      goto cleanup;
    }
    children = component_cons(component_leaf(46, number, bytes), children);
  }
  {
    lean_object*        bytes  = NULL;
    uint64_t            number = 0;
    cardano_ex_units_t* item   = cardano_protocol_parameters_get_max_endorser_block_execution_units(value);
    code                       = serialize_ex_units(item, &bytes);
    cardano_ex_units_unref(&item);
    if (code != CARDANO_SUCCESS)
    {
      if (bytes != NULL)
        lean_dec(bytes);
      goto cleanup;
    }
    children = component_cons(component_leaf(47, number, bytes), children);
  }
  {
    lean_object* bytes  = NULL;
    uint64_t     number = 0;
    number              = cardano_protocol_parameters_get_max_ref_script_size_per_endorser_block(value);
    bytes               = copy_bytes(NULL, 0);
    if (code != CARDANO_SUCCESS)
    {
      if (bytes != NULL)
        lean_dec(bytes);
      goto cleanup;
    }
    children = component_cons(component_leaf(48, number, bytes), children);
  }
  {
    lean_object* bytes  = NULL;
    uint64_t     number = 0;
    number              = cardano_protocol_parameters_get_peras_min_candidate_block_age(value);
    bytes               = copy_bytes(NULL, 0);
    if (code != CARDANO_SUCCESS)
    {
      if (bytes != NULL)
        lean_dec(bytes);
      goto cleanup;
    }
    children = component_cons(component_leaf(49, number, bytes), children);
  }
  {
    lean_object*             bytes  = NULL;
    uint64_t                 number = 0;
    cardano_unit_interval_t* item   = cardano_protocol_parameters_get_peras_healing_factor(value);
    number                          = item == NULL ? 0 : 1;
    if (item == NULL)
      bytes = copy_bytes(NULL, 0);
    else
      code = serialize_unit_interval(item, &bytes);
    cardano_unit_interval_unref(&item);
    if (code != CARDANO_SUCCESS)
    {
      if (bytes != NULL)
        lean_dec(bytes);
      goto cleanup;
    }
    children = component_cons(component_leaf(50, number, bytes), children);
  }
  {
    lean_object* bytes  = NULL;
    uint64_t     number = 0;
    number              = cardano_protocol_parameters_get_peras_cert_boost(value);
    bytes               = copy_bytes(NULL, 0);
    if (code != CARDANO_SUCCESS)
    {
      if (bytes != NULL)
        lean_dec(bytes);
      goto cleanup;
    }
    children = component_cons(component_leaf(51, number, bytes), children);
  }
  {
    lean_object* bytes  = NULL;
    uint64_t     number = 0;
    number              = cardano_protocol_parameters_get_peras_target_committee_size(value);
    bytes               = copy_bytes(NULL, 0);
    if (code != CARDANO_SUCCESS)
    {
      if (bytes != NULL)
        lean_dec(bytes);
      goto cleanup;
    }
    children = component_cons(component_leaf(52, number, bytes), children);
  }
  {
    lean_object*    bytes   = NULL;
    uint64_t        number  = 0;
    const uint64_t* item    = cardano_protocol_parameters_get_peras_bootstrap_round(value);
    byte_t          present = 1;
    number                  = item == NULL ? 0 : *item;
    bytes                   = copy_bytes(&present, item == NULL ? 0 : 1);
    if (code != CARDANO_SUCCESS)
    {
      if (bytes != NULL)
        lean_dec(bytes);
      goto cleanup;
    }
    children = component_cons(component_leaf(53, number, bytes), children);
  }
  {
    lean_object*             bytes  = NULL;
    uint64_t                 number = 0;
    cardano_unit_interval_t* item   = cardano_protocol_parameters_get_peras_quorum_threshold_safety_margin(value);
    code                            = serialize_unit_interval(item, &bytes);
    cardano_unit_interval_unref(&item);
    if (code != CARDANO_SUCCESS)
    {
      if (bytes != NULL)
        lean_dec(bytes);
      goto cleanup;
    }
    children = component_cons(component_leaf(54, number, bytes), children);
  }
  {
    lean_object* bytes  = NULL;
    uint64_t     number = 0;
    number              = cardano_protocol_parameters_get_ref_inputs_cost_per_multi_asset_byte(value);
    bytes               = copy_bytes(NULL, 0);
    if (code != CARDANO_SUCCESS)
    {
      if (bytes != NULL)
        lean_dec(bytes);
      goto cleanup;
    }
    children = component_cons(component_leaf(55, number, bytes), children);
  }
  {
    lean_object* bytes  = NULL;
    uint64_t     number = 0;
    number              = cardano_protocol_parameters_get_ref_inputs_cost_per_datum_byte(value);
    bytes               = copy_bytes(NULL, 0);
    if (code != CARDANO_SUCCESS)
    {
      if (bytes != NULL)
        lean_dec(bytes);
      goto cleanup;
    }
    children = component_cons(component_leaf(56, number, bytes), children);
  }
  *result = component_node(1, 0, copy_bytes(NULL, 0), copy_bytes(NULL, 0), lean_mk_string(""), component_reverse(children));
  return CARDANO_SUCCESS;
cleanup:
  lean_dec(children);
  return code;
}

/* Borrow a full snapshot, construct native parameters, and copy every getter. */
LEAN_EXPORT lean_obj_res
cometa_lean_protocol_parameters(b_lean_obj_arg fields)
{
  cardano_protocol_parameters_t* value    = NULL;
  lean_object*                   snapshot = NULL;
  cardano_error_t                code     = build_protocol_parameters(fields, &value);
  if (code == CARDANO_SUCCESS)
    code = read_protocol_parameters(value, &snapshot);
  cardano_protocol_parameters_unref(&value);
  if (code == CARDANO_SUCCESS)
    return lean_io_result_mk_ok(snapshot);
  return native_error(code);
}
#endif
