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

#ifndef COMETA_PROTOCOL_H
#define COMETA_PROTOCOL_H
/* CODECS *******************************************************************/
/* Forward declarations: the witness adapter owns the shared cost-model codec. */
static cardano_error_t parse_cost_models(lean_object*, cardano_costmdls_t**);
static cardano_error_t serialize_cost_models(cardano_costmdls_t*, lean_object**);
static cardano_error_t check_cost_model_map(cardano_cbor_reader_t*);
static cardano_error_t check_protocol_param_update_reader(cardano_cbor_reader_t*);

/* Validate compound rational framing before native readers that leave local
 * child references allocated when the final array delimiter is malformed. */
static cardano_error_t
check_protocol_ratios(cardano_cbor_reader_t* reader, int64_t count)
{
  cardano_error_t          code;
  int64_t                  length;
  cardano_unit_interval_t* item = NULL;
  TRY(cardano_cbor_reader_read_start_array(reader, &length));
  if (length != count && length != -1)
    return CARDANO_ERROR_INVALID_ARGUMENT;
  for (int64_t i = 0; i < count; ++i)
  {
    code = cardano_unit_interval_from_cbor(reader, &item);
    cardano_unit_interval_unref(&item);
    item = NULL;
    if (code != CARDANO_SUCCESS)
      goto cleanup;
  }
  TRY(cardano_cbor_reader_read_end_array(reader));
cleanup:
  return code;
}

