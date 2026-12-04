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

#ifndef COMETA_PROPOSALS_H
#define COMETA_PROPOSALS_H
/* CODECS *******************************************************************/
/* No handles escape: borrowed Lean inputs are read synchronously and every
 * acquired native getter reference is released after its snapshot is copied. */
static cardano_error_t check_governance_action_id_reader(cardano_cbor_reader_t* reader);
static cardano_error_t check_constitution_reader(cardano_cbor_reader_t* reader);
static cardano_error_t check_proposed_param_updates_reader(cardano_cbor_reader_t* reader);
static cardano_error_t check_update_reader(cardano_cbor_reader_t* reader);
static cardano_error_t check_credential_set_reader(cardano_cbor_reader_t* reader);
static cardano_error_t check_committee_members_map_reader(cardano_cbor_reader_t* reader);
static cardano_error_t check_parameter_change_action_reader(cardano_cbor_reader_t* reader);
static cardano_error_t check_hard_fork_initiation_action_reader(cardano_cbor_reader_t* reader);
static cardano_error_t check_treasury_withdrawals_action_reader(cardano_cbor_reader_t* reader);
static cardano_error_t check_no_confidence_action_reader(cardano_cbor_reader_t* reader);
static cardano_error_t check_update_committee_action_reader(cardano_cbor_reader_t* reader);
static cardano_error_t check_new_constitution_action_reader(cardano_cbor_reader_t* reader);
static cardano_error_t check_info_action_reader(cardano_cbor_reader_t* reader);
static cardano_error_t check_proposal_procedure_reader(cardano_cbor_reader_t* reader);
static cardano_error_t check_proposal_procedure_set_reader(cardano_cbor_reader_t* reader);

