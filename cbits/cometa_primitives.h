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

#ifndef COMETA_PRIMITIVES_H
#define COMETA_PRIMITIVES_H

/* NATIVE ADDRESSES **********************************************************/
static cardano_error_t
primitive_address(bool construct, lean_object* fields, lean_object** result)
{
  cardano_address_t*                 address    = NULL;
  cardano_base_address_t*            base       = NULL;
  cardano_enterprise_address_t*      enterprise = NULL;
  cardano_pointer_address_t*         pointer    = NULL;
  cardano_reward_address_t*          reward     = NULL;
  cardano_byron_address_t*           byron      = NULL;
  cardano_credential_t*              payment    = NULL;
  cardano_credential_t*              stake      = NULL;
  cardano_blake2b_hash_t*            root       = NULL;
  cardano_stake_pointer_t            location   = { 0 };
  cardano_byron_address_attributes_t attributes = { 0 };
  cardano_byron_address_type_t       byron_kind = 0;
  cardano_network_id_t               network    = 0;
  cardano_address_type_t             type       = 0;
  lean_object*                       children[2];
  lean_object*                       parts  = NULL;
  lean_object*                       first  = NULL;
  lean_object*                       second = NULL;
  cardano_error_t                    code   = CARDANO_SUCCESS;
  if (construct)
  {
    uint64_t kind = FIELD_KIND(fields), number = FIELD_NUMBER(fields);
    if (kind != 4 && number > 1)
    {
      code = CARDANO_ERROR_INVALID_ARGUMENT;
      goto cleanup;
    }
    network = (cardano_network_id_t)number;
    TRY(ledger_children(fields, kind == 0 || kind == 2 ? 2 : 1, children));
    if (kind != 4)
      TRY(build_credential(children[0], &payment));
    switch (kind)
    {
      case 0:
        TRY(build_credential(children[1], &stake));
        TRY(cardano_base_address_from_credentials(network, payment, stake, &base));
        address = cardano_base_address_to_address(base);
        break;
      case 1:
        TRY(cardano_enterprise_address_from_credentials(network, payment, &enterprise));
        address = cardano_enterprise_address_to_address(enterprise);
        break;
      case 2:
        location.slot     = FIELD_KIND(children[1]);
        location.tx_index = FIELD_NUMBER(children[1]);
        TRY(ledger_children(children[1], 1, children));
        location.cert_index = FIELD_NUMBER(children[0]);
        if (location.slot > UINT32_MAX || location.tx_index > UINT32_MAX || location.cert_index > UINT32_MAX)
        {
          code = CARDANO_ERROR_INVALID_ARGUMENT;
          goto cleanup;
        }
        TRY(cardano_pointer_address_from_credentials(network, payment, location, &pointer));
        address = cardano_pointer_address_to_address(pointer);
        break;
      case 3:
        TRY(cardano_reward_address_from_credentials(network, payment, &reward));
        address = cardano_reward_address_to_address(reward);
        break;
      case 4:
        if (number > 2 || lean_sarray_size(FIELD_BYTES(fields)) != 28 || lean_sarray_size(FIELD_EXTRA(fields)) > 64 || FIELD_KIND(children[0]) > 1 || FIELD_NUMBER(children[0]) > UINT32_MAX)
        {
          code = CARDANO_ERROR_INVALID_ARGUMENT;
          goto cleanup;
        }
        attributes.magic                = FIELD_KIND(children[0]) == 0 ? -1 : (int64_t)FIELD_NUMBER(children[0]);
        attributes.derivation_path_size = lean_sarray_size(FIELD_EXTRA(fields));
        memcpy(attributes.derivation_path, lean_sarray_cptr(FIELD_EXTRA(fields)), attributes.derivation_path_size);
        TRY(cardano_blake2b_hash_from_bytes(lean_sarray_cptr(FIELD_BYTES(fields)), 28, &root));
        TRY(cardano_byron_address_from_credentials(root, attributes, (cardano_byron_address_type_t)number, &byron));
        address = cardano_byron_address_to_address(byron);
        break;
      default:
        code = CARDANO_ERROR_INVALID_ARGUMENT;
        goto cleanup;
    }
    if (address == NULL)
    {
      code = CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
      goto cleanup;
    }
    *result = component_leaf(0, 0, copy_bytes(cardano_address_get_bytes(address), cardano_address_get_bytes_size(address)));
  }
  else
  {
    TRY(cardano_address_from_bytes(lean_sarray_cptr(FIELD_BYTES(fields)), lean_sarray_size(FIELD_BYTES(fields)), &address));
    TRY(cardano_address_get_type(address, &type));
    if (type != 8)
      TRY(cardano_address_get_network_id(address, &network));
    uint64_t kind = 0;
    if (type <= 3)
    {
      TRY(cardano_base_address_from_address(address, &base));
      payment = cardano_base_address_get_payment_credential(base);
      stake   = cardano_base_address_get_stake_credential(base);
      TRY(read_credential(payment, &first));
      TRY(read_credential(stake, &second));
      parts  = component_cons(first, component_cons(second, lean_box(0)));
      first  = NULL;
      second = NULL;
    }
    else if (type == 4 || type == 5)
    {
      kind = 2;
      TRY(cardano_pointer_address_from_address(address, &pointer));
      payment = cardano_pointer_address_get_payment_credential(pointer);
      TRY(cardano_pointer_address_get_stake_pointer(pointer, &location));
      TRY(read_credential(payment, &first));
      second = component_node(location.slot, location.tx_index, copy_bytes(NULL, 0), copy_bytes(NULL, 0), lean_mk_string(""), component_cons(component_leaf(0, location.cert_index, copy_bytes(NULL, 0)), lean_box(0)));
      parts  = component_cons(first, component_cons(second, lean_box(0)));
      first  = NULL;
      second = NULL;
    }
    else if (type == 6 || type == 7)
    {
      kind = 1;
      TRY(cardano_enterprise_address_from_address(address, &enterprise));
      payment = cardano_enterprise_address_get_payment_credential(enterprise);
      TRY(read_credential(payment, &first));
      parts = component_cons(first, lean_box(0));
      first = NULL;
    }
    else if (type == 14 || type == 15)
    {
      kind = 3;
      TRY(cardano_reward_address_from_address(address, &reward));
      payment = cardano_reward_address_get_credential(reward);
      TRY(read_credential(payment, &first));
      parts = component_cons(first, lean_box(0));
      first = NULL;
    }
    else if (type == 8)
    {
      TRY(cardano_byron_address_from_address(address, &byron));
      TRY(cardano_byron_address_get_type(byron, &byron_kind));
      TRY(cardano_byron_address_get_attributes(byron, &attributes));
      TRY(cardano_byron_address_get_root(byron, &root));
      if (attributes.derivation_path_size > 64 || attributes.magic < -1 || attributes.magic > UINT32_MAX)
      {
        code = CARDANO_ERROR_INVALID_ARGUMENT;
        goto cleanup;
      }
      parts   = component_cons(component_leaf(attributes.magic < 0 ? 0 : 1, attributes.magic < 0 ? 0 : (uint64_t)attributes.magic, copy_bytes(NULL, 0)), lean_box(0));
      *result = component_node(4, byron_kind, copy_bytes(cardano_blake2b_hash_get_data(root), cardano_blake2b_hash_get_bytes_size(root)), copy_bytes(attributes.derivation_path, attributes.derivation_path_size), lean_mk_string(""), parts);
      parts   = NULL;
      goto cleanup;
    }
    else
    {
      code = CARDANO_ERROR_INVALID_ARGUMENT;
      goto cleanup;
    }
    *result = component_node(kind, network, copy_bytes(NULL, 0), copy_bytes(NULL, 0), lean_mk_string(""), parts);
    parts   = NULL;
  }
cleanup:
  if (first != NULL)
    lean_dec(first);
  if (second != NULL)
    lean_dec(second);
  if (parts != NULL)
    lean_dec(parts);
  cardano_blake2b_hash_unref(&root);
  cardano_credential_unref(&payment);
  cardano_credential_unref(&stake);
  cardano_base_address_unref(&base);
  cardano_enterprise_address_unref(&enterprise);
  cardano_pointer_address_unref(&pointer);
  cardano_reward_address_unref(&reward);
  cardano_byron_address_unref(&byron);
  cardano_address_unref(&address);
  return code;
}

