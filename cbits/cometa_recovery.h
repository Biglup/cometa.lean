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

#ifndef COMETA_RECOVERY_H
#define COMETA_RECOVERY_H

#include <errno.h>
#include <fcntl.h>
#include <sys/stat.h>
#include <unistd.h>
#if defined(__linux__)
#include <sys/random.h>
#endif

/* SCOPED GENERATION *********************************************************/
/* Reuse the wallet's external class and lock/revocation discipline. No plaintext
 * enters a Lean object. Native allocation is wiped on every failure. */
LEAN_EXPORT lean_obj_res
cometa_lean_secret_generate(uint8_t size)
{
  if (size < 16 || size > 32 || size % 4 != 0)
    return native_error(CARDANO_ERROR_INVALID_ARGUMENT);
  cometa_secret* secret = calloc(1, sizeof(*secret));
  if (secret == NULL)
    return native_error(CARDANO_ERROR_MEMORY_ALLOCATION_FAILED);
  atomic_init(&secret->locked, false);
#if defined(__linux__)
  size_t filled = 0;
  while (filled < size)
  {
    ssize_t count = getrandom(secret->bytes + filled, size - filled, 0);
    if (count < 0 && errno == EINTR)
      continue;
    if (count <= 0)
    {
      secret_finalize(secret);
      return native_error(CARDANO_ERROR_INVALID_ARGUMENT);
    }
    filled += (size_t)count;
  }
#elif defined(__APPLE__)
  arc4random_buf(secret->bytes, size);
#else
  secret_finalize(secret);
  return native_error(CARDANO_ERROR_INVALID_ARGUMENT);
#endif
  secret->size = size;
  return lean_io_result_mk_ok(lean_alloc_external(get_secret_class(), secret));
}

/* MNEMONIC IMPORT ***********************************************************/
static bool
recovery_space(char value)
{
  return value == ' ' || value == '\t' || value == '\r' || value == '\n';
}

/* Borrow path. Read at most 257 bytes into stack storage; an extra byte detects
 * oversized or concurrently grown input. Regular-file preflight avoids FIFOs.
 * Native BIP39 validates vocabulary/checksum; wipe even partially decoded entropy. */
LEAN_EXPORT lean_obj_res
cometa_lean_secret_mnemonic(b_lean_obj_arg path)
{
  char            phrase[257] = { 0 };
  const char*     words[24]   = { 0 };
  size_t          used = 0, count = 0;
  int             fd = -1;
  struct stat     info;
  cardano_error_t code   = CARDANO_ERROR_INVALID_ARGUMENT;
  cometa_secret*  secret = NULL;
  if (strlen(lean_string_cstr(path)) != lean_string_size(path) - 1)
    goto cleanup;
  fd = open(lean_string_cstr(path), O_RDONLY | O_CLOEXEC | O_NONBLOCK);
  if (fd < 0 || fstat(fd, &info) != 0 || !S_ISREG(info.st_mode) || info.st_size > 256)
    goto cleanup;
  while (used < sizeof(phrase))
  {
    ssize_t read_count = read(fd, phrase + used, sizeof(phrase) - used);
    if (read_count < 0 && errno == EINTR)
      continue;
    if (read_count < 0)
      goto cleanup;
    if (read_count == 0)
      break;
    used += (size_t)read_count;
  }
  if (used == 0 || used > 256 || memchr(phrase, 0, used) != NULL)
    goto cleanup;
  for (size_t i = 0; i < used;)
  {
    if (recovery_space(phrase[i]))
    {
      phrase[i++] = 0;
      continue;
    }
    if (count == 24)
      goto cleanup;
    words[count++] = phrase + i;
    size_t start   = i;
    while (i < used && !recovery_space(phrase[i]))
    {
      if (phrase[i] < 'a' || phrase[i] > 'z' || i - start >= 8)
        goto cleanup;
      ++i;
    }
  }
  secret = calloc(1, sizeof(*secret));
  if (secret == NULL)
  {
    code = CARDANO_ERROR_MEMORY_ALLOCATION_FAILED;
    goto cleanup;
  }
  atomic_init(&secret->locked, false);
  code = cardano_bip39_mnemonic_words_to_entropy(words, count, secret->bytes, sizeof(secret->bytes), &secret->size);
cleanup:
  if (fd >= 0 && close(fd) != 0 && code == CARDANO_SUCCESS)
    code = CARDANO_ERROR_INVALID_ARGUMENT;
  secret_wipe(phrase, sizeof(phrase));
  secret_wipe(words, sizeof(words));
  if (code != CARDANO_SUCCESS)
  {
    if (secret != NULL)
      secret_finalize(secret);
    return native_error(code);
  }
  return lean_io_result_mk_ok(lean_alloc_external(get_secret_class(), secret));
}

/* EXPLICIT PLAINTEXT EXPORT *************************************************/
/* Borrow path/handle. Copy under the handle lock; release it before filesystem
 * effects. A concurrent close prevents future copies, not an already-started
 * export. O_EXCL refuses existing files and symlinks. Partial failures leave the
 * created file in place rather than risking unlinking a concurrently replaced path. */
LEAN_EXPORT lean_obj_res
cometa_lean_secret_export(b_lean_obj_arg handle, b_lean_obj_arg path, uint8_t mnemonic)
{
  byte_t          bytes[128]  = { 0 };
  char            phrase[256] = { 0 };
  const char*     words[24]   = { 0 };
  size_t          size = 0, count = 0, length = 0;
  const byte_t*   output = bytes;
  int             fd     = -1;
  cardano_error_t code   = CARDANO_ERROR_INVALID_ARGUMENT;
  if (strlen(lean_string_cstr(path)) != lean_string_size(path) - 1)
    goto cleanup;
  code = secret_copy(handle, bytes, &size);
  if (code != CARDANO_SUCCESS)
    goto cleanup;
  length = size;
  if (mnemonic)
  {
    code = cardano_bip39_entropy_to_mnemonic_words(bytes, size, words, &count);
    if (code != CARDANO_SUCCESS)
      goto cleanup;
    length = 0;
    for (size_t i = 0; i < count; ++i)
    {
      size_t word_size = strlen(words[i]);
      if (word_size >= sizeof(phrase) - length)
      {
        code = CARDANO_ERROR_INVALID_ARGUMENT;
        goto cleanup;
      }
      memcpy(phrase + length, words[i], word_size);
      length           += word_size;
      phrase[length++]  = i + 1 == count ? '\n' : ' ';
    }
    output = (const byte_t*)phrase;
  }
  code = CARDANO_ERROR_INVALID_ARGUMENT;
  fd   = open(lean_string_cstr(path), O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC, S_IRUSR | S_IWUSR);
  if (fd < 0)
    goto cleanup;
  size_t written = 0;
  while (written < length)
  {
    ssize_t chunk = write(fd, output + written, length - written);
    if (chunk < 0 && errno == EINTR)
      continue;
    if (chunk <= 0)
      goto cleanup;
    written += (size_t)chunk;
  }
  if (fsync(fd) == 0)
    code = CARDANO_SUCCESS;
cleanup:
  if (fd >= 0 && close(fd) != 0 && code == CARDANO_SUCCESS)
    code = CARDANO_ERROR_INVALID_ARGUMENT;
  secret_wipe(bytes, sizeof(bytes));
  secret_wipe(phrase, sizeof(phrase));
  secret_wipe(words, sizeof(words));
  return code == CARDANO_SUCCESS ? lean_io_result_mk_ok(lean_box(0)) : native_error(code);
}
#endif
