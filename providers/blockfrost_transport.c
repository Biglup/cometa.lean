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

/* Built with the pinned upstream provider/parsers by build-blockfrost.py. */
#define _POSIX_C_SOURCE 200809L
#include "blockfrost/common/blockfrost_common.h"
#include "blockfrost/common/blockfrost_url_builders.h"
#include "cometa_provider_plugin.h"
#include "utils.h"
#include <curl/curl.h>
#include <errno.h>
#include <limits.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

#include "blockfrost_validate.inc"

/* BOUNDED TRANSPORT *********************************************************/
typedef struct
{
    uint64_t timeout;
    uint64_t requests;
    uint64_t response;
    char     endpoint[512];
} cometa_blockfrost_config;

static _Thread_local const cometa_blockfrost_config* active_config;

static void
wipe(void* memory, size_t size)
{
  volatile unsigned char* bytes = memory;
  while (size-- != 0)
    *bytes++ = 0;
}

uint64_t
cometa_blockfrost_milliseconds(void)
{
  struct timespec time;
  if (clock_gettime(CLOCK_MONOTONIC, &time) != 0)
    return 0;
  return (uint64_t)time.tv_sec * 1000 + (uint64_t)time.tv_nsec / 1000000;
}

void
cardano_utils_safe_memcpy(void* dest, size_t capacity, const void* source, size_t size)
{
  if (dest != NULL && source != NULL)
    memcpy(dest, source, size < capacity ? size : capacity);
}

size_t
cardano_utils_safe_strlen(const char* text, size_t maximum)
{
  return text == NULL ? 0 : strnlen(text, maximum);
}

void
cardano_utils_set_error_message(cardano_provider_impl_t* impl, const char* text)
{
  (void)text;
  snprintf(impl->error_message, sizeof(impl->error_message), "Blockfrost operation failed");
}

uint64_t
cardano_utils_get_time(void)
{
  return cometa_blockfrost_milliseconds() / 1000;
}

uint64_t
cardano_utils_get_elapsed_time_since(uint64_t start)
{
  uint64_t now = cardano_utils_get_time();
  return now >= start ? now - start : 0;
}

void
cardano_utils_sleep(uint64_t duration)
{
  struct timespec delay = { (time_t)(duration / 1000), (long)(duration % 1000) * 1000000 };
  while (nanosleep(&delay, &delay) != 0 && errno == EINTR)
  {
  }
}

void
cometa_blockfrost_initialize(void* data)
{
  blockfrost_context_t* context = data;
  context->request_timeout_ms   = active_config->timeout;
  context->requests_left        = active_config->requests;
  context->response_limit       = active_config->response;
  context->deadline_ms          = 0;
  memcpy(context->endpoint, active_config->endpoint, sizeof(context->endpoint));
}

void
cometa_blockfrost_destroy(void* data)
{
  wipe(data, sizeof(blockfrost_context_t));
  free(data);
}

void
cardano_blockfrost_parse_error(cardano_provider_impl_t* impl, cardano_buffer_t* buffer)
{
  (void)buffer;
  cardano_utils_set_error_message(impl, "HTTP failure");
}

typedef struct
{
    cardano_buffer_t* buffer;
    size_t            maximum;
} response_sink;

static size_t
receive(void* bytes, size_t size, size_t count, void* pointer)
{
  response_sink* sink = pointer;
  if (size != 0 && count > SIZE_MAX / size)
    return 0;
  size_t length = size * count, used = cardano_buffer_get_size(sink->buffer);
  if (used > sink->maximum || length > sink->maximum - used)
    return 0;
  return cardano_buffer_write(sink->buffer, bytes, length) == CARDANO_SUCCESS ? length : 0;
}

