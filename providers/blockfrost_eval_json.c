/*
 * Copyright 2027 Biglup Labs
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

#include "blockfrost/parsers/blockfrost_parsers.h"
#include <cardano/cardano.h>

#include <limits.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

/* REQUEST ENCODING **********************************************************/

static void
property(cardano_json_writer_t* writer, const char* name)
{
  cardano_json_writer_write_property_name(writer, name, strlen(name));
}

/* Consume a populated native CBOR writer and return an owned hex string. */
static cardano_error_t
cbor_hex(cardano_cbor_writer_t* writer, char** text)
{
  if (writer == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  const size_t size = cardano_cbor_writer_get_hex_size(writer);
  if (size == 0 || size > 33554433)
    return CARDANO_ERROR_INVALID_ARGUMENT;
  *text = malloc(size);
  if (*text == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  const cardano_error_t code = cardano_cbor_writer_encode_hex(writer, *text, size);
  if (code != CARDANO_SUCCESS)
  {
    free(*text);
    *text = NULL;
  }
  return code;
}

static cardano_error_t
write_value(cardano_json_writer_t* writer, cardano_value_t* value)
{
  cardano_multi_asset_t*     assets   = NULL;
  cardano_policy_id_list_t*  policies = NULL;
  cardano_blake2b_hash_t*    policy   = NULL;
  cardano_asset_name_map_t*  names    = NULL;
  cardano_asset_name_list_t* keys     = NULL;
  cardano_asset_name_t*      name     = NULL;
  cardano_error_t            code     = CARDANO_SUCCESS;
  char                       hex[65];

  property(writer, "value");
  cardano_json_writer_write_start_object(writer);
  property(writer, "ada");
  cardano_json_writer_write_start_object(writer);
  property(writer, "lovelace");
  cardano_json_writer_write_uint(writer, cardano_value_get_coin(value));
  cardano_json_writer_write_end_object(writer);

  assets = cardano_value_get_multi_asset(value);
  if (assets == NULL)
    goto cleanup;
  code = cardano_multi_asset_get_keys(assets, &policies);
  if (code != CARDANO_SUCCESS)
    goto cleanup;

  for (size_t i = 0; i < cardano_policy_id_list_get_length(policies); ++i)
  {
    code = cardano_policy_id_list_get(policies, i, &policy);
    if (code != CARDANO_SUCCESS)
      goto cleanup;
    code = cardano_blake2b_hash_to_hex(policy, hex, sizeof(hex));
    if (code != CARDANO_SUCCESS)
      goto cleanup;
    property(writer, hex);
    cardano_json_writer_write_start_object(writer);

    code = cardano_multi_asset_get_assets(assets, policy, &names);
    if (code != CARDANO_SUCCESS)
      goto cleanup;
    code = cardano_asset_name_map_get_keys(names, &keys);
    if (code != CARDANO_SUCCESS)
      goto cleanup;
    for (size_t j = 0; j < cardano_asset_name_list_get_length(keys); ++j)
    {
      int64_t quantity = 0;
      code             = cardano_asset_name_list_get(keys, j, &name);
      if (code != CARDANO_SUCCESS)
        goto cleanup;
      code = cardano_asset_name_map_get(names, name, &quantity);
      if (code != CARDANO_SUCCESS)
        goto cleanup;
      if (quantity < 0)
      {
        code = CARDANO_ERROR_INVALID_ARGUMENT;
        goto cleanup;
      }
      property(writer, cardano_asset_name_get_hex(name));
      cardano_json_writer_write_uint(writer, (uint64_t)quantity);
      cardano_asset_name_unref(&name);
      name = NULL;
    }
    cardano_json_writer_write_end_object(writer);
    cardano_asset_name_list_unref(&keys);
    keys = NULL;
    cardano_asset_name_map_unref(&names);
    names = NULL;
    cardano_blake2b_hash_unref(&policy);
    policy = NULL;
  }

cleanup:
  cardano_asset_name_unref(&name);
  cardano_asset_name_list_unref(&keys);
  cardano_asset_name_map_unref(&names);
  cardano_blake2b_hash_unref(&policy);
  cardano_policy_id_list_unref(&policies);
  cardano_multi_asset_unref(&assets);
  if (code == CARDANO_SUCCESS)
    cardano_json_writer_write_end_object(writer);
  return code;
}

static cardano_error_t
write_datum(cardano_json_writer_t* writer, cardano_datum_t* datum)
{
  cardano_datum_type_t type = CARDANO_DATUM_TYPE_DATA_HASH;
  cardano_error_t      code = cardano_datum_get_type(datum, &type);
  if (code != CARDANO_SUCCESS)
    return code;
  if (type == CARDANO_DATUM_TYPE_DATA_HASH)
  {
    const char* hash = cardano_datum_get_data_hash_hex(datum);
    if (hash == NULL)
      return CARDANO_ERROR_INVALID_ARGUMENT;
    property(writer, "datumHash");
    cardano_json_writer_write_string(writer, hash, strlen(hash));
    return CARDANO_SUCCESS;
  }
  if (type != CARDANO_DATUM_TYPE_INLINE_DATA)
    return CARDANO_ERROR_INVALID_ARGUMENT;

  cardano_plutus_data_t* data    = cardano_datum_get_inline_data(datum);
  cardano_cbor_writer_t* encoded = cardano_cbor_writer_new();
  char*                  hex     = NULL;
  if (data == NULL || encoded == NULL)
    code = CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  else
    code = cardano_plutus_data_to_cbor(data, encoded);
  if (code == CARDANO_SUCCESS)
    code = cbor_hex(encoded, &hex);
  if (code == CARDANO_SUCCESS)
  {
    property(writer, "datum");
    cardano_json_writer_write_string(writer, hex, strlen(hex));
  }
  free(hex);
  cardano_cbor_writer_unref(&encoded);
  cardano_plutus_data_unref(&data);
  return code;
}

static cardano_error_t
write_script(cardano_json_writer_t* writer, cardano_script_t* script)
{
  cardano_script_language_t language = CARDANO_SCRIPT_LANGUAGE_NATIVE;
  cardano_error_t           code     = cardano_script_get_language(script, &language);
  if (code != CARDANO_SUCCESS)
    return code;
  const char* name = NULL;
  switch (language)
  {
    case CARDANO_SCRIPT_LANGUAGE_PLUTUS_V1:
      name = "plutus:v1";
      break;
    case CARDANO_SCRIPT_LANGUAGE_PLUTUS_V2:
      name = "plutus:v2";
      break;
    case CARDANO_SCRIPT_LANGUAGE_PLUTUS_V3:
      name = "plutus:v3";
      break;
    default:
      return CARDANO_ERROR_NOT_IMPLEMENTED;
  }

  cardano_cbor_writer_t* encoded = cardano_cbor_writer_new();
  char*                  hex     = NULL;
  if (encoded == NULL)
    code = CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  else
    code = cardano_script_to_cbor(script, encoded);
  if (code == CARDANO_SUCCESS)
    code = cbor_hex(encoded, &hex);
  if (code == CARDANO_SUCCESS)
  {
    property(writer, "script");
    cardano_json_writer_write_start_object(writer);
    property(writer, "language");
    cardano_json_writer_write_string(writer, name, strlen(name));
    property(writer, "cbor");
    cardano_json_writer_write_string(writer, hex, strlen(hex));
    cardano_json_writer_write_end_object(writer);
  }
  free(hex);
  cardano_cbor_writer_unref(&encoded);
  return code;
}

static cardano_error_t
write_utxo(cardano_json_writer_t* writer, cardano_utxo_t* utxo)
{
  cardano_transaction_input_t*  input   = cardano_utxo_get_input(utxo);
  cardano_transaction_output_t* output  = cardano_utxo_get_output(utxo);
  cardano_blake2b_hash_t*       hash    = NULL;
  cardano_address_t*            address = NULL;
  cardano_value_t*              value   = NULL;
  cardano_datum_t*              datum   = NULL;
  cardano_script_t*             script  = NULL;
  cardano_error_t               code    = CARDANO_ERROR_INVALID_ARGUMENT;
  char                          hex[65];
  if (input == NULL || output == NULL)
    goto cleanup;

  hash = cardano_transaction_input_get_id(input);
  if (hash == NULL)
    goto cleanup;
  code = cardano_blake2b_hash_to_hex(hash, hex, sizeof(hex));
  if (code != CARDANO_SUCCESS)
    goto cleanup;
  cardano_json_writer_write_start_array(writer);
  cardano_json_writer_write_start_object(writer);
  property(writer, "id");
  cardano_json_writer_write_string(writer, hex, strlen(hex));
  property(writer, "index");
  cardano_json_writer_write_uint(writer, cardano_transaction_input_get_index(input));
  cardano_json_writer_write_end_object(writer);

  cardano_json_writer_write_start_object(writer);
  address = cardano_transaction_output_get_address(output);
  value   = cardano_transaction_output_get_value(output);
  if (address == NULL || value == NULL || cardano_address_get_string(address) == NULL)
  {
    code = CARDANO_ERROR_INVALID_ARGUMENT;
    goto cleanup;
  }
  property(writer, "address");
  const char* display = cardano_address_get_string(address);
  cardano_json_writer_write_string(writer, display, strlen(display));
  code = write_value(writer, value);
  if (code != CARDANO_SUCCESS)
    goto cleanup;

  datum = cardano_transaction_output_get_datum(output);
  if (datum != NULL)
  {
    code = write_datum(writer, datum);
    if (code != CARDANO_SUCCESS)
      goto cleanup;
  }
  script = cardano_transaction_output_get_script_ref(output);
  if (script != NULL)
  {
    code = write_script(writer, script);
    if (code != CARDANO_SUCCESS)
      goto cleanup;
  }
  cardano_json_writer_write_end_object(writer);
  cardano_json_writer_write_end_array(writer);

cleanup:
  cardano_script_unref(&script);
  cardano_datum_unref(&datum);
  cardano_value_unref(&value);
  cardano_address_unref(&address);
  cardano_blake2b_hash_unref(&hash);
  cardano_transaction_output_unref(&output);
  cardano_transaction_input_unref(&input);
  return code;
}

cardano_error_t
cardano_evaluate_params_to_json(cardano_transaction_t* transaction, cardano_utxo_list_t* utxos, char** text, size_t* length)
{
  if (transaction == NULL || text == NULL || length == NULL)
    return CARDANO_ERROR_POINTER_IS_NULL;
  *text   = NULL;
  *length = 0;
  if (utxos != NULL && cardano_utxo_list_get_length(utxos) > 1024)
    return CARDANO_ERROR_INVALID_ARGUMENT;

  cardano_json_writer_t* writer  = cardano_json_writer_new(CARDANO_JSON_FORMAT_COMPACT);
  cardano_cbor_writer_t* encoded = cardano_cbor_writer_new();
  char*                  hex     = NULL;
  cardano_utxo_t*        utxo    = NULL;
  cardano_error_t        code    = CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  if (writer == NULL || encoded == NULL)
    goto cleanup;
  code = cardano_transaction_to_cbor(transaction, encoded);
  if (code != CARDANO_SUCCESS)
    goto cleanup;
  code = cbor_hex(encoded, &hex);
  if (code != CARDANO_SUCCESS)
    goto cleanup;

  cardano_json_writer_write_start_object(writer);
  property(writer, "cbor");
  cardano_json_writer_write_string(writer, hex, strlen(hex));
  property(writer, "additionalUtxoSet");
  cardano_json_writer_write_start_array(writer);
  if (utxos != NULL)
  {
    for (size_t i = 0; i < cardano_utxo_list_get_length(utxos); ++i)
    {
      code = cardano_utxo_list_get(utxos, i, &utxo);
      if (code != CARDANO_SUCCESS)
        goto cleanup;
      code = write_utxo(writer, utxo);
      cardano_utxo_unref(&utxo);
      utxo = NULL;
      if (code != CARDANO_SUCCESS)
        goto cleanup;
    }
  }
  cardano_json_writer_write_end_array(writer);
  cardano_json_writer_write_end_object(writer);

  const size_t size = cardano_json_writer_get_encoded_size(writer);
  if (size == 0 || size > 16777217)
  {
    code = CARDANO_ERROR_INVALID_ARGUMENT;
    goto cleanup;
  }
  *text = malloc(size);
  if (*text == NULL)
  {
    code = CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
    goto cleanup;
  }
  code = cardano_json_writer_encode(writer, *text, size);
  if (code == CARDANO_SUCCESS)
    *length = size - 1;
  else
  {
    free(*text);
    *text = NULL;
  }

cleanup:
  cardano_utxo_unref(&utxo);
  free(hex);
  cardano_cbor_writer_unref(&encoded);
  cardano_json_writer_unref(&writer);
  return code;
}

/* STRICT RESPONSE ASSOCIATION ************************************************/

static bool
pointer_from_text(const char* text, cardano_redeemer_tag_t* tag, uint64_t* index)
{
  const struct
  {
      const char*            name;
      cardano_redeemer_tag_t value;
  } names[] = {
    { "spend", CARDANO_REDEEMER_TAG_SPEND },
    { "mint", CARDANO_REDEEMER_TAG_MINT },
    { "certificate", CARDANO_REDEEMER_TAG_CERTIFYING },
    { "withdrawal", CARDANO_REDEEMER_TAG_REWARD },
    { "vote", CARDANO_REDEEMER_TAG_VOTING },
    { "propose", CARDANO_REDEEMER_TAG_PROPOSING }
  };

  const char* colon = strchr(text, ':');
  if (colon == NULL || colon[1] == 0)
    return false;
  bool found = false;
  for (size_t i = 0; i < sizeof(names) / sizeof(*names); ++i)
    if ((size_t)(colon - text) == strlen(names[i].name) && strncmp(text, names[i].name, colon - text) == 0)
    {
      *tag  = names[i].value;
      found = true;
      break;
    }
  if (!found)
    return false;
  uint64_t parsed = 0;
  for (const char* digit = colon + 1; *digit != 0; ++digit)
  {
    if (*digit < '0' || *digit > '9')
      return false;
    parsed = parsed * 10 + (uint64_t)(*digit - '0');
    if (parsed > UINT32_MAX)
      return false;
  }
  *index = parsed;
  return true;
}

cardano_error_t
cardano_blockfrost_parse_tx_eval_response(cardano_provider_impl_t* provider, const char* text, size_t length, cardano_redeemer_list_t* original, cardano_redeemer_list_t** result)
{
  (void)provider;
  if (text == NULL || original == NULL || result == NULL || length > 16777216)
    return CARDANO_ERROR_INVALID_ARGUMENT;
  *result                         = NULL;
  cardano_json_object_t* json     = cardano_json_object_parse(text, (int32_t)length);
  cardano_json_object_t* envelope = NULL;
  cardano_json_object_t* budgets  = NULL;
  cardano_redeemer_t*    redeemer = NULL;
  cardano_error_t        code     = CARDANO_ERROR_INVALID_JSON;
  bool*                  seen     = NULL;
  if (json == NULL || cardano_json_object_get_type(json) != CARDANO_JSON_OBJECT_TYPE_OBJECT)
    goto cleanup;

  if (!cardano_json_object_get_ex(json, "result", 6, &envelope) || cardano_json_object_get_type(envelope) != CARDANO_JSON_OBJECT_TYPE_OBJECT)
    goto cleanup;

  if (!cardano_json_object_get_ex(envelope, "EvaluationResult", 16, &budgets) || cardano_json_object_get_type(budgets) != CARDANO_JSON_OBJECT_TYPE_OBJECT)
    goto cleanup;

  const size_t count = cardano_redeemer_list_get_length(original);
  if (count > 1024 || cardano_json_object_get_property_count(budgets) != count)
    goto cleanup;
  seen = calloc(count == 0 ? 1 : count, sizeof(*seen));
  if (seen == NULL)
  {
    code = CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
    goto cleanup;
  }
  code = cardano_redeemer_list_clone(original, result);
  if (code != CARDANO_SUCCESS)
    goto cleanup;

  for (size_t i = 0; i < count; ++i)
  {
    size_t                 key_size = 0;
    const char*            key      = cardano_json_object_get_key_at(budgets, i, &key_size);
    cardano_json_object_t* item     = cardano_json_object_get_value_at_ex(budgets, i);
    cardano_json_object_t* memory   = NULL;
    cardano_json_object_t* steps    = NULL;
    cardano_redeemer_tag_t tag      = CARDANO_REDEEMER_TAG_SPEND;
    uint64_t               index = 0, mem = 0, cpu = 0;
    code = CARDANO_ERROR_INVALID_JSON;
    if (key == NULL || strlen(key) != key_size || !pointer_from_text(key, &tag, &index))
      goto cleanup;

    if (item == NULL || cardano_json_object_get_type(item) != CARDANO_JSON_OBJECT_TYPE_OBJECT || cardano_json_object_get_property_count(item) != 2)
      goto cleanup;

    if (!cardano_json_object_get_ex(item, "memory", 6, &memory) || !cardano_json_object_get_ex(item, "steps", 5, &steps))
      goto cleanup;

    if (cardano_json_object_get_uint(memory, &mem) != CARDANO_SUCCESS || cardano_json_object_get_uint(steps, &cpu) != CARDANO_SUCCESS)
      goto cleanup;

    size_t match = count;
    for (size_t j = 0; j < count; ++j)
    {
      code = cardano_redeemer_list_get(original, j, &redeemer);
      if (code != CARDANO_SUCCESS)
        goto cleanup;
      const bool equal = cardano_redeemer_get_tag(redeemer) == tag &&
        cardano_redeemer_get_index(redeemer) == index;
      cardano_redeemer_unref(&redeemer);
      redeemer = NULL;
      if (equal)
      {
        match = j;
        break;
      }
    }
    code = CARDANO_ERROR_INVALID_JSON;
    if (match == count || seen[match])
      goto cleanup;
    seen[match] = true;
    code        = cardano_redeemer_list_set_ex_units(*result, tag, index, mem, cpu);
    if (code != CARDANO_SUCCESS)
      goto cleanup;
  }
  code = CARDANO_SUCCESS;

cleanup:
  if (code != CARDANO_SUCCESS)
    cardano_redeemer_list_unref(result);
  cardano_redeemer_unref(&redeemer);
  free(seen);
  cardano_json_object_unref(&json);
  return code;
}
