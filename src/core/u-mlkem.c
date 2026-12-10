/***********************************************************************
**
**  REBOL [R3] Language Interpreter and Run-time Environment
**
**  Copyright 2026 Rebol Open Source Contributors
**  REBOL is a trademark of REBOL Technologies
**
**  Licensed under the Apache License, Version 2.0 (the "License");
**  you may not use this file except in compliance with the License.
**  You may obtain a copy of the License at
**
**  http://www.apache.org/licenses/LICENSE-2.0
**
**  Unless required by applicable law or agreed to in writing, software
**  distributed under the License is distributed on an "AS IS" BASIS,
**  WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
**  See the License for the specific language governing permissions and
**  limitations under the License.
**
************************************************************************
**
**  Module:  u-mlkem.c
**  Summary: ML-KEM (FIPS 203) using mlkem-native
**  Section: utility
**  Notes:
**    mlkem-native (src/core/mlkem, Apache-2.0 OR ISC OR MIT) is compiled
**    here as one unit for ML-KEM-768 and ML-KEM-1024; its directory must
**    be in the include path (for mlkem_native_config.h).
**
**    No Rebol headers are included: mlkem-native has macros of its own.
**    Only the deterministic API is built; the random coins come from the
**    caller (Rebol's CTR-DRBG), so no randombytes() is needed.
**
***********************************************************************/

#ifdef INCLUDE_MLKEM

#include <stdint.h>
#include <string.h>

#define MLK_CONFIG_MULTILEVEL_BUILD
#define MLK_CONFIG_NO_RANDOMIZED_API
#define MLK_CONFIG_INTERNAL_API_QUALIFIER static
#define MLK_CONFIG_EXTERNAL_API_QUALIFIER static

// The shared code includes some needed only by ML-KEM-512 (not built here).
#if defined(__GNUC__) || defined(__clang__)
#pragma GCC diagnostic push
#pragma GCC diagnostic ignored "-Wunused-function"
#endif

// ML-KEM-768 with the code shared by all levels, then ML-KEM-1024
#define MLK_CONFIG_MULTILEVEL_WITH_SHARED
#define MLK_CONFIG_MONOBUILD_KEEP_SHARED_HEADERS
#define MLK_CONFIG_PARAMETER_SET 768
#include "mlkem/mlkem_native.c"
#undef  MLK_CONFIG_PARAMETER_SET
#undef  MLK_CONFIG_MULTILEVEL_WITH_SHARED
#undef  MLK_CONFIG_MONOBUILD_KEEP_SHARED_HEADERS

#define MLK_CONFIG_MULTILEVEL_NO_SHARED
#define MLK_CONFIG_PARAMETER_SET 1024
#include "mlkem/mlkem_native.c"
#undef  MLK_CONFIG_PARAMETER_SET

#if defined(__GNUC__) || defined(__clang__)
#pragma GCC diagnostic pop
#endif

// the public API of both levels
#define MLK_CONFIG_PARAMETER_SET 768
#include "mlkem/mlkem_native.h"
#undef  MLK_CONFIG_PARAMETER_SET
#undef  MLK_H
#define MLK_CONFIG_PARAMETER_SET 1024
#include "mlkem/mlkem_native.h"
#undef  MLK_CONFIG_PARAMETER_SET

#include "sys-mlkem.h"


/* Sizes of the parameter set (level 768 or 1024), or 0 if not built. */
int MLKEM_Sizes(int level, MLKEM_SIZES *s)
{
	switch (level) {
	case 768:
		s->public_key  = MLKEM768_PUBLICKEYBYTES;
		s->private_key = MLKEM768_SECRETKEYBYTES;
		s->ciphertext  = MLKEM768_CIPHERTEXTBYTES;
		return 1;
	case 1024:
		s->public_key  = MLKEM1024_PUBLICKEYBYTES;
		s->private_key = MLKEM1024_SECRETKEYBYTES;
		s->ciphertext  = MLKEM1024_CIPHERTEXTBYTES;
		return 1;
	}
	return 0;
}

/* Key pair from 64 random bytes (d || z). Returns 0 on success. */
int MLKEM_Keypair(int level, unsigned char *pk, unsigned char *sk, const unsigned char *coins)
{
	switch (level) {
	case 768:  return PQCP_MLKEM_NATIVE_MLKEM768_keypair_derand(pk, sk, coins);
	case 1024: return PQCP_MLKEM_NATIVE_MLKEM1024_keypair_derand(pk, sk, coins);
	}
	return -1;
}

/* Ciphertext and 32 byte shared secret for a public key, from 32 random
** bytes. Fails (nonzero) if the public key does not pass the FIPS 203
** modulus check. */
int MLKEM_Encaps(int level, unsigned char *ct, unsigned char *ss, const unsigned char *pk, const unsigned char *coins)
{
	switch (level) {
	case 768:  return PQCP_MLKEM_NATIVE_MLKEM768_enc_derand(ct, ss, pk, coins);
	case 1024: return PQCP_MLKEM_NATIVE_MLKEM1024_enc_derand(ct, ss, pk, coins);
	}
	return -1;
}

/* The 32 byte shared secret. A modified ciphertext gives another secret
** (implicit rejection); fails only if the private key does not pass the
** FIPS 203 hash check. */
int MLKEM_Decaps(int level, unsigned char *ss, const unsigned char *ct, const unsigned char *sk)
{
	switch (level) {
	case 768:  return PQCP_MLKEM_NATIVE_MLKEM768_dec(ss, ct, sk);
	case 1024: return PQCP_MLKEM_NATIVE_MLKEM1024_dec(ss, ct, sk);
	}
	return -1;
}

#endif // INCLUDE_MLKEM
