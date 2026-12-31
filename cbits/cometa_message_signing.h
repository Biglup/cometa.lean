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

#ifndef COMETA_MESSAGE_SIGNING_H
#define COMETA_MESSAGE_SIGNING_H

/* SCOPED MESSAGE SIGNING ****************************************************/

#define MTRY(call)               \
  do                             \
  {                              \
    code = (call);               \
    if (code != CARDANO_SUCCESS) \
      goto cleanup;              \
  }                              \
  while (0)

/* The secret handle is borrowed and copied under its revocation lock. The
 * temporary key bytes are wiped on every exit. Only public outputs reach Lean. */
static cardano_error_t
message_private_key(b_lean_obj_arg handle, uint8_t extended, byte_t bytes[128], cardano_ed25519_private_key_t** key)
{
  size_t          size = 0;
  cardano_error_t code = secret_copy((lean_object*)handle, bytes, &size);
  if (code != CARDANO_SUCCESS)
    return code;

  if (extended != 0)
  {
    if (size != 64)
      return CARDANO_ERROR_INVALID_ARGUMENT;
    return cardano_ed25519_private_key_from_extended_bytes(bytes, size, key);
  }

  if (size != 32)
    return CARDANO_ERROR_INVALID_ARGUMENT;
  return cardano_ed25519_private_key_from_normal_bytes(bytes, size, key);
}

/* Sign exact bytes, including an empty message. The public key and signature
 * are independent copied buffers, suitable for native Ed25519 verification. */
LEAN_EXPORT lean_obj_res
cometa_lean_message_sign(b_lean_obj_arg handle, uint8_t extended, b_lean_obj_arg message)
{
  byte_t                         secret[128] = { 0 };
  cardano_ed25519_private_key_t* key         = NULL;
  cardano_ed25519_public_key_t*  public_key  = NULL;
  cardano_ed25519_signature_t*   signature   = NULL;
  cardano_error_t                code        = CARDANO_SUCCESS;
  lean_object*                   result      = NULL;

  if (lean_sarray_size(message) > 1048576)
    return native_error(CARDANO_ERROR_INVALID_ARGUMENT);

  MTRY(message_private_key(handle, extended, secret, &key));
  MTRY(cardano_ed25519_private_key_get_public_key(key, &public_key));
  MTRY(cardano_ed25519_private_key_sign(key, lean_sarray_cptr(message), lean_sarray_size(message), &signature));

  result = owned_pair(
    copy_bytes(cardano_ed25519_public_key_get_data(public_key), cardano_ed25519_public_key_get_bytes_size(public_key)),
    copy_bytes(cardano_ed25519_signature_get_data(signature), cardano_ed25519_signature_get_bytes_size(signature)));

cleanup:
  cardano_ed25519_signature_unref(&signature);
  cardano_ed25519_public_key_unref(&public_key);
  cardano_ed25519_private_key_unref(&key);
  secret_wipe(secret, sizeof(secret));
  return code == CARDANO_SUCCESS ? lean_io_result_mk_ok(result) : native_error(code);
}

/* CIP-8 address/key-hash binding. Hash mode rejects a binding that differs
 * from the signing key's native hash. Address mode leaves address authority to
 * the caller because a base address can contain multiple credentials. */
LEAN_EXPORT lean_obj_res
cometa_lean_cip8_sign(b_lean_obj_arg handle, uint8_t extended, b_lean_obj_arg message, uint8_t by_hash, b_lean_obj_arg binding)
{
  byte_t                         secret[128] = { 0 };
  cardano_ed25519_private_key_t* key         = NULL;
  cardano_ed25519_public_key_t*  public_key  = NULL;
  cardano_blake2b_hash_t*        key_hash    = NULL;
  cardano_address_t*             address     = NULL;
  cardano_buffer_t*              sign1       = NULL;
  cardano_buffer_t*              cose_key    = NULL;
  cardano_error_t                code        = CARDANO_SUCCESS;
  lean_object*                   result      = NULL;

  if (lean_sarray_size(message) == 0 || lean_sarray_size(message) > 1048576 || lean_sarray_size(binding) > 256)
    return native_error(CARDANO_ERROR_INVALID_ARGUMENT);

  MTRY(message_private_key(handle, extended, secret, &key));

  if (by_hash != 0)
  {
    MTRY(cardano_ed25519_private_key_get_public_key(key, &public_key));
    MTRY(cardano_ed25519_public_key_to_hash(public_key, &key_hash));
    if (lean_sarray_size(binding) != cardano_blake2b_hash_get_bytes_size(key_hash) || memcmp(lean_sarray_cptr(binding), cardano_blake2b_hash_get_data(key_hash), lean_sarray_size(binding)) != 0)
    {
      code = CARDANO_ERROR_INVALID_ARGUMENT;
      goto cleanup;
    }
    MTRY(cardano_cip8_sign_ex(lean_sarray_cptr(message), lean_sarray_size(message), key_hash, key, &sign1, &cose_key));
  }
  else
  {
    MTRY(cardano_address_from_bytes(lean_sarray_cptr(binding), lean_sarray_size(binding), &address));
    if (cardano_address_get_bytes_size(address) != lean_sarray_size(binding) || memcmp(cardano_address_get_bytes(address), lean_sarray_cptr(binding), lean_sarray_size(binding)) != 0)
    {
      code = CARDANO_ERROR_INVALID_ARGUMENT;
      goto cleanup;
    }
    MTRY(cardano_cip8_sign(lean_sarray_cptr(message), lean_sarray_size(message), address, key, &sign1, &cose_key));
  }

  result = owned_pair(copy_bytes(cardano_buffer_get_data(sign1), cardano_buffer_get_size(sign1)), copy_bytes(cardano_buffer_get_data(cose_key), cardano_buffer_get_size(cose_key)));

cleanup:
  cardano_buffer_unref(&cose_key);
  cardano_buffer_unref(&sign1);
  cardano_address_unref(&address);
  cardano_blake2b_hash_unref(&key_hash);
  cardano_ed25519_public_key_unref(&public_key);
  cardano_ed25519_private_key_unref(&key);
  secret_wipe(secret, sizeof(secret));
  return code == CARDANO_SUCCESS ? lean_io_result_mk_ok(result) : native_error(code);
}

#undef MTRY

#endif