/* TEXTUAL IP ADDRESSES ******************************************************/
static cardano_error_t
primitive_ip(uint8_t operation, lean_object* fields, lean_object** result)
{
  cardano_ipv4_t* v4     = NULL;
  cardano_ipv6_t* v6     = NULL;
  cardano_error_t code   = CARDANO_SUCCESS;
  const char*     text   = lean_string_cstr(FIELD_TEXT(fields));
  size_t          length = lean_string_size(FIELD_TEXT(fields)) - 1;
  if ((operation == 2 || operation == 4) && (length == 0 || length > 45 || strlen(text) != length))
    return CARDANO_ERROR_INVALID_ARGUMENT;
  if (operation == 2)
    TRY(cardano_ipv4_from_string(text, length, &v4));
  if (operation == 3)
    TRY(cardano_ipv4_new(lean_sarray_cptr(FIELD_BYTES(fields)), lean_sarray_size(FIELD_BYTES(fields)), &v4));
  if (operation == 4)
    TRY(cardano_ipv6_from_string(text, length, &v6));
  if (operation == 5)
    TRY(cardano_ipv6_new(lean_sarray_cptr(FIELD_BYTES(fields)), lean_sarray_size(FIELD_BYTES(fields)), &v6));
  *result = component_node(0, 0, v4 != NULL ? copy_bytes(cardano_ipv4_get_bytes(v4), cardano_ipv4_get_bytes_size(v4)) : copy_bytes(cardano_ipv6_get_bytes(v6), cardano_ipv6_get_bytes_size(v6)), copy_bytes(NULL, 0), lean_mk_string(v4 != NULL ? cardano_ipv4_get_string(v4) : cardano_ipv6_get_string(v6)), lean_box(0));
cleanup:
  cardano_ipv4_unref(&v4);
  cardano_ipv6_unref(&v6);
  return code;
}