static cardano_error_t
parse_governance_action_id(lean_object* bytes, cardano_governance_action_id_t** result)
{
  cardano_cbor_reader_t* reader = cardano_cbor_reader_new(lean_sarray_cptr(bytes), lean_sarray_size(bytes));
  if (reader == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_error_t code = check_governance_action_id_reader(reader);
  if (code == CARDANO_SUCCESS)
    code = require_end(reader);
  cardano_cbor_reader_unref(&reader);
  if (code != CARDANO_SUCCESS)
    return code;
  reader = cardano_cbor_reader_new(lean_sarray_cptr(bytes), lean_sarray_size(bytes));
  if (reader == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  code = cardano_governance_action_id_from_cbor(reader, result);
  if (code == CARDANO_SUCCESS)
    code = require_end(reader);
  cardano_cbor_reader_unref(&reader);
  return code;
}

static cardano_error_t
serialize_governance_action_id(cardano_governance_action_id_t* value, lean_object** result)
{
  cardano_cbor_writer_t* writer = cardano_cbor_writer_new();
  if (writer == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_error_t code = cardano_governance_action_id_to_cbor(value, writer);
  if (code == CARDANO_SUCCESS)
    code = component_writer_bytes(writer, result);
  cardano_cbor_writer_unref(&writer);
  return code;
}

static cardano_error_t
parse_constitution(lean_object* bytes, cardano_constitution_t** result)
{
  cardano_cbor_reader_t* reader = cardano_cbor_reader_new(lean_sarray_cptr(bytes), lean_sarray_size(bytes));
  if (reader == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_error_t code = check_constitution_reader(reader);
  if (code == CARDANO_SUCCESS)
    code = require_end(reader);
  cardano_cbor_reader_unref(&reader);
  if (code != CARDANO_SUCCESS)
    return code;
  reader = cardano_cbor_reader_new(lean_sarray_cptr(bytes), lean_sarray_size(bytes));
  if (reader == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  code = cardano_constitution_from_cbor(reader, result);
  if (code == CARDANO_SUCCESS)
    code = require_end(reader);
  cardano_cbor_reader_unref(&reader);
  return code;
}

static cardano_error_t
serialize_constitution(cardano_constitution_t* value, lean_object** result)
{
  cardano_cbor_writer_t* writer = cardano_cbor_writer_new();
  if (writer == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_error_t code = cardano_constitution_to_cbor(value, writer);
  if (code == CARDANO_SUCCESS)
    code = component_writer_bytes(writer, result);
  cardano_cbor_writer_unref(&writer);
  return code;
}

static cardano_error_t
parse_proposed_param_updates(lean_object* bytes, cardano_proposed_param_updates_t** result)
{
  cardano_cbor_reader_t* reader = cardano_cbor_reader_new(lean_sarray_cptr(bytes), lean_sarray_size(bytes));
  if (reader == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_error_t code = check_proposed_param_updates_reader(reader);
  if (code == CARDANO_SUCCESS)
    code = require_end(reader);
  cardano_cbor_reader_unref(&reader);
  if (code != CARDANO_SUCCESS)
    return code;
  reader = cardano_cbor_reader_new(lean_sarray_cptr(bytes), lean_sarray_size(bytes));
  if (reader == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  code = cardano_proposed_param_updates_from_cbor(reader, result);
  if (code == CARDANO_SUCCESS)
    code = require_end(reader);
  cardano_cbor_reader_unref(&reader);
  return code;
}

static cardano_error_t
serialize_proposed_param_updates(cardano_proposed_param_updates_t* value, lean_object** result)
{
  cardano_cbor_writer_t* writer = cardano_cbor_writer_new();
  if (writer == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_error_t code = cardano_proposed_param_updates_to_cbor(value, writer);
  if (code == CARDANO_SUCCESS)
    code = component_writer_bytes(writer, result);
  cardano_cbor_writer_unref(&writer);
  return code;
}

static cardano_error_t
parse_update(lean_object* bytes, cardano_update_t** result)
{
  cardano_cbor_reader_t* reader = cardano_cbor_reader_new(lean_sarray_cptr(bytes), lean_sarray_size(bytes));
  if (reader == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_error_t code = check_update_reader(reader);
  if (code == CARDANO_SUCCESS)
    code = require_end(reader);
  cardano_cbor_reader_unref(&reader);
  if (code != CARDANO_SUCCESS)
    return code;
  reader = cardano_cbor_reader_new(lean_sarray_cptr(bytes), lean_sarray_size(bytes));
  if (reader == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  code = cardano_update_from_cbor(reader, result);
  if (code == CARDANO_SUCCESS)
    code = require_end(reader);
  cardano_cbor_reader_unref(&reader);
  return code;
}

static cardano_error_t
serialize_update(cardano_update_t* value, lean_object** result)
{
  cardano_cbor_writer_t* writer = cardano_cbor_writer_new();
  if (writer == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_error_t code = cardano_update_to_cbor(value, writer);
  if (code == CARDANO_SUCCESS)
    code = component_writer_bytes(writer, result);
  cardano_cbor_writer_unref(&writer);
  return code;
}

static cardano_error_t
parse_credential_set(lean_object* bytes, cardano_credential_set_t** result)
{
  cardano_cbor_reader_t* reader = cardano_cbor_reader_new(lean_sarray_cptr(bytes), lean_sarray_size(bytes));
  if (reader == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_error_t code = check_credential_set_reader(reader);
  if (code == CARDANO_SUCCESS)
    code = require_end(reader);
  cardano_cbor_reader_unref(&reader);
  if (code != CARDANO_SUCCESS)
    return code;
  reader = cardano_cbor_reader_new(lean_sarray_cptr(bytes), lean_sarray_size(bytes));
  if (reader == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  code = cardano_credential_set_from_cbor(reader, result);
  if (code == CARDANO_SUCCESS)
    code = require_end(reader);
  cardano_cbor_reader_unref(&reader);
  return code;
}

static cardano_error_t
serialize_credential_set(cardano_credential_set_t* value, lean_object** result)
{
  cardano_cbor_writer_t* writer = cardano_cbor_writer_new();
  if (writer == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_error_t code = cardano_credential_set_to_cbor(value, writer);
  if (code == CARDANO_SUCCESS)
    code = component_writer_bytes(writer, result);
  cardano_cbor_writer_unref(&writer);
  return code;
}

static cardano_error_t
parse_committee_members_map(lean_object* bytes, cardano_committee_members_map_t** result)
{
  cardano_cbor_reader_t* reader = cardano_cbor_reader_new(lean_sarray_cptr(bytes), lean_sarray_size(bytes));
  if (reader == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_error_t code = check_committee_members_map_reader(reader);
  if (code == CARDANO_SUCCESS)
    code = require_end(reader);
  cardano_cbor_reader_unref(&reader);
  if (code != CARDANO_SUCCESS)
    return code;
  reader = cardano_cbor_reader_new(lean_sarray_cptr(bytes), lean_sarray_size(bytes));
  if (reader == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  code = cardano_committee_members_map_from_cbor(reader, result);
  if (code == CARDANO_SUCCESS)
    code = require_end(reader);
  cardano_cbor_reader_unref(&reader);
  return code;
}

static cardano_error_t
serialize_committee_members_map(cardano_committee_members_map_t* value, lean_object** result)
{
  cardano_cbor_writer_t* writer = cardano_cbor_writer_new();
  if (writer == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_error_t code = cardano_committee_members_map_to_cbor(value, writer);
  if (code == CARDANO_SUCCESS)
    code = component_writer_bytes(writer, result);
  cardano_cbor_writer_unref(&writer);
  return code;
}

static cardano_error_t
parse_parameter_change_action(lean_object* bytes, cardano_parameter_change_action_t** result)
{
  cardano_cbor_reader_t* reader = cardano_cbor_reader_new(lean_sarray_cptr(bytes), lean_sarray_size(bytes));
  if (reader == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_error_t code = check_parameter_change_action_reader(reader);
  if (code == CARDANO_SUCCESS)
    code = require_end(reader);
  cardano_cbor_reader_unref(&reader);
  if (code != CARDANO_SUCCESS)
    return code;
  reader = cardano_cbor_reader_new(lean_sarray_cptr(bytes), lean_sarray_size(bytes));
  if (reader == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  code = cardano_parameter_change_action_from_cbor(reader, result);
  if (code == CARDANO_SUCCESS)
    code = require_end(reader);
  cardano_cbor_reader_unref(&reader);
  return code;
}

static cardano_error_t
serialize_parameter_change_action(cardano_parameter_change_action_t* value, lean_object** result)
{
  cardano_cbor_writer_t* writer = cardano_cbor_writer_new();
  if (writer == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_error_t code = cardano_parameter_change_action_to_cbor(value, writer);
  if (code == CARDANO_SUCCESS)
    code = component_writer_bytes(writer, result);
  cardano_cbor_writer_unref(&writer);
  return code;
}

static cardano_error_t
parse_hard_fork_initiation_action(lean_object* bytes, cardano_hard_fork_initiation_action_t** result)
{
  cardano_cbor_reader_t* reader = cardano_cbor_reader_new(lean_sarray_cptr(bytes), lean_sarray_size(bytes));
  if (reader == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_error_t code = check_hard_fork_initiation_action_reader(reader);
  if (code == CARDANO_SUCCESS)
    code = require_end(reader);
  cardano_cbor_reader_unref(&reader);
  if (code != CARDANO_SUCCESS)
    return code;
  reader = cardano_cbor_reader_new(lean_sarray_cptr(bytes), lean_sarray_size(bytes));
  if (reader == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  code = cardano_hard_fork_initiation_action_from_cbor(reader, result);
  if (code == CARDANO_SUCCESS)
    code = require_end(reader);
  cardano_cbor_reader_unref(&reader);
  return code;
}

static cardano_error_t
serialize_hard_fork_initiation_action(cardano_hard_fork_initiation_action_t* value, lean_object** result)
{
  cardano_cbor_writer_t* writer = cardano_cbor_writer_new();
  if (writer == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_error_t code = cardano_hard_fork_initiation_action_to_cbor(value, writer);
  if (code == CARDANO_SUCCESS)
    code = component_writer_bytes(writer, result);
  cardano_cbor_writer_unref(&writer);
  return code;
}

static cardano_error_t
parse_treasury_withdrawals_action(lean_object* bytes, cardano_treasury_withdrawals_action_t** result)
{
  cardano_cbor_reader_t* reader = cardano_cbor_reader_new(lean_sarray_cptr(bytes), lean_sarray_size(bytes));
  if (reader == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_error_t code = check_treasury_withdrawals_action_reader(reader);
  if (code == CARDANO_SUCCESS)
    code = require_end(reader);
  cardano_cbor_reader_unref(&reader);
  if (code != CARDANO_SUCCESS)
    return code;
  reader = cardano_cbor_reader_new(lean_sarray_cptr(bytes), lean_sarray_size(bytes));
  if (reader == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  code = cardano_treasury_withdrawals_action_from_cbor(reader, result);
  if (code == CARDANO_SUCCESS)
    code = require_end(reader);
  cardano_cbor_reader_unref(&reader);
  return code;
}

static cardano_error_t
serialize_treasury_withdrawals_action(cardano_treasury_withdrawals_action_t* value, lean_object** result)
{
  cardano_cbor_writer_t* writer = cardano_cbor_writer_new();
  if (writer == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_error_t code = cardano_treasury_withdrawals_action_to_cbor(value, writer);
  if (code == CARDANO_SUCCESS)
    code = component_writer_bytes(writer, result);
  cardano_cbor_writer_unref(&writer);
  return code;
}

static cardano_error_t
parse_no_confidence_action(lean_object* bytes, cardano_no_confidence_action_t** result)
{
  cardano_cbor_reader_t* reader = cardano_cbor_reader_new(lean_sarray_cptr(bytes), lean_sarray_size(bytes));
  if (reader == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_error_t code = check_no_confidence_action_reader(reader);
  if (code == CARDANO_SUCCESS)
    code = require_end(reader);
  cardano_cbor_reader_unref(&reader);
  if (code != CARDANO_SUCCESS)
    return code;
  reader = cardano_cbor_reader_new(lean_sarray_cptr(bytes), lean_sarray_size(bytes));
  if (reader == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  code = cardano_no_confidence_action_from_cbor(reader, result);
  if (code == CARDANO_SUCCESS)
    code = require_end(reader);
  cardano_cbor_reader_unref(&reader);
  return code;
}

static cardano_error_t
serialize_no_confidence_action(cardano_no_confidence_action_t* value, lean_object** result)
{
  cardano_cbor_writer_t* writer = cardano_cbor_writer_new();
  if (writer == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_error_t code = cardano_no_confidence_action_to_cbor(value, writer);
  if (code == CARDANO_SUCCESS)
    code = component_writer_bytes(writer, result);
  cardano_cbor_writer_unref(&writer);
  return code;
}

static cardano_error_t
parse_update_committee_action(lean_object* bytes, cardano_update_committee_action_t** result)
{
  cardano_cbor_reader_t* reader = cardano_cbor_reader_new(lean_sarray_cptr(bytes), lean_sarray_size(bytes));
  if (reader == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_error_t code = check_update_committee_action_reader(reader);
  if (code == CARDANO_SUCCESS)
    code = require_end(reader);
  cardano_cbor_reader_unref(&reader);
  if (code != CARDANO_SUCCESS)
    return code;
  reader = cardano_cbor_reader_new(lean_sarray_cptr(bytes), lean_sarray_size(bytes));
  if (reader == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  code = cardano_update_committee_action_from_cbor(reader, result);
  if (code == CARDANO_SUCCESS)
    code = require_end(reader);
  cardano_cbor_reader_unref(&reader);
  return code;
}

static cardano_error_t
serialize_update_committee_action(cardano_update_committee_action_t* value, lean_object** result)
{
  cardano_cbor_writer_t* writer = cardano_cbor_writer_new();
  if (writer == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_error_t code = cardano_update_committee_action_to_cbor(value, writer);
  if (code == CARDANO_SUCCESS)
    code = component_writer_bytes(writer, result);
  cardano_cbor_writer_unref(&writer);
  return code;
}

static cardano_error_t
parse_new_constitution_action(lean_object* bytes, cardano_new_constitution_action_t** result)
{
  cardano_cbor_reader_t* reader = cardano_cbor_reader_new(lean_sarray_cptr(bytes), lean_sarray_size(bytes));
  if (reader == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_error_t code = check_new_constitution_action_reader(reader);
  if (code == CARDANO_SUCCESS)
    code = require_end(reader);
  cardano_cbor_reader_unref(&reader);
  if (code != CARDANO_SUCCESS)
    return code;
  reader = cardano_cbor_reader_new(lean_sarray_cptr(bytes), lean_sarray_size(bytes));
  if (reader == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  code = cardano_new_constitution_action_from_cbor(reader, result);
  if (code == CARDANO_SUCCESS)
    code = require_end(reader);
  cardano_cbor_reader_unref(&reader);
  return code;
}

static cardano_error_t
serialize_new_constitution_action(cardano_new_constitution_action_t* value, lean_object** result)
{
  cardano_cbor_writer_t* writer = cardano_cbor_writer_new();
  if (writer == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_error_t code = cardano_new_constitution_action_to_cbor(value, writer);
  if (code == CARDANO_SUCCESS)
    code = component_writer_bytes(writer, result);
  cardano_cbor_writer_unref(&writer);
  return code;
}

static cardano_error_t
parse_info_action(lean_object* bytes, cardano_info_action_t** result)
{
  cardano_cbor_reader_t* reader = cardano_cbor_reader_new(lean_sarray_cptr(bytes), lean_sarray_size(bytes));
  if (reader == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_error_t code = check_info_action_reader(reader);
  if (code == CARDANO_SUCCESS)
    code = require_end(reader);
  cardano_cbor_reader_unref(&reader);
  if (code != CARDANO_SUCCESS)
    return code;
  reader = cardano_cbor_reader_new(lean_sarray_cptr(bytes), lean_sarray_size(bytes));
  if (reader == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  code = cardano_info_action_from_cbor(reader, result);
  if (code == CARDANO_SUCCESS)
    code = require_end(reader);
  cardano_cbor_reader_unref(&reader);
  return code;
}

static cardano_error_t
serialize_info_action(cardano_info_action_t* value, lean_object** result)
{
  cardano_cbor_writer_t* writer = cardano_cbor_writer_new();
  if (writer == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_error_t code = cardano_info_action_to_cbor(value, writer);
  if (code == CARDANO_SUCCESS)
    code = component_writer_bytes(writer, result);
  cardano_cbor_writer_unref(&writer);
  return code;
}

static cardano_error_t
parse_proposal_procedure(lean_object* bytes, cardano_proposal_procedure_t** result)
{
  cardano_cbor_reader_t* reader = cardano_cbor_reader_new(lean_sarray_cptr(bytes), lean_sarray_size(bytes));
  if (reader == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_error_t code = check_proposal_procedure_reader(reader);
  if (code == CARDANO_SUCCESS)
    code = require_end(reader);
  cardano_cbor_reader_unref(&reader);
  if (code != CARDANO_SUCCESS)
    return code;
  reader = cardano_cbor_reader_new(lean_sarray_cptr(bytes), lean_sarray_size(bytes));
  if (reader == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  code = cardano_proposal_procedure_from_cbor(reader, result);
  if (code == CARDANO_SUCCESS)
    code = require_end(reader);
  cardano_cbor_reader_unref(&reader);
  return code;
}

static cardano_error_t
serialize_proposal_procedure(cardano_proposal_procedure_t* value, lean_object** result)
{
  cardano_cbor_writer_t* writer = cardano_cbor_writer_new();
  if (writer == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_error_t code = cardano_proposal_procedure_to_cbor(value, writer);
  if (code == CARDANO_SUCCESS)
    code = component_writer_bytes(writer, result);
  cardano_cbor_writer_unref(&writer);
  return code;
}

static cardano_error_t
parse_proposal_procedure_set(lean_object* bytes, cardano_proposal_procedure_set_t** result)
{
  cardano_cbor_reader_t* reader = cardano_cbor_reader_new(lean_sarray_cptr(bytes), lean_sarray_size(bytes));
  if (reader == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_error_t code = check_proposal_procedure_set_reader(reader);
  if (code == CARDANO_SUCCESS)
    code = require_end(reader);
  cardano_cbor_reader_unref(&reader);
  if (code != CARDANO_SUCCESS)
    return code;
  reader = cardano_cbor_reader_new(lean_sarray_cptr(bytes), lean_sarray_size(bytes));
  if (reader == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  code = cardano_proposal_procedure_set_from_cbor(reader, result);
  if (code == CARDANO_SUCCESS)
    code = require_end(reader);
  cardano_cbor_reader_unref(&reader);
  return code;
}

static cardano_error_t
serialize_proposal_procedure_set(cardano_proposal_procedure_set_t* value, lean_object** result)
{
  cardano_cbor_writer_t* writer = cardano_cbor_writer_new();
  if (writer == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_error_t code = cardano_proposal_procedure_set_to_cbor(value, writer);
  if (code == CARDANO_SUCCESS)
    code = component_writer_bytes(writer, result);
  cardano_cbor_writer_unref(&writer);
  return code;
}

/* CONSTITUTION *********************************************************/
static cardano_error_t
build_constitution(lean_object* fields, cardano_constitution_t** result)
{
  cardano_error_t         code;
  lean_object*            nodes[2];
  cardano_anchor_t*       anchor      = NULL;
  cardano_blake2b_hash_t* script_hash = NULL;
  TRY(ledger_children(fields, 2, nodes));
  TRY(parse_anchor(FIELD_BYTES(nodes[0]), &anchor));
  if (lean_sarray_size(FIELD_BYTES(nodes[1])) != 0)
  {
    TRY(cardano_blake2b_hash_from_bytes(lean_sarray_cptr(FIELD_BYTES(nodes[1])), lean_sarray_size(FIELD_BYTES(nodes[1])), &script_hash));
  }
  TRY(cardano_constitution_new(anchor, script_hash, result));
cleanup:
  cardano_anchor_unref(&anchor);
  cardano_blake2b_hash_unref(&script_hash);
  return code;
}

static cardano_error_t
read_constitution(cardano_constitution_t* value, lean_object** result)
{
  cardano_error_t         code        = CARDANO_SUCCESS;
  lean_object*            bytes       = NULL;
  lean_object*            children    = lean_box(0);
  cardano_anchor_t*       anchor      = NULL;
  cardano_blake2b_hash_t* script_hash = NULL;
  anchor                              = cardano_constitution_get_anchor(value);
  if (anchor == NULL)
  {
    code = CARDANO_ERROR_POINTER_IS_NULL;
    goto cleanup;
  }
  TRY(serialize_anchor(anchor, &bytes));
  children    = component_cons(component_leaf(0, 0, bytes), children);
  bytes       = NULL;
  script_hash = cardano_constitution_get_script_hash(value);
  if (script_hash == NULL)
    bytes = copy_bytes(NULL, 0);
  else
  {
    bytes = copy_bytes(cardano_blake2b_hash_get_data(script_hash), cardano_blake2b_hash_get_bytes_size(script_hash));
  }
  children = component_cons(component_leaf(0, 0, bytes), children);
  bytes    = NULL;
  *result  = component_node(47, 0, copy_bytes(NULL, 0), copy_bytes(NULL, 0), lean_mk_string(""), component_reverse(children));
  children = lean_box(0);
cleanup:
  cardano_anchor_unref(&anchor);
  cardano_blake2b_hash_unref(&script_hash);
  lean_dec(children);
  if (bytes != NULL)
    lean_dec(bytes);
  return code;
}

/* GOVERNANCE_ACTION_ID *********************************************************/
static cardano_error_t
build_governance_action_id(lean_object* fields, cardano_governance_action_id_t** result)
{
  cardano_error_t         code;
  lean_object*            nodes[2];
  cardano_blake2b_hash_t* hash = NULL;
  TRY(ledger_children(fields, 2, nodes));
  TRY(cardano_blake2b_hash_from_bytes(lean_sarray_cptr(FIELD_BYTES(nodes[0])), lean_sarray_size(FIELD_BYTES(nodes[0])), &hash));
  TRY(cardano_governance_action_id_new(hash, FIELD_NUMBER(nodes[1]), result));
cleanup:
  cardano_blake2b_hash_unref(&hash);
  return code;
}

static cardano_error_t
read_governance_action_id(cardano_governance_action_id_t* value, lean_object** result)
{
  cardano_error_t         code     = CARDANO_SUCCESS;
  lean_object*            bytes    = NULL;
  lean_object*            children = lean_box(0);
  cardano_blake2b_hash_t* hash     = NULL;
  uint64_t                index    = 0;
  hash                             = cardano_governance_action_id_get_hash(value);
  if (hash == NULL)
  {
    code = CARDANO_ERROR_POINTER_IS_NULL;
    goto cleanup;
  }
  bytes    = copy_bytes(cardano_blake2b_hash_get_data(hash), cardano_blake2b_hash_get_bytes_size(hash));
  children = component_cons(component_leaf(0, 0, bytes), children);
  bytes    = NULL;
  TRY(cardano_governance_action_id_get_index(value, &index));
  children = component_cons(component_leaf(0, index, copy_bytes(NULL, 0)), children);
  *result  = component_node(48, 0, copy_bytes(NULL, 0), copy_bytes(NULL, 0), lean_mk_string(""), component_reverse(children));
  children = lean_box(0);
cleanup:
  cardano_blake2b_hash_unref(&hash);
  lean_dec(children);
  if (bytes != NULL)
    lean_dec(bytes);
  return code;
}

/* PARAMETER_CHANGE_ACTION *********************************************************/
static cardano_error_t
build_parameter_change_action(lean_object* fields, cardano_parameter_change_action_t** result)
{
  cardano_error_t                  code;
  lean_object*                     nodes[3];
  cardano_protocol_param_update_t* protocol_param_update = NULL;
  cardano_governance_action_id_t*  governance_action_id  = NULL;
  cardano_blake2b_hash_t*          policy_hash           = NULL;
  TRY(ledger_children(fields, 3, nodes));
  TRY(parse_protocol_param_update(FIELD_BYTES(nodes[0]), &protocol_param_update));
  if (lean_sarray_size(FIELD_BYTES(nodes[1])) != 0)
  {
    TRY(parse_governance_action_id(FIELD_BYTES(nodes[1]), &governance_action_id));
  }
  if (lean_sarray_size(FIELD_BYTES(nodes[2])) != 0)
  {
    TRY(cardano_blake2b_hash_from_bytes(lean_sarray_cptr(FIELD_BYTES(nodes[2])), lean_sarray_size(FIELD_BYTES(nodes[2])), &policy_hash));
  }
  TRY(cardano_parameter_change_action_new(protocol_param_update, governance_action_id, policy_hash, result));
cleanup:
  cardano_protocol_param_update_unref(&protocol_param_update);
  cardano_governance_action_id_unref(&governance_action_id);
  cardano_blake2b_hash_unref(&policy_hash);
  return code;
}

static cardano_error_t
read_parameter_change_action(cardano_parameter_change_action_t* value, lean_object** result)
{
  cardano_error_t                  code                  = CARDANO_SUCCESS;
  lean_object*                     bytes                 = NULL;
  lean_object*                     children              = lean_box(0);
  cardano_protocol_param_update_t* protocol_param_update = NULL;
  cardano_governance_action_id_t*  governance_action_id  = NULL;
  cardano_blake2b_hash_t*          policy_hash           = NULL;
  protocol_param_update                                  = cardano_parameter_change_action_get_protocol_param_update(value);
  if (protocol_param_update == NULL)
  {
    code = CARDANO_ERROR_POINTER_IS_NULL;
    goto cleanup;
  }
  TRY(serialize_protocol_param_update(protocol_param_update, &bytes));
  children             = component_cons(component_leaf(0, 0, bytes), children);
  bytes                = NULL;
  governance_action_id = cardano_parameter_change_action_get_governance_action_id(value);
  if (governance_action_id == NULL)
    bytes = copy_bytes(NULL, 0);
  else
  {
    TRY(serialize_governance_action_id(governance_action_id, &bytes));
  }
  children    = component_cons(component_leaf(0, 0, bytes), children);
  bytes       = NULL;
  policy_hash = cardano_parameter_change_action_get_policy_hash(value);
  if (policy_hash == NULL)
    bytes = copy_bytes(NULL, 0);
  else
  {
    bytes = copy_bytes(cardano_blake2b_hash_get_data(policy_hash), cardano_blake2b_hash_get_bytes_size(policy_hash));
  }
  children = component_cons(component_leaf(0, 0, bytes), children);
  bytes    = NULL;
  *result  = component_node(0, 0, copy_bytes(NULL, 0), copy_bytes(NULL, 0), lean_mk_string(""), component_reverse(children));
  children = lean_box(0);
cleanup:
  cardano_protocol_param_update_unref(&protocol_param_update);
  cardano_governance_action_id_unref(&governance_action_id);
  cardano_blake2b_hash_unref(&policy_hash);
  lean_dec(children);
  if (bytes != NULL)
    lean_dec(bytes);
  return code;
}

/* HARD_FORK_INITIATION_ACTION *********************************************************/
static cardano_error_t
build_hard_fork_initiation_action(lean_object* fields, cardano_hard_fork_initiation_action_t** result)
{
  cardano_error_t                 code;
  lean_object*                    nodes[2];
  cardano_protocol_version_t*     protocol_version     = NULL;
  cardano_governance_action_id_t* governance_action_id = NULL;
  TRY(ledger_children(fields, 2, nodes));
  TRY(parse_protocol_version(FIELD_BYTES(nodes[0]), &protocol_version));
  if (lean_sarray_size(FIELD_BYTES(nodes[1])) != 0)
  {
    TRY(parse_governance_action_id(FIELD_BYTES(nodes[1]), &governance_action_id));
  }
  TRY(cardano_hard_fork_initiation_action_new(protocol_version, governance_action_id, result));
cleanup:
  cardano_protocol_version_unref(&protocol_version);
  cardano_governance_action_id_unref(&governance_action_id);
  return code;
}

static cardano_error_t
read_hard_fork_initiation_action(cardano_hard_fork_initiation_action_t* value, lean_object** result)
{
  cardano_error_t                 code                 = CARDANO_SUCCESS;
  lean_object*                    bytes                = NULL;
  lean_object*                    children             = lean_box(0);
  cardano_protocol_version_t*     protocol_version     = NULL;
  cardano_governance_action_id_t* governance_action_id = NULL;
  protocol_version                                     = cardano_hard_fork_initiation_action_get_protocol_version(value);
  if (protocol_version == NULL)
  {
    code = CARDANO_ERROR_POINTER_IS_NULL;
    goto cleanup;
  }
  TRY(serialize_protocol_version(protocol_version, &bytes));
  children             = component_cons(component_leaf(0, 0, bytes), children);
  bytes                = NULL;
  governance_action_id = cardano_hard_fork_initiation_action_get_governance_action_id(value);
  if (governance_action_id == NULL)
    bytes = copy_bytes(NULL, 0);
  else
  {
    TRY(serialize_governance_action_id(governance_action_id, &bytes));
  }
  children = component_cons(component_leaf(0, 0, bytes), children);
  bytes    = NULL;
  *result  = component_node(1, 0, copy_bytes(NULL, 0), copy_bytes(NULL, 0), lean_mk_string(""), component_reverse(children));
  children = lean_box(0);
cleanup:
  cardano_protocol_version_unref(&protocol_version);
  cardano_governance_action_id_unref(&governance_action_id);
  lean_dec(children);
  if (bytes != NULL)
    lean_dec(bytes);
  return code;
}

/* TREASURY_WITHDRAWALS_ACTION *********************************************************/
static cardano_error_t
build_treasury_withdrawals_action(lean_object* fields, cardano_treasury_withdrawals_action_t** result)
{
  cardano_error_t           code;
  lean_object*              nodes[2];
  cardano_withdrawal_map_t* withdrawals = NULL;
  cardano_blake2b_hash_t*   policy_hash = NULL;
  TRY(ledger_children(fields, 2, nodes));
  TRY(parse_withdrawals(FIELD_BYTES(nodes[0]), &withdrawals));
  if (lean_sarray_size(FIELD_BYTES(nodes[1])) != 0)
  {
    TRY(cardano_blake2b_hash_from_bytes(lean_sarray_cptr(FIELD_BYTES(nodes[1])), lean_sarray_size(FIELD_BYTES(nodes[1])), &policy_hash));
  }
  TRY(cardano_treasury_withdrawals_action_new(withdrawals, policy_hash, result));
cleanup:
  cardano_withdrawal_map_unref(&withdrawals);
  cardano_blake2b_hash_unref(&policy_hash);
  return code;
}

static cardano_error_t
read_treasury_withdrawals_action(cardano_treasury_withdrawals_action_t* value, lean_object** result)
{
  cardano_error_t           code        = CARDANO_SUCCESS;
  lean_object*              bytes       = NULL;
  lean_object*              children    = lean_box(0);
  cardano_withdrawal_map_t* withdrawals = NULL;
  cardano_blake2b_hash_t*   policy_hash = NULL;
  withdrawals                           = cardano_treasury_withdrawals_action_get_withdrawals(value);
  if (withdrawals == NULL)
  {
    code = CARDANO_ERROR_POINTER_IS_NULL;
    goto cleanup;
  }
  TRY(serialize_withdrawals(withdrawals, &bytes));
  children    = component_cons(component_leaf(0, 0, bytes), children);
  bytes       = NULL;
  policy_hash = cardano_treasury_withdrawals_action_get_policy_hash(value);
  if (policy_hash == NULL)
    bytes = copy_bytes(NULL, 0);
  else
  {
    bytes = copy_bytes(cardano_blake2b_hash_get_data(policy_hash), cardano_blake2b_hash_get_bytes_size(policy_hash));
  }
  children = component_cons(component_leaf(0, 0, bytes), children);
  bytes    = NULL;
  *result  = component_node(2, 0, copy_bytes(NULL, 0), copy_bytes(NULL, 0), lean_mk_string(""), component_reverse(children));
  children = lean_box(0);
cleanup:
  cardano_withdrawal_map_unref(&withdrawals);
  cardano_blake2b_hash_unref(&policy_hash);
  lean_dec(children);
  if (bytes != NULL)
    lean_dec(bytes);
  return code;
}

/* NO_CONFIDENCE_ACTION *********************************************************/
static cardano_error_t
build_no_confidence_action(lean_object* fields, cardano_no_confidence_action_t** result)
{
  cardano_error_t                 code;
  lean_object*                    nodes[1];
  cardano_governance_action_id_t* governance_action_id = NULL;
  TRY(ledger_children(fields, 1, nodes));
  if (lean_sarray_size(FIELD_BYTES(nodes[0])) != 0)
  {
    TRY(parse_governance_action_id(FIELD_BYTES(nodes[0]), &governance_action_id));
  }
  TRY(cardano_no_confidence_action_new(governance_action_id, result));
cleanup:
  cardano_governance_action_id_unref(&governance_action_id);
  return code;
}

static cardano_error_t
read_no_confidence_action(cardano_no_confidence_action_t* value, lean_object** result)
{
  cardano_error_t                 code                 = CARDANO_SUCCESS;
  lean_object*                    bytes                = NULL;
  lean_object*                    children             = lean_box(0);
  cardano_governance_action_id_t* governance_action_id = NULL;
  governance_action_id                                 = cardano_no_confidence_action_get_governance_action_id(value);
  if (governance_action_id == NULL)
    bytes = copy_bytes(NULL, 0);
  else
  {
    TRY(serialize_governance_action_id(governance_action_id, &bytes));
  }
  children = component_cons(component_leaf(0, 0, bytes), children);
  bytes    = NULL;
  *result  = component_node(3, 0, copy_bytes(NULL, 0), copy_bytes(NULL, 0), lean_mk_string(""), component_reverse(children));
  children = lean_box(0);
cleanup:
  cardano_governance_action_id_unref(&governance_action_id);
  lean_dec(children);
  if (bytes != NULL)
    lean_dec(bytes);
  return code;
}

/* UPDATE_COMMITTEE_ACTION *********************************************************/
static cardano_error_t
build_update_committee_action(lean_object* fields, cardano_update_committee_action_t** result)
{
  cardano_error_t                  code;
  lean_object*                     nodes[4];
  cardano_credential_set_t*        members_to_be_removed = NULL;
  cardano_committee_members_map_t* members_to_be_added   = NULL;
  cardano_unit_interval_t*         quorum                = NULL;
  cardano_governance_action_id_t*  governance_action_id  = NULL;
  TRY(ledger_children(fields, 4, nodes));
  TRY(parse_credential_set(FIELD_BYTES(nodes[0]), &members_to_be_removed));
  TRY(parse_committee_members_map(FIELD_BYTES(nodes[1]), &members_to_be_added));
  TRY(parse_unit_interval(FIELD_BYTES(nodes[2]), &quorum));
  if (lean_sarray_size(FIELD_BYTES(nodes[3])) != 0)
  {
    TRY(parse_governance_action_id(FIELD_BYTES(nodes[3]), &governance_action_id));
  }
  TRY(cardano_update_committee_action_new(members_to_be_removed, members_to_be_added, quorum, governance_action_id, result));
cleanup:
  cardano_credential_set_unref(&members_to_be_removed);
  cardano_committee_members_map_unref(&members_to_be_added);
  cardano_unit_interval_unref(&quorum);
  cardano_governance_action_id_unref(&governance_action_id);
  return code;
}

static cardano_error_t
read_update_committee_action(cardano_update_committee_action_t* value, lean_object** result)
{
  cardano_error_t                  code                  = CARDANO_SUCCESS;
  lean_object*                     bytes                 = NULL;
  lean_object*                     children              = lean_box(0);
  cardano_credential_set_t*        members_to_be_removed = NULL;
  cardano_committee_members_map_t* members_to_be_added   = NULL;
  cardano_unit_interval_t*         quorum                = NULL;
  cardano_governance_action_id_t*  governance_action_id  = NULL;
  members_to_be_removed                                  = cardano_update_committee_action_get_members_to_be_removed(value);
  if (members_to_be_removed == NULL)
  {
    code = CARDANO_ERROR_POINTER_IS_NULL;
    goto cleanup;
  }
  TRY(serialize_credential_set(members_to_be_removed, &bytes));
  children            = component_cons(component_leaf(0, 0, bytes), children);
  bytes               = NULL;
  members_to_be_added = cardano_update_committee_action_get_members_to_be_added(value);
  if (members_to_be_added == NULL)
  {
    code = CARDANO_ERROR_POINTER_IS_NULL;
    goto cleanup;
  }
  TRY(serialize_committee_members_map(members_to_be_added, &bytes));
  children = component_cons(component_leaf(0, 0, bytes), children);
  bytes    = NULL;
  quorum   = cardano_update_committee_action_get_quorum(value);
  if (quorum == NULL)
  {
    code = CARDANO_ERROR_POINTER_IS_NULL;
    goto cleanup;
  }
  TRY(serialize_unit_interval(quorum, &bytes));
  children             = component_cons(component_leaf(0, 0, bytes), children);
  bytes                = NULL;
  governance_action_id = cardano_update_committee_action_get_governance_action_id(value);
  if (governance_action_id == NULL)
    bytes = copy_bytes(NULL, 0);
  else
  {
    TRY(serialize_governance_action_id(governance_action_id, &bytes));
  }
  children = component_cons(component_leaf(0, 0, bytes), children);
  bytes    = NULL;
  *result  = component_node(4, 0, copy_bytes(NULL, 0), copy_bytes(NULL, 0), lean_mk_string(""), component_reverse(children));
  children = lean_box(0);
cleanup:
  cardano_credential_set_unref(&members_to_be_removed);
  cardano_committee_members_map_unref(&members_to_be_added);
  cardano_unit_interval_unref(&quorum);
  cardano_governance_action_id_unref(&governance_action_id);
  lean_dec(children);
  if (bytes != NULL)
    lean_dec(bytes);
  return code;
}

/* NEW_CONSTITUTION_ACTION *********************************************************/
static cardano_error_t
build_new_constitution_action(lean_object* fields, cardano_new_constitution_action_t** result)
{
  cardano_error_t                 code;
  lean_object*                    nodes[2];
  cardano_constitution_t*         constitution         = NULL;
  cardano_governance_action_id_t* governance_action_id = NULL;
  TRY(ledger_children(fields, 2, nodes));
  TRY(parse_constitution(FIELD_BYTES(nodes[0]), &constitution));
  if (lean_sarray_size(FIELD_BYTES(nodes[1])) != 0)
  {
    TRY(parse_governance_action_id(FIELD_BYTES(nodes[1]), &governance_action_id));
  }
  TRY(cardano_new_constitution_action_new(constitution, governance_action_id, result));
cleanup:
  cardano_constitution_unref(&constitution);
  cardano_governance_action_id_unref(&governance_action_id);
  return code;
}

static cardano_error_t
read_new_constitution_action(cardano_new_constitution_action_t* value, lean_object** result)
{
  cardano_error_t                 code                 = CARDANO_SUCCESS;
  lean_object*                    bytes                = NULL;
  lean_object*                    children             = lean_box(0);
  cardano_constitution_t*         constitution         = NULL;
  cardano_governance_action_id_t* governance_action_id = NULL;
  constitution                                         = cardano_new_constitution_action_get_constitution(value);
  if (constitution == NULL)
  {
    code = CARDANO_ERROR_POINTER_IS_NULL;
    goto cleanup;
  }
  TRY(serialize_constitution(constitution, &bytes));
  children             = component_cons(component_leaf(0, 0, bytes), children);
  bytes                = NULL;
  governance_action_id = cardano_new_constitution_action_get_governance_action_id(value);
  if (governance_action_id == NULL)
    bytes = copy_bytes(NULL, 0);
  else
  {
    TRY(serialize_governance_action_id(governance_action_id, &bytes));
  }
  children = component_cons(component_leaf(0, 0, bytes), children);
  bytes    = NULL;
  *result  = component_node(5, 0, copy_bytes(NULL, 0), copy_bytes(NULL, 0), lean_mk_string(""), component_reverse(children));
  children = lean_box(0);
cleanup:
  cardano_constitution_unref(&constitution);
  cardano_governance_action_id_unref(&governance_action_id);
  lean_dec(children);
  if (bytes != NULL)
    lean_dec(bytes);
  return code;
}

/* INFO_ACTION *********************************************************/
static cardano_error_t
build_info_action(lean_object* fields, cardano_info_action_t** result)
{
  (void)fields;
  return cardano_info_action_new(result);
}

static cardano_error_t
read_info_action(cardano_info_action_t* value, lean_object** result)
{
  (void)value;
  *result = component_leaf(6, 0, copy_bytes(NULL, 0));
  return CARDANO_SUCCESS;
}

/* PROPOSED_PARAM_UPDATES *********************************************************/
static cardano_error_t
build_proposed_param_updates(lean_object* fields, cardano_proposed_param_updates_t** result)
{
  cardano_error_t                   code;
  cardano_proposed_param_updates_t* value = NULL;
  cardano_blake2b_hash_t*           key   = NULL;
  cardano_protocol_param_update_t*  item  = NULL;
  TRY(cardano_proposed_param_updates_new(&value));
  for (lean_object* list = FIELD_CHILDREN(fields); !lean_is_scalar(list); list = lean_ctor_get(list, 1))
  {
    lean_object* field = lean_ctor_get(list, 0);
    TRY(cardano_blake2b_hash_from_bytes(lean_sarray_cptr(FIELD_BYTES(field)), lean_sarray_size(FIELD_BYTES(field)), &key));
    TRY(parse_protocol_param_update(FIELD_EXTRA(field), &item));
    TRY(cardano_proposed_param_updates_insert(value, key, item));
    cardano_blake2b_hash_unref(&key);
    key = NULL;
    cardano_protocol_param_update_unref(&item);
    item = NULL;
  }
  *result = value;
  value   = NULL;
cleanup:
  cardano_proposed_param_updates_unref(&value);
  cardano_blake2b_hash_unref(&key);
  cardano_protocol_param_update_unref(&item);
  return code;
}

static cardano_error_t
read_proposed_param_updates(cardano_proposed_param_updates_t* value, lean_object** result)
{
  cardano_error_t                  code     = CARDANO_SUCCESS;
  lean_object*                     children = lean_box(0);
  lean_object*                     bytes    = NULL;
  lean_object*                     extra    = NULL;
  cardano_blake2b_hash_t*          key      = NULL;
  uint64_t                         number   = 0;
  cardano_protocol_param_update_t* item     = NULL;
  for (size_t i = 0; i < cardano_proposed_param_updates_get_size(value); ++i)
  {
    TRY(cardano_proposed_param_updates_get_key_value_at(value, i, &key, &item));
    bytes = copy_bytes(cardano_blake2b_hash_get_data(key), cardano_blake2b_hash_get_bytes_size(key));
    TRY(serialize_protocol_param_update(item, &extra));
    cardano_protocol_param_update_unref(&item);
    item = NULL;
    cardano_blake2b_hash_unref(&key);
    key      = NULL;
    children = component_cons(component_node(0, number, bytes, extra, lean_mk_string(""), lean_box(0)), children);
    bytes    = NULL;
    extra    = NULL;
  }
  *result  = component_node(0, 0, copy_bytes(NULL, 0), copy_bytes(NULL, 0), lean_mk_string(""), component_reverse(children));
  children = lean_box(0);
cleanup:
  cardano_blake2b_hash_unref(&key);
  cardano_protocol_param_update_unref(&item);
  lean_dec(children);
  if (bytes != NULL)
    lean_dec(bytes);
  if (extra != NULL)
    lean_dec(extra);
  return code;
}

/* CREDENTIAL_SET *********************************************************/
static cardano_error_t
build_credential_set(lean_object* fields, cardano_credential_set_t** result)
{
  cardano_error_t           code;
  cardano_credential_set_t* value = NULL;
  cardano_credential_t*     key   = NULL;
  TRY(cardano_credential_set_new(&value));
  for (lean_object* list = FIELD_CHILDREN(fields); !lean_is_scalar(list); list = lean_ctor_get(list, 1))
  {
    lean_object* field = lean_ctor_get(list, 0);
    TRY(parse_credential(FIELD_BYTES(field), &key));
    TRY(cardano_credential_set_add(value, key));
    cardano_credential_unref(&key);
    key = NULL;
  }
  *result = value;
  value   = NULL;
cleanup:
  cardano_credential_set_unref(&value);
  cardano_credential_unref(&key);
  return code;
}

static cardano_error_t
read_credential_set(cardano_credential_set_t* value, lean_object** result)
{
  cardano_error_t       code     = CARDANO_SUCCESS;
  lean_object*          children = lean_box(0);
  lean_object*          bytes    = NULL;
  lean_object*          extra    = NULL;
  cardano_credential_t* key      = NULL;
  uint64_t              number   = 0;
  for (size_t i = 0; i < cardano_credential_set_get_length(value); ++i)
  {
    TRY(cardano_credential_set_get(value, i, &key));
    TRY(serialize_credential(key, &bytes));
    extra = copy_bytes(NULL, 0);
    cardano_credential_unref(&key);
    key      = NULL;
    children = component_cons(component_node(0, number, bytes, extra, lean_mk_string(""), lean_box(0)), children);
    bytes    = NULL;
    extra    = NULL;
  }
  *result  = component_node(0, 0, copy_bytes(NULL, 0), copy_bytes(NULL, 0), lean_mk_string(""), component_reverse(children));
  children = lean_box(0);
cleanup:
  cardano_credential_unref(&key);
  lean_dec(children);
  if (bytes != NULL)
    lean_dec(bytes);
  if (extra != NULL)
    lean_dec(extra);
  return code;
}

/* COMMITTEE_MEMBERS_MAP *********************************************************/
static cardano_error_t
build_committee_members_map(lean_object* fields, cardano_committee_members_map_t** result)
{
  cardano_error_t                  code;
  cardano_committee_members_map_t* value = NULL;
  cardano_credential_t*            key   = NULL;
  TRY(cardano_committee_members_map_new(&value));
  for (lean_object* list = FIELD_CHILDREN(fields); !lean_is_scalar(list); list = lean_ctor_get(list, 1))
  {
    lean_object* field = lean_ctor_get(list, 0);
    TRY(parse_credential(FIELD_BYTES(field), &key));
    TRY(cardano_committee_members_map_insert(value, key, FIELD_NUMBER(field)));
    cardano_credential_unref(&key);
    key = NULL;
  }
  *result = value;
  value   = NULL;
cleanup:
  cardano_committee_members_map_unref(&value);
  cardano_credential_unref(&key);
  return code;
}

static cardano_error_t
read_committee_members_map(cardano_committee_members_map_t* value, lean_object** result)
{
  cardano_error_t       code     = CARDANO_SUCCESS;
  lean_object*          children = lean_box(0);
  lean_object*          bytes    = NULL;
  lean_object*          extra    = NULL;
  cardano_credential_t* key      = NULL;
  uint64_t              number   = 0;
  for (size_t i = 0; i < cardano_committee_members_map_get_length(value); ++i)
  {
    TRY(cardano_committee_members_map_get_key_value_at(value, i, &key, &number));
    TRY(serialize_credential(key, &bytes));
    extra = copy_bytes(NULL, 0);
    cardano_credential_unref(&key);
    key      = NULL;
    children = component_cons(component_node(0, number, bytes, extra, lean_mk_string(""), lean_box(0)), children);
    bytes    = NULL;
    extra    = NULL;
  }
  *result  = component_node(0, 0, copy_bytes(NULL, 0), copy_bytes(NULL, 0), lean_mk_string(""), component_reverse(children));
  children = lean_box(0);
cleanup:
  cardano_credential_unref(&key);
  lean_dec(children);
  if (bytes != NULL)
    lean_dec(bytes);
  if (extra != NULL)
    lean_dec(extra);
  return code;
}

/* PROPOSAL_PROCEDURE_SET *********************************************************/
static cardano_error_t
build_proposal_procedure_set(lean_object* fields, cardano_proposal_procedure_set_t** result)
{
  cardano_error_t                   code;
  cardano_proposal_procedure_set_t* value = NULL;
  cardano_proposal_procedure_t*     key   = NULL;
  TRY(cardano_proposal_procedure_set_new(&value));
  for (lean_object* list = FIELD_CHILDREN(fields); !lean_is_scalar(list); list = lean_ctor_get(list, 1))
  {
    lean_object* field = lean_ctor_get(list, 0);
    TRY(parse_proposal_procedure(FIELD_BYTES(field), &key));
    TRY(cardano_proposal_procedure_set_add(value, key));
    cardano_proposal_procedure_unref(&key);
    key = NULL;
  }
  *result = value;
  value   = NULL;
cleanup:
  cardano_proposal_procedure_set_unref(&value);
  cardano_proposal_procedure_unref(&key);
  return code;
}

static cardano_error_t
read_proposal_procedure_set(cardano_proposal_procedure_set_t* value, lean_object** result)
{
  cardano_error_t               code     = CARDANO_SUCCESS;
  lean_object*                  children = lean_box(0);
  lean_object*                  bytes    = NULL;
  lean_object*                  extra    = NULL;
  cardano_proposal_procedure_t* key      = NULL;
  uint64_t                      number   = 0;
  for (size_t i = 0; i < cardano_proposal_procedure_set_get_length(value); ++i)
  {
    TRY(cardano_proposal_procedure_set_get(value, i, &key));
    TRY(serialize_proposal_procedure(key, &bytes));
    extra = copy_bytes(NULL, 0);
    cardano_proposal_procedure_unref(&key);
    key      = NULL;
    children = component_cons(component_node(0, number, bytes, extra, lean_mk_string(""), lean_box(0)), children);
    bytes    = NULL;
    extra    = NULL;
  }
  *result  = component_node(0, 0, copy_bytes(NULL, 0), copy_bytes(NULL, 0), lean_mk_string(""), component_reverse(children));
  children = lean_box(0);
cleanup:
  cardano_proposal_procedure_unref(&key);
  lean_dec(children);
  if (bytes != NULL)
    lean_dec(bytes);
  if (extra != NULL)
    lean_dec(extra);
  return code;
}

/* LEGACY UPDATE ************************************************************/
static cardano_error_t
build_update(lean_object* fields, cardano_update_t** result)
{
  cardano_proposed_param_updates_t* updates = NULL;
  cardano_error_t                   code    = parse_proposed_param_updates(FIELD_BYTES(fields), &updates);
  if (code == CARDANO_SUCCESS)
    code = cardano_update_new(FIELD_NUMBER(fields), updates, result);
  cardano_proposed_param_updates_unref(&updates);
  return code;
}

static cardano_error_t
read_update(cardano_update_t* value, lean_object** result)
{
  cardano_proposed_param_updates_t* updates = NULL;
  uint64_t                          epoch   = 0;
  lean_object*                      bytes   = NULL;
  cardano_error_t                   code;
  TRY(cardano_update_get_epoch(value, &epoch));
  TRY(cardano_update_get_proposed_parameters(value, &updates));
  /* Unlike the other getters, rc.7 returns a borrowed map here. Acquire our
   * cleanup reference explicitly while the parent update remains live. */
  cardano_proposed_param_updates_ref(updates);
  TRY(serialize_proposed_param_updates(updates, &bytes));
  *result = component_leaf(0, epoch, bytes);
  bytes   = NULL;
cleanup:
  if (bytes != NULL)
    lean_dec(bytes);
  cardano_proposed_param_updates_unref(&updates);
  return code;
}

/* ACTION DISPATCH **********************************************************/
static cardano_error_t
action_kind(lean_object* bytes, uint64_t* kind)
{
  cardano_cbor_reader_t* reader = cardano_cbor_reader_new(lean_sarray_cptr(bytes), lean_sarray_size(bytes));
  if (reader == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  int64_t         size;
  cardano_error_t code = cardano_cbor_reader_read_start_array(reader, &size);
  if (code == CARDANO_SUCCESS)
    code = cardano_cbor_reader_read_uint(reader, kind);
  cardano_cbor_reader_unref(&reader);
  return code;
}

static cardano_error_t
encode_action(lean_object* fields, lean_object** bytes)
{
  cardano_error_t code = CARDANO_ERROR_INVALID_ARGUMENT;
  switch (FIELD_KIND(fields))
  {
    case 0:
    {
      cardano_parameter_change_action_t* value = NULL;
      code                                     = build_parameter_change_action(fields, &value);
      if (code == CARDANO_SUCCESS)
        code = serialize_parameter_change_action(value, bytes);
      cardano_parameter_change_action_unref(&value);
      break;
    }
    case 1:
    {
      cardano_hard_fork_initiation_action_t* value = NULL;
      code                                         = build_hard_fork_initiation_action(fields, &value);
      if (code == CARDANO_SUCCESS)
        code = serialize_hard_fork_initiation_action(value, bytes);
      cardano_hard_fork_initiation_action_unref(&value);
      break;
    }
    case 2:
    {
      cardano_treasury_withdrawals_action_t* value = NULL;
      code                                         = build_treasury_withdrawals_action(fields, &value);
      if (code == CARDANO_SUCCESS)
        code = serialize_treasury_withdrawals_action(value, bytes);
      cardano_treasury_withdrawals_action_unref(&value);
      break;
    }
    case 3:
    {
      cardano_no_confidence_action_t* value = NULL;
      code                                  = build_no_confidence_action(fields, &value);
      if (code == CARDANO_SUCCESS)
        code = serialize_no_confidence_action(value, bytes);
      cardano_no_confidence_action_unref(&value);
      break;
    }
    case 4:
    {
      cardano_update_committee_action_t* value = NULL;
      code                                     = build_update_committee_action(fields, &value);
      if (code == CARDANO_SUCCESS)
        code = serialize_update_committee_action(value, bytes);
      cardano_update_committee_action_unref(&value);
      break;
    }
    case 5:
    {
      cardano_new_constitution_action_t* value = NULL;
      code                                     = build_new_constitution_action(fields, &value);
      if (code == CARDANO_SUCCESS)
        code = serialize_new_constitution_action(value, bytes);
      cardano_new_constitution_action_unref(&value);
      break;
    }
    case 6:
    {
      cardano_info_action_t* value = NULL;
      code                         = build_info_action(fields, &value);
      if (code == CARDANO_SUCCESS)
        code = serialize_info_action(value, bytes);
      cardano_info_action_unref(&value);
      break;
    }
  }
  return code;
}

static cardano_error_t
decode_action(lean_object* bytes, lean_object** fields)
{
  uint64_t        kind;
  cardano_error_t code = action_kind(bytes, &kind);
  if (code != CARDANO_SUCCESS)
    return code;
  code = CARDANO_ERROR_INVALID_ARGUMENT;
  switch (kind)
  {
    case 0:
    {
      cardano_parameter_change_action_t* value = NULL;
      code                                     = parse_parameter_change_action(bytes, &value);
      if (code == CARDANO_SUCCESS)
        code = read_parameter_change_action(value, fields);
      cardano_parameter_change_action_unref(&value);
      break;
    }
    case 1:
    {
      cardano_hard_fork_initiation_action_t* value = NULL;
      code                                         = parse_hard_fork_initiation_action(bytes, &value);
      if (code == CARDANO_SUCCESS)
        code = read_hard_fork_initiation_action(value, fields);
      cardano_hard_fork_initiation_action_unref(&value);
      break;
    }
    case 2:
    {
      cardano_treasury_withdrawals_action_t* value = NULL;
      code                                         = parse_treasury_withdrawals_action(bytes, &value);
      if (code == CARDANO_SUCCESS)
        code = read_treasury_withdrawals_action(value, fields);
      cardano_treasury_withdrawals_action_unref(&value);
      break;
    }
    case 3:
    {
      cardano_no_confidence_action_t* value = NULL;
      code                                  = parse_no_confidence_action(bytes, &value);
      if (code == CARDANO_SUCCESS)
        code = read_no_confidence_action(value, fields);
      cardano_no_confidence_action_unref(&value);
      break;
    }
    case 4:
    {
      cardano_update_committee_action_t* value = NULL;
      code                                     = parse_update_committee_action(bytes, &value);
      if (code == CARDANO_SUCCESS)
        code = read_update_committee_action(value, fields);
      cardano_update_committee_action_unref(&value);
      break;
    }
    case 5:
    {
      cardano_new_constitution_action_t* value = NULL;
      code                                     = parse_new_constitution_action(bytes, &value);
      if (code == CARDANO_SUCCESS)
        code = read_new_constitution_action(value, fields);
      cardano_new_constitution_action_unref(&value);
      break;
    }
    case 6:
    {
      cardano_info_action_t* value = NULL;
      code                         = parse_info_action(bytes, &value);
      if (code == CARDANO_SUCCESS)
        code = read_info_action(value, fields);
      cardano_info_action_unref(&value);
      break;
    }
  }
  return code;
}

/* PROPOSAL ENVELOPE *********************************************************/
static cardano_error_t
build_proposal_procedure(lean_object* fields, cardano_proposal_procedure_t** result)
{
  cardano_error_t           code;
  lean_object*              nodes[3];
  uint64_t                  kind;
  cardano_reward_address_t* reward = NULL;
  cardano_anchor_t*         anchor = NULL;
  TRY(ledger_children(fields, 3, nodes));
  TRY(parse_reward(FIELD_BYTES(nodes[0]), &reward));
  TRY(parse_anchor(FIELD_BYTES(nodes[1]), &anchor));
  TRY(action_kind(FIELD_BYTES(nodes[2]), &kind));
  switch (kind)
  {
    case 0:
    {
      cardano_parameter_change_action_t* action = NULL;
      code                                      = parse_parameter_change_action(FIELD_BYTES(nodes[2]), &action);
      if (code == CARDANO_SUCCESS)
        code = cardano_proposal_procedure_new_parameter_change_action(FIELD_NUMBER(fields), reward, anchor, action, result);
      cardano_parameter_change_action_unref(&action);
      break;
    }
    case 1:
    {
      cardano_hard_fork_initiation_action_t* action = NULL;
      code                                          = parse_hard_fork_initiation_action(FIELD_BYTES(nodes[2]), &action);
      if (code == CARDANO_SUCCESS)
        code = cardano_proposal_procedure_new_hard_fork_initiation_action(FIELD_NUMBER(fields), reward, anchor, action, result);
      cardano_hard_fork_initiation_action_unref(&action);
      break;
    }
    case 2:
    {
      cardano_treasury_withdrawals_action_t* action = NULL;
      code                                          = parse_treasury_withdrawals_action(FIELD_BYTES(nodes[2]), &action);
      if (code == CARDANO_SUCCESS)
        code = cardano_proposal_procedure_new_treasury_withdrawals_action(FIELD_NUMBER(fields), reward, anchor, action, result);
      cardano_treasury_withdrawals_action_unref(&action);
      break;
    }
    case 3:
    {
      cardano_no_confidence_action_t* action = NULL;
      code                                   = parse_no_confidence_action(FIELD_BYTES(nodes[2]), &action);
      if (code == CARDANO_SUCCESS)
        code = cardano_proposal_procedure_new_no_confidence_action(FIELD_NUMBER(fields), reward, anchor, action, result);
      cardano_no_confidence_action_unref(&action);
      break;
    }
    case 4:
    {
      cardano_update_committee_action_t* action = NULL;
      code                                      = parse_update_committee_action(FIELD_BYTES(nodes[2]), &action);
      if (code == CARDANO_SUCCESS)
        code = cardano_proposal_procedure_new_update_committee_action(FIELD_NUMBER(fields), reward, anchor, action, result);
      cardano_update_committee_action_unref(&action);
      break;
    }
    case 5:
    {
      cardano_new_constitution_action_t* action = NULL;
      code                                      = parse_new_constitution_action(FIELD_BYTES(nodes[2]), &action);
      if (code == CARDANO_SUCCESS)
        code = cardano_proposal_procedure_new_constitution_action(FIELD_NUMBER(fields), reward, anchor, action, result);
      cardano_new_constitution_action_unref(&action);
      break;
    }
    case 6:
    {
      cardano_info_action_t* action = NULL;
      code                          = parse_info_action(FIELD_BYTES(nodes[2]), &action);
      if (code == CARDANO_SUCCESS)
        code = cardano_proposal_procedure_new_info_action(FIELD_NUMBER(fields), reward, anchor, action, result);
      cardano_info_action_unref(&action);
      break;
    }
    default:
      code = CARDANO_ERROR_INVALID_ARGUMENT;
  }
cleanup:
  cardano_reward_address_unref(&reward);
  cardano_anchor_unref(&anchor);
  return code;
}

static cardano_error_t
read_proposal_procedure(cardano_proposal_procedure_t* value, lean_object** result)
{
  cardano_error_t                  code;
  cardano_governance_action_type_t kind;
  cardano_reward_address_t*        reward   = cardano_proposal_procedure_get_reward_address(value);
  cardano_anchor_t*                anchor   = cardano_proposal_procedure_get_anchor(value);
  lean_object*                     children = lean_box(0);
  lean_object*                     bytes    = NULL;
  if (reward == NULL || anchor == NULL)
  {
    code = CARDANO_ERROR_POINTER_IS_NULL;
    goto cleanup;
  }
  children = component_cons(component_leaf(0, 0, copy_bytes(cardano_reward_address_get_bytes(reward), cardano_reward_address_get_bytes_size(reward))), children);
  TRY(serialize_anchor(anchor, &bytes));
  children = component_cons(component_leaf(0, 0, bytes), children);
  bytes    = NULL;
  TRY(cardano_proposal_procedure_get_action_type(value, &kind));
  switch (kind)
  {
    case 0:
    {
      cardano_parameter_change_action_t* action = NULL;
      code                                      = cardano_proposal_procedure_to_parameter_change_action(value, &action);
      if (code == CARDANO_SUCCESS)
        code = serialize_parameter_change_action(action, &bytes);
      cardano_parameter_change_action_unref(&action);
      break;
    }
    case 1:
    {
      cardano_hard_fork_initiation_action_t* action = NULL;
      code                                          = cardano_proposal_procedure_to_hard_fork_initiation_action(value, &action);
      if (code == CARDANO_SUCCESS)
        code = serialize_hard_fork_initiation_action(action, &bytes);
      cardano_hard_fork_initiation_action_unref(&action);
      break;
    }
    case 2:
    {
      cardano_treasury_withdrawals_action_t* action = NULL;
      code                                          = cardano_proposal_procedure_to_treasury_withdrawals_action(value, &action);
      if (code == CARDANO_SUCCESS)
        code = serialize_treasury_withdrawals_action(action, &bytes);
      cardano_treasury_withdrawals_action_unref(&action);
      break;
    }
    case 3:
    {
      cardano_no_confidence_action_t* action = NULL;
      code                                   = cardano_proposal_procedure_to_no_confidence_action(value, &action);
      if (code == CARDANO_SUCCESS)
        code = serialize_no_confidence_action(action, &bytes);
      cardano_no_confidence_action_unref(&action);
      break;
    }
    case 4:
    {
      cardano_update_committee_action_t* action = NULL;
      code                                      = cardano_proposal_procedure_to_update_committee_action(value, &action);
      if (code == CARDANO_SUCCESS)
        code = serialize_update_committee_action(action, &bytes);
      cardano_update_committee_action_unref(&action);
      break;
    }
    case 5:
    {
      cardano_new_constitution_action_t* action = NULL;
      code                                      = cardano_proposal_procedure_to_constitution_action(value, &action);
      if (code == CARDANO_SUCCESS)
        code = serialize_new_constitution_action(action, &bytes);
      cardano_new_constitution_action_unref(&action);
      break;
    }
    case 6:
    {
      cardano_info_action_t* action = NULL;
      code                          = cardano_proposal_procedure_to_info_action(value, &action);
      if (code == CARDANO_SUCCESS)
        code = serialize_info_action(action, &bytes);
      cardano_info_action_unref(&action);
      break;
    }
    default:
      code = CARDANO_ERROR_INVALID_ARGUMENT;
  }
  if (code != CARDANO_SUCCESS)
    goto cleanup;
  children = component_cons(component_leaf(0, 0, bytes), children);
  bytes    = NULL;
  *result  = component_node(0, cardano_proposal_procedure_get_deposit(value), copy_bytes(NULL, 0), copy_bytes(NULL, 0), lean_mk_string(""), component_reverse(children));
  children = lean_box(0);
cleanup:
  cardano_reward_address_unref(&reward);
  cardano_anchor_unref(&anchor);
  lean_dec(children);
  if (bytes != NULL)
    lean_dec(bytes);
  return code;
}

/* PREFLIGHT ***************************************************************/
static cardano_error_t
proposal_array(cardano_cbor_reader_t* reader, int64_t expected)
{
  int64_t         size;
  cardano_error_t code = cardano_cbor_reader_read_start_array(reader, &size);
  if (code == CARDANO_SUCCESS && size != expected && size != -1)
    code = CARDANO_ERROR_INVALID_ARGUMENT;
  return code;
}

static cardano_error_t
proposal_hash(cardano_cbor_reader_t* reader, size_t width)
{
  cardano_buffer_t* bytes = NULL;
  cardano_error_t   code  = cardano_cbor_reader_read_bytestring(reader, &bytes);
  if (code == CARDANO_SUCCESS && cardano_buffer_get_size(bytes) != width)
    code = CARDANO_ERROR_INVALID_ARGUMENT;
  cardano_buffer_unref(&bytes);
  return code;
}

static cardano_error_t
proposal_optional(cardano_cbor_reader_t* reader, cardano_error_t (*check)(cardano_cbor_reader_t*))
{
  cardano_cbor_reader_state_t state;
  cardano_error_t             code = cardano_cbor_reader_peek_state(reader, &state);
  if (code != CARDANO_SUCCESS)
    return code;
  return state == CARDANO_CBOR_READER_STATE_NULL ? cardano_cbor_reader_read_null(reader) : check(reader);
}

static cardano_error_t
proposal_policy(cardano_cbor_reader_t* reader)
{
  return proposal_hash(reader, 28);
}

static cardano_error_t
proposal_uint(cardano_cbor_reader_t* reader)
{
  uint64_t number;
  return cardano_cbor_reader_read_uint(reader, &number);
}

static cardano_error_t
proposal_reward(cardano_cbor_reader_t* reader)
{
  cardano_buffer_t* bytes = NULL;
  cardano_error_t   code  = cardano_cbor_reader_read_bytestring(reader, &bytes);
  if (code == CARDANO_SUCCESS)
    code = check_reward_bytes(cardano_buffer_get_data(bytes), cardano_buffer_get_size(bytes));
  cardano_buffer_unref(&bytes);
  return code;
}

static cardano_error_t
proposal_credential(cardano_cbor_reader_t* reader)
{
  cardano_credential_t* credential = NULL;
  cardano_error_t       code       = cardano_credential_from_cbor(reader, &credential);
  cardano_credential_unref(&credential);
  return code;
}

static cardano_error_t
check_governance_action_id_reader(cardano_cbor_reader_t* reader)
{
  cardano_governance_action_id_t* value = NULL;
  cardano_error_t                 code  = cardano_governance_action_id_from_cbor(reader, &value);
  cardano_governance_action_id_unref(&value);
  return code;
}

static cardano_error_t
check_credential_set_reader(cardano_cbor_reader_t* reader)
{
  cardano_error_t             code;
  int64_t                     length;
  cardano_cbor_reader_state_t state;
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
    TRY(proposal_credential(reader));
  }
  TRY(cardano_cbor_reader_read_end_array(reader));
cleanup:
  return code;
}

static cardano_error_t
check_committee_members_map_reader(cardano_cbor_reader_t* reader)
{
  cardano_error_t             code;
  int64_t                     length;
  cardano_cbor_reader_state_t state;
  TRY(cardano_cbor_reader_read_start_map(reader, &length));
  for (;;)
  {
    TRY(cardano_cbor_reader_peek_state(reader, &state));
    if (state == CARDANO_CBOR_READER_STATE_END_MAP)
      break;
    TRY(proposal_credential(reader));
    TRY(proposal_uint(reader));
  }
  TRY(cardano_cbor_reader_read_end_map(reader));
cleanup:
  return code;
}

static cardano_error_t
proposal_unit_interval(cardano_cbor_reader_t* reader)
{
  cardano_unit_interval_t* value = NULL;
  cardano_error_t          code  = cardano_unit_interval_from_cbor(reader, &value);
  cardano_unit_interval_unref(&value);
  return code;
}

static cardano_error_t
proposal_protocol_version(cardano_cbor_reader_t* reader)
{
  cardano_protocol_version_t* value = NULL;
  cardano_error_t             code  = cardano_protocol_version_from_cbor(reader, &value);
  cardano_protocol_version_unref(&value);
  return code;
}

static cardano_error_t
check_constitution_reader(cardano_cbor_reader_t* reader)
{
  cardano_error_t code;
  TRY(proposal_array(reader, 2));
  TRY(check_anchor_reader(reader));
  TRY(proposal_optional(reader, proposal_policy));
  TRY(cardano_cbor_reader_read_end_array(reader));
cleanup:
  return code;
}

static cardano_error_t
check_proposed_param_updates_reader(cardano_cbor_reader_t* reader)
{
  cardano_error_t             code;
  int64_t                     size;
  cardano_cbor_reader_state_t state;
  TRY(cardano_cbor_reader_read_start_map(reader, &size));
  for (;;)
  {
    TRY(cardano_cbor_reader_peek_state(reader, &state));
    if (state == CARDANO_CBOR_READER_STATE_END_MAP)
      break;
    TRY(proposal_hash(reader, 28));
    TRY(check_protocol_param_update_reader(reader));
  }
  TRY(cardano_cbor_reader_read_end_map(reader));
cleanup:
  return code;
}

static cardano_error_t
check_update_reader(cardano_cbor_reader_t* reader)
{
  cardano_error_t code;
  TRY(proposal_array(reader, 2));
  TRY(check_proposed_param_updates_reader(reader));
  TRY(proposal_uint(reader));
  TRY(cardano_cbor_reader_read_end_array(reader));
cleanup:
  return code;
}

static cardano_error_t
check_parameter_change_action_reader(cardano_cbor_reader_t* reader)
{
  cardano_error_t code;
  uint64_t        kind;
  TRY(proposal_array(reader, 4));
  TRY(cardano_cbor_reader_read_uint(reader, &kind));
  if (kind != 0)
    return CARDANO_ERROR_INVALID_ARGUMENT;
  TRY(proposal_optional(reader, check_governance_action_id_reader));
  TRY(check_protocol_param_update_reader(reader));
  TRY(proposal_optional(reader, proposal_policy));
  TRY(cardano_cbor_reader_read_end_array(reader));
cleanup:
  return code;
}

static cardano_error_t
check_hard_fork_initiation_action_reader(cardano_cbor_reader_t* reader)
{
  cardano_error_t code;
  uint64_t        kind;
  TRY(proposal_array(reader, 3));
  TRY(cardano_cbor_reader_read_uint(reader, &kind));
  if (kind != 1)
    return CARDANO_ERROR_INVALID_ARGUMENT;
  TRY(proposal_optional(reader, check_governance_action_id_reader));
  TRY(proposal_protocol_version(reader));
  TRY(cardano_cbor_reader_read_end_array(reader));
cleanup:
  return code;
}

static cardano_error_t
check_treasury_withdrawals_action_reader(cardano_cbor_reader_t* reader)
{
  cardano_error_t code;
  uint64_t        kind;
  TRY(proposal_array(reader, 3));
  TRY(cardano_cbor_reader_read_uint(reader, &kind));
  if (kind != 2)
    return CARDANO_ERROR_INVALID_ARGUMENT;
  TRY(check_withdrawal_keys(reader));
  TRY(proposal_optional(reader, proposal_policy));
  TRY(cardano_cbor_reader_read_end_array(reader));
cleanup:
  return code;
}

static cardano_error_t
check_no_confidence_action_reader(cardano_cbor_reader_t* reader)
{
  cardano_error_t code;
  uint64_t        kind;
  TRY(proposal_array(reader, 2));
  TRY(cardano_cbor_reader_read_uint(reader, &kind));
  if (kind != 3)
    return CARDANO_ERROR_INVALID_ARGUMENT;
  TRY(proposal_optional(reader, check_governance_action_id_reader));
  TRY(cardano_cbor_reader_read_end_array(reader));
cleanup:
  return code;
}

static cardano_error_t
check_update_committee_action_reader(cardano_cbor_reader_t* reader)
{
  cardano_error_t code;
  uint64_t        kind;
  TRY(proposal_array(reader, 5));
  TRY(cardano_cbor_reader_read_uint(reader, &kind));
  if (kind != 4)
    return CARDANO_ERROR_INVALID_ARGUMENT;
  TRY(proposal_optional(reader, check_governance_action_id_reader));
  TRY(check_credential_set_reader(reader));
  TRY(check_committee_members_map_reader(reader));
  TRY(proposal_unit_interval(reader));
  TRY(cardano_cbor_reader_read_end_array(reader));
cleanup:
  return code;
}

static cardano_error_t
check_new_constitution_action_reader(cardano_cbor_reader_t* reader)
{
  cardano_error_t code;
  uint64_t        kind;
  TRY(proposal_array(reader, 3));
  TRY(cardano_cbor_reader_read_uint(reader, &kind));
  if (kind != 5)
    return CARDANO_ERROR_INVALID_ARGUMENT;
  TRY(proposal_optional(reader, check_governance_action_id_reader));
  TRY(check_constitution_reader(reader));
  TRY(cardano_cbor_reader_read_end_array(reader));
cleanup:
  return code;
}

static cardano_error_t
check_info_action_reader(cardano_cbor_reader_t* reader)
{
  cardano_error_t code;
  uint64_t        kind;
  TRY(proposal_array(reader, 1));
  TRY(cardano_cbor_reader_read_uint(reader, &kind));
  if (kind != 6)
    return CARDANO_ERROR_INVALID_ARGUMENT;
  TRY(cardano_cbor_reader_read_end_array(reader));
cleanup:
  return code;
}

static cardano_error_t
check_action_reader(cardano_cbor_reader_t* reader)
{
  cardano_cbor_reader_t* clone = NULL;
  uint64_t               kind;
  int64_t                size;
  cardano_error_t        code = cardano_cbor_reader_clone(reader, &clone);
  if (code == CARDANO_SUCCESS)
    code = cardano_cbor_reader_read_start_array(clone, &size);
  if (code == CARDANO_SUCCESS)
    code = cardano_cbor_reader_read_uint(clone, &kind);
  cardano_cbor_reader_unref(&clone);
  if (code != CARDANO_SUCCESS)
    return code;
  switch (kind)
  {
    case 0:
      return check_parameter_change_action_reader(reader);
    case 1:
      return check_hard_fork_initiation_action_reader(reader);
    case 2:
      return check_treasury_withdrawals_action_reader(reader);
    case 3:
      return check_no_confidence_action_reader(reader);
    case 4:
      return check_update_committee_action_reader(reader);
    case 5:
      return check_new_constitution_action_reader(reader);
    case 6:
      return check_info_action_reader(reader);
    default:
      return CARDANO_ERROR_INVALID_ARGUMENT;
  }
}

static cardano_error_t
check_proposal_procedure_reader(cardano_cbor_reader_t* reader)
{
  cardano_error_t code;
  TRY(proposal_array(reader, 4));
  TRY(proposal_uint(reader));
  TRY(proposal_reward(reader));
  TRY(check_action_reader(reader));
  TRY(check_anchor_reader(reader));
  TRY(cardano_cbor_reader_read_end_array(reader));
cleanup:
  return code;
}

static cardano_error_t
check_proposal_procedure_set_reader(cardano_cbor_reader_t* reader)
{
  cardano_error_t             code;
  int64_t                     size;
  cardano_cbor_reader_state_t state;
  TRY(cardano_cbor_reader_peek_state(reader, &state));
  if (state == CARDANO_CBOR_READER_STATE_TAG)
  {
    cardano_cbor_tag_t tag;
    TRY(cardano_cbor_reader_read_tag(reader, &tag));
    if (tag != 258)
      return CARDANO_ERROR_INVALID_ARGUMENT;
  }
  TRY(cardano_cbor_reader_read_start_array(reader, &size));
  for (;;)
  {
    TRY(cardano_cbor_reader_peek_state(reader, &state));
    if (state == CARDANO_CBOR_READER_STATE_END_ARRAY)
      break;
    TRY(check_proposal_procedure_reader(reader));
  }
  TRY(cardano_cbor_reader_read_end_array(reader));
cleanup:
  return code;
}
#endif
