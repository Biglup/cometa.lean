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

#ifndef COMETA_GOVERNANCE_H
#define COMETA_GOVERNANCE_H

/* CODECS AND OWNERSHIP ******************************************************/
/* All native out-pointers and getter references are owned by this call.
 * Borrowed byte buffers are copied before their owners are released. */
/* The pinned anchor parser treats NUL as a terminator. Reject embedded NULs
 * before it can turn a URL into a different getter value. */
static cardano_error_t
check_anchor_reader(cardano_cbor_reader_t* reader)
{
  cardano_buffer_t*           text = NULL;
  cardano_error_t             code;
  int64_t                     length;
  cardano_cbor_reader_state_t state;
  TRY(cardano_cbor_reader_peek_state(reader, &state));
  if (state == CARDANO_CBOR_READER_STATE_NULL)
    return cardano_cbor_reader_read_null(reader);
  TRY(cardano_cbor_reader_read_start_array(reader, &length));
  TRY(cardano_cbor_reader_read_textstring(reader, &text));
  size_t size = cardano_buffer_get_size(text);
  if (size == 0 || size > 128 || memchr(cardano_buffer_get_data(text), 0, size) != NULL)
  {
    code = CARDANO_ERROR_INVALID_ARGUMENT;
    goto cleanup;
  }
  TRY(cardano_cbor_reader_skip_value(reader));
  TRY(cardano_cbor_reader_read_end_array(reader));
cleanup:
  cardano_buffer_unref(&text);
  return code;
}

/* Native child readers can allocate before rejecting an array ending. Preflight
 * with the concrete child parser and always release its out-pointer before the
 * generic certificate wrapper or collection parser can hide that allocation. */
