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

static cardano_error_t
resolve_unspent_outputs(cardano_provider_impl_t* impl, cardano_transaction_input_set_t* inputs, cardano_utxo_list_t** output)
{
  cardano_error_t code = cardano_utxo_list_new(output);
  if (code != CARDANO_SUCCESS)
    return code;
  for (size_t i = 0; i < cardano_transaction_input_set_get_length(inputs); ++i)
  {
    cardano_transaction_input_t*  input      = NULL;
    cardano_blake2b_hash_t*       hash       = NULL;
    cardano_buffer_t*             response   = NULL;
    cardano_json_object_t*        json       = NULL;
    cardano_utxo_list_t*          candidates = NULL;
    cardano_utxo_list_t*          unspent    = NULL;
    cardano_utxo_t*               candidate  = NULL;
    cardano_transaction_input_t*  reference  = NULL;
    cardano_transaction_output_t* value      = NULL;
    cardano_address_t*            address    = NULL;
    char*                         url        = NULL;
    char                          hex[65]    = { 0 };
#define RESOLVE(call)            \
  do                             \
  {                              \
    code = (call);               \
    if (code != CARDANO_SUCCESS) \
      goto resolve_cleanup;      \
  }                              \
  while (0)
    RESOLVE(cardano_transaction_input_set_get(inputs, i, &input));
    hash = cardano_transaction_input_get_id(input);
    RESOLVE(cardano_blake2b_hash_to_hex(hash, hex, sizeof(hex)));
    url             = cardano_blockfrost_build_transaction_utxos_url(impl, hex);
    uint64_t status = 0;
    RESOLVE(cardano_blockfrost_http_get(impl, url, cardano_utils_safe_strlen(url, 2048), &status, &response));
    if (status == 404)
      goto resolve_cleanup;
    if (status != 200)
    {
      code = CARDANO_ERROR_INVALID_HTTP_REQUEST;
      goto resolve_cleanup;
    }
    json                           = cardano_json_object_parse((const char*)cardano_buffer_get_data(response), (int32_t)cardano_buffer_get_size(response));
    cardano_json_object_t* outputs = NULL;
    if (json == NULL || !cardano_json_object_get_ex(json, "outputs", 7, &outputs))
    {
      code = CARDANO_ERROR_INVALID_JSON;
      goto resolve_cleanup;
    }
    size_t      length = 0;
    const char* text   = cardano_json_object_to_json_string(outputs, CARDANO_JSON_FORMAT_COMPACT, &length);
    if (text == NULL || length == 0)
    {
      code = CARDANO_ERROR_INVALID_JSON;
      goto resolve_cleanup;
    }
    RESOLVE(cardano_blockfrost_parse_tx_unspent_outputs(impl, text, length - 1, hex, 64, &candidates));
    for (size_t j = 0; j < cardano_utxo_list_get_length(candidates); ++j)
    {
      RESOLVE(cardano_utxo_list_get(candidates, j, &candidate));
      reference = cardano_utxo_get_input(candidate);
      if (reference != NULL && cardano_transaction_input_equals(input, reference))
      {
        value   = cardano_utxo_get_output(candidate);
        address = cardano_transaction_output_get_address(value);
        if (address == NULL)
        {
          code = CARDANO_ERROR_INVALID_JSON;
          goto resolve_cleanup;
        }
        RESOLVE(get_unspent_outputs(impl, address, &unspent));
        cardano_transaction_input_unref(&reference);
        reference = NULL;
        cardano_utxo_unref(&candidate);
        candidate = NULL;
        for (size_t k = 0; k < cardano_utxo_list_get_length(unspent); ++k)
        {
          RESOLVE(cardano_utxo_list_get(unspent, k, &candidate));
          reference    = cardano_utxo_get_input(candidate);
          bool matches = reference != NULL && cardano_transaction_input_equals(input, reference);
          if (matches)
            RESOLVE(cardano_utxo_list_add(*output, candidate));
          cardano_transaction_input_unref(&reference);
          reference = NULL;
          cardano_utxo_unref(&candidate);
          candidate = NULL;
          if (matches)
            break;
        }
        break;
      }
      cardano_transaction_input_unref(&reference);
      reference = NULL;
      cardano_utxo_unref(&candidate);
      candidate = NULL;
    }
  resolve_cleanup:
    free(url);
    cardano_address_unref(&address);
    cardano_transaction_output_unref(&value);
    cardano_transaction_input_unref(&reference);
    reference = NULL;
    cardano_utxo_unref(&candidate);
    candidate = NULL;
    cardano_utxo_list_unref(&unspent);
    cardano_utxo_list_unref(&candidates);
    cardano_json_object_unref(&json);
    cardano_buffer_unref(&response);
    cardano_blake2b_hash_unref(&hash);
    cardano_transaction_input_unref(&input);
    if (code != CARDANO_SUCCESS)
    {
      cardano_utxo_list_unref(output);
      return code;
    }
#undef RESOLVE
  }
  return CARDANO_SUCCESS;
}
