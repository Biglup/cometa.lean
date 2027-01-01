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

/* All borrowed inputs stay alive through encoding and response matching. The
 * provider owns the returned list only on success; every other path releases it. */
static cardano_error_t
evaluate_transaction(cardano_provider_impl_t* impl, cardano_transaction_t* tx, cardano_utxo_list_t* inputs, cardano_redeemer_list_t** result)
{
  cardano_witness_set_t*   witnesses = NULL;
  cardano_redeemer_list_t* original  = NULL;
  cardano_buffer_t*        response  = NULL;
  char*                    request   = NULL;
  char*                    url       = NULL;
  size_t                   size      = 0;
  uint64_t                 status    = 0;
  cardano_error_t          code      = CARDANO_ERROR_INVALID_ARGUMENT;

  if (impl == NULL || tx == NULL || result == NULL)
    return CARDANO_ERROR_POINTER_IS_NULL;
  *result = NULL;

  witnesses = cardano_transaction_get_witness_set(tx);
  if (witnesses == NULL)
    goto cleanup;
  original = cardano_witness_set_get_redeemers(witnesses);
  if (original == NULL)
  {
    code = cardano_redeemer_list_new(&original);
    if (code != CARDANO_SUCCESS)
      goto cleanup;
  }

  code = cardano_evaluate_params_to_json(tx, inputs, &request, &size);
  if (code != CARDANO_SUCCESS)
    goto cleanup;
  url = cardano_blockfrost_get_endpoint_url(((blockfrost_context_t*)impl->context)->network, "/utils/txs/evaluate/utxos");
  if (url == NULL)
  {
    code = CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
    goto cleanup;
  }

  code = cardano_blockfrost_http_post(impl, url, strlen(url), (const byte_t*)request, size, CARDANO_BLOCKFROST_CONTENT_TYPE_JSON, &status, &response);
  if (code != CARDANO_SUCCESS)
    goto cleanup;
  if (status != 200)
  {
    code = CARDANO_ERROR_INVALID_HTTP_REQUEST;
    goto cleanup;
  }
  code = cardano_blockfrost_parse_tx_eval_response(impl, (const char*)cardano_buffer_get_data(response), cardano_buffer_get_size(response), original, result);

cleanup:
  if (code != CARDANO_SUCCESS)
    cardano_redeemer_list_unref(result);
  free(url);
  free(request);
  cardano_buffer_unref(&response);
  cardano_redeemer_list_unref(&original);
  cardano_witness_set_unref(&witnesses);
  return code;
}
