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
await_transaction_confirmation(cardano_provider_impl_t* impl, cardano_blake2b_hash_t* id, uint64_t timeout, bool* confirmed)
{
  *confirmed = false;
  if (timeout == 0)
    return CARDANO_SUCCESS;
  if (timeout > 300000)
    return CARDANO_ERROR_INVALID_ARGUMENT;
  char            hex[65] = { 0 };
  cardano_error_t result  = cardano_blake2b_hash_to_hex(id, hex, sizeof(hex));
  if (result != CARDANO_SUCCESS)
    return result;
  char path[80];
  snprintf(path, sizeof(path), "txs/%s", hex);
  blockfrost_context_t* context = (blockfrost_context_t*)impl->context;
  char*                 url     = cardano_blockfrost_get_endpoint_url(context->network, path);
  if (url == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  uint64_t start       = cometa_blockfrost_milliseconds();
  context->deadline_ms = start + timeout;
  while (cometa_blockfrost_milliseconds() < context->deadline_ms)
  {
    cardano_buffer_t* response = NULL;
    uint64_t          status   = 0;
    result                     = cardano_blockfrost_http_get(impl, url, strlen(url), &status, &response);
    cardano_buffer_unref(&response);
    if (cometa_blockfrost_milliseconds() >= context->deadline_ms)
    {
      result = CARDANO_SUCCESS;
      break;
    }
    if (result != CARDANO_SUCCESS)
      break;
    if (status == 200)
    {
      *confirmed = true;
      break;
    }
    if (status != 404)
    {
      result = CARDANO_ERROR_INVALID_HTTP_REQUEST;
      break;
    }
    uint64_t now = cometa_blockfrost_milliseconds();
    if (now >= context->deadline_ms)
      break;
    uint64_t remaining = context->deadline_ms - now;
    cardano_utils_sleep(remaining < 200 ? remaining : 200);
  }
  context->deadline_ms = 0;
  free(url);
  return result;
}