static cardano_error_t
http(cardano_provider_impl_t* impl, const char* url, const byte_t* body, size_t size, bool post, cardano_blockfrost_content_type_t content, uint64_t* status, cardano_buffer_t** response)
{
  blockfrost_context_t* context = (blockfrost_context_t*)impl->context;
  *status                       = 0;
  *response                     = NULL;
  if (url == NULL || context->requests_left == 0 || size > 16777216)
    return CARDANO_ERROR_INVALID_HTTP_REQUEST;
  --context->requests_left;
  uint64_t timeout = context->request_timeout_ms;
  if (context->deadline_ms != 0)
  {
    uint64_t now = cometa_blockfrost_milliseconds();
    if (now >= context->deadline_ms)
      return CARDANO_ERROR_INVALID_HTTP_REQUEST;
    if (timeout > context->deadline_ms - now)
      timeout = context->deadline_ms - now;
  }
  const char* base = cardano_blockfrost_get_network_base_url(context->network);
  if (base == NULL || strncmp(url, base, strlen(base)) != 0)
    return CARDANO_ERROR_INVALID_ARGUMENT;
  char        endpoint[2048];
  const char* selected = context->endpoint[0] == 0 ? base : context->endpoint;
  int         written  = snprintf(endpoint, sizeof(endpoint), "%s%s", selected, url + strlen(base));
  if (written < 0 || (size_t)written >= sizeof(endpoint))
    return CARDANO_ERROR_INVALID_ARGUMENT;
  CURL* curl = curl_easy_init();
  if (curl == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  struct curl_slist* headers = NULL;
  char               credential[80];
  snprintf(credential, sizeof(credential), "project_id: %.*s", (int)context->project_id_size, context->project_id);
  headers = curl_slist_append(NULL, credential);
  wipe(credential, sizeof(credential));
  if (headers == NULL)
  {
    curl_easy_cleanup(curl);
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  }
  struct curl_slist* appended = curl_slist_append(headers, content == CARDANO_BLOCKFROST_CONTENT_TYPE_CBOR ? "Content-Type: application/cbor" : "Content-Type: application/json");
  cardano_error_t    result   = CARDANO_ERROR_INVALID_HTTP_REQUEST;
  response_sink      sink     = { cardano_buffer_new(1024), (size_t)context->response_limit };
  if (appended == NULL || sink.buffer == NULL)
  {
    result = CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
    goto cleanup;
  }
  headers = appended;
#define OPTION(option, value)                              \
  do                                                       \
  {                                                        \
    if (curl_easy_setopt(curl, option, value) != CURLE_OK) \
      goto cleanup;                                        \
  }                                                        \
  while (0)
  OPTION(CURLOPT_URL, endpoint);
  OPTION(CURLOPT_HTTPHEADER, headers);
  OPTION(CURLOPT_FOLLOWLOCATION, 0L);
  OPTION(CURLOPT_SSL_VERIFYPEER, 1L);
  OPTION(CURLOPT_SSL_VERIFYHOST, 2L);
  OPTION(CURLOPT_NOSIGNAL, 1L);
  OPTION(CURLOPT_TIMEOUT_MS, (long)timeout);
  OPTION(CURLOPT_CONNECTTIMEOUT_MS, (long)timeout);
  OPTION(CURLOPT_WRITEFUNCTION, receive);
  OPTION(CURLOPT_WRITEDATA, &sink);
  if (post)
  {
    OPTION(CURLOPT_POST, 1L);
    OPTION(CURLOPT_POSTFIELDS, body);
    OPTION(CURLOPT_POSTFIELDSIZE_LARGE, (curl_off_t)size);
  }
  if (curl_easy_perform(curl) != CURLE_OK)
    goto cleanup;
  long response_code = 0;
  if (curl_easy_getinfo(curl, CURLINFO_RESPONSE_CODE, &response_code) != CURLE_OK)
    goto cleanup;
  *status = (uint64_t)response_code;
  if (response_code == 200 && !valid_response(url + strlen(base), sink.buffer))
  {
    result = CARDANO_ERROR_INVALID_JSON;
    goto cleanup;
  }
  *response   = sink.buffer;
  sink.buffer = NULL;
  result      = CARDANO_SUCCESS;
cleanup:
  cardano_buffer_unref(&sink.buffer);
  curl_easy_cleanup(curl);
  for (struct curl_slist* item = headers; item != NULL; item = item->next)
    wipe(item->data, strlen(item->data));
  curl_slist_free_all(headers);
  return result;
#undef OPTION
}

cardano_error_t
cardano_blockfrost_http_get(cardano_provider_impl_t* impl, const char* url, size_t length, uint64_t* status, cardano_buffer_t** response)
{
  (void)length;
  return http(impl, url, NULL, 0, false, CARDANO_BLOCKFROST_CONTENT_TYPE_JSON, status, response);
}

cardano_error_t
cardano_blockfrost_http_post(cardano_provider_impl_t* impl, const char* url, size_t length, const byte_t* body, size_t size, cardano_blockfrost_content_type_t content, uint64_t* status, cardano_buffer_t** response)
{
  (void)length;
  return http(impl, url, body, size, true, content, status, response);
}

static pthread_once_t curl_once        = PTHREAD_ONCE_INIT;
static bool           curl_initialized = false;

static void
initialize_curl(void)
{
  curl_initialized = curl_global_init(CURL_GLOBAL_DEFAULT) == CURLE_OK;
}

__attribute__((destructor)) static void
cleanup_curl(void)
{
  if (curl_initialized)
    curl_global_cleanup();
}

/* FACTORY CONFIGURATION *****************************************************/
extern cardano_error_t create_blockfrost_provider(cardano_network_magic_t, const char*, size_t, cardano_provider_t**);

uint32_t
cometa_provider_abi(void)
{
  return 1;
}

cardano_error_t
cometa_provider_create(uint32_t magic, const uint8_t* config, size_t config_size, const uint8_t* credential, size_t credential_size, cardano_provider_t** provider, uint32_t* capabilities)
{
  if (config_size > 600 || credential_size == 0 || credential_size >= 64 || cardano_blockfrost_get_network_base_url((cardano_network_magic_t)magic) == NULL)
    return CARDANO_ERROR_INVALID_ARGUMENT;
  for (size_t i = 0; i < credential_size; ++i)
    if (!((credential[i] >= 'a' && credential[i] <= 'z') || (credential[i] >= 'A' && credential[i] <= 'Z') ||
          (credential[i] >= '0' && credential[i] <= '9')))
      return CARDANO_ERROR_INVALID_ARGUMENT;
  char text[601] = { 0 };
  memcpy(text, config, config_size);
  if (strlen(text) != config_size)
    return CARDANO_ERROR_INVALID_ARGUMENT;
  char*    cursor = text;
  uint64_t numbers[3];
  for (size_t i = 0; i < 3; ++i)
  {
    if (*cursor < '0' || *cursor > '9')
      return CARDANO_ERROR_INVALID_ARGUMENT;
    errno                    = 0;
    char*              end   = NULL;
    unsigned long long value = strtoull(cursor, &end, 10);
    if (errno != 0 || *end != ':')
      return CARDANO_ERROR_INVALID_ARGUMENT;
    numbers[i] = (uint64_t)value;
    cursor     = end + 1;
  }
  if (numbers[0] == 0 || numbers[0] > 300000 || numbers[1] == 0 || numbers[1] > 8192 || numbers[2] == 0 || numbers[2] > 16777216 || strlen(cursor) >= 512)
    return CARDANO_ERROR_INVALID_ARGUMENT;
  if (*cursor != 0)
  {
    bool secure = strncmp(cursor, "https://", 8) == 0;
    bool local  = strncmp(cursor, "http://127.0.0.1:", 17) == 0 || strncmp(cursor, "http://localhost:", 17) == 0;
    if ((!secure && !local) || cursor[strlen(cursor) - 1] != '/' || strchr(cursor, '@') || strchr(cursor, '?') || strchr(cursor, '#'))
      return CARDANO_ERROR_INVALID_ARGUMENT;
    for (const char* item = cursor; *item; ++item)
      if ((unsigned char)*item <= 32 || (unsigned char)*item >= 127)
        return CARDANO_ERROR_INVALID_ARGUMENT;
  }
  cometa_blockfrost_config settings = { numbers[0], numbers[1], numbers[2], { 0 } };
  memcpy(settings.endpoint, cursor, strlen(cursor));
  if (pthread_once(&curl_once, initialize_curl) != 0 || !curl_initialized)
    return CARDANO_ERROR_GENERIC;
  const cometa_blockfrost_config* previous = active_config;
  active_config                            = &settings;
  cardano_error_t result                   = create_blockfrost_provider((cardano_network_magic_t)magic, (const char*)credential, credential_size, provider);
  active_config                            = previous;
  *capabilities                            = 1023;
  return result;
}