/* PARAMETER APPLICATION *****************************************************/
static cardano_error_t
primitive_apply(lean_object* fields, lean_object** result)
{
  cardano_plutus_list_t* params = NULL;
  cardano_plutus_data_t* data   = NULL;
  cardano_buffer_t*      output = NULL;
  cardano_error_t        code   = CARDANO_SUCCESS;
  size_t                 total = lean_sarray_size(FIELD_BYTES(fields)), count = 0;
  if (total == 0 || total > 1048576)
    return CARDANO_ERROR_INVALID_ARGUMENT;
  TRY(cardano_plutus_list_new(&params));
  for (lean_object* items = FIELD_CHILDREN(fields); !lean_is_scalar(items); items = lean_ctor_get(items, 1))
  {
    lean_object* bytes = FIELD_BYTES(lean_ctor_get(items, 0));
    if (++count > 64 || lean_sarray_size(bytes) > 1048576 - total)
    {
      code = CARDANO_ERROR_INVALID_ARGUMENT;
      goto cleanup;
    }
    total += lean_sarray_size(bytes);
    TRY(parse_data(bytes, &data));
    TRY(cardano_plutus_list_add(params, data));
    cardano_plutus_data_unref(&data);
    data = NULL;
  }
  TRY(cardano_uplc_apply_params_to_script(params, lean_sarray_cptr(FIELD_BYTES(fields)), lean_sarray_size(FIELD_BYTES(fields)), &output));
  if (cardano_buffer_get_size(output) > 1048576)
  {
    code = CARDANO_ERROR_INVALID_ARGUMENT;
    goto cleanup;
  }
  *result = component_leaf(0, 0, copy_bytes(cardano_buffer_get_data(output), cardano_buffer_get_size(output)));
cleanup:
  cardano_plutus_data_unref(&data);
  cardano_plutus_list_unref(&params);
  cardano_buffer_unref(&output);
  return code;
}

