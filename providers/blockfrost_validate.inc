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

/* Reject incomplete/wrongly typed envelopes before upstream example parsers. */
static bool
json_string(cardano_json_object_t* object, const char* key, bool optional)
{
  cardano_json_object_t* value = NULL;
  if (!cardano_json_object_get_ex(object, key, strlen(key), &value))
    return optional;
  return cardano_json_object_get_type(value) == CARDANO_JSON_OBJECT_TYPE_STRING ||
    (optional && cardano_json_object_get_type(value) == CARDANO_JSON_OBJECT_TYPE_NULL);
}

static bool
valid_outputs(cardano_json_object_t* array, bool transaction)
{
  if (cardano_json_object_get_type(array) != CARDANO_JSON_OBJECT_TYPE_ARRAY)
    return false;
  for (size_t i = 0; i < cardano_json_object_array_get_length(array); ++i)
  {
    cardano_json_object_t* item   = cardano_json_object_array_get_ex(array, i);
    cardano_json_object_t* index  = NULL;
    cardano_json_object_t* amount = NULL;
    uint64_t               number = 0;
    if (!json_string(item, "address", false) || (!transaction && !json_string(item, "tx_hash", false)) || !cardano_json_object_get_ex(item, "output_index", 12, &index) || cardano_json_object_get_uint(index, &number) != CARDANO_SUCCESS || !cardano_json_object_get_ex(item, "amount", 6, &amount) || cardano_json_object_get_type(amount) != CARDANO_JSON_OBJECT_TYPE_ARRAY || !json_string(item, "data_hash", true) || !json_string(item, "inline_datum", true) || !json_string(item, "reference_script_hash", true))
      return false;
    bool lovelace = false;
    for (size_t j = 0; j < cardano_json_object_array_get_length(amount); ++j)
    {
      cardano_json_object_t* entry    = cardano_json_object_array_get_ex(amount, j);
      cardano_json_object_t* unit     = NULL;
      cardano_json_object_t* quantity = NULL;
      if (!json_string(entry, "unit", false) || !json_string(entry, "quantity", false))
        return false;
      if (!cardano_json_object_get_ex(entry, "unit", 4, &unit) || !cardano_json_object_get_ex(entry, "quantity", 8, &quantity) || cardano_json_object_get_uint(quantity, &number) != CARDANO_SUCCESS)
        return false;
      size_t      length = 0;
      const char* name   = cardano_json_object_get_string(unit, &length);
      if (strcmp(name, "lovelace") == 0)
        lovelace = true;
      for (size_t k = 0; k < j; ++k)
      {
        cardano_json_object_t* previous      = cardano_json_object_array_get_ex(amount, k);
        cardano_json_object_t* previous_unit = NULL;
        if (!cardano_json_object_get_ex(previous, "unit", 4, &previous_unit))
          return false;
        const char* old = cardano_json_object_get_string(previous_unit, &length);
        if (old == NULL || strcmp(name, old) == 0)
          return false;
      }
    }
    if (!lovelace)
      return false;
  }
  return true;
}

static bool
valid_response(const char* path, cardano_buffer_t* response)
{
  cardano_json_object_t* json = cardano_json_object_parse((const char*)cardano_buffer_get_data(response), (int32_t)cardano_buffer_get_size(response));
  if (json == NULL)
    return false;
  bool valid = true;
  if (strncmp(path, "addresses/", 10) == 0)
    valid = valid_outputs(json, false);
  else if (strncmp(path, "txs/", 4) == 0 && strstr(path, "/utxos") != NULL)
  {
    cardano_json_object_t* outputs = NULL;
    valid                          = cardano_json_object_get_ex(json, "outputs", 7, &outputs) && valid_outputs(outputs, true);
  }
  else if (strcmp(path, "epochs/latest/parameters") == 0)
  {
    cardano_json_object_t* version = NULL;
    uint64_t               major   = 0;
    valid                          = cardano_json_object_get_ex(json, "protocol_major_ver", 18, &version) &&
      cardano_json_object_get_uint(version, &major) == CARDANO_SUCCESS && major >= 9 && major <= 10;
    static const char* required[] = { "min_fee_a", "min_fee_b", "max_block_size", "max_tx_size", "max_block_header_size", "key_deposit", "pool_deposit", "e_max", "n_opt", "a0", "rho", "tau", "protocol_major_ver", "protocol_minor_ver", "coins_per_utxo_size", "min_pool_cost", "cost_models_raw", "price_mem", "price_step", "max_tx_ex_mem", "max_tx_ex_steps", "max_block_ex_mem", "max_block_ex_steps", "max_val_size", "collateral_percent", "max_collateral_inputs", "pvt_motion_no_confidence", "pvt_committee_normal", "pvt_committee_no_confidence", "pvt_hard_fork_initiation", "pvt_p_p_security_group", "dvt_motion_no_confidence", "dvt_committee_normal", "dvt_committee_no_confidence", "dvt_update_to_constitution", "dvt_hard_fork_initiation", "dvt_p_p_network_group", "dvt_p_p_economic_group", "dvt_p_p_technical_group", "dvt_p_p_gov_group", "dvt_treasury_withdrawal", "committee_min_size", "committee_max_term_length", "gov_action_lifetime", "gov_action_deposit", "drep_deposit", "drep_activity", "min_fee_ref_script_cost_per_byte" };
    for (size_t i = 0; valid && i < sizeof(required) / sizeof(*required); ++i)
    {
      cardano_json_object_t* value = NULL;
      valid                        = cardano_json_object_get_ex(json, required[i], strlen(required[i]), &value) &&
        cardano_json_object_get_type(value) != CARDANO_JSON_OBJECT_TYPE_NULL;
    }
    cardano_json_object_t* models = NULL;
    valid                         = valid && cardano_json_object_get_ex(json, "cost_models_raw", 15, &models) &&
      cardano_json_object_get_type(models) == CARDANO_JSON_OBJECT_TYPE_OBJECT;
    const char* languages[] = { "PlutusV1", "PlutusV2", "PlutusV3" };
    for (size_t i = 0; valid && i < 3; ++i)
    {
      cardano_json_object_t* model = NULL;
      if (cardano_json_object_get_ex(models, languages[i], 8, &model))
        valid = cardano_json_object_get_type(model) == CARDANO_JSON_OBJECT_TYPE_ARRAY;
    }
  }
  else if (strncmp(path, "accounts/", 9) == 0)
    valid = json_string(json, "withdrawable_amount", false);
  else if (strncmp(path, "scripts/datum/", 14) == 0 || strstr(path, "/cbor") != NULL)
    valid = json_string(json, "cbor", false);
  else if (strncmp(path, "assets/", 7) == 0)
  {
    valid = cardano_json_object_get_type(json) == CARDANO_JSON_OBJECT_TYPE_ARRAY;
    for (size_t i = 0; valid && i < cardano_json_object_array_get_length(json); ++i)
      valid = json_string(cardano_json_object_array_get_ex(json, i), "address", false);
  }
  else if (strcmp(path, "tx/submit") == 0)
    valid = cardano_json_object_get_type(json) == CARDANO_JSON_OBJECT_TYPE_STRING;
  else if (strncmp(path, "scripts/", 8) == 0 && strstr(path, "/json") != NULL)
  {
    cardano_json_object_t* script = NULL;
    valid                         = cardano_json_object_get_ex(json, "json", 4, &script) && json_string(script, "type", false);
  }
  else if (strncmp(path, "scripts/", 8) == 0)
    valid = json_string(json, "type", false);
  cardano_json_object_unref(&json);
  return valid;
}
