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

#ifndef COMETA_PROVIDER_PLUGIN_H
#define COMETA_PROVIDER_PLUGIN_H
#include <cardano/providers/provider.h>
#include <stdint.h>

/* PLUGIN ABI ****************************************************************/
/* ABI 1 uses cardano-c 2.0.0-rc.7 at the repository's pinned source revision.
 * Build against that same shared library. The loader owns the returned provider,
 * including a non-null partial result on failure. Config and credential buffers
 * are borrowed only during create; a plugin must copy anything it retains.
 * Bits 0..9 advertise parameters, address UTxOs, rewards, asset UTxOs, NFT,
 * input resolution, datum, confirmation, submission, evaluation respectively.
 * Native contexts must wipe retained credentials in their deallocator. No Lean
 * callbacks or background threads may outlive an operation or destruction. */
typedef uint32_t (*cometa_provider_abi_fn)(void);
typedef cardano_error_t (*cometa_provider_create_fn)(uint32_t network_magic, const uint8_t* config, size_t config_size, const uint8_t* credential, size_t credential_size, cardano_provider_t** provider, uint32_t* capabilities);
/* Export these names from a trusted local provider plugin. */
uint32_t        cometa_provider_abi(void);
cardano_error_t cometa_provider_create(uint32_t network_magic, const uint8_t* config, size_t config_size, const uint8_t* credential, size_t credential_size, cardano_provider_t** provider, uint32_t* capabilities);
#endif
