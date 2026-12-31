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

#ifndef COMETA_POOL_H
#define COMETA_POOL_H

/* CODECS *******************************************************************/
/* Borrowed Lean input remains live for this call. All native references,
 * including partially populated error outputs, are released by the caller. */
static cardano_error_t check_relay_reader(cardano_cbor_reader_t* reader);
static cardano_error_t check_relays_reader(cardano_cbor_reader_t* reader);
static cardano_error_t check_pool_metadata_reader(cardano_cbor_reader_t* reader);
static cardano_error_t check_pool_params_reader(cardano_cbor_reader_t* reader);

static cardano_error_t
parse_unit_interval(lean_object* bytes, cardano_unit_interval_t** result)
{
  cardano_cbor_reader_t* reader = cardano_cbor_reader_new(lean_sarray_cptr(bytes), lean_sarray_size(bytes));
  if (reader == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_error_t code = CARDANO_SUCCESS;
  if (code == CARDANO_SUCCESS)
    code = cardano_unit_interval_from_cbor(reader, result);
  if (code == CARDANO_SUCCESS)
    code = require_end(reader);
  cardano_cbor_reader_unref(&reader);
  return code;
}

static cardano_error_t
serialize_unit_interval(cardano_unit_interval_t* value, lean_object** result)
{
  cardano_cbor_writer_t* writer = cardano_cbor_writer_new();
  if (writer == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_error_t code = cardano_unit_interval_to_cbor(value, writer);
  if (code == CARDANO_SUCCESS)
    code = component_writer_bytes(writer, result);
  cardano_cbor_writer_unref(&writer);
  return code;
}

static cardano_error_t
parse_relay(lean_object* bytes, cardano_relay_t** result)
{
  cardano_cbor_reader_t* reader = cardano_cbor_reader_new(lean_sarray_cptr(bytes), lean_sarray_size(bytes));
  if (reader == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_error_t        code  = CARDANO_SUCCESS;
  cardano_cbor_reader_t* clone = NULL;
  code                         = cardano_cbor_reader_clone(reader, &clone);
  if (code == CARDANO_SUCCESS)
    code = check_relay_reader(clone);
  cardano_cbor_reader_unref(&clone);
  if (code == CARDANO_SUCCESS)
    code = cardano_relay_from_cbor(reader, result);
  if (code == CARDANO_SUCCESS)
    code = require_end(reader);
  cardano_cbor_reader_unref(&reader);
  return code;
}

static cardano_error_t
serialize_relay(cardano_relay_t* value, lean_object** result)
{
  cardano_cbor_writer_t* writer = cardano_cbor_writer_new();
  if (writer == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_error_t code = cardano_relay_to_cbor(value, writer);
  if (code == CARDANO_SUCCESS)
    code = component_writer_bytes(writer, result);
  cardano_cbor_writer_unref(&writer);
  return code;
}

static cardano_error_t
parse_pool_metadata(lean_object* bytes, cardano_pool_metadata_t** result)
{
  cardano_cbor_reader_t* reader = cardano_cbor_reader_new(lean_sarray_cptr(bytes), lean_sarray_size(bytes));
  if (reader == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_error_t        code  = CARDANO_SUCCESS;
  cardano_cbor_reader_t* clone = NULL;
  code                         = cardano_cbor_reader_clone(reader, &clone);
  if (code == CARDANO_SUCCESS)
    code = check_pool_metadata_reader(clone);
  cardano_cbor_reader_unref(&clone);
  if (code == CARDANO_SUCCESS)
    code = cardano_pool_metadata_from_cbor(reader, result);
  if (code == CARDANO_SUCCESS)
    code = require_end(reader);
  cardano_cbor_reader_unref(&reader);
  return code;
}

static cardano_error_t
serialize_pool_metadata(cardano_pool_metadata_t* value, lean_object** result)
{
  cardano_cbor_writer_t* writer = cardano_cbor_writer_new();
  if (writer == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_error_t code = cardano_pool_metadata_to_cbor(value, writer);
  if (code == CARDANO_SUCCESS)
    code = component_writer_bytes(writer, result);
  cardano_cbor_writer_unref(&writer);
  return code;
}

static cardano_error_t
parse_bls_key(lean_object* bytes, cardano_bls_key_t** result)
{
  cardano_cbor_reader_t* reader = cardano_cbor_reader_new(lean_sarray_cptr(bytes), lean_sarray_size(bytes));
  if (reader == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_error_t code = CARDANO_SUCCESS;
  if (code == CARDANO_SUCCESS)
    code = cardano_bls_key_from_cbor(reader, result);
  if (code == CARDANO_SUCCESS)
    code = require_end(reader);
  cardano_cbor_reader_unref(&reader);
  return code;
}

static cardano_error_t
serialize_bls_key(cardano_bls_key_t* value, lean_object** result)
{
  cardano_cbor_writer_t* writer = cardano_cbor_writer_new();
  if (writer == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_error_t code = cardano_bls_key_to_cbor(value, writer);
  if (code == CARDANO_SUCCESS)
    code = component_writer_bytes(writer, result);
  cardano_cbor_writer_unref(&writer);
  return code;
}

static cardano_error_t
parse_pool_owners(lean_object* bytes, cardano_pool_owners_t** result)
{
  cardano_cbor_reader_t* reader = cardano_cbor_reader_new(lean_sarray_cptr(bytes), lean_sarray_size(bytes));
  if (reader == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_error_t code = CARDANO_SUCCESS;
  if (code == CARDANO_SUCCESS)
    code = cardano_pool_owners_from_cbor(reader, result);
  if (code == CARDANO_SUCCESS)
    code = require_end(reader);
  cardano_cbor_reader_unref(&reader);
  return code;
}

static cardano_error_t
serialize_pool_owners(cardano_pool_owners_t* value, lean_object** result)
{
  cardano_cbor_writer_t* writer = cardano_cbor_writer_new();
  if (writer == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_error_t code = cardano_pool_owners_to_cbor(value, writer);
  if (code == CARDANO_SUCCESS)
    code = component_writer_bytes(writer, result);
  cardano_cbor_writer_unref(&writer);
  return code;
}

static cardano_error_t
parse_relays(lean_object* bytes, cardano_relays_t** result)
{
  cardano_cbor_reader_t* reader = cardano_cbor_reader_new(lean_sarray_cptr(bytes), lean_sarray_size(bytes));
  if (reader == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_error_t        code  = CARDANO_SUCCESS;
  cardano_cbor_reader_t* clone = NULL;
  code                         = cardano_cbor_reader_clone(reader, &clone);
  if (code == CARDANO_SUCCESS)
    code = check_relays_reader(clone);
  cardano_cbor_reader_unref(&clone);
  if (code == CARDANO_SUCCESS)
    code = cardano_relays_from_cbor(reader, result);
  if (code == CARDANO_SUCCESS)
    code = require_end(reader);
  cardano_cbor_reader_unref(&reader);
  return code;
}

static cardano_error_t
serialize_relays(cardano_relays_t* value, lean_object** result)
{
  cardano_cbor_writer_t* writer = cardano_cbor_writer_new();
  if (writer == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_error_t code = cardano_relays_to_cbor(value, writer);
  if (code == CARDANO_SUCCESS)
    code = component_writer_bytes(writer, result);
  cardano_cbor_writer_unref(&writer);
  return code;
}

static cardano_error_t
parse_pool_params(lean_object* bytes, cardano_pool_params_t** result)
{
  cardano_cbor_reader_t* reader = cardano_cbor_reader_new(lean_sarray_cptr(bytes), lean_sarray_size(bytes));
  if (reader == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_error_t        code  = CARDANO_SUCCESS;
  cardano_cbor_reader_t* clone = NULL;
  code                         = cardano_cbor_reader_clone(reader, &clone);
  if (code == CARDANO_SUCCESS)
    code = check_pool_params_reader(clone);
  cardano_cbor_reader_unref(&clone);
  if (code == CARDANO_SUCCESS)
    code = cardano_pool_params_from_cbor(reader, result);
  if (code == CARDANO_SUCCESS)
    code = require_end(reader);
  cardano_cbor_reader_unref(&reader);
  return code;
}

static cardano_error_t
serialize_pool_params(cardano_pool_params_t* value, lean_object** result)
{
  cardano_cbor_writer_t* writer = cardano_cbor_writer_new();
  if (writer == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_error_t code = cardano_pool_params_to_cbor(value, writer);
  if (code == CARDANO_SUCCESS)
    code = component_writer_bytes(writer, result);
  cardano_cbor_writer_unref(&writer);
  return code;
}

static cardano_error_t
parse_mir_cert(lean_object* bytes, cardano_mir_cert_t** result)
{
  cardano_cbor_reader_t* reader = cardano_cbor_reader_new(lean_sarray_cptr(bytes), lean_sarray_size(bytes));
  if (reader == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_error_t code = CARDANO_SUCCESS;
  if (code == CARDANO_SUCCESS)
    code = cardano_mir_cert_from_cbor(reader, result);
  if (code == CARDANO_SUCCESS)
    code = require_end(reader);
  cardano_cbor_reader_unref(&reader);
  return code;
}

static cardano_error_t
serialize_mir_cert(cardano_mir_cert_t* value, lean_object** result)
{
  cardano_cbor_writer_t* writer = cardano_cbor_writer_new();
  if (writer == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_error_t code = cardano_mir_cert_to_cbor(value, writer);
  if (code == CARDANO_SUCCESS)
    code = component_writer_bytes(writer, result);
  cardano_cbor_writer_unref(&writer);
  return code;
}

/* SMALL COMPONENTS *********************************************************/
static cardano_error_t
build_unit_interval(lean_object* fields, cardano_unit_interval_t** result)
{
  return cardano_unit_interval_new(FIELD_KIND(fields), FIELD_NUMBER(fields), result);
}

static cardano_error_t
read_unit_interval(cardano_unit_interval_t* value, lean_object** result)
{
  *result = component_leaf(cardano_unit_interval_get_numerator(value), cardano_unit_interval_get_denominator(value), copy_bytes(NULL, 0));
  return CARDANO_SUCCESS;
}

static cardano_error_t
build_bls_key(lean_object* fields, cardano_bls_key_t** result)
{
  lean_object* key   = FIELD_BYTES(fields);
  lean_object* proof = FIELD_EXTRA(fields);
  return cardano_bls_key_new(lean_sarray_cptr(key), lean_sarray_size(key), lean_sarray_cptr(proof), lean_sarray_size(proof), result);
}

static cardano_error_t
read_bls_key(cardano_bls_key_t* value, lean_object** result)
{
  *result = component_node(0, 0, copy_bytes(cardano_bls_key_get_public_key_bytes(value), cardano_bls_key_get_public_key_size(value)), copy_bytes(cardano_bls_key_get_possession_proof_bytes(value), cardano_bls_key_get_possession_proof_size(value)), lean_mk_string(""), lean_box(0));
  return CARDANO_SUCCESS;
}

static cardano_error_t
build_pool_metadata(lean_object* fields, cardano_pool_metadata_t** result)
{
  cardano_blake2b_hash_t* hash  = NULL;
  lean_object*            bytes = FIELD_BYTES(fields);
  lean_object*            url   = FIELD_EXTRA(fields);
  cardano_error_t         code  = cardano_blake2b_hash_from_bytes(lean_sarray_cptr(bytes), lean_sarray_size(bytes), &hash);
  if (code == CARDANO_SUCCESS)
    code = cardano_pool_metadata_new((const char*)lean_sarray_cptr(url), lean_sarray_size(url), hash, result);
  cardano_blake2b_hash_unref(&hash);
  return code;
}

static cardano_error_t
read_pool_metadata(cardano_pool_metadata_t* value, lean_object** result)
{
  cardano_blake2b_hash_t* hash = NULL;
  cardano_error_t         code;
  TRY(cardano_pool_metadata_get_hash(value, &hash));
  size_t size = cardano_pool_metadata_get_url_size(value);
  if (hash == NULL)
  {
    code = CARDANO_ERROR_INVALID_ARGUMENT;
    goto cleanup;
  }
  *result = component_node(0, 0, copy_bytes(cardano_blake2b_hash_get_data(hash), cardano_blake2b_hash_get_bytes_size(hash)), copy_bytes((const byte_t*)cardano_pool_metadata_get_url(value), size), lean_mk_string(""), lean_box(0));
cleanup:
  cardano_blake2b_hash_unref(&hash);
  return code;
}

/* RELAYS *******************************************************************/
/* Transport: kind is relay type; number is port+1, or zero for absence.
 * Address relays use bytes/extra for IPv4/IPv6. DNS relays use bytes for UTF-8. */
static cardano_error_t
build_relay(lean_object* fields, cardano_relay_t** result)
{
  cardano_ipv4_t*                   ipv4    = NULL;
  cardano_ipv6_t*                   ipv6    = NULL;
  cardano_single_host_addr_relay_t* address = NULL;
  cardano_single_host_name_relay_t* single  = NULL;
  cardano_multi_host_name_relay_t*  multi   = NULL;
  lean_object*                      bytes   = FIELD_BYTES(fields);
  lean_object*                      extra   = FIELD_EXTRA(fields);
  cardano_error_t                   code    = CARDANO_ERROR_INVALID_ARGUMENT;
  if (FIELD_NUMBER(fields) > 65536)
    return code;
  uint16_t        port     = (uint16_t)(FIELD_NUMBER(fields) - 1);
  const uint16_t* port_ptr = FIELD_NUMBER(fields) == 0 ? NULL : &port;
  switch (FIELD_KIND(fields))
  {
    case 0:
      if (lean_sarray_size(bytes) != 0)
        TRY(cardano_ipv4_new(lean_sarray_cptr(bytes), lean_sarray_size(bytes), &ipv4));
      if (lean_sarray_size(extra) != 0)
        TRY(cardano_ipv6_new(lean_sarray_cptr(extra), lean_sarray_size(extra), &ipv6));
      TRY(cardano_single_host_addr_relay_new(port_ptr, ipv4, ipv6, &address));
      TRY(cardano_relay_new_single_host_addr(address, result));
      break;
    case 1:
      TRY(cardano_single_host_name_relay_new(port_ptr, (const char*)lean_sarray_cptr(bytes), lean_sarray_size(bytes), &single));
      TRY(cardano_relay_new_single_host_name(single, result));
      break;
    case 2:
      TRY(cardano_multi_host_name_relay_new((const char*)lean_sarray_cptr(bytes), lean_sarray_size(bytes), &multi));
      TRY(cardano_relay_new_multi_host_name(multi, result));
      break;
    default:
      break;
  }
cleanup:
  cardano_ipv4_unref(&ipv4);
  cardano_ipv6_unref(&ipv6);
  cardano_single_host_addr_relay_unref(&address);
  cardano_single_host_name_relay_unref(&single);
  cardano_multi_host_name_relay_unref(&multi);
  return code;
}

static cardano_error_t
read_relay(cardano_relay_t* value, lean_object** result)
{
  cardano_relay_type_t              kind;
  cardano_ipv4_t*                   ipv4    = NULL;
  cardano_ipv6_t*                   ipv6    = NULL;
  cardano_single_host_addr_relay_t* address = NULL;
  cardano_single_host_name_relay_t* single  = NULL;
  cardano_multi_host_name_relay_t*  multi   = NULL;
  cardano_error_t                   code;
  const uint16_t*                   port = NULL;
  TRY(cardano_relay_get_type(value, &kind));
  switch (kind)
  {
    case 0:
      TRY(cardano_relay_to_single_host_addr(value, &address));
      TRY(cardano_single_host_addr_relay_get_ipv4(address, &ipv4));
      TRY(cardano_single_host_addr_relay_get_ipv6(address, &ipv6));
      port    = cardano_single_host_addr_relay_get_port(address);
      *result = component_node(0, port == NULL ? 0 : (uint64_t)*port + 1, ipv4 == NULL ? copy_bytes(NULL, 0) : copy_bytes(cardano_ipv4_get_bytes(ipv4), cardano_ipv4_get_bytes_size(ipv4)), ipv6 == NULL ? copy_bytes(NULL, 0) : copy_bytes(cardano_ipv6_get_bytes(ipv6), cardano_ipv6_get_bytes_size(ipv6)), lean_mk_string(""), lean_box(0));
      break;
    case 1:
      TRY(cardano_relay_to_single_host_name(value, &single));
      port    = cardano_single_host_name_relay_get_port(single);
      *result = component_leaf(1, port == NULL ? 0 : (uint64_t)*port + 1, copy_bytes((const byte_t*)cardano_single_host_name_relay_get_dns(single), cardano_single_host_name_relay_get_dns_size(single) - 1));
      break;
    case 2:
      TRY(cardano_relay_to_multi_host_name(value, &multi));
      *result = component_leaf(2, 0, copy_bytes((const byte_t*)cardano_multi_host_name_relay_get_dns(multi), cardano_multi_host_name_relay_get_dns_size(multi) - 1));
      break;
    default:
      code = CARDANO_ERROR_INVALID_ARGUMENT;
      break;
  }
cleanup:
  cardano_ipv4_unref(&ipv4);
  cardano_ipv6_unref(&ipv6);
  cardano_single_host_addr_relay_unref(&address);
  cardano_single_host_name_relay_unref(&single);
  cardano_multi_host_name_relay_unref(&multi);
  return code;
}

/* POOL_OWNERS ***********************************************************/
static cardano_error_t
build_pool_owners(lean_object* fields, cardano_pool_owners_t** result)
{
  cardano_pool_owners_t*  value = NULL;
  cardano_blake2b_hash_t* item  = NULL;
  cardano_error_t         code;
  TRY(cardano_pool_owners_new(&value));
  for (lean_object* list = FIELD_CHILDREN(fields); !lean_is_scalar(list); list = lean_ctor_get(list, 1))
  {
    lean_object* bytes = FIELD_BYTES(lean_ctor_get(list, 0));
    TRY(cardano_blake2b_hash_from_bytes(lean_sarray_cptr(bytes), lean_sarray_size(bytes), &item));
    TRY(cardano_pool_owners_add(value, item));
    cardano_blake2b_hash_unref(&item);
    item = NULL;
  }
  *result = value;
  value   = NULL;
cleanup:
  cardano_blake2b_hash_unref(&item);
  cardano_pool_owners_unref(&value);
  return code;
}

static cardano_error_t
read_pool_owners(cardano_pool_owners_t* value, lean_object** result)
{
  cardano_blake2b_hash_t* item     = NULL;
  lean_object*            children = lean_box(0);
  lean_object*            bytes    = NULL;
  cardano_error_t         code     = CARDANO_SUCCESS;
  for (size_t i = 0; i < cardano_pool_owners_get_length(value); ++i)
  {
    TRY(cardano_pool_owners_get(value, i, &item));
    bytes    = copy_bytes(cardano_blake2b_hash_get_data(item), cardano_blake2b_hash_get_bytes_size(item));
    children = component_cons(component_leaf(0, 0, bytes), children);
    bytes    = NULL;
    cardano_blake2b_hash_unref(&item);
    item = NULL;
  }
  *result  = component_node(0, 0, copy_bytes(NULL, 0), copy_bytes(NULL, 0), lean_mk_string(""), component_reverse(children));
  children = lean_box(0);
cleanup:
  lean_dec(children);
  if (bytes != NULL)
    lean_dec(bytes);
  cardano_blake2b_hash_unref(&item);
  return code;
}

/* RELAYS ***********************************************************/
static cardano_error_t
build_relays(lean_object* fields, cardano_relays_t** result)
{
  cardano_relays_t* value = NULL;
  cardano_relay_t*  item  = NULL;
  cardano_error_t   code;
  TRY(cardano_relays_new(&value));
  for (lean_object* list = FIELD_CHILDREN(fields); !lean_is_scalar(list); list = lean_ctor_get(list, 1))
  {
    lean_object* bytes = FIELD_BYTES(lean_ctor_get(list, 0));
    TRY(parse_relay(bytes, &item));
    TRY(cardano_relays_add(value, item));
    cardano_relay_unref(&item);
    item = NULL;
  }
  *result = value;
  value   = NULL;
cleanup:
  cardano_relay_unref(&item);
  cardano_relays_unref(&value);
  return code;
}

static cardano_error_t
read_relays(cardano_relays_t* value, lean_object** result)
{
  cardano_relay_t* item     = NULL;
  lean_object*     children = lean_box(0);
  lean_object*     bytes    = NULL;
  cardano_error_t  code     = CARDANO_SUCCESS;
  for (size_t i = 0; i < cardano_relays_get_length(value); ++i)
  {
    TRY(cardano_relays_get(value, i, &item));
    TRY(serialize_relay(item, &bytes));
    children = component_cons(component_leaf(0, 0, bytes), children);
    bytes    = NULL;
    cardano_relay_unref(&item);
    item = NULL;
  }
  *result  = component_node(0, 0, copy_bytes(NULL, 0), copy_bytes(NULL, 0), lean_mk_string(""), component_reverse(children));
  children = lean_box(0);
cleanup:
  lean_dec(children);
  if (bytes != NULL)
    lean_dec(bytes);
  cardano_relay_unref(&item);
  return code;
}

/* POOL PARAMETERS: NATIVE EMBEDDED GROUP ************************************/
static cardano_error_t
build_pool_params(lean_object* fields, cardano_pool_params_t** result)
{
  cardano_error_t           code;
  lean_object*              nodes[10];
  cardano_pool_params_t*    value             = NULL;
  cardano_blake2b_hash_t*   operator_key_hash = NULL;
  cardano_blake2b_hash_t*   vrf_vk_hash       = NULL;
  cardano_unit_interval_t*  margin            = NULL;
  cardano_reward_address_t* reward_account    = NULL;
  cardano_pool_owners_t*    owners            = NULL;
  cardano_relays_t*         relays            = NULL;
  cardano_pool_metadata_t*  metadata          = NULL;
  cardano_bls_key_t*        bls_key           = NULL;
  TRY(ledger_children(fields, 10, nodes));
  TRY(cardano_blake2b_hash_from_bytes(lean_sarray_cptr(FIELD_BYTES(nodes[0])), lean_sarray_size(FIELD_BYTES(nodes[0])), &operator_key_hash));
  TRY(cardano_blake2b_hash_from_bytes(lean_sarray_cptr(FIELD_BYTES(nodes[1])), lean_sarray_size(FIELD_BYTES(nodes[1])), &vrf_vk_hash));
  TRY(parse_unit_interval(FIELD_BYTES(nodes[4]), &margin));
  TRY(parse_reward(FIELD_BYTES(nodes[5]), &reward_account));
  TRY(parse_pool_owners(FIELD_BYTES(nodes[6]), &owners));
  TRY(parse_relays(FIELD_BYTES(nodes[7]), &relays));
  if (lean_sarray_size(FIELD_BYTES(nodes[8])) != 0)
    TRY(parse_pool_metadata(FIELD_BYTES(nodes[8]), &metadata));
  if (lean_sarray_size(FIELD_BYTES(nodes[9])) != 0)
    TRY(parse_bls_key(FIELD_BYTES(nodes[9]), &bls_key));
  TRY(cardano_pool_params_new(operator_key_hash, vrf_vk_hash, FIELD_NUMBER(nodes[2]), FIELD_NUMBER(nodes[3]), margin, reward_account, owners, relays, metadata, &value));
  TRY(cardano_pool_params_set_bls_key(value, bls_key));
  *result = value;
  value   = NULL;
cleanup:
  cardano_blake2b_hash_unref(&operator_key_hash);
  cardano_blake2b_hash_unref(&vrf_vk_hash);
  cardano_unit_interval_unref(&margin);
  cardano_reward_address_unref(&reward_account);
  cardano_pool_owners_unref(&owners);
  cardano_relays_unref(&relays);
  cardano_pool_metadata_unref(&metadata);
  cardano_bls_key_unref(&bls_key);
  cardano_pool_params_unref(&value);
  return code;
}

static cardano_error_t
read_pool_params(cardano_pool_params_t* value, lean_object** result)
{
  cardano_error_t           code;
  lean_object*              children          = lean_box(0);
  lean_object*              bytes             = NULL;
  cardano_blake2b_hash_t*   operator_key_hash = NULL;
  cardano_blake2b_hash_t*   vrf_vk_hash       = NULL;
  uint64_t                  pledge            = 0;
  uint64_t                  cost              = 0;
  cardano_unit_interval_t*  margin            = NULL;
  cardano_reward_address_t* reward_account    = NULL;
  cardano_pool_owners_t*    owners            = NULL;
  cardano_relays_t*         relays            = NULL;
  cardano_pool_metadata_t*  metadata          = NULL;
  cardano_bls_key_t*        bls_key           = NULL;
  TRY(cardano_pool_params_get_operator_key_hash(value, &operator_key_hash));
  if (operator_key_hash == NULL)
  {
    code = CARDANO_ERROR_POINTER_IS_NULL;
    goto cleanup;
  }
  bytes    = copy_bytes(cardano_blake2b_hash_get_data(operator_key_hash), cardano_blake2b_hash_get_bytes_size(operator_key_hash));
  children = component_cons(component_leaf(0, 0, bytes), children);
  bytes    = NULL;
  TRY(cardano_pool_params_get_vrf_vk_hash(value, &vrf_vk_hash));
  if (vrf_vk_hash == NULL)
  {
    code = CARDANO_ERROR_POINTER_IS_NULL;
    goto cleanup;
  }
  bytes    = copy_bytes(cardano_blake2b_hash_get_data(vrf_vk_hash), cardano_blake2b_hash_get_bytes_size(vrf_vk_hash));
  children = component_cons(component_leaf(0, 0, bytes), children);
  bytes    = NULL;
  TRY(cardano_pool_params_get_pledge(value, &pledge));
  children = component_cons(component_leaf(0, pledge, copy_bytes(NULL, 0)), children);
  TRY(cardano_pool_params_get_cost(value, &cost));
  children = component_cons(component_leaf(0, cost, copy_bytes(NULL, 0)), children);
  TRY(cardano_pool_params_get_margin(value, &margin));
  if (margin == NULL)
  {
    code = CARDANO_ERROR_POINTER_IS_NULL;
    goto cleanup;
  }
  TRY(serialize_unit_interval(margin, &bytes));
  children = component_cons(component_leaf(0, 0, bytes), children);
  bytes    = NULL;
  TRY(cardano_pool_params_get_reward_account(value, &reward_account));
  if (reward_account == NULL)
  {
    code = CARDANO_ERROR_POINTER_IS_NULL;
    goto cleanup;
  }
  bytes    = copy_bytes(cardano_reward_address_get_bytes(reward_account), cardano_reward_address_get_bytes_size(reward_account));
  children = component_cons(component_leaf(0, 0, bytes), children);
  bytes    = NULL;
  TRY(cardano_pool_params_get_owners(value, &owners));
  if (owners == NULL)
  {
    code = CARDANO_ERROR_POINTER_IS_NULL;
    goto cleanup;
  }
  TRY(serialize_pool_owners(owners, &bytes));
  children = component_cons(component_leaf(0, 0, bytes), children);
  bytes    = NULL;
  TRY(cardano_pool_params_get_relays(value, &relays));
  if (relays == NULL)
  {
    code = CARDANO_ERROR_POINTER_IS_NULL;
    goto cleanup;
  }
  TRY(serialize_relays(relays, &bytes));
  children = component_cons(component_leaf(0, 0, bytes), children);
  bytes    = NULL;
  TRY(cardano_pool_params_get_metadata(value, &metadata));
  if (metadata != NULL)
  {
    TRY(serialize_pool_metadata(metadata, &bytes));
  }
  else
    bytes = copy_bytes(NULL, 0);
  children = component_cons(component_leaf(0, 0, bytes), children);
  bytes    = NULL;
  TRY(cardano_pool_params_get_bls_key(value, &bls_key));
  if (bls_key != NULL)
  {
    TRY(serialize_bls_key(bls_key, &bytes));
  }
  else
    bytes = copy_bytes(NULL, 0);
  children = component_cons(component_leaf(0, 0, bytes), children);
  bytes    = NULL;
  *result  = component_node(0, 0, copy_bytes(NULL, 0), copy_bytes(NULL, 0), lean_mk_string(""), component_reverse(children));
  children = lean_box(0);
cleanup:
  lean_dec(children);
  if (bytes != NULL)
    lean_dec(bytes);
  cardano_blake2b_hash_unref(&operator_key_hash);
  cardano_blake2b_hash_unref(&vrf_vk_hash);
  cardano_unit_interval_unref(&margin);
  cardano_reward_address_unref(&reward_account);
  cardano_pool_owners_unref(&owners);
  cardano_relays_unref(&relays);
  cardano_pool_metadata_unref(&metadata);
  cardano_bls_key_unref(&bls_key);
  return code;
}

/* MOVE INSTANTANEOUS REWARDS ************************************************/
/* Indexed getters preserve native duplicate pairs until Lean validates them. */
static cardano_error_t
build_mir_cert(lean_object* fields, cardano_mir_cert_t** result)
{
  cardano_mir_to_pot_cert_t*         pot        = NULL;
  cardano_mir_to_stake_creds_cert_t* rewards    = NULL;
  cardano_credential_t*              credential = NULL;
  cardano_bigint_t*                  delta      = NULL;
  cardano_error_t                    code       = CARDANO_ERROR_INVALID_ARGUMENT;
  if (FIELD_NUMBER(fields) > 1)
    return code;
  if (FIELD_KIND(fields) == 0)
  {
    lean_object* nodes[1];
    TRY(ledger_children(fields, 1, nodes));
    TRY(cardano_mir_to_pot_cert_new((cardano_mir_cert_pot_type_t)FIELD_NUMBER(fields), FIELD_NUMBER(nodes[0]), &pot));
    TRY(cardano_mir_cert_new_to_other_pot(pot, result));
  }
  else if (FIELD_KIND(fields) == 1)
  {
    TRY(cardano_mir_to_stake_creds_cert_new((cardano_mir_cert_pot_type_t)FIELD_NUMBER(fields), &rewards));
    for (lean_object* list = FIELD_CHILDREN(fields); !lean_is_scalar(list); list = lean_ctor_get(list, 1))
    {
      lean_object* node = lean_ctor_get(list, 0);
      TRY(parse_credential(FIELD_BYTES(node), &credential));
      lean_object* text = FIELD_TEXT(node);
      TRY(cardano_bigint_from_string(lean_string_cstr(text), lean_string_size(text) - 1, 10, &delta));
      TRY(cardano_mir_to_stake_creds_cert_insert_delta(rewards, credential, delta));
      cardano_bigint_unref(&delta);
      delta = NULL;
      cardano_credential_unref(&credential);
      credential = NULL;
    }
    TRY(cardano_mir_cert_new_to_stake_creds(rewards, result));
  }
cleanup:
  cardano_bigint_unref(&delta);
  cardano_credential_unref(&credential);
  cardano_mir_to_pot_cert_unref(&pot);
  cardano_mir_to_stake_creds_cert_unref(&rewards);
  return code;
}

static cardano_error_t
read_mir_cert(cardano_mir_cert_t* value, lean_object** result)
{
  cardano_mir_to_pot_cert_t*         pot        = NULL;
  cardano_mir_to_stake_creds_cert_t* rewards    = NULL;
  cardano_credential_t*              credential = NULL;
  cardano_bigint_t*                  delta      = NULL;
  cardano_mir_cert_type_t            kind;
  cardano_mir_cert_pot_type_t        source;
  cardano_error_t                    code;
  uint64_t                           amount   = 0;
  char                               text[24] = { 0 };
  lean_object*                       children = lean_box(0);
  lean_object*                       bytes    = NULL;
  TRY(cardano_mir_cert_get_type(value, &kind));
  if (kind == 0)
  {
    TRY(cardano_mir_cert_as_to_other_pot(value, &pot));
    TRY(cardano_mir_to_pot_cert_get_pot(pot, &source));
    TRY(cardano_mir_to_pot_cert_get_amount(pot, &amount));
    children = component_cons(component_leaf(0, amount, copy_bytes(NULL, 0)), children);
  }
  else if (kind == 1)
  {
    TRY(cardano_mir_cert_as_to_stake_creds(value, &rewards));
    TRY(cardano_mir_to_stake_creds_cert_get_pot(rewards, &source));
    for (size_t i = 0; i < cardano_mir_to_stake_creds_cert_get_size(rewards); ++i)
    {
      TRY(cardano_mir_to_stake_creds_cert_get_key_at(rewards, i, &credential));
      TRY(cardano_mir_to_stake_creds_cert_get_delta_at(rewards, i, &delta));
      size_t size = cardano_bigint_get_string_size(delta, 10);
      if (size == 0 || size > sizeof(text))
      {
        code = CARDANO_ERROR_INTEGER_OVERFLOW;
        goto cleanup;
      }
      TRY(cardano_bigint_to_string(delta, text, size, 10));
      TRY(serialize_credential(credential, &bytes));
      children = component_cons(component_node(0, 0, bytes, copy_bytes(NULL, 0), lean_mk_string(text), lean_box(0)), children);
      bytes    = NULL;
      cardano_bigint_unref(&delta);
      delta = NULL;
      cardano_credential_unref(&credential);
      credential = NULL;
    }
  }
  else
  {
    code = CARDANO_ERROR_INVALID_ARGUMENT;
    goto cleanup;
  }
  *result  = component_node(kind, source, copy_bytes(NULL, 0), copy_bytes(NULL, 0), lean_mk_string(""), component_reverse(children));
  children = lean_box(0);
cleanup:
  lean_dec(children);
  if (bytes != NULL)
    lean_dec(bytes);
  cardano_credential_unref(&credential);
  cardano_bigint_unref(&delta);
  cardano_mir_to_pot_cert_unref(&pot);
  cardano_mir_to_stake_creds_cert_unref(&rewards);
  return code;
}

/* NESTED PARSER GUARDS ******************************************************/
static cardano_error_t
check_pool_text(cardano_cbor_reader_t* reader, size_t maximum, bool nonempty)
{
  cardano_buffer_t* text = NULL;
  cardano_error_t   code = cardano_cbor_reader_read_textstring(reader, &text);
  if (code == CARDANO_SUCCESS)
  {
    size_t size = cardano_buffer_get_size(text);
    if ((nonempty && size == 0) || size > maximum || memchr(cardano_buffer_get_data(text), 0, size) != NULL)
      code = CARDANO_ERROR_INVALID_ARGUMENT;
  }
  cardano_buffer_unref(&text);
  return code;
}

static cardano_error_t
check_pool_metadata_reader(cardano_cbor_reader_t* reader)
{
  cardano_error_t code;
  int64_t         length;
  TRY(cardano_cbor_reader_read_start_array(reader, &length));
  TRY(check_pool_text(reader, 128, false));
  TRY(cardano_cbor_reader_skip_value(reader));
  TRY(cardano_cbor_reader_read_end_array(reader));
cleanup:
  return code;
}

static cardano_error_t
check_relay_reader(cardano_cbor_reader_t* reader)
{
  cardano_cbor_reader_t* clone = NULL;
  cardano_error_t        code;
  int64_t                length;
  uint64_t               kind;
  TRY(cardano_cbor_reader_clone(reader, &clone));
  TRY(cardano_cbor_reader_read_start_array(clone, &length));
  TRY(cardano_cbor_reader_read_uint(clone, &kind));
  if (kind < 2)
    TRY(cardano_cbor_reader_skip_value(clone));
  if (kind == 1 || kind == 2)
    TRY(check_pool_text(clone, 64, true));
  cardano_cbor_reader_unref(&clone);
  clone = NULL;
  /* The concrete reader's out-pointer must be released even on failure. */
  switch (kind)
  {
    case 0:
    {
      cardano_single_host_addr_relay_t* value = NULL;
      code                                    = cardano_single_host_addr_relay_from_cbor(reader, &value);
      cardano_single_host_addr_relay_unref(&value);
      break;
    }
    case 1:
    {
      cardano_single_host_name_relay_t* value = NULL;
      code                                    = cardano_single_host_name_relay_from_cbor(reader, &value);
      cardano_single_host_name_relay_unref(&value);
      break;
    }
    case 2:
    {
      cardano_multi_host_name_relay_t* value = NULL;
      code                                   = cardano_multi_host_name_relay_from_cbor(reader, &value);
      cardano_multi_host_name_relay_unref(&value);
      break;
    }
    default:
      code = CARDANO_ERROR_INVALID_ARGUMENT;
      break;
  }
cleanup:
  cardano_cbor_reader_unref(&clone);
  return code;
}

static cardano_error_t
check_relays_reader(cardano_cbor_reader_t* reader)
{
  cardano_error_t             code;
  cardano_cbor_reader_state_t state;
  int64_t                     length;
  TRY(cardano_cbor_reader_read_start_array(reader, &length));
  for (;;)
  {
    TRY(cardano_cbor_reader_peek_state(reader, &state));
    if (state == CARDANO_CBOR_READER_STATE_END_ARRAY)
      break;
    TRY(check_relay_reader(reader));
  }
  TRY(cardano_cbor_reader_read_end_array(reader));
cleanup:
  return code;
}

static cardano_error_t
check_pool_params_reader(cardano_cbor_reader_t* reader)
{
  cardano_error_t             code;
  cardano_cbor_reader_state_t state;
  cardano_buffer_t*           reward = NULL;
  TRY(cardano_cbor_reader_skip_value(reader)); /* operator */
  TRY(cardano_cbor_reader_skip_value(reader)); /* VRF */
  TRY(cardano_cbor_reader_peek_state(reader, &state));
  if (state == CARDANO_CBOR_READER_STATE_START_ARRAY || state == CARDANO_CBOR_READER_STATE_NULL)
    TRY(cardano_cbor_reader_skip_value(reader)); /* optional BLS */
  TRY(cardano_cbor_reader_skip_value(reader));   /* pledge */
  TRY(cardano_cbor_reader_skip_value(reader));   /* cost */
  TRY(cardano_cbor_reader_skip_value(reader));   /* margin */
  TRY(cardano_cbor_reader_read_bytestring(reader, &reward));
  TRY(check_reward_bytes(cardano_buffer_get_data(reward), cardano_buffer_get_size(reward)));
  TRY(cardano_cbor_reader_skip_value(reader)); /* owners */
  TRY(check_relays_reader(reader));
  TRY(cardano_cbor_reader_peek_state(reader, &state));
  if (state == CARDANO_CBOR_READER_STATE_NULL)
    TRY(cardano_cbor_reader_read_null(reader));
  else
    TRY(check_pool_metadata_reader(reader));
cleanup:
  cardano_buffer_unref(&reward);
  return code;
}
#endif
