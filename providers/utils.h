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

#ifndef COMETA_BLOCKFROST_UTILS_H
#define COMETA_BLOCKFROST_UTILS_H
#include <cardano/cardano.h>
#include <stddef.h>
#include <stdint.h>
#define console_debug(...) ((void)0)
void     cardano_utils_safe_memcpy(void*, size_t, const void*, size_t);
size_t   cardano_utils_safe_strlen(const char*, size_t);
void     cardano_utils_set_error_message(cardano_provider_impl_t*, const char*);
uint64_t cardano_utils_get_time(void);
uint64_t cometa_blockfrost_milliseconds(void);
uint64_t cardano_utils_get_elapsed_time_since(uint64_t);
void     cardano_utils_sleep(uint64_t);
void     cometa_blockfrost_initialize(void*);
void     cometa_blockfrost_destroy(void*);
#endif