/* NATIVE ENCODING CHOICES ****************************************************/
static cardano_error_t
primitive_encoding(uint8_t operation, lean_object* fields, lean_object** result)
{
  cardano_transaction_t*          tx        = NULL;
  cardano_transaction_body_t*     body      = NULL;
  cardano_witness_set_t*          witnesses = NULL;
  cardano_auxiliary_data_t*       auxiliary = NULL;
  cardano_transaction_metadata_t* metadata  = NULL;
  cardano_native_script_list_t*   scripts   = NULL;
  cardano_native_script_t*        script    = NULL;
  cardano_redeemer_list_t*        redeemers = NULL;
  cardano_redeemer_t*             redeemer  = NULL;
  cardano_plutus_data_t*          data      = NULL;
  cardano_ex_units_t*             units     = NULL;
  cardano_cbor_writer_t*          writer    = cardano_cbor_writer_new();
  lean_object*                    encoded   = NULL;
  cardano_error_t                 code      = CARDANO_SUCCESS;
  uint64_t                        mode      = FIELD_KIND(fields);
  if (writer == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  if (mode > 2)
  {
    code = CARDANO_ERROR_INVALID_ARGUMENT;
    goto cleanup;
  }
  if (operation == 7)
  {
    TRY(parse_witness_transaction(FIELD_BYTES(fields), &tx));
    bool valid = cardano_transaction_get_is_valid(tx);
    if (mode == 0 && !valid)
    {
      code = CARDANO_ERROR_INVALID_ARGUMENT;
      goto cleanup;
    }
    body      = cardano_transaction_get_body(tx);
    witnesses = cardano_transaction_get_witness_set(tx);
    auxiliary = cardano_transaction_get_auxiliary_data(tx);
    TRY(cardano_cbor_writer_write_start_array(writer, mode == 0 ? 3 : 4));
    TRY(cardano_transaction_body_to_cbor(body, writer));
    TRY(cardano_witness_set_to_cbor(witnesses, writer));
    if (mode == 1)
      TRY(cardano_cbor_writer_write_bool(writer, valid));
    if (auxiliary == NULL)
    {
      TRY(cardano_cbor_writer_write_null(writer));
    }
    else
    {
      TRY(cardano_auxiliary_data_to_cbor(auxiliary, writer));
    }
    if (mode == 2)
      TRY(cardano_cbor_writer_write_bool(writer, valid));
  }
  else if (operation == 8)
  {
    TRY(parse_auxiliary(FIELD_BYTES(fields), &auxiliary));
    if (mode == 2)
    {
      cardano_auxiliary_data_clear_cbor_cache(auxiliary);
      TRY(cardano_auxiliary_data_to_cbor(auxiliary, writer));
    }
    else
    {
      metadata = cardano_auxiliary_data_get_transaction_metadata(auxiliary);
      if (metadata == NULL)
      {
        code = CARDANO_ERROR_INVALID_ARGUMENT;
        goto cleanup;
      }
      if (mode == 1)
        TRY(cardano_cbor_writer_write_start_array(writer, 2));
      TRY(cardano_transaction_metadata_to_cbor(metadata, writer));
      if (mode == 1)
      {
        scripts = cardano_auxiliary_data_get_native_scripts(auxiliary);
        if (scripts == NULL)
        {
          code = CARDANO_ERROR_INVALID_ARGUMENT;
          goto cleanup;
        }
        TRY(cardano_cbor_writer_write_start_array(writer, (int64_t)cardano_native_script_list_get_length(scripts)));
        for (size_t i = 0; i < cardano_native_script_list_get_length(scripts); ++i)
        {
          TRY(cardano_native_script_list_get(scripts, i, &script));
          TRY(cardano_native_script_to_cbor(script, writer));
          cardano_native_script_unref(&script);
          script = NULL;
        }
      }
    }
  }
  else if (operation == 9)
  {
    if (mode > 1)
    {
      code = CARDANO_ERROR_INVALID_ARGUMENT;
      goto cleanup;
    }
    TRY(parse_redeemers(FIELD_BYTES(fields), &redeemers));
    size_t count = cardano_redeemer_list_get_length(redeemers);
    if (mode == 0)
    {
      TRY(cardano_cbor_writer_write_start_array(writer, (int64_t)count));
    }
    else
    {
      TRY(cardano_cbor_writer_write_start_map(writer, (int64_t)count));
    }
    for (size_t i = 0; i < count; ++i)
    {
      TRY(cardano_redeemer_list_get(redeemers, i, &redeemer));
      data  = cardano_redeemer_get_data(redeemer);
      units = cardano_redeemer_get_ex_units(redeemer);
      TRY(cardano_cbor_writer_write_start_array(writer, mode == 0 ? 4 : 2));
      TRY(cardano_cbor_writer_write_uint(writer, cardano_redeemer_get_tag(redeemer)));
      TRY(cardano_cbor_writer_write_uint(writer, cardano_redeemer_get_index(redeemer)));
      if (mode == 1)
      {
        TRY(cardano_cbor_writer_write_start_array(writer, 2));
      }
      TRY(cardano_plutus_data_to_cbor(data, writer));
      TRY(cardano_ex_units_to_cbor(units, writer));

      cardano_ex_units_unref(&units);
      units = NULL;
      cardano_plutus_data_unref(&data);
      data = NULL;
      cardano_redeemer_unref(&redeemer);
      redeemer = NULL;
    }
  }
  TRY(component_writer_bytes(writer, &encoded));
  *result = component_leaf(0, 0, encoded);
  encoded = NULL;
cleanup:
  if (encoded != NULL)
    lean_dec(encoded);
  cardano_redeemer_unref(&redeemer);
  cardano_redeemer_list_unref(&redeemers);
  cardano_plutus_data_unref(&data);
  cardano_ex_units_unref(&units);
  cardano_native_script_unref(&script);
  cardano_native_script_list_unref(&scripts);
  cardano_transaction_metadata_unref(&metadata);
  cardano_auxiliary_data_unref(&auxiliary);
  cardano_witness_set_unref(&witnesses);
  cardano_transaction_body_unref(&body);
  cardano_transaction_unref(&tx);
  cardano_cbor_writer_unref(&writer);
  return code;
}

/* FOREIGN ENTRY POINT ******************************************************/
/* fields is borrowed. Helpers release all acquired native references and copy
 * observations into one owned result; no native object survives this call. */
LEAN_EXPORT lean_obj_res
cometa_lean_primitive_call(uint8_t operation, b_lean_obj_arg fields)
{
  lean_object*    result = NULL;
  cardano_error_t code   = CARDANO_ERROR_INVALID_ARGUMENT;
  if (operation <= 1)
    code = primitive_address(operation == 0, fields, &result);
  else if (operation <= 5)
    code = primitive_ip(operation, fields, &result);
  else if (operation == 6)
    code = primitive_apply(fields, &result);
  else if (operation <= 9)
    code = primitive_encoding(operation, fields, &result);
  return code == CARDANO_SUCCESS ? lean_io_result_mk_ok(result) : native_error(code);
}
#endif