static cardano_error_t
check_certificate_reader(cardano_cbor_reader_t* reader)
{
  cardano_cbor_reader_t* clone = NULL;
  cardano_error_t        code;
  int64_t                length;
  uint64_t               kind;
  TRY(cardano_cbor_reader_clone(reader, &clone));
  TRY(cardano_cbor_reader_skip_value(clone));
  cardano_cbor_reader_unref(&clone);
  clone = NULL;
  TRY(cardano_cbor_reader_clone(reader, &clone));
  TRY(cardano_cbor_reader_read_start_array(clone, &length));
  TRY(cardano_cbor_reader_read_uint(clone, &kind));
  if (kind == 3)
    TRY(check_pool_params_reader(clone));
  if (kind == 15 || kind == 16 || kind == 18)
  {
    TRY(cardano_cbor_reader_skip_value(clone));
    if (kind == 16)
      TRY(cardano_cbor_reader_skip_value(clone));
    TRY(check_anchor_reader(clone));
  }
  cardano_cbor_reader_unref(&clone);
  clone = NULL;
  switch (kind)
  {
    case 0:
    {
      cardano_stake_registration_cert_t* value = NULL;
      code                                     = cardano_stake_registration_cert_from_cbor(reader, &value);
      cardano_stake_registration_cert_unref(&value);
      break;
    }
    case 1:
    {
      cardano_stake_deregistration_cert_t* value = NULL;
      code                                       = cardano_stake_deregistration_cert_from_cbor(reader, &value);
      cardano_stake_deregistration_cert_unref(&value);
      break;
    }
    case 2:
    {
      cardano_stake_delegation_cert_t* value = NULL;
      code                                   = cardano_stake_delegation_cert_from_cbor(reader, &value);
      cardano_stake_delegation_cert_unref(&value);
      break;
    }
    case 3:
    {
      cardano_pool_registration_cert_t* value = NULL;
      code                                    = cardano_pool_registration_cert_from_cbor(reader, &value);
      cardano_pool_registration_cert_unref(&value);
      break;
    }
    case 4:
    {
      cardano_pool_retirement_cert_t* value = NULL;
      code                                  = cardano_pool_retirement_cert_from_cbor(reader, &value);
      cardano_pool_retirement_cert_unref(&value);
      break;
    }
    case 5:
    {
      cardano_genesis_key_delegation_cert_t* value = NULL;
      code                                         = cardano_genesis_key_delegation_cert_from_cbor(reader, &value);
      cardano_genesis_key_delegation_cert_unref(&value);
      break;
    }
    case 6:
    {
      cardano_mir_cert_t* value = NULL;
      code                      = cardano_mir_cert_from_cbor(reader, &value);
      cardano_mir_cert_unref(&value);
      break;
    }
    case 7:
    {
      cardano_registration_cert_t* value = NULL;
      code                               = cardano_registration_cert_from_cbor(reader, &value);
      cardano_registration_cert_unref(&value);
      break;
    }
    case 8:
    {
      cardano_unregistration_cert_t* value = NULL;
      code                                 = cardano_unregistration_cert_from_cbor(reader, &value);
      cardano_unregistration_cert_unref(&value);
      break;
    }
    case 9:
    {
      cardano_vote_delegation_cert_t* value = NULL;
      code                                  = cardano_vote_delegation_cert_from_cbor(reader, &value);
      cardano_vote_delegation_cert_unref(&value);
      break;
    }
    case 10:
    {
      cardano_stake_vote_delegation_cert_t* value = NULL;
      code                                        = cardano_stake_vote_delegation_cert_from_cbor(reader, &value);
      cardano_stake_vote_delegation_cert_unref(&value);
      break;
    }
    case 11:
    {
      cardano_stake_registration_delegation_cert_t* value = NULL;
      code                                                = cardano_stake_registration_delegation_cert_from_cbor(reader, &value);
      cardano_stake_registration_delegation_cert_unref(&value);
      break;
    }
    case 12:
    {
      cardano_vote_registration_delegation_cert_t* value = NULL;
      code                                               = cardano_vote_registration_delegation_cert_from_cbor(reader, &value);
      cardano_vote_registration_delegation_cert_unref(&value);
      break;
    }
    case 13:
    {
      cardano_stake_vote_registration_delegation_cert_t* value = NULL;
      code                                                     = cardano_stake_vote_registration_delegation_cert_from_cbor(reader, &value);
      cardano_stake_vote_registration_delegation_cert_unref(&value);
      break;
    }
    case 14:
    {
      cardano_auth_committee_hot_cert_t* value = NULL;
      code                                     = cardano_auth_committee_hot_cert_from_cbor(reader, &value);
      cardano_auth_committee_hot_cert_unref(&value);
      break;
    }
    case 15:
    {
      cardano_resign_committee_cold_cert_t* value = NULL;
      code                                        = cardano_resign_committee_cold_cert_from_cbor(reader, &value);
      cardano_resign_committee_cold_cert_unref(&value);
      break;
    }
    case 16:
    {
      cardano_register_drep_cert_t* value = NULL;
      code                                = cardano_register_drep_cert_from_cbor(reader, &value);
      cardano_register_drep_cert_unref(&value);
      break;
    }
    case 17:
    {
      cardano_unregister_drep_cert_t* value = NULL;
      code                                  = cardano_unregister_drep_cert_from_cbor(reader, &value);
      cardano_unregister_drep_cert_unref(&value);
      break;
    }
    case 18:
    {
      cardano_update_drep_cert_t* value = NULL;
      code                              = cardano_update_drep_cert_from_cbor(reader, &value);
      cardano_update_drep_cert_unref(&value);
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
check_certificates_reader(cardano_cbor_reader_t* reader)
{
  cardano_error_t             code;
  cardano_cbor_reader_state_t state;
  int64_t                     length;
  TRY(cardano_cbor_reader_peek_state(reader, &state));
  if (state == CARDANO_CBOR_READER_STATE_TAG)
  {
    cardano_cbor_tag_t tag;
    TRY(cardano_cbor_reader_read_tag(reader, &tag));
    if (tag != 258)
      return CARDANO_ERROR_INVALID_ARGUMENT;
  }
  TRY(cardano_cbor_reader_read_start_array(reader, &length));
  for (;;)
  {
    TRY(cardano_cbor_reader_peek_state(reader, &state));
    if (state == CARDANO_CBOR_READER_STATE_END_ARRAY)
      break;
    TRY(check_certificate_reader(reader));
  }
  TRY(cardano_cbor_reader_read_end_array(reader));
cleanup:
  return code;
}

/* Native insertion permits repeated pairs, but key lookup observes only the
 * first value. Reject ambiguity before parsing, and reject empty per-voter maps
 * which native parsing drops. */
static cardano_error_t
check_voting_reader(cardano_cbor_reader_t* reader)
{
  cardano_cbor_reader_t*          clone     = NULL;
  cardano_voting_procedures_t*    seen      = NULL;
  cardano_voter_t*                voter     = NULL;
  cardano_governance_action_id_t* action    = NULL;
  cardano_voting_procedure_t*     procedure = NULL;
  cardano_voting_procedure_t*     previous  = NULL;
  cardano_cbor_reader_state_t     state;
  cardano_error_t                 code;
  int64_t                         length;
  TRY(cardano_voting_procedures_new(&seen));
  TRY(cardano_cbor_reader_read_start_map(reader, &length));
  for (;;)
  {
    TRY(cardano_cbor_reader_peek_state(reader, &state));
    if (state == CARDANO_CBOR_READER_STATE_END_MAP)
      break;
    TRY(cardano_voter_from_cbor(reader, &voter));
    TRY(cardano_cbor_reader_read_start_map(reader, &length));
    bool any = false;
    for (;;)
    {
      TRY(cardano_cbor_reader_peek_state(reader, &state));
      if (state == CARDANO_CBOR_READER_STATE_END_MAP)
        break;
      any = true;
      TRY(cardano_governance_action_id_from_cbor(reader, &action));
      TRY(cardano_cbor_reader_clone(reader, &clone));
      TRY(cardano_cbor_reader_read_start_array(clone, &length));
      TRY(cardano_cbor_reader_skip_value(clone));
      TRY(check_anchor_reader(clone));
      TRY(cardano_cbor_reader_read_end_array(clone));
      cardano_cbor_reader_unref(&clone);
      clone = NULL;
      TRY(cardano_voting_procedure_from_cbor(reader, &procedure));
      previous = cardano_voting_procedures_get(seen, voter, action);
      if (previous != NULL)
      {
        code = CARDANO_ERROR_INVALID_ARGUMENT;
        goto cleanup;
      }
      TRY(cardano_voting_procedures_insert(seen, voter, action, procedure));
      cardano_governance_action_id_unref(&action);
      action = NULL;
      cardano_voting_procedure_unref(&procedure);
      procedure = NULL;
    }
    if (!any)
    {
      code = CARDANO_ERROR_INVALID_ARGUMENT;
      goto cleanup;
    }
    TRY(cardano_cbor_reader_read_end_map(reader));
    cardano_voter_unref(&voter);
    voter = NULL;
  }
  TRY(cardano_cbor_reader_read_end_map(reader));
cleanup:
  cardano_voter_unref(&voter);
  cardano_governance_action_id_unref(&action);
  cardano_voting_procedure_unref(&procedure);
  cardano_voting_procedure_unref(&previous);
  cardano_voting_procedures_unref(&seen);
  cardano_cbor_reader_unref(&clone);
  return code;
}

static cardano_error_t
parse_anchor(lean_object* bytes, cardano_anchor_t** result)
{
  cardano_cbor_reader_t* reader = cardano_cbor_reader_new(lean_sarray_cptr(bytes), lean_sarray_size(bytes));
  if (reader == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_cbor_reader_t* clone = NULL;
  cardano_error_t        code  = cardano_cbor_reader_clone(reader, &clone);
  if (code == CARDANO_SUCCESS)
    code = check_anchor_reader(clone);
  cardano_cbor_reader_unref(&clone);
  if (code == CARDANO_SUCCESS)
    code = cardano_anchor_from_cbor(reader, result);
  if (code == CARDANO_SUCCESS)
    code = require_end(reader);
  cardano_cbor_reader_unref(&reader);
  return code;
}

static cardano_error_t
serialize_anchor(cardano_anchor_t* value, lean_object** result)
{
  cardano_cbor_writer_t* writer = cardano_cbor_writer_new();
  if (writer == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_error_t code = cardano_anchor_to_cbor(value, writer);
  if (code == CARDANO_SUCCESS)
    code = component_writer_bytes(writer, result);
  cardano_cbor_writer_unref(&writer);
  return code;
}

static cardano_error_t
parse_drep(lean_object* bytes, cardano_drep_t** result)
{
  cardano_cbor_reader_t* reader = cardano_cbor_reader_new(lean_sarray_cptr(bytes), lean_sarray_size(bytes));
  if (reader == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_error_t code = cardano_drep_from_cbor(reader, result);
  if (code == CARDANO_SUCCESS)
    code = require_end(reader);
  cardano_cbor_reader_unref(&reader);
  return code;
}

static cardano_error_t
serialize_drep(cardano_drep_t* value, lean_object** result)
{
  cardano_cbor_writer_t* writer = cardano_cbor_writer_new();
  if (writer == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_error_t code = cardano_drep_to_cbor(value, writer);
  if (code == CARDANO_SUCCESS)
    code = component_writer_bytes(writer, result);
  cardano_cbor_writer_unref(&writer);
  return code;
}

static cardano_error_t
parse_certificate(lean_object* bytes, cardano_certificate_t** result)
{
  cardano_cbor_reader_t* reader = cardano_cbor_reader_new(lean_sarray_cptr(bytes), lean_sarray_size(bytes));
  if (reader == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_cbor_reader_t* clone = NULL;
  cardano_error_t        code  = cardano_cbor_reader_clone(reader, &clone);
  if (code == CARDANO_SUCCESS)
    code = check_certificate_reader(clone);
  cardano_cbor_reader_unref(&clone);
  if (code == CARDANO_SUCCESS)
    code = cardano_certificate_from_cbor(reader, result);
  if (code == CARDANO_SUCCESS)
    code = require_end(reader);
  cardano_cbor_reader_unref(&reader);
  return code;
}

static cardano_error_t
serialize_certificate(cardano_certificate_t* value, lean_object** result)
{
  cardano_cbor_writer_t* writer = cardano_cbor_writer_new();
  if (writer == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_error_t code = cardano_certificate_to_cbor(value, writer);
  if (code == CARDANO_SUCCESS)
    code = component_writer_bytes(writer, result);
  cardano_cbor_writer_unref(&writer);
  return code;
}

static cardano_error_t
parse_certificate_set(lean_object* bytes, cardano_certificate_set_t** result)
{
  cardano_cbor_reader_t* reader = cardano_cbor_reader_new(lean_sarray_cptr(bytes), lean_sarray_size(bytes));
  if (reader == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_cbor_reader_t* clone = NULL;
  cardano_error_t        code  = cardano_cbor_reader_clone(reader, &clone);
  if (code == CARDANO_SUCCESS)
    code = check_certificates_reader(clone);
  cardano_cbor_reader_unref(&clone);
  if (code == CARDANO_SUCCESS)
    code = cardano_certificate_set_from_cbor(reader, result);
  if (code == CARDANO_SUCCESS)
    code = require_end(reader);
  cardano_cbor_reader_unref(&reader);
  return code;
}

static cardano_error_t
serialize_certificate_set(cardano_certificate_set_t* value, lean_object** result)
{
  cardano_cbor_writer_t* writer = cardano_cbor_writer_new();
  if (writer == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_error_t code = cardano_certificate_set_to_cbor(value, writer);
  if (code == CARDANO_SUCCESS)
    code = component_writer_bytes(writer, result);
  cardano_cbor_writer_unref(&writer);
  return code;
}

static cardano_error_t
parse_voting_procedures(lean_object* bytes, cardano_voting_procedures_t** result)
{
  cardano_cbor_reader_t* reader = cardano_cbor_reader_new(lean_sarray_cptr(bytes), lean_sarray_size(bytes));
  if (reader == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_cbor_reader_t* clone = NULL;
  cardano_error_t        code  = cardano_cbor_reader_clone(reader, &clone);
  if (code == CARDANO_SUCCESS)
    code = check_voting_reader(clone);
  cardano_cbor_reader_unref(&clone);
  if (code == CARDANO_SUCCESS)
    code = cardano_voting_procedures_from_cbor(reader, result);
  if (code == CARDANO_SUCCESS)
    code = require_end(reader);
  cardano_cbor_reader_unref(&reader);
  return code;
}

static cardano_error_t
serialize_voting_procedures(cardano_voting_procedures_t* value, lean_object** result)
{
  cardano_cbor_writer_t* writer = cardano_cbor_writer_new();
  if (writer == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_error_t code = cardano_voting_procedures_to_cbor(value, writer);
  if (code == CARDANO_SUCCESS)
    code = component_writer_bytes(writer, result);
  cardano_cbor_writer_unref(&writer);
  return code;
}

/* ANCHORS AND DELEGATION TARGETS *********************************************/
static cardano_error_t
build_anchor(lean_object* fields, cardano_anchor_t** result)
{
  cardano_blake2b_hash_t* hash  = NULL;
  lean_object*            bytes = FIELD_BYTES(fields);
  lean_object*            url   = FIELD_EXTRA(fields);
  cardano_error_t         code  = cardano_blake2b_hash_from_bytes(lean_sarray_cptr(bytes), lean_sarray_size(bytes), &hash);
  if (code == CARDANO_SUCCESS)
    code = cardano_anchor_new((const char*)lean_sarray_cptr(url), lean_sarray_size(url), hash, result);
  cardano_blake2b_hash_unref(&hash);
  return code;
}

static cardano_error_t
read_anchor(cardano_anchor_t* value, lean_object** result)
{
  size_t size = cardano_anchor_get_url_size(value);
  if (size == 0)
    return CARDANO_ERROR_INVALID_ARGUMENT;
  *result = component_node(0, 0, copy_bytes(cardano_anchor_get_hash_bytes(value), cardano_anchor_get_hash_bytes_size(value)), copy_bytes((const byte_t*)cardano_anchor_get_url(value), size - 1), lean_mk_string(""), lean_box(0));
  return CARDANO_SUCCESS;
}

static cardano_error_t
build_drep(lean_object* fields, cardano_drep_t** result)
{
  cardano_credential_t* credential = NULL;
  cardano_error_t       code       = CARDANO_SUCCESS;
  if (FIELD_KIND(fields) < 2)
    TRY(build_credential(fields, &credential));
  if (FIELD_KIND(fields) > 3)
  {
    code = CARDANO_ERROR_INVALID_ARGUMENT;
    goto cleanup;
  }
  TRY(cardano_drep_new((cardano_drep_type_t)FIELD_KIND(fields), credential, result));
cleanup:
  cardano_credential_unref(&credential);
  return code;
}

static cardano_error_t
read_drep(cardano_drep_t* value, lean_object** result)
{
  cardano_drep_type_t   kind;
  cardano_credential_t* credential = NULL;
  cardano_error_t       code;
  TRY(cardano_drep_get_type(value, &kind));
  if (kind < 2)
  {
    TRY(cardano_drep_get_credential(value, &credential));
    TRY(read_credential(credential, result));
  }
  else
  {
    *result = component_leaf(kind, 0, copy_bytes(NULL, 0));
  }
cleanup:
  cardano_credential_unref(&credential);
  return code;
}

/* CERTIFICATES *************************************************************/

static cardano_error_t
build_cert_stake_registration(lean_object* fields, cardano_certificate_t** result)
{
  cardano_error_t                    code;
  lean_object*                       nodes[1];
  cardano_stake_registration_cert_t* value      = NULL;
  cardano_credential_t*              credential = NULL;
  TRY(ledger_children(fields, 1, nodes));
  TRY(parse_credential(FIELD_BYTES(nodes[0]), &credential));
  TRY(cardano_stake_registration_cert_new(credential, &value));
  TRY(cardano_certificate_new_stake_registration(value, result));
cleanup:
  cardano_credential_unref(&credential);
  cardano_stake_registration_cert_unref(&value);
  return code;
}

static cardano_error_t
read_cert_stake_registration(cardano_certificate_t* certificate, lean_object** result)
{
  cardano_error_t                    code;
  cardano_stake_registration_cert_t* value      = NULL;
  lean_object*                       children   = lean_box(0);
  lean_object*                       bytes      = NULL;
  cardano_credential_t*              credential = NULL;
  TRY(cardano_certificate_to_stake_registration(certificate, &value));
  credential = cardano_stake_registration_cert_get_credential(value);
  if (credential == NULL)
  {
    code = CARDANO_ERROR_POINTER_IS_NULL;
    goto cleanup;
  }
  TRY(serialize_credential(credential, &bytes));
  children = component_cons(component_leaf(0, 0, bytes), children);
  bytes    = NULL;
  *result  = component_node(0, 0, copy_bytes(NULL, 0), copy_bytes(NULL, 0), lean_mk_string(""), component_reverse(children));
  children = lean_box(0);
cleanup:
  lean_dec(children);
  if (bytes != NULL)
    lean_dec(bytes);
  cardano_credential_unref(&credential);
  cardano_stake_registration_cert_unref(&value);
  return code;
}

static cardano_error_t
build_cert_stake_deregistration(lean_object* fields, cardano_certificate_t** result)
{
  cardano_error_t                      code;
  lean_object*                         nodes[1];
  cardano_stake_deregistration_cert_t* value      = NULL;
  cardano_credential_t*                credential = NULL;
  TRY(ledger_children(fields, 1, nodes));
  TRY(parse_credential(FIELD_BYTES(nodes[0]), &credential));
  TRY(cardano_stake_deregistration_cert_new(credential, &value));
  TRY(cardano_certificate_new_stake_deregistration(value, result));
cleanup:
  cardano_credential_unref(&credential);
  cardano_stake_deregistration_cert_unref(&value);
  return code;
}

static cardano_error_t
read_cert_stake_deregistration(cardano_certificate_t* certificate, lean_object** result)
{
  cardano_error_t                      code;
  cardano_stake_deregistration_cert_t* value      = NULL;
  lean_object*                         children   = lean_box(0);
  lean_object*                         bytes      = NULL;
  cardano_credential_t*                credential = NULL;
  TRY(cardano_certificate_to_stake_deregistration(certificate, &value));
  credential = cardano_stake_deregistration_cert_get_credential(value);
  if (credential == NULL)
  {
    code = CARDANO_ERROR_POINTER_IS_NULL;
    goto cleanup;
  }
  TRY(serialize_credential(credential, &bytes));
  children = component_cons(component_leaf(0, 0, bytes), children);
  bytes    = NULL;
  *result  = component_node(1, 0, copy_bytes(NULL, 0), copy_bytes(NULL, 0), lean_mk_string(""), component_reverse(children));
  children = lean_box(0);
cleanup:
  lean_dec(children);
  if (bytes != NULL)
    lean_dec(bytes);
  cardano_credential_unref(&credential);
  cardano_stake_deregistration_cert_unref(&value);
  return code;
}

static cardano_error_t
build_cert_stake_delegation(lean_object* fields, cardano_certificate_t** result)
{
  cardano_error_t                  code;
  lean_object*                     nodes[2];
  cardano_stake_delegation_cert_t* value         = NULL;
  cardano_credential_t*            credential    = NULL;
  cardano_blake2b_hash_t*          pool_key_hash = NULL;
  TRY(ledger_children(fields, 2, nodes));
  TRY(parse_credential(FIELD_BYTES(nodes[0]), &credential));
  TRY(cardano_blake2b_hash_from_bytes(lean_sarray_cptr(FIELD_BYTES(nodes[1])), lean_sarray_size(FIELD_BYTES(nodes[1])), &pool_key_hash));
  TRY(cardano_stake_delegation_cert_new(credential, pool_key_hash, &value));
  TRY(cardano_certificate_new_stake_delegation(value, result));
cleanup:
  cardano_credential_unref(&credential);
  cardano_blake2b_hash_unref(&pool_key_hash);
  cardano_stake_delegation_cert_unref(&value);
  return code;
}

static cardano_error_t
read_cert_stake_delegation(cardano_certificate_t* certificate, lean_object** result)
{
  cardano_error_t                  code;
  cardano_stake_delegation_cert_t* value         = NULL;
  lean_object*                     children      = lean_box(0);
  lean_object*                     bytes         = NULL;
  cardano_credential_t*            credential    = NULL;
  cardano_blake2b_hash_t*          pool_key_hash = NULL;
  TRY(cardano_certificate_to_stake_delegation(certificate, &value));
  credential = cardano_stake_delegation_cert_get_credential(value);
  if (credential == NULL)
  {
    code = CARDANO_ERROR_POINTER_IS_NULL;
    goto cleanup;
  }
  TRY(serialize_credential(credential, &bytes));
  children      = component_cons(component_leaf(0, 0, bytes), children);
  bytes         = NULL;
  pool_key_hash = cardano_stake_delegation_cert_get_pool_key_hash(value);
  if (pool_key_hash == NULL)
  {
    code = CARDANO_ERROR_POINTER_IS_NULL;
    goto cleanup;
  }
  bytes    = copy_bytes(cardano_blake2b_hash_get_data(pool_key_hash), cardano_blake2b_hash_get_bytes_size(pool_key_hash));
  children = component_cons(component_leaf(0, 0, bytes), children);
  bytes    = NULL;
  *result  = component_node(2, 0, copy_bytes(NULL, 0), copy_bytes(NULL, 0), lean_mk_string(""), component_reverse(children));
  children = lean_box(0);
cleanup:
  lean_dec(children);
  if (bytes != NULL)
    lean_dec(bytes);
  cardano_credential_unref(&credential);
  cardano_blake2b_hash_unref(&pool_key_hash);
  cardano_stake_delegation_cert_unref(&value);
  return code;
}

static cardano_error_t
build_cert_pool_retirement(lean_object* fields, cardano_certificate_t** result)
{
  cardano_error_t                 code;
  lean_object*                    nodes[2];
  cardano_pool_retirement_cert_t* value         = NULL;
  cardano_blake2b_hash_t*         pool_key_hash = NULL;
  TRY(ledger_children(fields, 2, nodes));
  TRY(cardano_blake2b_hash_from_bytes(lean_sarray_cptr(FIELD_BYTES(nodes[0])), lean_sarray_size(FIELD_BYTES(nodes[0])), &pool_key_hash));
  TRY(cardano_pool_retirement_cert_new(pool_key_hash, FIELD_NUMBER(nodes[1]), &value));
  TRY(cardano_certificate_new_pool_retirement(value, result));
cleanup:
  cardano_blake2b_hash_unref(&pool_key_hash);
  cardano_pool_retirement_cert_unref(&value);
  return code;
}

static cardano_error_t
read_cert_pool_retirement(cardano_certificate_t* certificate, lean_object** result)
{
  cardano_error_t                 code;
  cardano_pool_retirement_cert_t* value         = NULL;
  lean_object*                    children      = lean_box(0);
  lean_object*                    bytes         = NULL;
  cardano_blake2b_hash_t*         pool_key_hash = NULL;
  TRY(cardano_certificate_to_pool_retirement(certificate, &value));
  pool_key_hash = cardano_pool_retirement_cert_get_pool_key_hash(value);
  if (pool_key_hash == NULL)
  {
    code = CARDANO_ERROR_POINTER_IS_NULL;
    goto cleanup;
  }
  bytes    = copy_bytes(cardano_blake2b_hash_get_data(pool_key_hash), cardano_blake2b_hash_get_bytes_size(pool_key_hash));
  children = component_cons(component_leaf(0, 0, bytes), children);
  bytes    = NULL;
  children = component_cons(component_leaf(0, cardano_pool_retirement_cert_get_epoch(value), copy_bytes(NULL, 0)), children);
  *result  = component_node(4, 0, copy_bytes(NULL, 0), copy_bytes(NULL, 0), lean_mk_string(""), component_reverse(children));
  children = lean_box(0);
cleanup:
  lean_dec(children);
  if (bytes != NULL)
    lean_dec(bytes);
  cardano_blake2b_hash_unref(&pool_key_hash);
  cardano_pool_retirement_cert_unref(&value);
  return code;
}

static cardano_error_t
build_cert_genesis_key_delegation(lean_object* fields, cardano_certificate_t** result)
{
  cardano_error_t                        code;
  lean_object*                           nodes[3];
  cardano_genesis_key_delegation_cert_t* value                 = NULL;
  cardano_blake2b_hash_t*                genesis_hash          = NULL;
  cardano_blake2b_hash_t*                genesis_delegate_hash = NULL;
  cardano_blake2b_hash_t*                vrf_key_hash          = NULL;
  TRY(ledger_children(fields, 3, nodes));
  TRY(cardano_blake2b_hash_from_bytes(lean_sarray_cptr(FIELD_BYTES(nodes[0])), lean_sarray_size(FIELD_BYTES(nodes[0])), &genesis_hash));
  TRY(cardano_blake2b_hash_from_bytes(lean_sarray_cptr(FIELD_BYTES(nodes[1])), lean_sarray_size(FIELD_BYTES(nodes[1])), &genesis_delegate_hash));
  TRY(cardano_blake2b_hash_from_bytes(lean_sarray_cptr(FIELD_BYTES(nodes[2])), lean_sarray_size(FIELD_BYTES(nodes[2])), &vrf_key_hash));
  TRY(cardano_genesis_key_delegation_cert_new(genesis_hash, genesis_delegate_hash, vrf_key_hash, &value));
  TRY(cardano_certificate_new_genesis_key_delegation(value, result));
cleanup:
  cardano_blake2b_hash_unref(&genesis_hash);
  cardano_blake2b_hash_unref(&genesis_delegate_hash);
  cardano_blake2b_hash_unref(&vrf_key_hash);
  cardano_genesis_key_delegation_cert_unref(&value);
  return code;
}

static cardano_error_t
read_cert_genesis_key_delegation(cardano_certificate_t* certificate, lean_object** result)
{
  cardano_error_t                        code;
  cardano_genesis_key_delegation_cert_t* value                 = NULL;
  lean_object*                           children              = lean_box(0);
  lean_object*                           bytes                 = NULL;
  cardano_blake2b_hash_t*                genesis_hash          = NULL;
  cardano_blake2b_hash_t*                genesis_delegate_hash = NULL;
  cardano_blake2b_hash_t*                vrf_key_hash          = NULL;
  TRY(cardano_certificate_to_genesis_key_delegation(certificate, &value));
  genesis_hash = cardano_genesis_key_delegation_cert_get_genesis_hash(value);
  if (genesis_hash == NULL)
  {
    code = CARDANO_ERROR_POINTER_IS_NULL;
    goto cleanup;
  }
  bytes                 = copy_bytes(cardano_blake2b_hash_get_data(genesis_hash), cardano_blake2b_hash_get_bytes_size(genesis_hash));
  children              = component_cons(component_leaf(0, 0, bytes), children);
  bytes                 = NULL;
  genesis_delegate_hash = cardano_genesis_key_delegation_cert_get_genesis_delegate_hash(value);
  if (genesis_delegate_hash == NULL)
  {
    code = CARDANO_ERROR_POINTER_IS_NULL;
    goto cleanup;
  }
  bytes        = copy_bytes(cardano_blake2b_hash_get_data(genesis_delegate_hash), cardano_blake2b_hash_get_bytes_size(genesis_delegate_hash));
  children     = component_cons(component_leaf(0, 0, bytes), children);
  bytes        = NULL;
  vrf_key_hash = cardano_genesis_key_delegation_cert_get_vrf_key_hash(value);
  if (vrf_key_hash == NULL)
  {
    code = CARDANO_ERROR_POINTER_IS_NULL;
    goto cleanup;
  }
  bytes    = copy_bytes(cardano_blake2b_hash_get_data(vrf_key_hash), cardano_blake2b_hash_get_bytes_size(vrf_key_hash));
  children = component_cons(component_leaf(0, 0, bytes), children);
  bytes    = NULL;
  *result  = component_node(5, 0, copy_bytes(NULL, 0), copy_bytes(NULL, 0), lean_mk_string(""), component_reverse(children));
  children = lean_box(0);
cleanup:
  lean_dec(children);
  if (bytes != NULL)
    lean_dec(bytes);
  cardano_blake2b_hash_unref(&genesis_hash);
  cardano_blake2b_hash_unref(&genesis_delegate_hash);
  cardano_blake2b_hash_unref(&vrf_key_hash);
  cardano_genesis_key_delegation_cert_unref(&value);
  return code;
}

static cardano_error_t
build_cert_registration(lean_object* fields, cardano_certificate_t** result)
{
  cardano_error_t              code;
  lean_object*                 nodes[2];
  cardano_registration_cert_t* value            = NULL;
  cardano_credential_t*        stake_credential = NULL;
  TRY(ledger_children(fields, 2, nodes));
  TRY(parse_credential(FIELD_BYTES(nodes[0]), &stake_credential));
  TRY(cardano_registration_cert_new(stake_credential, FIELD_NUMBER(nodes[1]), &value));
  TRY(cardano_certificate_new_registration(value, result));
cleanup:
  cardano_credential_unref(&stake_credential);
  cardano_registration_cert_unref(&value);
  return code;
}

static cardano_error_t
read_cert_registration(cardano_certificate_t* certificate, lean_object** result)
{
  cardano_error_t              code;
  cardano_registration_cert_t* value            = NULL;
  lean_object*                 children         = lean_box(0);
  lean_object*                 bytes            = NULL;
  cardano_credential_t*        stake_credential = NULL;
  TRY(cardano_certificate_to_registration(certificate, &value));
  stake_credential = cardano_registration_cert_get_stake_credential(value);
  if (stake_credential == NULL)
  {
    code = CARDANO_ERROR_POINTER_IS_NULL;
    goto cleanup;
  }
  TRY(serialize_credential(stake_credential, &bytes));
  children = component_cons(component_leaf(0, 0, bytes), children);
  bytes    = NULL;
  children = component_cons(component_leaf(0, cardano_registration_cert_get_deposit(value), copy_bytes(NULL, 0)), children);
  *result  = component_node(7, 0, copy_bytes(NULL, 0), copy_bytes(NULL, 0), lean_mk_string(""), component_reverse(children));
  children = lean_box(0);
cleanup:
  lean_dec(children);
  if (bytes != NULL)
    lean_dec(bytes);
  cardano_credential_unref(&stake_credential);
  cardano_registration_cert_unref(&value);
  return code;
}

static cardano_error_t
build_cert_unregistration(lean_object* fields, cardano_certificate_t** result)
{
  cardano_error_t                code;
  lean_object*                   nodes[2];
  cardano_unregistration_cert_t* value      = NULL;
  cardano_credential_t*          credential = NULL;
  TRY(ledger_children(fields, 2, nodes));
  TRY(parse_credential(FIELD_BYTES(nodes[0]), &credential));
  TRY(cardano_unregistration_cert_new(credential, FIELD_NUMBER(nodes[1]), &value));
  TRY(cardano_certificate_new_unregistration(value, result));
cleanup:
  cardano_credential_unref(&credential);
  cardano_unregistration_cert_unref(&value);
  return code;
}

static cardano_error_t
read_cert_unregistration(cardano_certificate_t* certificate, lean_object** result)
{
  cardano_error_t                code;
  cardano_unregistration_cert_t* value      = NULL;
  lean_object*                   children   = lean_box(0);
  lean_object*                   bytes      = NULL;
  cardano_credential_t*          credential = NULL;
  TRY(cardano_certificate_to_unregistration(certificate, &value));
  credential = cardano_unregistration_cert_get_credential(value);
  if (credential == NULL)
  {
    code = CARDANO_ERROR_POINTER_IS_NULL;
    goto cleanup;
  }
  TRY(serialize_credential(credential, &bytes));
  children = component_cons(component_leaf(0, 0, bytes), children);
  bytes    = NULL;
  children = component_cons(component_leaf(0, cardano_unregistration_cert_get_deposit(value), copy_bytes(NULL, 0)), children);
  *result  = component_node(8, 0, copy_bytes(NULL, 0), copy_bytes(NULL, 0), lean_mk_string(""), component_reverse(children));
  children = lean_box(0);
cleanup:
  lean_dec(children);
  if (bytes != NULL)
    lean_dec(bytes);
  cardano_credential_unref(&credential);
  cardano_unregistration_cert_unref(&value);
  return code;
}

static cardano_error_t
build_cert_vote_delegation(lean_object* fields, cardano_certificate_t** result)
{
  cardano_error_t                 code;
  lean_object*                    nodes[2];
  cardano_vote_delegation_cert_t* value      = NULL;
  cardano_credential_t*           credential = NULL;
  cardano_drep_t*                 drep       = NULL;
  TRY(ledger_children(fields, 2, nodes));
  TRY(parse_credential(FIELD_BYTES(nodes[0]), &credential));
  TRY(parse_drep(FIELD_BYTES(nodes[1]), &drep));
  TRY(cardano_vote_delegation_cert_new(credential, drep, &value));
  TRY(cardano_certificate_new_vote_delegation(value, result));
cleanup:
  cardano_credential_unref(&credential);
  cardano_drep_unref(&drep);
  cardano_vote_delegation_cert_unref(&value);
  return code;
}

static cardano_error_t
read_cert_vote_delegation(cardano_certificate_t* certificate, lean_object** result)
{
  cardano_error_t                 code;
  cardano_vote_delegation_cert_t* value      = NULL;
  lean_object*                    children   = lean_box(0);
  lean_object*                    bytes      = NULL;
  cardano_credential_t*           credential = NULL;
  cardano_drep_t*                 drep       = NULL;
  TRY(cardano_certificate_to_vote_delegation(certificate, &value));
  credential = cardano_vote_delegation_cert_get_credential(value);
  if (credential == NULL)
  {
    code = CARDANO_ERROR_POINTER_IS_NULL;
    goto cleanup;
  }
  TRY(serialize_credential(credential, &bytes));
  children = component_cons(component_leaf(0, 0, bytes), children);
  bytes    = NULL;
  drep     = cardano_vote_delegation_cert_get_drep(value);
  if (drep == NULL)
  {
    code = CARDANO_ERROR_POINTER_IS_NULL;
    goto cleanup;
  }
  TRY(serialize_drep(drep, &bytes));
  children = component_cons(component_leaf(0, 0, bytes), children);
  bytes    = NULL;
  *result  = component_node(9, 0, copy_bytes(NULL, 0), copy_bytes(NULL, 0), lean_mk_string(""), component_reverse(children));
  children = lean_box(0);
cleanup:
  lean_dec(children);
  if (bytes != NULL)
    lean_dec(bytes);
  cardano_credential_unref(&credential);
  cardano_drep_unref(&drep);
  cardano_vote_delegation_cert_unref(&value);
  return code;
}

static cardano_error_t
build_cert_stake_vote_delegation(lean_object* fields, cardano_certificate_t** result)
{
  cardano_error_t                       code;
  lean_object*                          nodes[3];
  cardano_stake_vote_delegation_cert_t* value         = NULL;
  cardano_credential_t*                 credential    = NULL;
  cardano_blake2b_hash_t*               pool_key_hash = NULL;
  cardano_drep_t*                       drep          = NULL;
  TRY(ledger_children(fields, 3, nodes));
  TRY(parse_credential(FIELD_BYTES(nodes[0]), &credential));
  TRY(cardano_blake2b_hash_from_bytes(lean_sarray_cptr(FIELD_BYTES(nodes[1])), lean_sarray_size(FIELD_BYTES(nodes[1])), &pool_key_hash));
  TRY(parse_drep(FIELD_BYTES(nodes[2]), &drep));
  TRY(cardano_stake_vote_delegation_cert_new(credential, pool_key_hash, drep, &value));
  TRY(cardano_certificate_new_stake_vote_delegation(value, result));
cleanup:
  cardano_credential_unref(&credential);
  cardano_blake2b_hash_unref(&pool_key_hash);
  cardano_drep_unref(&drep);
  cardano_stake_vote_delegation_cert_unref(&value);
  return code;
}

static cardano_error_t
read_cert_stake_vote_delegation(cardano_certificate_t* certificate, lean_object** result)
{
  cardano_error_t                       code;
  cardano_stake_vote_delegation_cert_t* value         = NULL;
  lean_object*                          children      = lean_box(0);
  lean_object*                          bytes         = NULL;
  cardano_credential_t*                 credential    = NULL;
  cardano_blake2b_hash_t*               pool_key_hash = NULL;
  cardano_drep_t*                       drep          = NULL;
  TRY(cardano_certificate_to_stake_vote_delegation(certificate, &value));
  credential = cardano_stake_vote_delegation_cert_get_credential(value);
  if (credential == NULL)
  {
    code = CARDANO_ERROR_POINTER_IS_NULL;
    goto cleanup;
  }
  TRY(serialize_credential(credential, &bytes));
  children      = component_cons(component_leaf(0, 0, bytes), children);
  bytes         = NULL;
  pool_key_hash = cardano_stake_vote_delegation_cert_get_pool_key_hash(value);
  if (pool_key_hash == NULL)
  {
    code = CARDANO_ERROR_POINTER_IS_NULL;
    goto cleanup;
  }
  bytes    = copy_bytes(cardano_blake2b_hash_get_data(pool_key_hash), cardano_blake2b_hash_get_bytes_size(pool_key_hash));
  children = component_cons(component_leaf(0, 0, bytes), children);
  bytes    = NULL;
  drep     = cardano_stake_vote_delegation_cert_get_drep(value);
  if (drep == NULL)
  {
    code = CARDANO_ERROR_POINTER_IS_NULL;
    goto cleanup;
  }
  TRY(serialize_drep(drep, &bytes));
  children = component_cons(component_leaf(0, 0, bytes), children);
  bytes    = NULL;
  *result  = component_node(10, 0, copy_bytes(NULL, 0), copy_bytes(NULL, 0), lean_mk_string(""), component_reverse(children));
  children = lean_box(0);
cleanup:
  lean_dec(children);
  if (bytes != NULL)
    lean_dec(bytes);
  cardano_credential_unref(&credential);
  cardano_blake2b_hash_unref(&pool_key_hash);
  cardano_drep_unref(&drep);
  cardano_stake_vote_delegation_cert_unref(&value);
  return code;
}

static cardano_error_t
build_cert_stake_registration_delegation(lean_object* fields, cardano_certificate_t** result)
{
  cardano_error_t                               code;
  lean_object*                                  nodes[3];
  cardano_stake_registration_delegation_cert_t* value         = NULL;
  cardano_credential_t*                         credential    = NULL;
  cardano_blake2b_hash_t*                       pool_key_hash = NULL;
  TRY(ledger_children(fields, 3, nodes));
  TRY(parse_credential(FIELD_BYTES(nodes[0]), &credential));
  TRY(cardano_blake2b_hash_from_bytes(lean_sarray_cptr(FIELD_BYTES(nodes[1])), lean_sarray_size(FIELD_BYTES(nodes[1])), &pool_key_hash));
  TRY(cardano_stake_registration_delegation_cert_new(credential, pool_key_hash, FIELD_NUMBER(nodes[2]), &value));
  TRY(cardano_certificate_new_stake_registration_delegation(value, result));
cleanup:
  cardano_credential_unref(&credential);
  cardano_blake2b_hash_unref(&pool_key_hash);
  cardano_stake_registration_delegation_cert_unref(&value);
  return code;
}

static cardano_error_t
read_cert_stake_registration_delegation(cardano_certificate_t* certificate, lean_object** result)
{
  cardano_error_t                               code;
  cardano_stake_registration_delegation_cert_t* value         = NULL;
  lean_object*                                  children      = lean_box(0);
  lean_object*                                  bytes         = NULL;
  cardano_credential_t*                         credential    = NULL;
  cardano_blake2b_hash_t*                       pool_key_hash = NULL;
  TRY(cardano_certificate_to_stake_registration_delegation(certificate, &value));
  credential = cardano_stake_registration_delegation_cert_get_credential(value);
  if (credential == NULL)
  {
    code = CARDANO_ERROR_POINTER_IS_NULL;
    goto cleanup;
  }
  TRY(serialize_credential(credential, &bytes));
  children      = component_cons(component_leaf(0, 0, bytes), children);
  bytes         = NULL;
  pool_key_hash = cardano_stake_registration_delegation_cert_get_pool_key_hash(value);
  if (pool_key_hash == NULL)
  {
    code = CARDANO_ERROR_POINTER_IS_NULL;
    goto cleanup;
  }
  bytes    = copy_bytes(cardano_blake2b_hash_get_data(pool_key_hash), cardano_blake2b_hash_get_bytes_size(pool_key_hash));
  children = component_cons(component_leaf(0, 0, bytes), children);
  bytes    = NULL;
  children = component_cons(component_leaf(0, cardano_stake_registration_delegation_cert_get_deposit(value), copy_bytes(NULL, 0)), children);
  *result  = component_node(11, 0, copy_bytes(NULL, 0), copy_bytes(NULL, 0), lean_mk_string(""), component_reverse(children));
  children = lean_box(0);
cleanup:
  lean_dec(children);
  if (bytes != NULL)
    lean_dec(bytes);
  cardano_credential_unref(&credential);
  cardano_blake2b_hash_unref(&pool_key_hash);
  cardano_stake_registration_delegation_cert_unref(&value);
  return code;
}

static cardano_error_t
build_cert_vote_registration_delegation(lean_object* fields, cardano_certificate_t** result)
{
  cardano_error_t                              code;
  lean_object*                                 nodes[3];
  cardano_vote_registration_delegation_cert_t* value      = NULL;
  cardano_credential_t*                        credential = NULL;
  cardano_drep_t*                              drep       = NULL;
  TRY(ledger_children(fields, 3, nodes));
  TRY(parse_credential(FIELD_BYTES(nodes[0]), &credential));
  TRY(parse_drep(FIELD_BYTES(nodes[2]), &drep));
  TRY(cardano_vote_registration_delegation_cert_new(credential, FIELD_NUMBER(nodes[1]), drep, &value));
  TRY(cardano_certificate_new_vote_registration_delegation(value, result));
cleanup:
  cardano_credential_unref(&credential);
  cardano_drep_unref(&drep);
  cardano_vote_registration_delegation_cert_unref(&value);
  return code;
}

static cardano_error_t
read_cert_vote_registration_delegation(cardano_certificate_t* certificate, lean_object** result)
{
  cardano_error_t                              code;
  cardano_vote_registration_delegation_cert_t* value      = NULL;
  lean_object*                                 children   = lean_box(0);
  lean_object*                                 bytes      = NULL;
  cardano_credential_t*                        credential = NULL;
  cardano_drep_t*                              drep       = NULL;
  TRY(cardano_certificate_to_vote_registration_delegation(certificate, &value));
  credential = cardano_vote_registration_delegation_cert_get_credential(value);
  if (credential == NULL)
  {
    code = CARDANO_ERROR_POINTER_IS_NULL;
    goto cleanup;
  }
  TRY(serialize_credential(credential, &bytes));
  children = component_cons(component_leaf(0, 0, bytes), children);
  bytes    = NULL;
  children = component_cons(component_leaf(0, cardano_vote_registration_delegation_cert_get_deposit(value), copy_bytes(NULL, 0)), children);
  drep     = cardano_vote_registration_delegation_cert_get_drep(value);
  if (drep == NULL)
  {
    code = CARDANO_ERROR_POINTER_IS_NULL;
    goto cleanup;
  }
  TRY(serialize_drep(drep, &bytes));
  children = component_cons(component_leaf(0, 0, bytes), children);
  bytes    = NULL;
  *result  = component_node(12, 0, copy_bytes(NULL, 0), copy_bytes(NULL, 0), lean_mk_string(""), component_reverse(children));
  children = lean_box(0);
cleanup:
  lean_dec(children);
  if (bytes != NULL)
    lean_dec(bytes);
  cardano_credential_unref(&credential);
  cardano_drep_unref(&drep);
  cardano_vote_registration_delegation_cert_unref(&value);
  return code;
}

static cardano_error_t
build_cert_stake_vote_registration_delegation(lean_object* fields, cardano_certificate_t** result)
{
  cardano_error_t                                    code;
  lean_object*                                       nodes[4];
  cardano_stake_vote_registration_delegation_cert_t* value         = NULL;
  cardano_credential_t*                              credential    = NULL;
  cardano_drep_t*                                    drep          = NULL;
  cardano_blake2b_hash_t*                            pool_key_hash = NULL;
  TRY(ledger_children(fields, 4, nodes));
  TRY(parse_credential(FIELD_BYTES(nodes[0]), &credential));
  TRY(parse_drep(FIELD_BYTES(nodes[2]), &drep));
  TRY(cardano_blake2b_hash_from_bytes(lean_sarray_cptr(FIELD_BYTES(nodes[3])), lean_sarray_size(FIELD_BYTES(nodes[3])), &pool_key_hash));
  TRY(cardano_stake_vote_registration_delegation_cert_new(credential, FIELD_NUMBER(nodes[1]), drep, pool_key_hash, &value));
  TRY(cardano_certificate_new_stake_vote_registration_delegation(value, result));
cleanup:
  cardano_credential_unref(&credential);
  cardano_drep_unref(&drep);
  cardano_blake2b_hash_unref(&pool_key_hash);
  cardano_stake_vote_registration_delegation_cert_unref(&value);
  return code;
}

static cardano_error_t
read_cert_stake_vote_registration_delegation(cardano_certificate_t* certificate, lean_object** result)
{
  cardano_error_t                                    code;
  cardano_stake_vote_registration_delegation_cert_t* value         = NULL;
  lean_object*                                       children      = lean_box(0);
  lean_object*                                       bytes         = NULL;
  cardano_credential_t*                              credential    = NULL;
  cardano_drep_t*                                    drep          = NULL;
  cardano_blake2b_hash_t*                            pool_key_hash = NULL;
  TRY(cardano_certificate_to_stake_vote_registration_delegation(certificate, &value));
  credential = cardano_stake_vote_registration_delegation_cert_get_credential(value);
  if (credential == NULL)
  {
    code = CARDANO_ERROR_POINTER_IS_NULL;
    goto cleanup;
  }
  TRY(serialize_credential(credential, &bytes));
  children = component_cons(component_leaf(0, 0, bytes), children);
  bytes    = NULL;
  children = component_cons(component_leaf(0, cardano_stake_vote_registration_delegation_cert_get_deposit(value), copy_bytes(NULL, 0)), children);
  drep     = cardano_stake_vote_registration_delegation_cert_get_drep(value);
  if (drep == NULL)
  {
    code = CARDANO_ERROR_POINTER_IS_NULL;
    goto cleanup;
  }
  TRY(serialize_drep(drep, &bytes));
  children      = component_cons(component_leaf(0, 0, bytes), children);
  bytes         = NULL;
  pool_key_hash = cardano_stake_vote_registration_delegation_cert_get_pool_key_hash(value);
  if (pool_key_hash == NULL)
  {
    code = CARDANO_ERROR_POINTER_IS_NULL;
    goto cleanup;
  }
  bytes    = copy_bytes(cardano_blake2b_hash_get_data(pool_key_hash), cardano_blake2b_hash_get_bytes_size(pool_key_hash));
  children = component_cons(component_leaf(0, 0, bytes), children);
  bytes    = NULL;
  *result  = component_node(13, 0, copy_bytes(NULL, 0), copy_bytes(NULL, 0), lean_mk_string(""), component_reverse(children));
  children = lean_box(0);
cleanup:
  lean_dec(children);
  if (bytes != NULL)
    lean_dec(bytes);
  cardano_credential_unref(&credential);
  cardano_drep_unref(&drep);
  cardano_blake2b_hash_unref(&pool_key_hash);
  cardano_stake_vote_registration_delegation_cert_unref(&value);
  return code;
}

static cardano_error_t
build_cert_auth_committee_hot(lean_object* fields, cardano_certificate_t** result)
{
  cardano_error_t                    code;
  lean_object*                       nodes[2];
  cardano_auth_committee_hot_cert_t* value     = NULL;
  cardano_credential_t*              cold_cred = NULL;
  cardano_credential_t*              hot_cred  = NULL;
  TRY(ledger_children(fields, 2, nodes));
  TRY(parse_credential(FIELD_BYTES(nodes[0]), &cold_cred));
  TRY(parse_credential(FIELD_BYTES(nodes[1]), &hot_cred));
  TRY(cardano_auth_committee_hot_cert_new(cold_cred, hot_cred, &value));
  TRY(cardano_certificate_new_auth_committee_hot(value, result));
cleanup:
  cardano_credential_unref(&cold_cred);
  cardano_credential_unref(&hot_cred);
  cardano_auth_committee_hot_cert_unref(&value);
  return code;
}

static cardano_error_t
read_cert_auth_committee_hot(cardano_certificate_t* certificate, lean_object** result)
{
  cardano_error_t                    code;
  cardano_auth_committee_hot_cert_t* value     = NULL;
  lean_object*                       children  = lean_box(0);
  lean_object*                       bytes     = NULL;
  cardano_credential_t*              cold_cred = NULL;
  cardano_credential_t*              hot_cred  = NULL;
  TRY(cardano_certificate_to_auth_committee_hot(certificate, &value));
  TRY(cardano_auth_committee_hot_cert_get_cold_cred(value, &cold_cred));
  if (cold_cred == NULL)
  {
    code = CARDANO_ERROR_POINTER_IS_NULL;
    goto cleanup;
  }
  TRY(serialize_credential(cold_cred, &bytes));
  children = component_cons(component_leaf(0, 0, bytes), children);
  bytes    = NULL;
  TRY(cardano_auth_committee_hot_cert_get_hot_cred(value, &hot_cred));
  if (hot_cred == NULL)
  {
    code = CARDANO_ERROR_POINTER_IS_NULL;
    goto cleanup;
  }
  TRY(serialize_credential(hot_cred, &bytes));
  children = component_cons(component_leaf(0, 0, bytes), children);
  bytes    = NULL;
  *result  = component_node(14, 0, copy_bytes(NULL, 0), copy_bytes(NULL, 0), lean_mk_string(""), component_reverse(children));
  children = lean_box(0);
cleanup:
  lean_dec(children);
  if (bytes != NULL)
    lean_dec(bytes);
  cardano_credential_unref(&cold_cred);
  cardano_credential_unref(&hot_cred);
  cardano_auth_committee_hot_cert_unref(&value);
  return code;
}

static cardano_error_t
build_cert_resign_committee_cold(lean_object* fields, cardano_certificate_t** result)
{
  cardano_error_t                       code;
  lean_object*                          nodes[2];
  cardano_resign_committee_cold_cert_t* value      = NULL;
  cardano_credential_t*                 credential = NULL;
  cardano_anchor_t*                     anchor     = NULL;
  TRY(ledger_children(fields, 2, nodes));
  TRY(parse_credential(FIELD_BYTES(nodes[0]), &credential));
  if (FIELD_KIND(nodes[1]) != 0)
    TRY(parse_anchor(FIELD_BYTES(nodes[1]), &anchor));
  TRY(cardano_resign_committee_cold_cert_new(credential, anchor, &value));
  TRY(cardano_certificate_new_resign_committee_cold(value, result));
cleanup:
  cardano_credential_unref(&credential);
  cardano_anchor_unref(&anchor);
  cardano_resign_committee_cold_cert_unref(&value);
  return code;
}

static cardano_error_t
read_cert_resign_committee_cold(cardano_certificate_t* certificate, lean_object** result)
{
  cardano_error_t                       code;
  cardano_resign_committee_cold_cert_t* value      = NULL;
  lean_object*                          children   = lean_box(0);
  lean_object*                          bytes      = NULL;
  cardano_credential_t*                 credential = NULL;
  cardano_anchor_t*                     anchor     = NULL;
  TRY(cardano_certificate_to_resign_committee_cold(certificate, &value));
  credential = cardano_resign_committee_cold_cert_get_credential(value);
  if (credential == NULL)
  {
    code = CARDANO_ERROR_POINTER_IS_NULL;
    goto cleanup;
  }
  TRY(serialize_credential(credential, &bytes));
  children = component_cons(component_leaf(0, 0, bytes), children);
  bytes    = NULL;
  anchor   = cardano_resign_committee_cold_cert_get_anchor(value);
  if (anchor != NULL)
  {
    TRY(serialize_anchor(anchor, &bytes));
    children = component_cons(component_leaf(1, 0, bytes), children);
    bytes    = NULL;
  }
  else
    children = component_cons(component_leaf(0, 0, copy_bytes(NULL, 0)), children);
  *result  = component_node(15, 0, copy_bytes(NULL, 0), copy_bytes(NULL, 0), lean_mk_string(""), component_reverse(children));
  children = lean_box(0);
cleanup:
  lean_dec(children);
  if (bytes != NULL)
    lean_dec(bytes);
  cardano_credential_unref(&credential);
  cardano_anchor_unref(&anchor);
  cardano_resign_committee_cold_cert_unref(&value);
  return code;
}

static cardano_error_t
build_cert_register_drep(lean_object* fields, cardano_certificate_t** result)
{
  cardano_error_t               code;
  lean_object*                  nodes[3];
  cardano_register_drep_cert_t* value      = NULL;
  cardano_credential_t*         credential = NULL;
  cardano_anchor_t*             anchor     = NULL;
  TRY(ledger_children(fields, 3, nodes));
  TRY(parse_credential(FIELD_BYTES(nodes[0]), &credential));
  if (FIELD_KIND(nodes[2]) != 0)
    TRY(parse_anchor(FIELD_BYTES(nodes[2]), &anchor));
  TRY(cardano_register_drep_cert_new(credential, FIELD_NUMBER(nodes[1]), anchor, &value));
  TRY(cardano_certificate_new_register_drep(value, result));
cleanup:
  cardano_credential_unref(&credential);
  cardano_anchor_unref(&anchor);
  cardano_register_drep_cert_unref(&value);
  return code;
}

static cardano_error_t
read_cert_register_drep(cardano_certificate_t* certificate, lean_object** result)
{
  cardano_error_t               code;
  cardano_register_drep_cert_t* value      = NULL;
  lean_object*                  children   = lean_box(0);
  lean_object*                  bytes      = NULL;
  cardano_credential_t*         credential = NULL;
  cardano_anchor_t*             anchor     = NULL;
  TRY(cardano_certificate_to_register_drep(certificate, &value));
  credential = cardano_register_drep_cert_get_credential(value);
  if (credential == NULL)
  {
    code = CARDANO_ERROR_POINTER_IS_NULL;
    goto cleanup;
  }
  TRY(serialize_credential(credential, &bytes));
  children = component_cons(component_leaf(0, 0, bytes), children);
  bytes    = NULL;
  children = component_cons(component_leaf(0, cardano_register_drep_cert_get_deposit(value), copy_bytes(NULL, 0)), children);
  anchor   = cardano_register_drep_cert_get_anchor(value);
  if (anchor != NULL)
  {
    TRY(serialize_anchor(anchor, &bytes));
    children = component_cons(component_leaf(1, 0, bytes), children);
    bytes    = NULL;
  }
  else
    children = component_cons(component_leaf(0, 0, copy_bytes(NULL, 0)), children);
  *result  = component_node(16, 0, copy_bytes(NULL, 0), copy_bytes(NULL, 0), lean_mk_string(""), component_reverse(children));
  children = lean_box(0);
cleanup:
  lean_dec(children);
  if (bytes != NULL)
    lean_dec(bytes);
  cardano_credential_unref(&credential);
  cardano_anchor_unref(&anchor);
  cardano_register_drep_cert_unref(&value);
  return code;
}

static cardano_error_t
build_cert_unregister_drep(lean_object* fields, cardano_certificate_t** result)
{
  cardano_error_t                 code;
  lean_object*                    nodes[2];
  cardano_unregister_drep_cert_t* value      = NULL;
  cardano_credential_t*           credential = NULL;
  TRY(ledger_children(fields, 2, nodes));
  TRY(parse_credential(FIELD_BYTES(nodes[0]), &credential));
  TRY(cardano_unregister_drep_cert_new(credential, FIELD_NUMBER(nodes[1]), &value));
  TRY(cardano_certificate_new_unregister_drep(value, result));
cleanup:
  cardano_credential_unref(&credential);
  cardano_unregister_drep_cert_unref(&value);
  return code;
}

static cardano_error_t
read_cert_unregister_drep(cardano_certificate_t* certificate, lean_object** result)
{
  cardano_error_t                 code;
  cardano_unregister_drep_cert_t* value      = NULL;
  lean_object*                    children   = lean_box(0);
  lean_object*                    bytes      = NULL;
  cardano_credential_t*           credential = NULL;
  TRY(cardano_certificate_to_unregister_drep(certificate, &value));
  credential = cardano_unregister_drep_cert_get_credential(value);
  if (credential == NULL)
  {
    code = CARDANO_ERROR_POINTER_IS_NULL;
    goto cleanup;
  }
  TRY(serialize_credential(credential, &bytes));
  children = component_cons(component_leaf(0, 0, bytes), children);
  bytes    = NULL;
  children = component_cons(component_leaf(0, cardano_unregister_drep_cert_get_deposit(value), copy_bytes(NULL, 0)), children);
  *result  = component_node(17, 0, copy_bytes(NULL, 0), copy_bytes(NULL, 0), lean_mk_string(""), component_reverse(children));
  children = lean_box(0);
cleanup:
  lean_dec(children);
  if (bytes != NULL)
    lean_dec(bytes);
  cardano_credential_unref(&credential);
  cardano_unregister_drep_cert_unref(&value);
  return code;
}

static cardano_error_t
build_cert_update_drep(lean_object* fields, cardano_certificate_t** result)
{
  cardano_error_t             code;
  lean_object*                nodes[2];
  cardano_update_drep_cert_t* value      = NULL;
  cardano_credential_t*       credential = NULL;
  cardano_anchor_t*           anchor     = NULL;
  TRY(ledger_children(fields, 2, nodes));
  TRY(parse_credential(FIELD_BYTES(nodes[0]), &credential));
  if (FIELD_KIND(nodes[1]) != 0)
    TRY(parse_anchor(FIELD_BYTES(nodes[1]), &anchor));
  TRY(cardano_update_drep_cert_new(credential, anchor, &value));
  TRY(cardano_certificate_new_update_drep(value, result));
cleanup:
  cardano_credential_unref(&credential);
  cardano_anchor_unref(&anchor);
  cardano_update_drep_cert_unref(&value);
  return code;
}

static cardano_error_t
read_cert_update_drep(cardano_certificate_t* certificate, lean_object** result)
{
  cardano_error_t             code;
  cardano_update_drep_cert_t* value      = NULL;
  lean_object*                children   = lean_box(0);
  lean_object*                bytes      = NULL;
  cardano_credential_t*       credential = NULL;
  cardano_anchor_t*           anchor     = NULL;
  TRY(cardano_certificate_to_update_drep(certificate, &value));
  credential = cardano_update_drep_cert_get_credential(value);
  if (credential == NULL)
  {
    code = CARDANO_ERROR_POINTER_IS_NULL;
    goto cleanup;
  }
  TRY(serialize_credential(credential, &bytes));
  children = component_cons(component_leaf(0, 0, bytes), children);
  bytes    = NULL;
  anchor   = cardano_update_drep_cert_get_anchor(value);
  if (anchor != NULL)
  {
    TRY(serialize_anchor(anchor, &bytes));
    children = component_cons(component_leaf(1, 0, bytes), children);
    bytes    = NULL;
  }
  else
    children = component_cons(component_leaf(0, 0, copy_bytes(NULL, 0)), children);
  *result  = component_node(18, 0, copy_bytes(NULL, 0), copy_bytes(NULL, 0), lean_mk_string(""), component_reverse(children));
  children = lean_box(0);
cleanup:
  lean_dec(children);
  if (bytes != NULL)
    lean_dec(bytes);
  cardano_credential_unref(&credential);
  cardano_anchor_unref(&anchor);
  cardano_update_drep_cert_unref(&value);
  return code;
}

static cardano_error_t
build_cert_pool_registration(lean_object* fields, cardano_certificate_t** result)
{
  lean_object*                      nodes[1];
  cardano_pool_params_t*            value = NULL;
  cardano_pool_registration_cert_t* cert  = NULL;
  cardano_error_t                   code;
  TRY(ledger_children(fields, 1, nodes));
  TRY(parse_pool_params(FIELD_BYTES(nodes[0]), &value));
  TRY(cardano_pool_registration_cert_new(value, &cert));
  TRY(cardano_certificate_new_pool_registration(cert, result));
cleanup:
  cardano_pool_registration_cert_unref(&cert);
  cardano_pool_params_unref(&value);
  return code;
}

static cardano_error_t
read_cert_pool_registration(cardano_certificate_t* certificate, lean_object** result)
{
  cardano_pool_params_t*            value = NULL;
  cardano_pool_registration_cert_t* cert  = NULL;
  lean_object*                      bytes = NULL;
  cardano_error_t                   code;
  TRY(cardano_certificate_to_pool_registration(certificate, &cert));
  TRY(cardano_pool_registration_cert_get_params(cert, &value));
  TRY(serialize_pool_params(value, &bytes));
  *result = component_leaf(3, 0, bytes);
  bytes   = NULL;
cleanup:
  if (bytes != NULL)
    lean_dec(bytes);
  cardano_pool_registration_cert_unref(&cert);
  cardano_pool_params_unref(&value);
  return code;
}

static cardano_error_t
build_cert_mir(lean_object* fields, cardano_certificate_t** result)
{
  lean_object*        nodes[1];
  cardano_mir_cert_t* value = NULL;
  cardano_error_t     code;
  TRY(ledger_children(fields, 1, nodes));
  TRY(parse_mir_cert(FIELD_BYTES(nodes[0]), &value));
  TRY(cardano_certificate_new_mir(value, result));
cleanup:
  cardano_mir_cert_unref(&value);
  return code;
}

static cardano_error_t
read_cert_mir(cardano_certificate_t* certificate, lean_object** result)
{
  cardano_mir_cert_t* value = NULL;
  lean_object*        bytes = NULL;
  cardano_error_t     code;
  TRY(cardano_certificate_to_mir(certificate, &value));
  TRY(serialize_mir_cert(value, &bytes));
  *result = component_leaf(6, 0, bytes);
  bytes   = NULL;
cleanup:
  if (bytes != NULL)
    lean_dec(bytes);
  cardano_mir_cert_unref(&value);
  return code;
}

static cardano_error_t
build_certificate(lean_object* fields, cardano_certificate_t** result)
{
  switch (FIELD_KIND(fields))
  {
    case 3:
      return build_cert_pool_registration(fields, result);
    case 6:
      return build_cert_mir(fields, result);
    case 0:
      return build_cert_stake_registration(fields, result);
    case 1:
      return build_cert_stake_deregistration(fields, result);
    case 2:
      return build_cert_stake_delegation(fields, result);
    case 4:
      return build_cert_pool_retirement(fields, result);
    case 5:
      return build_cert_genesis_key_delegation(fields, result);
    case 7:
      return build_cert_registration(fields, result);
    case 8:
      return build_cert_unregistration(fields, result);
    case 9:
      return build_cert_vote_delegation(fields, result);
    case 10:
      return build_cert_stake_vote_delegation(fields, result);
    case 11:
      return build_cert_stake_registration_delegation(fields, result);
    case 12:
      return build_cert_vote_registration_delegation(fields, result);
    case 13:
      return build_cert_stake_vote_registration_delegation(fields, result);
    case 14:
      return build_cert_auth_committee_hot(fields, result);
    case 15:
      return build_cert_resign_committee_cold(fields, result);
    case 16:
      return build_cert_register_drep(fields, result);
    case 17:
      return build_cert_unregister_drep(fields, result);
    case 18:
      return build_cert_update_drep(fields, result);
    default:
      return CARDANO_ERROR_INVALID_ARGUMENT;
  }
}

static cardano_error_t
read_certificate(cardano_certificate_t* value, lean_object** result)
{
  cardano_cert_type_t kind;
  cardano_error_t     code = cardano_cert_get_type(value, &kind);
  if (code != CARDANO_SUCCESS)
    return code;
  switch (kind)
  {
    case 0:
      return read_cert_stake_registration(value, result);
    case 1:
      return read_cert_stake_deregistration(value, result);
    case 2:
      return read_cert_stake_delegation(value, result);
    case 4:
      return read_cert_pool_retirement(value, result);
    case 5:
      return read_cert_genesis_key_delegation(value, result);
    case 7:
      return read_cert_registration(value, result);
    case 8:
      return read_cert_unregistration(value, result);
    case 9:
      return read_cert_vote_delegation(value, result);
    case 10:
      return read_cert_stake_vote_delegation(value, result);
    case 11:
      return read_cert_stake_registration_delegation(value, result);
    case 12:
      return read_cert_vote_registration_delegation(value, result);
    case 13:
      return read_cert_stake_vote_registration_delegation(value, result);
    case 14:
      return read_cert_auth_committee_hot(value, result);
    case 15:
      return read_cert_resign_committee_cold(value, result);
    case 16:
      return read_cert_register_drep(value, result);
    case 17:
      return read_cert_unregister_drep(value, result);
    case 18:
      return read_cert_update_drep(value, result);
    case 3:
      return read_cert_pool_registration(value, result);
    case 6:
      return read_cert_mir(value, result);
    default:
      return CARDANO_ERROR_INVALID_ARGUMENT;
  }
}

static cardano_error_t
build_certificate_set(lean_object* fields, cardano_certificate_set_t** result)
{
  cardano_certificate_set_t* value       = NULL;
  cardano_certificate_t*     certificate = NULL;
  cardano_error_t            code;
  TRY(cardano_certificate_set_new(&value));
  for (lean_object* list = FIELD_CHILDREN(fields); !lean_is_scalar(list); list = lean_ctor_get(list, 1))
  {
    TRY(parse_certificate(FIELD_BYTES(lean_ctor_get(list, 0)), &certificate));
    TRY(cardano_certificate_set_add(value, certificate));
    cardano_certificate_unref(&certificate);
    certificate = NULL;
  }
  *result = value;
  value   = NULL;
cleanup:
  cardano_certificate_unref(&certificate);
  cardano_certificate_set_unref(&value);
  return code;
}

static cardano_error_t
read_certificate_set(cardano_certificate_set_t* value, lean_object** result)
{
  cardano_certificate_t* certificate = NULL;
  lean_object*           children    = lean_box(0);
  lean_object*           bytes       = NULL;
  cardano_error_t        code        = CARDANO_SUCCESS;
  for (size_t i = 0; i < cardano_certificate_set_get_length(value); ++i)
  {
    TRY(cardano_certificate_set_get(value, i, &certificate));
    TRY(serialize_certificate(certificate, &bytes));
    children = component_cons(component_leaf(0, 0, bytes), children);
    bytes    = NULL;
    cardano_certificate_unref(&certificate);
    certificate = NULL;
  }
  *result  = component_node(0, 0, copy_bytes(NULL, 0), copy_bytes(NULL, 0), lean_mk_string(""), component_reverse(children));
  children = lean_box(0);
cleanup:
  lean_dec(children);
  if (bytes != NULL)
    lean_dec(bytes);
  cardano_certificate_unref(&certificate);
  return code;
}

/* VOTING PROCEDURES *********************************************************/
static cardano_error_t
build_voting_procedures(lean_object* fields, cardano_voting_procedures_t** result)
{
  cardano_voting_procedures_t*    value      = NULL;
  cardano_voter_t*                voter      = NULL;
  cardano_credential_t*           credential = NULL;
  cardano_blake2b_hash_t*         hash       = NULL;
  cardano_governance_action_id_t* action     = NULL;
  cardano_voting_procedure_t*     procedure  = NULL;
  cardano_anchor_t*               anchor     = NULL;
  cardano_error_t                 code;
  TRY(cardano_voting_procedures_new(&value));
  for (lean_object* list = FIELD_CHILDREN(fields); !lean_is_scalar(list); list = lean_ctor_get(list, 1))
  {
    lean_object* entry = lean_ctor_get(list, 0);
    lean_object* children[1];
    TRY(ledger_children(entry, 1, children));
    lean_object* vote = children[0];
    uint64_t     kind = FIELD_KIND(entry);
    if (kind > 4 || FIELD_KIND(vote) > 2)
    {
      code = CARDANO_ERROR_INVALID_ARGUMENT;
      goto cleanup;
    }
    lean_object* credential_fields = component_leaf(kind == 1 || kind == 3 ? 1 : 0, 0, copy_bytes(lean_sarray_cptr(FIELD_BYTES(entry)), lean_sarray_size(FIELD_BYTES(entry))));
    code                           = build_credential(credential_fields, &credential);
    lean_dec(credential_fields);
    if (code != CARDANO_SUCCESS)
      goto cleanup;
    TRY(cardano_voter_new((cardano_voter_type_t)kind, credential, &voter));
    TRY(cardano_blake2b_hash_from_bytes(lean_sarray_cptr(FIELD_EXTRA(entry)), lean_sarray_size(FIELD_EXTRA(entry)), &hash));
    TRY(cardano_governance_action_id_new(hash, FIELD_NUMBER(entry), &action));
    if (lean_sarray_size(FIELD_BYTES(vote)) != 0)
      TRY(parse_anchor(FIELD_BYTES(vote), &anchor));
    TRY(cardano_voting_procedure_new((cardano_vote_t)FIELD_KIND(vote), anchor, &procedure));
    TRY(cardano_voting_procedures_insert(value, voter, action, procedure));
    cardano_voter_unref(&voter);
    voter = NULL;
    cardano_credential_unref(&credential);
    credential = NULL;
    cardano_blake2b_hash_unref(&hash);
    hash = NULL;
    cardano_governance_action_id_unref(&action);
    action = NULL;
    cardano_voting_procedure_unref(&procedure);
    procedure = NULL;
    cardano_anchor_unref(&anchor);
    anchor = NULL;
  }
  *result = value;
  value   = NULL;
cleanup:
  cardano_voter_unref(&voter);
  cardano_credential_unref(&credential);
  cardano_blake2b_hash_unref(&hash);
  cardano_governance_action_id_unref(&action);
  cardano_voting_procedure_unref(&procedure);
  cardano_anchor_unref(&anchor);
  cardano_voting_procedures_unref(&value);
  return code;
}

static cardano_error_t
read_voting_procedures(cardano_voting_procedures_t* value, lean_object** result)
{
  cardano_voter_list_t*                voters     = NULL;
  cardano_governance_action_id_list_t* actions    = NULL;
  cardano_voter_t*                     voter      = NULL;
  cardano_credential_t*                credential = NULL;
  cardano_blake2b_hash_t*              voter_hash = NULL;
  cardano_governance_action_id_t*      action     = NULL;
  cardano_voting_procedure_t*          procedure  = NULL;
  cardano_anchor_t*                    anchor     = NULL;
  lean_object*                         children   = lean_box(0);
  lean_object*                         bytes      = NULL;
  cardano_error_t                      code;
  TRY(cardano_voting_procedures_get_voters(value, &voters));
  for (size_t i = 0; i < cardano_voter_list_get_length(voters); ++i)
  {
    TRY(cardano_voter_list_get(voters, i, &voter));
    cardano_voter_type_t kind;
    TRY(cardano_voter_get_type(voter, &kind));
    credential = cardano_voter_get_credential(voter);
    if (credential == NULL)
    {
      code = CARDANO_ERROR_POINTER_IS_NULL;
      goto cleanup;
    }
    voter_hash = cardano_credential_get_hash(credential);
    if (voter_hash == NULL)
    {
      code = CARDANO_ERROR_POINTER_IS_NULL;
      goto cleanup;
    }
    TRY(cardano_voting_procedures_get_governance_ids_by_voter(value, voter, &actions));
    if (actions == NULL)
    {
      code = CARDANO_ERROR_POINTER_IS_NULL;
      goto cleanup;
    }
    for (size_t j = 0; j < cardano_governance_action_id_list_get_length(actions); ++j)
    {
      TRY(cardano_governance_action_id_list_get(actions, j, &action));
      uint64_t index;
      TRY(cardano_governance_action_id_get_index(action, &index));
      procedure = cardano_voting_procedures_get(value, voter, action);
      if (procedure == NULL)
      {
        code = CARDANO_ERROR_POINTER_IS_NULL;
        goto cleanup;
      }
      anchor = cardano_voting_procedure_get_anchor(procedure);
      if (anchor != NULL)
        TRY(serialize_anchor(anchor, &bytes));
      else
        bytes = copy_bytes(NULL, 0);
      lean_object* vote = component_leaf(cardano_voting_procedure_get_vote(procedure), 0, bytes);
      bytes             = NULL;
      children          = component_cons(component_node(kind, index, copy_bytes(cardano_blake2b_hash_get_data(voter_hash), cardano_blake2b_hash_get_bytes_size(voter_hash)), copy_bytes(cardano_governance_action_id_get_hash_bytes(action), cardano_governance_action_id_get_hash_bytes_size(action)), lean_mk_string(""), component_cons(vote, lean_box(0))), children);
      cardano_governance_action_id_unref(&action);
      action = NULL;
      cardano_voting_procedure_unref(&procedure);
      procedure = NULL;
      cardano_anchor_unref(&anchor);
      anchor = NULL;
    }
    cardano_governance_action_id_list_unref(&actions);
    actions = NULL;
    cardano_voter_unref(&voter);
    voter = NULL;
    cardano_credential_unref(&credential);
    credential = NULL;
    cardano_blake2b_hash_unref(&voter_hash);
    voter_hash = NULL;
  }
  *result  = component_node(0, 0, copy_bytes(NULL, 0), copy_bytes(NULL, 0), lean_mk_string(""), component_reverse(children));
  children = lean_box(0);
cleanup:
  lean_dec(children);
  if (bytes != NULL)
    lean_dec(bytes);
  cardano_voter_list_unref(&voters);
  cardano_governance_action_id_list_unref(&actions);
  cardano_voter_unref(&voter);
  cardano_credential_unref(&credential);
  cardano_blake2b_hash_unref(&voter_hash);
  cardano_governance_action_id_unref(&action);
  cardano_voting_procedure_unref(&procedure);
  cardano_anchor_unref(&anchor);
  return code;
}
#endif