static cardano_error_t
parse_protocol_version(lean_object* bytes, cardano_protocol_version_t** result)
{
  cardano_cbor_reader_t* reader = cardano_cbor_reader_new(lean_sarray_cptr(bytes), lean_sarray_size(bytes));
  if (reader == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_error_t code = CARDANO_SUCCESS;
  if (code == CARDANO_SUCCESS)
    code = cardano_protocol_version_from_cbor(reader, result);
  if (code == CARDANO_SUCCESS)
    code = require_end(reader);
  cardano_cbor_reader_unref(&reader);
  return code;
}

static cardano_error_t
serialize_protocol_version(cardano_protocol_version_t* value, lean_object** result)
{
  cardano_cbor_writer_t* writer = cardano_cbor_writer_new();
  if (writer == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_error_t code = cardano_protocol_version_to_cbor(value, writer);
  if (code == CARDANO_SUCCESS)
    code = component_writer_bytes(writer, result);
  cardano_cbor_writer_unref(&writer);
  return code;
}

static cardano_error_t
parse_ex_units(lean_object* bytes, cardano_ex_units_t** result)
{
  cardano_cbor_reader_t* reader = cardano_cbor_reader_new(lean_sarray_cptr(bytes), lean_sarray_size(bytes));
  if (reader == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_error_t code = CARDANO_SUCCESS;
  if (code == CARDANO_SUCCESS)
    code = cardano_ex_units_from_cbor(reader, result);
  if (code == CARDANO_SUCCESS)
    code = require_end(reader);
  cardano_cbor_reader_unref(&reader);
  return code;
}

static cardano_error_t
serialize_ex_units(cardano_ex_units_t* value, lean_object** result)
{
  cardano_cbor_writer_t* writer = cardano_cbor_writer_new();
  if (writer == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_error_t code = cardano_ex_units_to_cbor(value, writer);
  if (code == CARDANO_SUCCESS)
    code = component_writer_bytes(writer, result);
  cardano_cbor_writer_unref(&writer);
  return code;
}

static cardano_error_t
parse_ex_unit_prices(lean_object* bytes, cardano_ex_unit_prices_t** result)
{
  cardano_cbor_reader_t* reader = cardano_cbor_reader_new(lean_sarray_cptr(bytes), lean_sarray_size(bytes));
  if (reader == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_cbor_reader_t* clone = NULL;
  cardano_error_t        code  = cardano_cbor_reader_clone(reader, &clone);
  if (code == CARDANO_SUCCESS)
    code = check_protocol_ratios(clone, 2);
  cardano_cbor_reader_unref(&clone);
  if (code == CARDANO_SUCCESS)
    code = cardano_ex_unit_prices_from_cbor(reader, result);
  if (code == CARDANO_SUCCESS)
    code = require_end(reader);
  cardano_cbor_reader_unref(&reader);
  return code;
}

static cardano_error_t
serialize_ex_unit_prices(cardano_ex_unit_prices_t* value, lean_object** result)
{
  cardano_cbor_writer_t* writer = cardano_cbor_writer_new();
  if (writer == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_error_t code = cardano_ex_unit_prices_to_cbor(value, writer);
  if (code == CARDANO_SUCCESS)
    code = component_writer_bytes(writer, result);
  cardano_cbor_writer_unref(&writer);
  return code;
}

static cardano_error_t
parse_pool_voting_thresholds(lean_object* bytes, cardano_pool_voting_thresholds_t** result)
{
  cardano_cbor_reader_t* reader = cardano_cbor_reader_new(lean_sarray_cptr(bytes), lean_sarray_size(bytes));
  if (reader == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_cbor_reader_t* clone = NULL;
  cardano_error_t        code  = cardano_cbor_reader_clone(reader, &clone);
  if (code == CARDANO_SUCCESS)
    code = check_protocol_ratios(clone, 5);
  cardano_cbor_reader_unref(&clone);
  if (code == CARDANO_SUCCESS)
    code = cardano_pool_voting_thresholds_from_cbor(reader, result);
  if (code == CARDANO_SUCCESS)
    code = require_end(reader);
  cardano_cbor_reader_unref(&reader);
  return code;
}

static cardano_error_t
serialize_pool_voting_thresholds(cardano_pool_voting_thresholds_t* value, lean_object** result)
{
  cardano_cbor_writer_t* writer = cardano_cbor_writer_new();
  if (writer == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_error_t code = cardano_pool_voting_thresholds_to_cbor(value, writer);
  if (code == CARDANO_SUCCESS)
    code = component_writer_bytes(writer, result);
  cardano_cbor_writer_unref(&writer);
  return code;
}

static cardano_error_t
parse_drep_voting_thresholds(lean_object* bytes, cardano_drep_voting_thresholds_t** result)
{
  cardano_cbor_reader_t* reader = cardano_cbor_reader_new(lean_sarray_cptr(bytes), lean_sarray_size(bytes));
  if (reader == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_cbor_reader_t* clone = NULL;
  cardano_error_t        code  = cardano_cbor_reader_clone(reader, &clone);
  if (code == CARDANO_SUCCESS)
    code = check_protocol_ratios(clone, 10);
  cardano_cbor_reader_unref(&clone);
  if (code == CARDANO_SUCCESS)
    code = cardano_drep_voting_thresholds_from_cbor(reader, result);
  if (code == CARDANO_SUCCESS)
    code = require_end(reader);
  cardano_cbor_reader_unref(&reader);
  return code;
}

static cardano_error_t
serialize_drep_voting_thresholds(cardano_drep_voting_thresholds_t* value, lean_object** result)
{
  cardano_cbor_writer_t* writer = cardano_cbor_writer_new();
  if (writer == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_error_t code = cardano_drep_voting_thresholds_to_cbor(value, writer);
  if (code == CARDANO_SUCCESS)
    code = component_writer_bytes(writer, result);
  cardano_cbor_writer_unref(&writer);
  return code;
}

static cardano_error_t
parse_protocol_param_update(lean_object* bytes, cardano_protocol_param_update_t** result)
{
  cardano_cbor_reader_t* reader = cardano_cbor_reader_new(lean_sarray_cptr(bytes), lean_sarray_size(bytes));
  if (reader == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_error_t        code  = CARDANO_SUCCESS;
  cardano_cbor_reader_t* clone = NULL;
  code                         = cardano_cbor_reader_clone(reader, &clone);
  if (code == CARDANO_SUCCESS)
    code = check_protocol_param_update_reader(clone);
  cardano_cbor_reader_unref(&clone);
  if (code == CARDANO_SUCCESS)
    code = cardano_protocol_param_update_from_cbor(reader, result);
  if (code == CARDANO_SUCCESS)
    code = require_end(reader);
  cardano_cbor_reader_unref(&reader);
  return code;
}

static cardano_error_t
serialize_protocol_param_update(cardano_protocol_param_update_t* value, lean_object** result)
{
  cardano_cbor_writer_t* writer = cardano_cbor_writer_new();
  if (writer == NULL)
    return CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
  cardano_error_t code = cardano_protocol_param_update_to_cbor(value, writer);
  if (code == CARDANO_SUCCESS)
    code = component_writer_bytes(writer, result);
  cardano_cbor_writer_unref(&writer);
  return code;
}

/* PROTOCOL_VERSION *********************************************************/
static cardano_error_t
build_protocol_version(lean_object* fields, cardano_protocol_version_t** result)
{
  lean_object*    nodes[2];
  cardano_error_t code;
  TRY(ledger_children(fields, 2, nodes));
  TRY(cardano_protocol_version_new(FIELD_NUMBER(nodes[0]), FIELD_NUMBER(nodes[1]), result));
cleanup:
  return code;
}

static cardano_error_t
read_protocol_version(cardano_protocol_version_t* value, lean_object** result)
{
  lean_object* children = lean_box(0);
  children              = component_cons(component_leaf(0, cardano_protocol_version_get_major(value), copy_bytes(NULL, 0)), children);
  children              = component_cons(component_leaf(0, cardano_protocol_version_get_minor(value), copy_bytes(NULL, 0)), children);
  *result               = component_node(0, 0, copy_bytes(NULL, 0), copy_bytes(NULL, 0), lean_mk_string(""), component_reverse(children));
  return CARDANO_SUCCESS;
}

/* EX_UNITS *********************************************************/
static cardano_error_t
build_ex_units(lean_object* fields, cardano_ex_units_t** result)
{
  lean_object*    nodes[2];
  cardano_error_t code;
  TRY(ledger_children(fields, 2, nodes));
  TRY(cardano_ex_units_new(FIELD_NUMBER(nodes[0]), FIELD_NUMBER(nodes[1]), result));
cleanup:
  return code;
}

static cardano_error_t
read_ex_units(cardano_ex_units_t* value, lean_object** result)
{
  lean_object* children = lean_box(0);
  children              = component_cons(component_leaf(0, cardano_ex_units_get_memory(value), copy_bytes(NULL, 0)), children);
  children              = component_cons(component_leaf(0, cardano_ex_units_get_cpu_steps(value), copy_bytes(NULL, 0)), children);
  *result               = component_node(0, 0, copy_bytes(NULL, 0), copy_bytes(NULL, 0), lean_mk_string(""), component_reverse(children));
  return CARDANO_SUCCESS;
}

/* EX_UNIT_PRICES *********************************************************/
static cardano_error_t
build_ex_unit_prices(lean_object* fields, cardano_ex_unit_prices_t** result)
{
  lean_object*             nodes[2];
  cardano_error_t          code;
  cardano_unit_interval_t* item0 = NULL;
  cardano_unit_interval_t* item1 = NULL;
  TRY(ledger_children(fields, 2, nodes));
  TRY(parse_unit_interval(FIELD_BYTES(nodes[0]), &item0));
  TRY(parse_unit_interval(FIELD_BYTES(nodes[1]), &item1));
  TRY(cardano_ex_unit_prices_new(item0, item1, result));
cleanup:
  cardano_unit_interval_unref(&item0);
  cardano_unit_interval_unref(&item1);
  return code;
}

static cardano_error_t
read_ex_unit_prices(cardano_ex_unit_prices_t* value, lean_object** result)
{
  lean_object*             children = lean_box(0);
  cardano_error_t          code     = CARDANO_SUCCESS;
  cardano_unit_interval_t* item     = NULL;
  lean_object*             bytes    = NULL;
  TRY(cardano_ex_unit_prices_get_memory_prices(value, &item));
  TRY(serialize_unit_interval(item, &bytes));
  cardano_unit_interval_unref(&item);
  item     = NULL;
  children = component_cons(component_leaf(0, 0, bytes), children);
  bytes    = NULL;
  TRY(cardano_ex_unit_prices_get_steps_prices(value, &item));
  TRY(serialize_unit_interval(item, &bytes));
  cardano_unit_interval_unref(&item);
  item     = NULL;
  children = component_cons(component_leaf(0, 0, bytes), children);
  bytes    = NULL;
  *result  = component_node(0, 0, copy_bytes(NULL, 0), copy_bytes(NULL, 0), lean_mk_string(""), component_reverse(children));
  return CARDANO_SUCCESS;
cleanup:
  cardano_unit_interval_unref(&item);
  if (bytes != NULL)
    lean_dec(bytes);
  lean_dec(children);
  return code;
}

/* POOL_VOTING_THRESHOLDS *********************************************************/
static cardano_error_t
build_pool_voting_thresholds(lean_object* fields, cardano_pool_voting_thresholds_t** result)
{
  lean_object*             nodes[5];
  cardano_error_t          code;
  cardano_unit_interval_t* item0 = NULL;
  cardano_unit_interval_t* item1 = NULL;
  cardano_unit_interval_t* item2 = NULL;
  cardano_unit_interval_t* item3 = NULL;
  cardano_unit_interval_t* item4 = NULL;
  TRY(ledger_children(fields, 5, nodes));
  TRY(parse_unit_interval(FIELD_BYTES(nodes[0]), &item0));
  TRY(parse_unit_interval(FIELD_BYTES(nodes[1]), &item1));
  TRY(parse_unit_interval(FIELD_BYTES(nodes[2]), &item2));
  TRY(parse_unit_interval(FIELD_BYTES(nodes[3]), &item3));
  TRY(parse_unit_interval(FIELD_BYTES(nodes[4]), &item4));
  TRY(cardano_pool_voting_thresholds_new(item0, item1, item2, item3, item4, result));
cleanup:
  cardano_unit_interval_unref(&item0);
  cardano_unit_interval_unref(&item1);
  cardano_unit_interval_unref(&item2);
  cardano_unit_interval_unref(&item3);
  cardano_unit_interval_unref(&item4);
  return code;
}

static cardano_error_t
read_pool_voting_thresholds(cardano_pool_voting_thresholds_t* value, lean_object** result)
{
  lean_object*             children = lean_box(0);
  cardano_error_t          code     = CARDANO_SUCCESS;
  cardano_unit_interval_t* item     = NULL;
  lean_object*             bytes    = NULL;
  TRY(cardano_pool_voting_thresholds_get_motion_no_confidence(value, &item));
  TRY(serialize_unit_interval(item, &bytes));
  cardano_unit_interval_unref(&item);
  item     = NULL;
  children = component_cons(component_leaf(0, 0, bytes), children);
  bytes    = NULL;
  TRY(cardano_pool_voting_thresholds_get_committee_normal(value, &item));
  TRY(serialize_unit_interval(item, &bytes));
  cardano_unit_interval_unref(&item);
  item     = NULL;
  children = component_cons(component_leaf(0, 0, bytes), children);
  bytes    = NULL;
  TRY(cardano_pool_voting_thresholds_get_committee_no_confidence(value, &item));
  TRY(serialize_unit_interval(item, &bytes));
  cardano_unit_interval_unref(&item);
  item     = NULL;
  children = component_cons(component_leaf(0, 0, bytes), children);
  bytes    = NULL;
  TRY(cardano_pool_voting_thresholds_get_hard_fork_initiation(value, &item));
  TRY(serialize_unit_interval(item, &bytes));
  cardano_unit_interval_unref(&item);
  item     = NULL;
  children = component_cons(component_leaf(0, 0, bytes), children);
  bytes    = NULL;
  TRY(cardano_pool_voting_thresholds_get_security_relevant_param(value, &item));
  TRY(serialize_unit_interval(item, &bytes));
  cardano_unit_interval_unref(&item);
  item     = NULL;
  children = component_cons(component_leaf(0, 0, bytes), children);
  bytes    = NULL;
  *result  = component_node(0, 0, copy_bytes(NULL, 0), copy_bytes(NULL, 0), lean_mk_string(""), component_reverse(children));
  return CARDANO_SUCCESS;
cleanup:
  cardano_unit_interval_unref(&item);
  if (bytes != NULL)
    lean_dec(bytes);
  lean_dec(children);
  return code;
}

/* DREP_VOTING_THRESHOLDS *********************************************************/
static cardano_error_t
build_drep_voting_thresholds(lean_object* fields, cardano_drep_voting_thresholds_t** result)
{
  lean_object*             nodes[10];
  cardano_error_t          code;
  cardano_unit_interval_t* item0 = NULL;
  cardano_unit_interval_t* item1 = NULL;
  cardano_unit_interval_t* item2 = NULL;
  cardano_unit_interval_t* item3 = NULL;
  cardano_unit_interval_t* item4 = NULL;
  cardano_unit_interval_t* item5 = NULL;
  cardano_unit_interval_t* item6 = NULL;
  cardano_unit_interval_t* item7 = NULL;
  cardano_unit_interval_t* item8 = NULL;
  cardano_unit_interval_t* item9 = NULL;
  TRY(ledger_children(fields, 10, nodes));
  TRY(parse_unit_interval(FIELD_BYTES(nodes[0]), &item0));
  TRY(parse_unit_interval(FIELD_BYTES(nodes[1]), &item1));
  TRY(parse_unit_interval(FIELD_BYTES(nodes[2]), &item2));
  TRY(parse_unit_interval(FIELD_BYTES(nodes[3]), &item3));
  TRY(parse_unit_interval(FIELD_BYTES(nodes[4]), &item4));
  TRY(parse_unit_interval(FIELD_BYTES(nodes[5]), &item5));
  TRY(parse_unit_interval(FIELD_BYTES(nodes[6]), &item6));
  TRY(parse_unit_interval(FIELD_BYTES(nodes[7]), &item7));
  TRY(parse_unit_interval(FIELD_BYTES(nodes[8]), &item8));
  TRY(parse_unit_interval(FIELD_BYTES(nodes[9]), &item9));
  TRY(cardano_drep_voting_thresholds_new(item0, item1, item2, item3, item4, item5, item6, item7, item8, item9, result));
cleanup:
  cardano_unit_interval_unref(&item0);
  cardano_unit_interval_unref(&item1);
  cardano_unit_interval_unref(&item2);
  cardano_unit_interval_unref(&item3);
  cardano_unit_interval_unref(&item4);
  cardano_unit_interval_unref(&item5);
  cardano_unit_interval_unref(&item6);
  cardano_unit_interval_unref(&item7);
  cardano_unit_interval_unref(&item8);
  cardano_unit_interval_unref(&item9);
  return code;
}

static cardano_error_t
read_drep_voting_thresholds(cardano_drep_voting_thresholds_t* value, lean_object** result)
{
  lean_object*             children = lean_box(0);
  cardano_error_t          code     = CARDANO_SUCCESS;
  cardano_unit_interval_t* item     = NULL;
  lean_object*             bytes    = NULL;
  TRY(cardano_drep_voting_thresholds_get_motion_no_confidence(value, &item));
  TRY(serialize_unit_interval(item, &bytes));
  cardano_unit_interval_unref(&item);
  item     = NULL;
  children = component_cons(component_leaf(0, 0, bytes), children);
  bytes    = NULL;
  TRY(cardano_drep_voting_thresholds_get_committee_normal(value, &item));
  TRY(serialize_unit_interval(item, &bytes));
  cardano_unit_interval_unref(&item);
  item     = NULL;
  children = component_cons(component_leaf(0, 0, bytes), children);
  bytes    = NULL;
  TRY(cardano_drep_voting_thresholds_get_committee_no_confidence(value, &item));
  TRY(serialize_unit_interval(item, &bytes));
  cardano_unit_interval_unref(&item);
  item     = NULL;
  children = component_cons(component_leaf(0, 0, bytes), children);
  bytes    = NULL;
  TRY(cardano_drep_voting_thresholds_get_update_constitution(value, &item));
  TRY(serialize_unit_interval(item, &bytes));
  cardano_unit_interval_unref(&item);
  item     = NULL;
  children = component_cons(component_leaf(0, 0, bytes), children);
  bytes    = NULL;
  TRY(cardano_drep_voting_thresholds_get_hard_fork_initiation(value, &item));
  TRY(serialize_unit_interval(item, &bytes));
  cardano_unit_interval_unref(&item);
  item     = NULL;
  children = component_cons(component_leaf(0, 0, bytes), children);
  bytes    = NULL;
  TRY(cardano_drep_voting_thresholds_get_pp_network_group(value, &item));
  TRY(serialize_unit_interval(item, &bytes));
  cardano_unit_interval_unref(&item);
  item     = NULL;
  children = component_cons(component_leaf(0, 0, bytes), children);
  bytes    = NULL;
  TRY(cardano_drep_voting_thresholds_get_pp_economic_group(value, &item));
  TRY(serialize_unit_interval(item, &bytes));
  cardano_unit_interval_unref(&item);
  item     = NULL;
  children = component_cons(component_leaf(0, 0, bytes), children);
  bytes    = NULL;
  TRY(cardano_drep_voting_thresholds_get_pp_technical_group(value, &item));
  TRY(serialize_unit_interval(item, &bytes));
  cardano_unit_interval_unref(&item);
  item     = NULL;
  children = component_cons(component_leaf(0, 0, bytes), children);
  bytes    = NULL;
  TRY(cardano_drep_voting_thresholds_get_pp_governance_group(value, &item));
  TRY(serialize_unit_interval(item, &bytes));
  cardano_unit_interval_unref(&item);
  item     = NULL;
  children = component_cons(component_leaf(0, 0, bytes), children);
  bytes    = NULL;
  TRY(cardano_drep_voting_thresholds_get_treasury_withdrawal(value, &item));
  TRY(serialize_unit_interval(item, &bytes));
  cardano_unit_interval_unref(&item);
  item     = NULL;
  children = component_cons(component_leaf(0, 0, bytes), children);
  bytes    = NULL;
  *result  = component_node(0, 0, copy_bytes(NULL, 0), copy_bytes(NULL, 0), lean_mk_string(""), component_reverse(children));
  return CARDANO_SUCCESS;
cleanup:
  cardano_unit_interval_unref(&item);
  if (bytes != NULL)
    lean_dec(bytes);
  lean_dec(children);
  return code;
}

/* SPARSE UPDATES ***********************************************************/
static cardano_error_t
build_protocol_param_update(lean_object* fields, cardano_protocol_param_update_t** result)
{
  cardano_error_t                  code;
  cardano_protocol_param_update_t* update = NULL;
  TRY(cardano_protocol_param_update_new(&update));
  for (lean_object* list = FIELD_CHILDREN(fields); !lean_is_scalar(list); list = lean_ctor_get(list, 1))
  {
    lean_object* field  = lean_ctor_get(list, 0);
    uint64_t     number = FIELD_NUMBER(field);
    lean_object* bytes  = FIELD_BYTES(field);
    switch (FIELD_KIND(field))
    {
      case 0:
      {
        code = cardano_protocol_param_update_set_min_fee_a(update, &number);
        break;
      }
      case 1:
      {
        code = cardano_protocol_param_update_set_min_fee_b(update, &number);
        break;
      }
      case 2:
      {
        code = cardano_protocol_param_update_set_max_block_body_size(update, &number);
        break;
      }
      case 3:
      {
        code = cardano_protocol_param_update_set_max_tx_size(update, &number);
        break;
      }
      case 4:
      {
        code = cardano_protocol_param_update_set_max_block_header_size(update, &number);
        break;
      }
      case 5:
      {
        code = cardano_protocol_param_update_set_key_deposit(update, &number);
        break;
      }
      case 6:
      {
        code = cardano_protocol_param_update_set_pool_deposit(update, &number);
        break;
      }
      case 7:
      {
        code = cardano_protocol_param_update_set_max_epoch(update, &number);
        break;
      }
      case 8:
      {
        code = cardano_protocol_param_update_set_n_opt(update, &number);
        break;
      }
      case 9:
      {
        cardano_unit_interval_t* item = NULL;
        code                          = parse_unit_interval(bytes, &item);
        if (code == CARDANO_SUCCESS)
          code = cardano_protocol_param_update_set_pool_pledge_influence(update, item);
        cardano_unit_interval_unref(&item);
        break;
      }
      case 10:
      {
        cardano_unit_interval_t* item = NULL;
        code                          = parse_unit_interval(bytes, &item);
        if (code == CARDANO_SUCCESS)
          code = cardano_protocol_param_update_set_expansion_rate(update, item);
        cardano_unit_interval_unref(&item);
        break;
      }
      case 11:
      {
        cardano_unit_interval_t* item = NULL;
        code                          = parse_unit_interval(bytes, &item);
        if (code == CARDANO_SUCCESS)
          code = cardano_protocol_param_update_set_treasury_growth_rate(update, item);
        cardano_unit_interval_unref(&item);
        break;
      }
      case 12:
      {
        cardano_unit_interval_t* item = NULL;
        code                          = parse_unit_interval(bytes, &item);
        if (code == CARDANO_SUCCESS)
          code = cardano_protocol_param_update_set_d(update, item);
        cardano_unit_interval_unref(&item);
        break;
      }
      case 13:
      {
        cardano_buffer_t* item = cardano_buffer_new(lean_sarray_size(bytes) == 0 ? 1 : lean_sarray_size(bytes));
        if (item == NULL)
        {
          code = CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
          goto cleanup;
        }
        /* Neutral nonce has length zero. Avoid native zero-capacity realloc. */
        code = CARDANO_SUCCESS;
        if (lean_sarray_size(bytes) != 0)
          code = cardano_buffer_write(item, lean_sarray_cptr(bytes), lean_sarray_size(bytes));
        if (code == CARDANO_SUCCESS)
          code = cardano_protocol_param_update_set_extra_entropy(update, item);
        cardano_buffer_unref(&item);
        break;
      }
      case 14:
      {
        cardano_protocol_version_t* item = NULL;
        code                             = parse_protocol_version(bytes, &item);
        if (code == CARDANO_SUCCESS)
          code = cardano_protocol_param_update_set_protocol_version(update, item);
        cardano_protocol_version_unref(&item);
        break;
      }
      case 16:
      {
        code = cardano_protocol_param_update_set_min_pool_cost(update, &number);
        break;
      }
      case 17:
      {
        code = cardano_protocol_param_update_set_ada_per_utxo_byte(update, &number);
        break;
      }
      case 18:
      {
        cardano_costmdls_t* item = NULL;
        code                     = parse_cost_models(bytes, &item);
        if (code == CARDANO_SUCCESS)
          code = cardano_protocol_param_update_set_cost_models(update, item);
        cardano_costmdls_unref(&item);
        break;
      }
      case 19:
      {
        cardano_ex_unit_prices_t* item = NULL;
        code                           = parse_ex_unit_prices(bytes, &item);
        if (code == CARDANO_SUCCESS)
          code = cardano_protocol_param_update_set_execution_costs(update, item);
        cardano_ex_unit_prices_unref(&item);
        break;
      }
      case 20:
      {
        cardano_ex_units_t* item = NULL;
        code                     = parse_ex_units(bytes, &item);
        if (code == CARDANO_SUCCESS)
          code = cardano_protocol_param_update_set_max_tx_ex_units(update, item);
        cardano_ex_units_unref(&item);
        break;
      }
      case 21:
      {
        cardano_ex_units_t* item = NULL;
        code                     = parse_ex_units(bytes, &item);
        if (code == CARDANO_SUCCESS)
          code = cardano_protocol_param_update_set_max_block_ex_units(update, item);
        cardano_ex_units_unref(&item);
        break;
      }
      case 22:
      {
        code = cardano_protocol_param_update_set_max_value_size(update, &number);
        break;
      }
      case 23:
      {
        code = cardano_protocol_param_update_set_collateral_percentage(update, &number);
        break;
      }
      case 24:
      {
        code = cardano_protocol_param_update_set_max_collateral_inputs(update, &number);
        break;
      }
      case 25:
      {
        cardano_pool_voting_thresholds_t* item = NULL;
        code                                   = parse_pool_voting_thresholds(bytes, &item);
        if (code == CARDANO_SUCCESS)
          code = cardano_protocol_param_update_set_pool_voting_thresholds(update, item);
        cardano_pool_voting_thresholds_unref(&item);
        break;
      }
      case 26:
      {
        cardano_drep_voting_thresholds_t* item = NULL;
        code                                   = parse_drep_voting_thresholds(bytes, &item);
        if (code == CARDANO_SUCCESS)
          code = cardano_protocol_param_update_set_drep_voting_thresholds(update, item);
        cardano_drep_voting_thresholds_unref(&item);
        break;
      }
      case 27:
      {
        code = cardano_protocol_param_update_set_min_committee_size(update, &number);
        break;
      }
      case 28:
      {
        code = cardano_protocol_param_update_set_committee_term_limit(update, &number);
        break;
      }
      case 29:
      {
        code = cardano_protocol_param_update_set_governance_action_validity_period(update, &number);
        break;
      }
      case 30:
      {
        code = cardano_protocol_param_update_set_governance_action_deposit(update, &number);
        break;
      }
      case 31:
      {
        code = cardano_protocol_param_update_set_drep_deposit(update, &number);
        break;
      }
      case 32:
      {
        code = cardano_protocol_param_update_set_drep_inactivity_period(update, &number);
        break;
      }
      case 33:
      {
        cardano_unit_interval_t* item = NULL;
        code                          = parse_unit_interval(bytes, &item);
        if (code == CARDANO_SUCCESS)
          code = cardano_protocol_param_update_set_ref_script_cost_per_byte(update, item);
        cardano_unit_interval_unref(&item);
        break;
      }
      case 34:
      {
        code = cardano_protocol_param_update_set_max_ref_script_size_per_block(update, &number);
        break;
      }
      case 35:
      {
        code = cardano_protocol_param_update_set_max_ref_script_size_per_tx(update, &number);
        break;
      }
      case 36:
      {
        code = cardano_protocol_param_update_set_ref_script_cost_stride(update, &number);
        break;
      }
      case 37:
      {
        cardano_unit_interval_t* item = NULL;
        code                          = parse_unit_interval(bytes, &item);
        if (code == CARDANO_SUCCESS)
          code = cardano_protocol_param_update_set_ref_script_cost_multiplier(update, item);
        cardano_unit_interval_unref(&item);
        break;
      }
      case 38:
      {
        if (number == 0)
        {
          code = cardano_protocol_param_update_set_max_pledge_leverage_unbounded(update);
          break;
        }
        cardano_unit_interval_t* item = NULL;
        code                          = parse_unit_interval(bytes, &item);
        if (code == CARDANO_SUCCESS)
          code = cardano_protocol_param_update_set_max_pledge_leverage(update, item);
        cardano_unit_interval_unref(&item);
        break;
      }
      case 39:
      {
        cardano_unit_interval_t* item = NULL;
        code                          = parse_unit_interval(bytes, &item);
        if (code == CARDANO_SUCCESS)
          code = cardano_protocol_param_update_set_min_pool_margin(update, item);
        cardano_unit_interval_unref(&item);
        break;
      }
      case 40:
      {
        code = cardano_protocol_param_update_set_leios_announcement_period_length(update, &number);
        break;
      }
      case 41:
      {
        code = cardano_protocol_param_update_set_leios_vote_period_length(update, &number);
        break;
      }
      case 42:
      {
        code = cardano_protocol_param_update_set_leios_diffusion_period_length(update, &number);
        break;
      }
      case 43:
      {
        code = cardano_protocol_param_update_set_leios_committee_size(update, &number);
        break;
      }
      case 44:
      {
        cardano_unit_interval_t* item = NULL;
        code                          = parse_unit_interval(bytes, &item);
        if (code == CARDANO_SUCCESS)
          code = cardano_protocol_param_update_set_leios_quorum_stake_threshold(update, item);
        cardano_unit_interval_unref(&item);
        break;
      }
      case 45:
      {
        code = cardano_protocol_param_update_set_max_endorser_block_references_size(update, &number);
        break;
      }
      case 46:
      {
        code = cardano_protocol_param_update_set_max_endorser_block_txs_size(update, &number);
        break;
      }
      case 47:
      {
        cardano_ex_units_t* item = NULL;
        code                     = parse_ex_units(bytes, &item);
        if (code == CARDANO_SUCCESS)
          code = cardano_protocol_param_update_set_max_endorser_block_execution_units(update, item);
        cardano_ex_units_unref(&item);
        break;
      }
      case 48:
      {
        code = cardano_protocol_param_update_set_max_ref_script_size_per_endorser_block(update, &number);
        break;
      }
      case 49:
      {
        code = cardano_protocol_param_update_set_peras_min_candidate_block_age(update, &number);
        break;
      }
      case 50:
      {
        cardano_unit_interval_t* item = NULL;
        code                          = parse_unit_interval(bytes, &item);
        if (code == CARDANO_SUCCESS)
          code = cardano_protocol_param_update_set_peras_healing_factor(update, item);
        cardano_unit_interval_unref(&item);
        break;
      }
      case 51:
      {
        code = cardano_protocol_param_update_set_peras_cert_boost(update, &number);
        break;
      }
      case 52:
      {
        code = cardano_protocol_param_update_set_peras_target_committee_size(update, &number);
        break;
      }
      case 53:
      {
        code = lean_sarray_size(bytes) == 0 ? cardano_protocol_param_update_set_peras_bootstrap_round_null(update) : cardano_protocol_param_update_set_peras_bootstrap_round(update, &number);
        break;
      }
      case 54:
      {
        cardano_unit_interval_t* item = NULL;
        code                          = parse_unit_interval(bytes, &item);
        if (code == CARDANO_SUCCESS)
          code = cardano_protocol_param_update_set_peras_quorum_threshold_safety_margin(update, item);
        cardano_unit_interval_unref(&item);
        break;
      }
      case 55:
      {
        code = cardano_protocol_param_update_set_ref_inputs_cost_per_multi_asset_byte(update, &number);
        break;
      }
      case 56:
      {
        code = cardano_protocol_param_update_set_ref_inputs_cost_per_datum_byte(update, &number);
        break;
      }
      default:
        code = CARDANO_ERROR_INVALID_ARGUMENT;
        break;
    }
    if (code != CARDANO_SUCCESS)
      goto cleanup;
  }
  *result = update;
  update  = NULL;
cleanup:
  cardano_protocol_param_update_unref(&update);
  return code;
}

static cardano_error_t
read_protocol_param_update(cardano_protocol_param_update_t* value, lean_object** result)
{
  cardano_error_t code     = CARDANO_SUCCESS;
  lean_object*    children = lean_box(0);
  {
    lean_object* bytes  = NULL;
    uint64_t     number = 0;
    code                = cardano_protocol_param_update_get_min_fee_a(value, &number);
    if (code == CARDANO_SUCCESS)
      bytes = copy_bytes(NULL, 0);
    if (code == CARDANO_SUCCESS)
      children = component_cons(component_leaf(0, number, bytes), children);
    else
    {
      if (bytes != NULL)
        lean_dec(bytes);
      if (code != CARDANO_ERROR_ELEMENT_NOT_FOUND)
        goto cleanup;
    }
  }
  {
    lean_object* bytes  = NULL;
    uint64_t     number = 0;
    code                = cardano_protocol_param_update_get_min_fee_b(value, &number);
    if (code == CARDANO_SUCCESS)
      bytes = copy_bytes(NULL, 0);
    if (code == CARDANO_SUCCESS)
      children = component_cons(component_leaf(1, number, bytes), children);
    else
    {
      if (bytes != NULL)
        lean_dec(bytes);
      if (code != CARDANO_ERROR_ELEMENT_NOT_FOUND)
        goto cleanup;
    }
  }
  {
    lean_object* bytes  = NULL;
    uint64_t     number = 0;
    code                = cardano_protocol_param_update_get_max_block_body_size(value, &number);
    if (code == CARDANO_SUCCESS)
      bytes = copy_bytes(NULL, 0);
    if (code == CARDANO_SUCCESS)
      children = component_cons(component_leaf(2, number, bytes), children);
    else
    {
      if (bytes != NULL)
        lean_dec(bytes);
      if (code != CARDANO_ERROR_ELEMENT_NOT_FOUND)
        goto cleanup;
    }
  }
  {
    lean_object* bytes  = NULL;
    uint64_t     number = 0;
    code                = cardano_protocol_param_update_get_max_tx_size(value, &number);
    if (code == CARDANO_SUCCESS)
      bytes = copy_bytes(NULL, 0);
    if (code == CARDANO_SUCCESS)
      children = component_cons(component_leaf(3, number, bytes), children);
    else
    {
      if (bytes != NULL)
        lean_dec(bytes);
      if (code != CARDANO_ERROR_ELEMENT_NOT_FOUND)
        goto cleanup;
    }
  }
  {
    lean_object* bytes  = NULL;
    uint64_t     number = 0;
    code                = cardano_protocol_param_update_get_max_block_header_size(value, &number);
    if (code == CARDANO_SUCCESS)
      bytes = copy_bytes(NULL, 0);
    if (code == CARDANO_SUCCESS)
      children = component_cons(component_leaf(4, number, bytes), children);
    else
    {
      if (bytes != NULL)
        lean_dec(bytes);
      if (code != CARDANO_ERROR_ELEMENT_NOT_FOUND)
        goto cleanup;
    }
  }
  {
    lean_object* bytes  = NULL;
    uint64_t     number = 0;
    code                = cardano_protocol_param_update_get_key_deposit(value, &number);
    if (code == CARDANO_SUCCESS)
      bytes = copy_bytes(NULL, 0);
    if (code == CARDANO_SUCCESS)
      children = component_cons(component_leaf(5, number, bytes), children);
    else
    {
      if (bytes != NULL)
        lean_dec(bytes);
      if (code != CARDANO_ERROR_ELEMENT_NOT_FOUND)
        goto cleanup;
    }
  }
  {
    lean_object* bytes  = NULL;
    uint64_t     number = 0;
    code                = cardano_protocol_param_update_get_pool_deposit(value, &number);
    if (code == CARDANO_SUCCESS)
      bytes = copy_bytes(NULL, 0);
    if (code == CARDANO_SUCCESS)
      children = component_cons(component_leaf(6, number, bytes), children);
    else
    {
      if (bytes != NULL)
        lean_dec(bytes);
      if (code != CARDANO_ERROR_ELEMENT_NOT_FOUND)
        goto cleanup;
    }
  }
  {
    lean_object* bytes  = NULL;
    uint64_t     number = 0;
    code                = cardano_protocol_param_update_get_max_epoch(value, &number);
    if (code == CARDANO_SUCCESS)
      bytes = copy_bytes(NULL, 0);
    if (code == CARDANO_SUCCESS)
      children = component_cons(component_leaf(7, number, bytes), children);
    else
    {
      if (bytes != NULL)
        lean_dec(bytes);
      if (code != CARDANO_ERROR_ELEMENT_NOT_FOUND)
        goto cleanup;
    }
  }
  {
    lean_object* bytes  = NULL;
    uint64_t     number = 0;
    code                = cardano_protocol_param_update_get_n_opt(value, &number);
    if (code == CARDANO_SUCCESS)
      bytes = copy_bytes(NULL, 0);
    if (code == CARDANO_SUCCESS)
      children = component_cons(component_leaf(8, number, bytes), children);
    else
    {
      if (bytes != NULL)
        lean_dec(bytes);
      if (code != CARDANO_ERROR_ELEMENT_NOT_FOUND)
        goto cleanup;
    }
  }
  {
    lean_object*             bytes  = NULL;
    uint64_t                 number = 0;
    cardano_unit_interval_t* item   = NULL;
    code                            = cardano_protocol_param_update_get_pool_pledge_influence(value, &item);
    if (code == CARDANO_SUCCESS)
      code = serialize_unit_interval(item, &bytes);
    cardano_unit_interval_unref(&item);
    if (code == CARDANO_SUCCESS)
      children = component_cons(component_leaf(9, number, bytes), children);
    else
    {
      if (bytes != NULL)
        lean_dec(bytes);
      if (code != CARDANO_ERROR_ELEMENT_NOT_FOUND)
        goto cleanup;
    }
  }
  {
    lean_object*             bytes  = NULL;
    uint64_t                 number = 0;
    cardano_unit_interval_t* item   = NULL;
    code                            = cardano_protocol_param_update_get_expansion_rate(value, &item);
    if (code == CARDANO_SUCCESS)
      code = serialize_unit_interval(item, &bytes);
    cardano_unit_interval_unref(&item);
    if (code == CARDANO_SUCCESS)
      children = component_cons(component_leaf(10, number, bytes), children);
    else
    {
      if (bytes != NULL)
        lean_dec(bytes);
      if (code != CARDANO_ERROR_ELEMENT_NOT_FOUND)
        goto cleanup;
    }
  }
  {
    lean_object*             bytes  = NULL;
    uint64_t                 number = 0;
    cardano_unit_interval_t* item   = NULL;
    code                            = cardano_protocol_param_update_get_treasury_growth_rate(value, &item);
    if (code == CARDANO_SUCCESS)
      code = serialize_unit_interval(item, &bytes);
    cardano_unit_interval_unref(&item);
    if (code == CARDANO_SUCCESS)
      children = component_cons(component_leaf(11, number, bytes), children);
    else
    {
      if (bytes != NULL)
        lean_dec(bytes);
      if (code != CARDANO_ERROR_ELEMENT_NOT_FOUND)
        goto cleanup;
    }
  }
  {
    lean_object*             bytes  = NULL;
    uint64_t                 number = 0;
    cardano_unit_interval_t* item   = NULL;
    code                            = cardano_protocol_param_update_get_d(value, &item);
    if (code == CARDANO_SUCCESS)
      code = serialize_unit_interval(item, &bytes);
    cardano_unit_interval_unref(&item);
    if (code == CARDANO_SUCCESS)
      children = component_cons(component_leaf(12, number, bytes), children);
    else
    {
      if (bytes != NULL)
        lean_dec(bytes);
      if (code != CARDANO_ERROR_ELEMENT_NOT_FOUND)
        goto cleanup;
    }
  }
  {
    lean_object*      bytes  = NULL;
    uint64_t          number = 0;
    cardano_buffer_t* item   = NULL;
    code                     = cardano_protocol_param_update_get_extra_entropy(value, &item);
    if (code == CARDANO_SUCCESS)
      bytes = copy_bytes(cardano_buffer_get_data(item), cardano_buffer_get_size(item));
    cardano_buffer_unref(&item);
    if (code == CARDANO_SUCCESS)
      children = component_cons(component_leaf(13, number, bytes), children);
    else
    {
      if (bytes != NULL)
        lean_dec(bytes);
      if (code != CARDANO_ERROR_ELEMENT_NOT_FOUND)
        goto cleanup;
    }
  }
  {
    lean_object*                bytes  = NULL;
    uint64_t                    number = 0;
    cardano_protocol_version_t* item   = NULL;
    code                               = cardano_protocol_param_update_get_protocol_version(value, &item);
    if (code == CARDANO_SUCCESS)
      code = serialize_protocol_version(item, &bytes);
    cardano_protocol_version_unref(&item);
    if (code == CARDANO_SUCCESS)
      children = component_cons(component_leaf(14, number, bytes), children);
    else
    {
      if (bytes != NULL)
        lean_dec(bytes);
      if (code != CARDANO_ERROR_ELEMENT_NOT_FOUND)
        goto cleanup;
    }
  }
  {
    lean_object* bytes  = NULL;
    uint64_t     number = 0;
    code                = cardano_protocol_param_update_get_min_pool_cost(value, &number);
    if (code == CARDANO_SUCCESS)
      bytes = copy_bytes(NULL, 0);
    if (code == CARDANO_SUCCESS)
      children = component_cons(component_leaf(16, number, bytes), children);
    else
    {
      if (bytes != NULL)
        lean_dec(bytes);
      if (code != CARDANO_ERROR_ELEMENT_NOT_FOUND)
        goto cleanup;
    }
  }
  {
    lean_object* bytes  = NULL;
    uint64_t     number = 0;
    code                = cardano_protocol_param_update_get_ada_per_utxo_byte(value, &number);
    if (code == CARDANO_SUCCESS)
      bytes = copy_bytes(NULL, 0);
    if (code == CARDANO_SUCCESS)
      children = component_cons(component_leaf(17, number, bytes), children);
    else
    {
      if (bytes != NULL)
        lean_dec(bytes);
      if (code != CARDANO_ERROR_ELEMENT_NOT_FOUND)
        goto cleanup;
    }
  }
  {
    lean_object*        bytes  = NULL;
    uint64_t            number = 0;
    cardano_costmdls_t* item   = NULL;
    code                       = cardano_protocol_param_update_get_cost_models(value, &item);
    if (code == CARDANO_SUCCESS)
      code = serialize_cost_models(item, &bytes);
    cardano_costmdls_unref(&item);
    if (code == CARDANO_SUCCESS)
      children = component_cons(component_leaf(18, number, bytes), children);
    else
    {
      if (bytes != NULL)
        lean_dec(bytes);
      if (code != CARDANO_ERROR_ELEMENT_NOT_FOUND)
        goto cleanup;
    }
  }
  {
    lean_object*              bytes  = NULL;
    uint64_t                  number = 0;
    cardano_ex_unit_prices_t* item   = NULL;
    code                             = cardano_protocol_param_update_get_execution_costs(value, &item);
    if (code == CARDANO_SUCCESS)
      code = serialize_ex_unit_prices(item, &bytes);
    cardano_ex_unit_prices_unref(&item);
    if (code == CARDANO_SUCCESS)
      children = component_cons(component_leaf(19, number, bytes), children);
    else
    {
      if (bytes != NULL)
        lean_dec(bytes);
      if (code != CARDANO_ERROR_ELEMENT_NOT_FOUND)
        goto cleanup;
    }
  }
  {
    lean_object*        bytes  = NULL;
    uint64_t            number = 0;
    cardano_ex_units_t* item   = NULL;
    code                       = cardano_protocol_param_update_get_max_tx_ex_units(value, &item);
    if (code == CARDANO_SUCCESS)
      code = serialize_ex_units(item, &bytes);
    cardano_ex_units_unref(&item);
    if (code == CARDANO_SUCCESS)
      children = component_cons(component_leaf(20, number, bytes), children);
    else
    {
      if (bytes != NULL)
        lean_dec(bytes);
      if (code != CARDANO_ERROR_ELEMENT_NOT_FOUND)
        goto cleanup;
    }
  }
  {
    lean_object*        bytes  = NULL;
    uint64_t            number = 0;
    cardano_ex_units_t* item   = NULL;
    code                       = cardano_protocol_param_update_get_max_block_ex_units(value, &item);
    if (code == CARDANO_SUCCESS)
      code = serialize_ex_units(item, &bytes);
    cardano_ex_units_unref(&item);
    if (code == CARDANO_SUCCESS)
      children = component_cons(component_leaf(21, number, bytes), children);
    else
    {
      if (bytes != NULL)
        lean_dec(bytes);
      if (code != CARDANO_ERROR_ELEMENT_NOT_FOUND)
        goto cleanup;
    }
  }
  {
    lean_object* bytes  = NULL;
    uint64_t     number = 0;
    code                = cardano_protocol_param_update_get_max_value_size(value, &number);
    if (code == CARDANO_SUCCESS)
      bytes = copy_bytes(NULL, 0);
    if (code == CARDANO_SUCCESS)
      children = component_cons(component_leaf(22, number, bytes), children);
    else
    {
      if (bytes != NULL)
        lean_dec(bytes);
      if (code != CARDANO_ERROR_ELEMENT_NOT_FOUND)
        goto cleanup;
    }
  }
  {
    lean_object* bytes  = NULL;
    uint64_t     number = 0;
    code                = cardano_protocol_param_update_get_collateral_percentage(value, &number);
    if (code == CARDANO_SUCCESS)
      bytes = copy_bytes(NULL, 0);
    if (code == CARDANO_SUCCESS)
      children = component_cons(component_leaf(23, number, bytes), children);
    else
    {
      if (bytes != NULL)
        lean_dec(bytes);
      if (code != CARDANO_ERROR_ELEMENT_NOT_FOUND)
        goto cleanup;
    }
  }
  {
    lean_object* bytes  = NULL;
    uint64_t     number = 0;
    code                = cardano_protocol_param_update_get_max_collateral_inputs(value, &number);
    if (code == CARDANO_SUCCESS)
      bytes = copy_bytes(NULL, 0);
    if (code == CARDANO_SUCCESS)
      children = component_cons(component_leaf(24, number, bytes), children);
    else
    {
      if (bytes != NULL)
        lean_dec(bytes);
      if (code != CARDANO_ERROR_ELEMENT_NOT_FOUND)
        goto cleanup;
    }
  }
  {
    lean_object*                      bytes  = NULL;
    uint64_t                          number = 0;
    cardano_pool_voting_thresholds_t* item   = NULL;
    code                                     = cardano_protocol_param_update_get_pool_voting_thresholds(value, &item);
    if (code == CARDANO_SUCCESS)
      code = serialize_pool_voting_thresholds(item, &bytes);
    cardano_pool_voting_thresholds_unref(&item);
    if (code == CARDANO_SUCCESS)
      children = component_cons(component_leaf(25, number, bytes), children);
    else
    {
      if (bytes != NULL)
        lean_dec(bytes);
      if (code != CARDANO_ERROR_ELEMENT_NOT_FOUND)
        goto cleanup;
    }
  }
  {
    lean_object*                      bytes  = NULL;
    uint64_t                          number = 0;
    cardano_drep_voting_thresholds_t* item   = NULL;
    code                                     = cardano_protocol_param_update_get_drep_voting_thresholds(value, &item);
    if (code == CARDANO_SUCCESS)
      code = serialize_drep_voting_thresholds(item, &bytes);
    cardano_drep_voting_thresholds_unref(&item);
    if (code == CARDANO_SUCCESS)
      children = component_cons(component_leaf(26, number, bytes), children);
    else
    {
      if (bytes != NULL)
        lean_dec(bytes);
      if (code != CARDANO_ERROR_ELEMENT_NOT_FOUND)
        goto cleanup;
    }
  }
  {
    lean_object* bytes  = NULL;
    uint64_t     number = 0;
    code                = cardano_protocol_param_update_get_min_committee_size(value, &number);
    if (code == CARDANO_SUCCESS)
      bytes = copy_bytes(NULL, 0);
    if (code == CARDANO_SUCCESS)
      children = component_cons(component_leaf(27, number, bytes), children);
    else
    {
      if (bytes != NULL)
        lean_dec(bytes);
      if (code != CARDANO_ERROR_ELEMENT_NOT_FOUND)
        goto cleanup;
    }
  }
  {
    lean_object* bytes  = NULL;
    uint64_t     number = 0;
    code                = cardano_protocol_param_update_get_committee_term_limit(value, &number);
    if (code == CARDANO_SUCCESS)
      bytes = copy_bytes(NULL, 0);
    if (code == CARDANO_SUCCESS)
      children = component_cons(component_leaf(28, number, bytes), children);
    else
    {
      if (bytes != NULL)
        lean_dec(bytes);
      if (code != CARDANO_ERROR_ELEMENT_NOT_FOUND)
        goto cleanup;
    }
  }
  {
    lean_object* bytes  = NULL;
    uint64_t     number = 0;
    code                = cardano_protocol_param_update_get_governance_action_validity_period(value, &number);
    if (code == CARDANO_SUCCESS)
      bytes = copy_bytes(NULL, 0);
    if (code == CARDANO_SUCCESS)
      children = component_cons(component_leaf(29, number, bytes), children);
    else
    {
      if (bytes != NULL)
        lean_dec(bytes);
      if (code != CARDANO_ERROR_ELEMENT_NOT_FOUND)
        goto cleanup;
    }
  }
  {
    lean_object* bytes  = NULL;
    uint64_t     number = 0;
    code                = cardano_protocol_param_update_get_governance_action_deposit(value, &number);
    if (code == CARDANO_SUCCESS)
      bytes = copy_bytes(NULL, 0);
    if (code == CARDANO_SUCCESS)
      children = component_cons(component_leaf(30, number, bytes), children);
    else
    {
      if (bytes != NULL)
        lean_dec(bytes);
      if (code != CARDANO_ERROR_ELEMENT_NOT_FOUND)
        goto cleanup;
    }
  }
  {
    lean_object* bytes  = NULL;
    uint64_t     number = 0;
    code                = cardano_protocol_param_update_get_drep_deposit(value, &number);
    if (code == CARDANO_SUCCESS)
      bytes = copy_bytes(NULL, 0);
    if (code == CARDANO_SUCCESS)
      children = component_cons(component_leaf(31, number, bytes), children);
    else
    {
      if (bytes != NULL)
        lean_dec(bytes);
      if (code != CARDANO_ERROR_ELEMENT_NOT_FOUND)
        goto cleanup;
    }
  }
  {
    lean_object* bytes  = NULL;
    uint64_t     number = 0;
    code                = cardano_protocol_param_update_get_drep_inactivity_period(value, &number);
    if (code == CARDANO_SUCCESS)
      bytes = copy_bytes(NULL, 0);
    if (code == CARDANO_SUCCESS)
      children = component_cons(component_leaf(32, number, bytes), children);
    else
    {
      if (bytes != NULL)
        lean_dec(bytes);
      if (code != CARDANO_ERROR_ELEMENT_NOT_FOUND)
        goto cleanup;
    }
  }
  {
    lean_object*             bytes  = NULL;
    uint64_t                 number = 0;
    cardano_unit_interval_t* item   = NULL;
    code                            = cardano_protocol_param_update_get_ref_script_cost_per_byte(value, &item);
    if (code == CARDANO_SUCCESS)
      code = serialize_unit_interval(item, &bytes);
    cardano_unit_interval_unref(&item);
    if (code == CARDANO_SUCCESS)
      children = component_cons(component_leaf(33, number, bytes), children);
    else
    {
      if (bytes != NULL)
        lean_dec(bytes);
      if (code != CARDANO_ERROR_ELEMENT_NOT_FOUND)
        goto cleanup;
    }
  }
  {
    lean_object* bytes  = NULL;
    uint64_t     number = 0;
    code                = cardano_protocol_param_update_get_max_ref_script_size_per_block(value, &number);
    if (code == CARDANO_SUCCESS)
      bytes = copy_bytes(NULL, 0);
    if (code == CARDANO_SUCCESS)
      children = component_cons(component_leaf(34, number, bytes), children);
    else
    {
      if (bytes != NULL)
        lean_dec(bytes);
      if (code != CARDANO_ERROR_ELEMENT_NOT_FOUND)
        goto cleanup;
    }
  }
  {
    lean_object* bytes  = NULL;
    uint64_t     number = 0;
    code                = cardano_protocol_param_update_get_max_ref_script_size_per_tx(value, &number);
    if (code == CARDANO_SUCCESS)
      bytes = copy_bytes(NULL, 0);
    if (code == CARDANO_SUCCESS)
      children = component_cons(component_leaf(35, number, bytes), children);
    else
    {
      if (bytes != NULL)
        lean_dec(bytes);
      if (code != CARDANO_ERROR_ELEMENT_NOT_FOUND)
        goto cleanup;
    }
  }
  {
    lean_object* bytes  = NULL;
    uint64_t     number = 0;
    code                = cardano_protocol_param_update_get_ref_script_cost_stride(value, &number);
    if (code == CARDANO_SUCCESS)
      bytes = copy_bytes(NULL, 0);
    if (code == CARDANO_SUCCESS)
      children = component_cons(component_leaf(36, number, bytes), children);
    else
    {
      if (bytes != NULL)
        lean_dec(bytes);
      if (code != CARDANO_ERROR_ELEMENT_NOT_FOUND)
        goto cleanup;
    }
  }
  {
    lean_object*             bytes  = NULL;
    uint64_t                 number = 0;
    cardano_unit_interval_t* item   = NULL;
    code                            = cardano_protocol_param_update_get_ref_script_cost_multiplier(value, &item);
    if (code == CARDANO_SUCCESS)
      code = serialize_unit_interval(item, &bytes);
    cardano_unit_interval_unref(&item);
    if (code == CARDANO_SUCCESS)
      children = component_cons(component_leaf(37, number, bytes), children);
    else
    {
      if (bytes != NULL)
        lean_dec(bytes);
      if (code != CARDANO_ERROR_ELEMENT_NOT_FOUND)
        goto cleanup;
    }
  }
  {
    lean_object*             bytes  = NULL;
    uint64_t                 number = 0;
    cardano_unit_interval_t* item   = NULL;
    code                            = cardano_protocol_param_update_get_max_pledge_leverage(value, &item);
    if (code == CARDANO_SUCCESS)
    {
      number = item == NULL ? 0 : 1;
      if (item == NULL)
        bytes = copy_bytes(NULL, 0);
      else
        code = serialize_unit_interval(item, &bytes);
    }
    cardano_unit_interval_unref(&item);
    if (code == CARDANO_SUCCESS)
      children = component_cons(component_leaf(38, number, bytes), children);
    else
    {
      if (bytes != NULL)
        lean_dec(bytes);
      if (code != CARDANO_ERROR_ELEMENT_NOT_FOUND)
        goto cleanup;
    }
  }
  {
    lean_object*             bytes  = NULL;
    uint64_t                 number = 0;
    cardano_unit_interval_t* item   = NULL;
    code                            = cardano_protocol_param_update_get_min_pool_margin(value, &item);
    if (code == CARDANO_SUCCESS)
      code = serialize_unit_interval(item, &bytes);
    cardano_unit_interval_unref(&item);
    if (code == CARDANO_SUCCESS)
      children = component_cons(component_leaf(39, number, bytes), children);
    else
    {
      if (bytes != NULL)
        lean_dec(bytes);
      if (code != CARDANO_ERROR_ELEMENT_NOT_FOUND)
        goto cleanup;
    }
  }
  {
    lean_object* bytes  = NULL;
    uint64_t     number = 0;
    code                = cardano_protocol_param_update_get_leios_announcement_period_length(value, &number);
    if (code == CARDANO_SUCCESS)
      bytes = copy_bytes(NULL, 0);
    if (code == CARDANO_SUCCESS)
      children = component_cons(component_leaf(40, number, bytes), children);
    else
    {
      if (bytes != NULL)
        lean_dec(bytes);
      if (code != CARDANO_ERROR_ELEMENT_NOT_FOUND)
        goto cleanup;
    }
  }
  {
    lean_object* bytes  = NULL;
    uint64_t     number = 0;
    code                = cardano_protocol_param_update_get_leios_vote_period_length(value, &number);
    if (code == CARDANO_SUCCESS)
      bytes = copy_bytes(NULL, 0);
    if (code == CARDANO_SUCCESS)
      children = component_cons(component_leaf(41, number, bytes), children);
    else
    {
      if (bytes != NULL)
        lean_dec(bytes);
      if (code != CARDANO_ERROR_ELEMENT_NOT_FOUND)
        goto cleanup;
    }
  }
  {
    lean_object* bytes  = NULL;
    uint64_t     number = 0;
    code                = cardano_protocol_param_update_get_leios_diffusion_period_length(value, &number);
    if (code == CARDANO_SUCCESS)
      bytes = copy_bytes(NULL, 0);
    if (code == CARDANO_SUCCESS)
      children = component_cons(component_leaf(42, number, bytes), children);
    else
    {
      if (bytes != NULL)
        lean_dec(bytes);
      if (code != CARDANO_ERROR_ELEMENT_NOT_FOUND)
        goto cleanup;
    }
  }
  {
    lean_object* bytes  = NULL;
    uint64_t     number = 0;
    code                = cardano_protocol_param_update_get_leios_committee_size(value, &number);
    if (code == CARDANO_SUCCESS)
      bytes = copy_bytes(NULL, 0);
    if (code == CARDANO_SUCCESS)
      children = component_cons(component_leaf(43, number, bytes), children);
    else
    {
      if (bytes != NULL)
        lean_dec(bytes);
      if (code != CARDANO_ERROR_ELEMENT_NOT_FOUND)
        goto cleanup;
    }
  }
  {
    lean_object*             bytes  = NULL;
    uint64_t                 number = 0;
    cardano_unit_interval_t* item   = NULL;
    code                            = cardano_protocol_param_update_get_leios_quorum_stake_threshold(value, &item);
    if (code == CARDANO_SUCCESS)
      code = serialize_unit_interval(item, &bytes);
    cardano_unit_interval_unref(&item);
    if (code == CARDANO_SUCCESS)
      children = component_cons(component_leaf(44, number, bytes), children);
    else
    {
      if (bytes != NULL)
        lean_dec(bytes);
      if (code != CARDANO_ERROR_ELEMENT_NOT_FOUND)
        goto cleanup;
    }
  }
  {
    lean_object* bytes  = NULL;
    uint64_t     number = 0;
    code                = cardano_protocol_param_update_get_max_endorser_block_references_size(value, &number);
    if (code == CARDANO_SUCCESS)
      bytes = copy_bytes(NULL, 0);
    if (code == CARDANO_SUCCESS)
      children = component_cons(component_leaf(45, number, bytes), children);
    else
    {
      if (bytes != NULL)
        lean_dec(bytes);
      if (code != CARDANO_ERROR_ELEMENT_NOT_FOUND)
        goto cleanup;
    }
  }
  {
    lean_object* bytes  = NULL;
    uint64_t     number = 0;
    code                = cardano_protocol_param_update_get_max_endorser_block_txs_size(value, &number);
    if (code == CARDANO_SUCCESS)
      bytes = copy_bytes(NULL, 0);
    if (code == CARDANO_SUCCESS)
      children = component_cons(component_leaf(46, number, bytes), children);
    else
    {
      if (bytes != NULL)
        lean_dec(bytes);
      if (code != CARDANO_ERROR_ELEMENT_NOT_FOUND)
        goto cleanup;
    }
  }
  {
    lean_object*        bytes  = NULL;
    uint64_t            number = 0;
    cardano_ex_units_t* item   = NULL;
    code                       = cardano_protocol_param_update_get_max_endorser_block_execution_units(value, &item);
    if (code == CARDANO_SUCCESS)
      code = serialize_ex_units(item, &bytes);
    cardano_ex_units_unref(&item);
    if (code == CARDANO_SUCCESS)
      children = component_cons(component_leaf(47, number, bytes), children);
    else
    {
      if (bytes != NULL)
        lean_dec(bytes);
      if (code != CARDANO_ERROR_ELEMENT_NOT_FOUND)
        goto cleanup;
    }
  }
  {
    lean_object* bytes  = NULL;
    uint64_t     number = 0;
    code                = cardano_protocol_param_update_get_max_ref_script_size_per_endorser_block(value, &number);
    if (code == CARDANO_SUCCESS)
      bytes = copy_bytes(NULL, 0);
    if (code == CARDANO_SUCCESS)
      children = component_cons(component_leaf(48, number, bytes), children);
    else
    {
      if (bytes != NULL)
        lean_dec(bytes);
      if (code != CARDANO_ERROR_ELEMENT_NOT_FOUND)
        goto cleanup;
    }
  }
  {
    lean_object* bytes  = NULL;
    uint64_t     number = 0;
    code                = cardano_protocol_param_update_get_peras_min_candidate_block_age(value, &number);
    if (code == CARDANO_SUCCESS)
      bytes = copy_bytes(NULL, 0);
    if (code == CARDANO_SUCCESS)
      children = component_cons(component_leaf(49, number, bytes), children);
    else
    {
      if (bytes != NULL)
        lean_dec(bytes);
      if (code != CARDANO_ERROR_ELEMENT_NOT_FOUND)
        goto cleanup;
    }
  }
  {
    lean_object*             bytes  = NULL;
    uint64_t                 number = 0;
    cardano_unit_interval_t* item   = NULL;
    code                            = cardano_protocol_param_update_get_peras_healing_factor(value, &item);
    if (code == CARDANO_SUCCESS)
      code = serialize_unit_interval(item, &bytes);
    cardano_unit_interval_unref(&item);
    if (code == CARDANO_SUCCESS)
      children = component_cons(component_leaf(50, number, bytes), children);
    else
    {
      if (bytes != NULL)
        lean_dec(bytes);
      if (code != CARDANO_ERROR_ELEMENT_NOT_FOUND)
        goto cleanup;
    }
  }
  {
    lean_object* bytes  = NULL;
    uint64_t     number = 0;
    code                = cardano_protocol_param_update_get_peras_cert_boost(value, &number);
    if (code == CARDANO_SUCCESS)
      bytes = copy_bytes(NULL, 0);
    if (code == CARDANO_SUCCESS)
      children = component_cons(component_leaf(51, number, bytes), children);
    else
    {
      if (bytes != NULL)
        lean_dec(bytes);
      if (code != CARDANO_ERROR_ELEMENT_NOT_FOUND)
        goto cleanup;
    }
  }
  {
    lean_object* bytes  = NULL;
    uint64_t     number = 0;
    code                = cardano_protocol_param_update_get_peras_target_committee_size(value, &number);
    if (code == CARDANO_SUCCESS)
      bytes = copy_bytes(NULL, 0);
    if (code == CARDANO_SUCCESS)
      children = component_cons(component_leaf(52, number, bytes), children);
    else
    {
      if (bytes != NULL)
        lean_dec(bytes);
      if (code != CARDANO_ERROR_ELEMENT_NOT_FOUND)
        goto cleanup;
    }
  }
  {
    lean_object* bytes  = NULL;
    uint64_t     number = 0;
    code                = cardano_protocol_param_update_get_peras_bootstrap_round(value, &number);
    if (cardano_protocol_param_update_has_peras_bootstrap_round(value))
    {
      bool is_null = cardano_protocol_param_update_is_peras_bootstrap_round_null(value);
      if (is_null)
        code = CARDANO_SUCCESS;
      byte_t present = 1;
      bytes          = copy_bytes(&present, is_null ? 0 : 1);
    }
    if (code == CARDANO_SUCCESS)
      children = component_cons(component_leaf(53, number, bytes), children);
    else
    {
      if (bytes != NULL)
        lean_dec(bytes);
      if (code != CARDANO_ERROR_ELEMENT_NOT_FOUND)
        goto cleanup;
    }
  }
  {
    lean_object*             bytes  = NULL;
    uint64_t                 number = 0;
    cardano_unit_interval_t* item   = NULL;
    code                            = cardano_protocol_param_update_get_peras_quorum_threshold_safety_margin(value, &item);
    if (code == CARDANO_SUCCESS)
      code = serialize_unit_interval(item, &bytes);
    cardano_unit_interval_unref(&item);
    if (code == CARDANO_SUCCESS)
      children = component_cons(component_leaf(54, number, bytes), children);
    else
    {
      if (bytes != NULL)
        lean_dec(bytes);
      if (code != CARDANO_ERROR_ELEMENT_NOT_FOUND)
        goto cleanup;
    }
  }
  {
    lean_object* bytes  = NULL;
    uint64_t     number = 0;
    code                = cardano_protocol_param_update_get_ref_inputs_cost_per_multi_asset_byte(value, &number);
    if (code == CARDANO_SUCCESS)
      bytes = copy_bytes(NULL, 0);
    if (code == CARDANO_SUCCESS)
      children = component_cons(component_leaf(55, number, bytes), children);
    else
    {
      if (bytes != NULL)
        lean_dec(bytes);
      if (code != CARDANO_ERROR_ELEMENT_NOT_FOUND)
        goto cleanup;
    }
  }
  {
    lean_object* bytes  = NULL;
    uint64_t     number = 0;
    code                = cardano_protocol_param_update_get_ref_inputs_cost_per_datum_byte(value, &number);
    if (code == CARDANO_SUCCESS)
      bytes = copy_bytes(NULL, 0);
    if (code == CARDANO_SUCCESS)
      children = component_cons(component_leaf(56, number, bytes), children);
    else
    {
      if (bytes != NULL)
        lean_dec(bytes);
      if (code != CARDANO_ERROR_ELEMENT_NOT_FOUND)
        goto cleanup;
    }
  }
  *result = component_node(0, 0, copy_bytes(NULL, 0), copy_bytes(NULL, 0), lean_mk_string(""), component_reverse(children));
  return CARDANO_SUCCESS;
cleanup:
  lean_dec(children);
  return code;
}

/* Reject duplicate keys before native setters overwrite their allocations.
 * Child readers always have their partial output released on failure. */
static cardano_error_t
check_protocol_param_update_reader(cardano_cbor_reader_t* reader)
{
  int64_t         size = 0;
  cardano_error_t code;
  uint64_t        seen = 0;
  TRY(cardano_cbor_reader_read_start_map(reader, &size));
  if (size < 0 || size > 56)
    return CARDANO_ERROR_INVALID_ARGUMENT;
  for (int64_t i = 0; i < size; ++i)
  {
    uint64_t key = 0;
    TRY(cardano_cbor_reader_read_uint(reader, &key));
    if (key > 56 || key == 15 || (seen & (UINT64_C(1) << key)) != 0)
      return CARDANO_ERROR_INVALID_ARGUMENT;
    seen |= UINT64_C(1) << key;
    switch (key)
    {
      case 0:
      {
        uint64_t number;
        TRY(cardano_cbor_reader_read_uint(reader, &number));
        break;
      }
      case 1:
      {
        uint64_t number;
        TRY(cardano_cbor_reader_read_uint(reader, &number));
        break;
      }
      case 2:
      {
        uint64_t number;
        TRY(cardano_cbor_reader_read_uint(reader, &number));
        break;
      }
      case 3:
      {
        uint64_t number;
        TRY(cardano_cbor_reader_read_uint(reader, &number));
        break;
      }
      case 4:
      {
        uint64_t number;
        TRY(cardano_cbor_reader_read_uint(reader, &number));
        break;
      }
      case 5:
      {
        uint64_t number;
        TRY(cardano_cbor_reader_read_uint(reader, &number));
        break;
      }
      case 6:
      {
        uint64_t number;
        TRY(cardano_cbor_reader_read_uint(reader, &number));
        break;
      }
      case 7:
      {
        uint64_t number;
        TRY(cardano_cbor_reader_read_uint(reader, &number));
        break;
      }
      case 8:
      {
        uint64_t number;
        TRY(cardano_cbor_reader_read_uint(reader, &number));
        break;
      }
      case 9:
      {
        cardano_unit_interval_t* item = NULL;
        code                          = cardano_unit_interval_from_cbor(reader, &item);
        cardano_unit_interval_unref(&item);
        if (code != CARDANO_SUCCESS)
          goto cleanup;
        break;
      }
      case 10:
      {
        cardano_unit_interval_t* item = NULL;
        code                          = cardano_unit_interval_from_cbor(reader, &item);
        cardano_unit_interval_unref(&item);
        if (code != CARDANO_SUCCESS)
          goto cleanup;
        break;
      }
      case 11:
      {
        cardano_unit_interval_t* item = NULL;
        code                          = cardano_unit_interval_from_cbor(reader, &item);
        cardano_unit_interval_unref(&item);
        if (code != CARDANO_SUCCESS)
          goto cleanup;
        break;
      }
      case 12:
      {
        cardano_unit_interval_t* item = NULL;
        code                          = cardano_unit_interval_from_cbor(reader, &item);
        cardano_unit_interval_unref(&item);
        if (code != CARDANO_SUCCESS)
          goto cleanup;
        break;
      }
      case 13:
      {
        int64_t           count;
        uint64_t          tag;
        cardano_buffer_t* nonce = NULL;
        TRY(cardano_cbor_reader_read_start_array(reader, &count));
        TRY(cardano_cbor_reader_read_uint(reader, &tag));
        if (!((count == 1 && tag == 0) || (count == 2 && tag == 1)))
          return CARDANO_ERROR_INVALID_ARGUMENT;
        if (count == 2)
        {
          code = cardano_cbor_reader_read_bytestring(reader, &nonce);
          if (code == CARDANO_SUCCESS && cardano_buffer_get_size(nonce) != 32)
            code = CARDANO_ERROR_INVALID_ARGUMENT;
          cardano_buffer_unref(&nonce);
          if (code != CARDANO_SUCCESS)
            goto cleanup;
        }
        TRY(cardano_cbor_reader_read_end_array(reader));
        break;
      }
      case 14:
      {
        cardano_protocol_version_t* item = NULL;
        code                             = cardano_protocol_version_from_cbor(reader, &item);
        cardano_protocol_version_unref(&item);
        if (code != CARDANO_SUCCESS)
          goto cleanup;
        break;
      }
      case 16:
      {
        uint64_t number;
        TRY(cardano_cbor_reader_read_uint(reader, &number));
        break;
      }
      case 17:
      {
        uint64_t number;
        TRY(cardano_cbor_reader_read_uint(reader, &number));
        break;
      }
      case 18:
      {
        TRY(check_cost_model_map(reader));
        break;
      }
      case 19:
      {
        TRY(check_protocol_ratios(reader, 2));
        break;
      }
      case 20:
      {
        cardano_ex_units_t* item = NULL;
        code                     = cardano_ex_units_from_cbor(reader, &item);
        cardano_ex_units_unref(&item);
        if (code != CARDANO_SUCCESS)
          goto cleanup;
        break;
      }
      case 21:
      {
        cardano_ex_units_t* item = NULL;
        code                     = cardano_ex_units_from_cbor(reader, &item);
        cardano_ex_units_unref(&item);
        if (code != CARDANO_SUCCESS)
          goto cleanup;
        break;
      }
      case 22:
      {
        uint64_t number;
        TRY(cardano_cbor_reader_read_uint(reader, &number));
        break;
      }
      case 23:
      {
        uint64_t number;
        TRY(cardano_cbor_reader_read_uint(reader, &number));
        break;
      }
      case 24:
      {
        uint64_t number;
        TRY(cardano_cbor_reader_read_uint(reader, &number));
        break;
      }
      case 25:
      {
        TRY(check_protocol_ratios(reader, 5));
        break;
      }
      case 26:
      {
        TRY(check_protocol_ratios(reader, 10));
        break;
      }
      case 27:
      {
        uint64_t number;
        TRY(cardano_cbor_reader_read_uint(reader, &number));
        break;
      }
      case 28:
      {
        uint64_t number;
        TRY(cardano_cbor_reader_read_uint(reader, &number));
        break;
      }
      case 29:
      {
        uint64_t number;
        TRY(cardano_cbor_reader_read_uint(reader, &number));
        break;
      }
      case 30:
      {
        uint64_t number;
        TRY(cardano_cbor_reader_read_uint(reader, &number));
        break;
      }
      case 31:
      {
        uint64_t number;
        TRY(cardano_cbor_reader_read_uint(reader, &number));
        break;
      }
      case 32:
      {
        uint64_t number;
        TRY(cardano_cbor_reader_read_uint(reader, &number));
        break;
      }
      case 33:
      {
        cardano_unit_interval_t* item = NULL;
        code                          = cardano_unit_interval_from_cbor(reader, &item);
        cardano_unit_interval_unref(&item);
        if (code != CARDANO_SUCCESS)
          goto cleanup;
        break;
      }
      case 34:
      {
        uint64_t number;
        TRY(cardano_cbor_reader_read_uint(reader, &number));
        break;
      }
      case 35:
      {
        uint64_t number;
        TRY(cardano_cbor_reader_read_uint(reader, &number));
        break;
      }
      case 36:
      {
        uint64_t number;
        TRY(cardano_cbor_reader_read_uint(reader, &number));
        break;
      }
      case 37:
      {
        cardano_unit_interval_t* item = NULL;
        code                          = cardano_unit_interval_from_cbor(reader, &item);
        cardano_unit_interval_unref(&item);
        if (code != CARDANO_SUCCESS)
          goto cleanup;
        break;
      }
      case 38:
      {
        cardano_cbor_reader_state_t state;
        TRY(cardano_cbor_reader_peek_state(reader, &state));
        if (state == CARDANO_CBOR_READER_STATE_NULL)
        {
          TRY(cardano_cbor_reader_read_null(reader));
          break;
        }
        cardano_unit_interval_t* item = NULL;
        code                          = cardano_unit_interval_from_cbor(reader, &item);
        cardano_unit_interval_unref(&item);
        if (code != CARDANO_SUCCESS)
          goto cleanup;
        break;
      }
      case 39:
      {
        cardano_unit_interval_t* item = NULL;
        code                          = cardano_unit_interval_from_cbor(reader, &item);
        cardano_unit_interval_unref(&item);
        if (code != CARDANO_SUCCESS)
          goto cleanup;
        break;
      }
      case 40:
      {
        uint64_t number;
        TRY(cardano_cbor_reader_read_uint(reader, &number));
        break;
      }
      case 41:
      {
        uint64_t number;
        TRY(cardano_cbor_reader_read_uint(reader, &number));
        break;
      }
      case 42:
      {
        uint64_t number;
        TRY(cardano_cbor_reader_read_uint(reader, &number));
        break;
      }
      case 43:
      {
        uint64_t number;
        TRY(cardano_cbor_reader_read_uint(reader, &number));
        break;
      }
      case 44:
      {
        cardano_unit_interval_t* item = NULL;
        code                          = cardano_unit_interval_from_cbor(reader, &item);
        cardano_unit_interval_unref(&item);
        if (code != CARDANO_SUCCESS)
          goto cleanup;
        break;
      }
      case 45:
      {
        uint64_t number;
        TRY(cardano_cbor_reader_read_uint(reader, &number));
        break;
      }
      case 46:
      {
        uint64_t number;
        TRY(cardano_cbor_reader_read_uint(reader, &number));
        break;
      }
      case 47:
      {
        cardano_ex_units_t* item = NULL;
        code                     = cardano_ex_units_from_cbor(reader, &item);
        cardano_ex_units_unref(&item);
        if (code != CARDANO_SUCCESS)
          goto cleanup;
        break;
      }
      case 48:
      {
        uint64_t number;
        TRY(cardano_cbor_reader_read_uint(reader, &number));
        break;
      }
      case 49:
      {
        uint64_t number;
        TRY(cardano_cbor_reader_read_uint(reader, &number));
        break;
      }
      case 50:
      {
        cardano_unit_interval_t* item = NULL;
        code                          = cardano_unit_interval_from_cbor(reader, &item);
        cardano_unit_interval_unref(&item);
        if (code != CARDANO_SUCCESS)
          goto cleanup;
        break;
      }
      case 51:
      {
        uint64_t number;
        TRY(cardano_cbor_reader_read_uint(reader, &number));
        break;
      }
      case 52:
      {
        uint64_t number;
        TRY(cardano_cbor_reader_read_uint(reader, &number));
        break;
      }
      case 53:
      {
        cardano_cbor_reader_state_t state;
        TRY(cardano_cbor_reader_peek_state(reader, &state));
        if (state == CARDANO_CBOR_READER_STATE_NULL)
        {
          TRY(cardano_cbor_reader_read_null(reader));
          break;
        }
        uint64_t number;
        TRY(cardano_cbor_reader_read_uint(reader, &number));
        break;
      }
      case 54:
      {
        cardano_unit_interval_t* item = NULL;
        code                          = cardano_unit_interval_from_cbor(reader, &item);
        cardano_unit_interval_unref(&item);
        if (code != CARDANO_SUCCESS)
          goto cleanup;
        break;
      }
      case 55:
      {
        uint64_t number;
        TRY(cardano_cbor_reader_read_uint(reader, &number));
        break;
      }
      case 56:
      {
        uint64_t number;
        TRY(cardano_cbor_reader_read_uint(reader, &number));
        break;
      }
    }
  }
  TRY(cardano_cbor_reader_read_end_map(reader));
cleanup:
  return code;
}
#endif
