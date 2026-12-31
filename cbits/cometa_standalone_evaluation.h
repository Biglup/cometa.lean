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

#ifndef COMETA_STANDALONE_EVALUATION_H
#define COMETA_STANDALONE_EVALUATION_H

/* SINGLE PROGRAM EVALUATION *************************************************/

#define STRY(call)               \
  do                             \
  {                              \
    code = (call);               \
    if (code != CARDANO_SUCCESS) \
      goto cleanup;              \
  }                              \
  while (0)

/* All inputs are borrowed. The native result owns its arena and copied
 * arguments; this call copies only its outcome, spent units and encoded value
 * before releasing every native reference. A successful script can still have
 * an encoding error, which is returned separately in the child node's kind. */
LEAN_EXPORT lean_obj_res
cometa_lean_script_evaluate(
  b_lean_obj_arg script,
  uint8_t        language,
  uint64_t       protocol_major,
  b_lean_obj_arg models_bytes,
  b_lean_obj_arg arguments,
  uint64_t       cpu_budget,
  uint64_t       memory_budget)
{
  cardano_costmdls_t*          models       = NULL;
  cardano_cost_model_t*        model        = NULL;
  cardano_plutus_list_t*       parameters   = NULL;
  cardano_plutus_data_t*       data         = NULL;
  cardano_script_evaluation_t* evaluation   = NULL;
  cardano_buffer_t*            encoded      = NULL;
  lean_object*                 result       = NULL;
  cardano_error_t              code         = CARDANO_SUCCESS;
  int64_t                      cpu_spent    = 0;
  int64_t                      memory_spent = 0;

  if (language > 3 || cpu_budget > INT64_MAX || memory_budget > INT64_MAX)
    return native_error(CARDANO_ERROR_INVALID_ARGUMENT);

  STRY(parse_cost_models(models_bytes, &models));
  STRY(cardano_costmdls_get_by_language_id(models, language, &model));
  if (model == NULL)
  {
    code = CARDANO_ERROR_INVALID_PLUTUS_COST_MODEL;
    goto cleanup;
  }

  STRY(cardano_plutus_list_new(&parameters));
  for (size_t i = 0; i < lean_array_size(arguments); ++i)
  {
    STRY(parse_data(lean_array_get_core(arguments, i), &data));
    STRY(cardano_plutus_list_add(parameters, data));
    cardano_plutus_data_unref(&data);
    data = NULL;
  }

  STRY(cardano_script_evaluate(
    lean_sarray_cptr(script), lean_sarray_size(script), (cardano_plutus_language_version_t)language, protocol_major, model, parameters, (int64_t)cpu_budget, (int64_t)memory_budget, &evaluation));
  if (evaluation == NULL)
  {
    code = CARDANO_ERROR_ILLEGAL_STATE;
    goto cleanup;
  }

  STRY(cardano_script_evaluation_get_spent(evaluation, &cpu_spent, &memory_spent));
  if (cpu_spent < 0 || memory_spent < 0)
  {
    code = CARDANO_ERROR_ILLEGAL_STATE;
    goto cleanup;
  }

  cardano_script_evaluation_status_t status        = cardano_script_evaluation_get_status(evaluation);
  cardano_error_t                    encoding_code = CARDANO_SUCCESS;
  if (status == CARDANO_SCRIPT_EVALUATION_SUCCESS)
    encoding_code = cardano_script_evaluation_to_cbor(evaluation, &encoded);

  lean_object* value = encoding_code != CARDANO_SUCCESS || encoded == NULL ? copy_bytes(NULL, 0) : copy_bytes(cardano_buffer_get_data(encoded), cardano_buffer_get_size(encoded));
  lean_object* spent = component_leaf((uint64_t)encoding_code, (uint64_t)memory_spent, copy_bytes(NULL, 0));
  result             = component_node((uint64_t)status, (uint64_t)cpu_spent, value, copy_bytes(NULL, 0), lean_mk_string(""), component_cons(spent, lean_box(0)));

cleanup:
  cardano_buffer_unref(&encoded);
  cardano_script_evaluation_unref(&evaluation);
  cardano_plutus_data_unref(&data);
  cardano_plutus_list_unref(&parameters);
  cardano_cost_model_unref(&model);
  cardano_costmdls_unref(&models);
  return code == CARDANO_SUCCESS ? lean_io_result_mk_ok(result) : native_error(code);
}

#undef STRY
#endif /* COMETA_STANDALONE_EVALUATION_H */
