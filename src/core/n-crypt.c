/***********************************************************************
**
**  REBOL [R3] Language Interpreter and Run-time Environment
**
**  Copyright 2012 REBOL Technologies
**  Copyright 2012-2026 Rebol Open Source Contributors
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
**  Module:  n-crypt.c
**  Summary: native functions for cryptography
**  Section: natives
**  Author:  Oldes, Cyphre
**  Notes:
**
***********************************************************************/

#include "sys-crypt.h"
#include "sys-rc4.h"
#ifdef INCLUDE_AES_DEPRECATED
#include "sys-aes.h"
#endif
#include "mbedtls/cipher_wrap.h"
#include "mbedtls/platform.h"

#ifdef INCLUDE_CHACHA20POLY1305_DEPRECATED
#include "sys-chacha20.h"
#include "sys-poly1305.h"
#endif
#ifdef INCLUDE_MLKEM
#include "sys-mlkem.h"
#endif


static mbedtls_entropy_context entropy;
static mbedtls_ctr_drbg_context ctr_drbg;
static REBOOL ctr_drbg_seeded = FALSE;

static REBOOL Seed_Ctr_Drbg(void);


/***********************************************************************
**
*/	int Crypt_Random(void *ctx, unsigned char *output, size_t len)
/*
**		Fills the buffer with cryptographically secure random bytes from
**		the shared CTR-DRBG. Never raises an error: returns 0 on success.
**		Has the mbedtls f_rng signature; ctx is ignored (pass NULL), as
**		there is just the shared CTR-DRBG.
**
***********************************************************************/
{
	size_t n;
	int err;
	UNUSED(ctx);
	if (!ctr_drbg_seeded && !Seed_Ctr_Drbg())
		return MBEDTLS_ERR_CTR_DRBG_ENTROPY_SOURCE_FAILED;
	while (len > 0) {
		// a single request is limited by MBEDTLS_CTR_DRBG_MAX_REQUEST
		n = MIN(len, MBEDTLS_CTR_DRBG_MAX_REQUEST);
		if ((err = mbedtls_ctr_drbg_random(&ctr_drbg, output, n))) return err;
		output += n;
		len    -= n;
	}
	return 0;
}

/***********************************************************************
**
*/	void Crypt_Random_Bytes(REBYTE *dest, REBCNT length)
/*
**		Same as Crypt_Random, but raises an error on failure.
**
***********************************************************************/
{
	if (Crypt_Random(NULL, dest, length)) Trap0(RE_FEATURE_NA);
}


/***********************************************************************
**
*/	static REBOOL Seed_Ctr_Drbg(void)
/*
**		Initializes and seeds the shared CTR-DRBG from OS entropy.
**		May be called lazily if secure random data is requested
**		before Init_Crypt (or if the initial seeding failed).
**
***********************************************************************/
{
	const char *pers = "rebol";

	if (ctr_drbg_seeded) return TRUE;

	mbedtls_ctr_drbg_free(&ctr_drbg);
	mbedtls_entropy_free(&entropy);
	mbedtls_ctr_drbg_init(&ctr_drbg);
	mbedtls_entropy_init(&entropy);

	ctr_drbg_seeded = (0 == mbedtls_ctr_drbg_seed(
		&ctr_drbg, mbedtls_entropy_func, &entropy,
		(const unsigned char *)pers, strlen(pers)));
	return ctr_drbg_seeded;
}


/***********************************************************************
**
*/	void Init_Crypt(void)
/*
***********************************************************************/
{
	REBVAL *blk;
	REBVAL  tmp;
//	REBCNT  sym;

	mbedtls_platform_set_calloc_free(Make_Managed_CMem, Free_Managed_CMem);

	Seed_Ctr_Drbg(); // failure is reported on first use of secure random data

#ifdef INCLUDE_AES_DEPRECATED
	Register_Handle(SYM_AES,  sizeof(AES_CTX), NULL);
#endif
#ifdef INCLUDE_RC4
	Register_Handle(SYM_RC4,  sizeof(RC4_CTX), NULL);
#endif
	Register_Handle(SYM_DHM,  sizeof(DHM_CTX), (REB_HANDLE_FREE_FUNC)mbedtls_dhm_free);
#ifdef INCLUDE_RSA
	Register_Handle(SYM_RSA,  sizeof(RSA_CTX), (REB_HANDLE_FREE_FUNC)mbedtls_rsa_free);
#endif
	Register_Handle(SYM_ECDH, sizeof(ECDH_CTX), (REB_HANDLE_FREE_FUNC)mbedtls_ecdh_free);
	Register_Handle(SYM_CRYPT, sizeof(CRYPT_CTX), (REB_HANDLE_FREE_FUNC)crypt_context_free);
#ifdef INCLUDE_CHACHA20POLY1305_DEPRECATED
	Register_Handle(SYM_CHACHA20, sizeof(poly1305_context), NULL);
	Register_Handle(SYM_POLY1305, sizeof(poly1305_context), NULL);
	Register_Handle(SYM_CHACHA20POLY1305, sizeof(chacha20poly1305_ctx), NULL);
#endif

	#define add_ec_word(sym) Init_Word(&tmp, sym); VAL_SET_LINE(&tmp); Append_Val(VAL_SERIES(blk), &tmp);
	blk = Get_System(SYS_CATALOG, CAT_CIPHERS);
	if (blk && IS_BLOCK(blk)) {
		add_ec_word(SYM_AES_128_ECB)
		add_ec_word(SYM_AES_192_ECB)
		add_ec_word(SYM_AES_256_ECB)
		#ifdef MBEDTLS_CIPHER_MODE_CBC
			add_ec_word(SYM_AES_128_CBC)
			add_ec_word(SYM_AES_192_CBC)
			add_ec_word(SYM_AES_256_CBC)
		#endif
		#ifdef MBEDTLS_CCM_C
			add_ec_word(SYM_AES_128_CCM)
			add_ec_word(SYM_AES_192_CCM)
			add_ec_word(SYM_AES_256_CCM)
		#endif
		#ifdef MBEDTLS_GCM_C
			add_ec_word(SYM_AES_128_GCM)
			add_ec_word(SYM_AES_192_GCM)
			add_ec_word(SYM_AES_256_GCM)
		#endif
		#ifdef MBEDTLS_CAMELLIA_C
			add_ec_word(SYM_CAMELLIA_128_ECB)
			add_ec_word(SYM_CAMELLIA_192_ECB)
			add_ec_word(SYM_CAMELLIA_256_ECB)
		#ifdef MBEDTLS_CIPHER_MODE_CBC
			add_ec_word(SYM_CAMELLIA_128_CBC)
			add_ec_word(SYM_CAMELLIA_192_CBC)
			add_ec_word(SYM_CAMELLIA_256_CBC)
		#endif
		#ifdef MBEDTLS_CCM_C
			add_ec_word(SYM_CAMELLIA_128_CCM)
			add_ec_word(SYM_CAMELLIA_192_CCM)
			add_ec_word(SYM_CAMELLIA_256_CCM)
		#endif
		#ifdef MBEDTLS_GCM_C
			add_ec_word(SYM_CAMELLIA_128_GCM)
			add_ec_word(SYM_CAMELLIA_192_GCM)
			add_ec_word(SYM_CAMELLIA_256_GCM)
		#endif
		#endif
		#ifdef MBEDTLS_ARIA_C
		add_ec_word(SYM_ARIA_128_ECB)
		add_ec_word(SYM_ARIA_192_ECB)
		add_ec_word(SYM_ARIA_256_ECB)
		#ifdef MBEDTLS_CIPHER_MODE_CBC
		add_ec_word(SYM_ARIA_128_CBC)
		add_ec_word(SYM_ARIA_192_CBC)
		add_ec_word(SYM_ARIA_256_CBC)
		#endif
		#ifdef MBEDTLS_CCM_C
			add_ec_word(SYM_ARIA_128_CCM)
			add_ec_word(SYM_ARIA_192_CCM)
			add_ec_word(SYM_ARIA_256_CCM)
		#endif
		#ifdef MBEDTLS_GCM_C
		add_ec_word(SYM_ARIA_128_GCM)
		add_ec_word(SYM_ARIA_192_GCM)
		add_ec_word(SYM_ARIA_256_GCM)
		#endif
		#endif
		#ifdef MBEDTLS_CHACHA20_C
			add_ec_word(SYM_CHACHA20)
		#endif
		#ifdef MBEDTLS_CHACHAPOLY_C
			add_ec_word(SYM_CHACHA20_POLY1305)
		#endif
		#ifdef MBEDTLS_DES_C
			add_ec_word(SYM_DES_ECB)
			add_ec_word(SYM_DES3_ECB)
			#ifdef MBEDTLS_CIPHER_MODE_CBC
			add_ec_word(SYM_DES_CBC)
			add_ec_word(SYM_DES3_CBC)
			#endif
		#endif
	}

	blk = Get_System(SYS_CATALOG, CAT_ELLIPTIC_CURVES);
	if (blk && IS_BLOCK(blk)) {
		
		#ifdef MBEDTLS_ECP_DP_SECP192R1_ENABLED
		add_ec_word(SYM_SECP192R1)
		#endif
		#ifdef MBEDTLS_ECP_DP_SECP224R1_ENABLED
		add_ec_word(SYM_SECP224R1)
		#endif
		#ifdef MBEDTLS_ECP_DP_SECP256R1_ENABLED
		add_ec_word(SYM_SECP256R1)
		#endif
		#ifdef MBEDTLS_ECP_DP_SECP384R1_ENABLED
		add_ec_word(SYM_SECP384R1)
		#endif
		#ifdef MBEDTLS_ECP_DP_SECP521R1_ENABLED
		add_ec_word(SYM_SECP521R1)
		#endif
		#ifdef MBEDTLS_ECP_DP_SECP192K1_ENABLED
		add_ec_word(SYM_SECP192K1)
		#endif
		#ifdef MBEDTLS_ECP_DP_SECP224K1_ENABLED
		add_ec_word(SYM_SECP224K1)
		#endif
		#ifdef MBEDTLS_ECP_DP_SECP256K1_ENABLED
		add_ec_word(SYM_SECP256K1)
		#endif
		#ifdef MBEDTLS_ECP_DP_BP256R1_ENABLED
		add_ec_word(SYM_BP256R1)
		#endif
		#ifdef MBEDTLS_ECP_DP_BP384R1_ENABLED
		add_ec_word(SYM_BP384R1)
		#endif
		#ifdef MBEDTLS_ECP_DP_BP512R1_ENABLED
		add_ec_word(SYM_BP512R1)
		#endif
		#ifdef MBEDTLS_ECP_DP_CURVE25519_ENABLED
		add_ec_word(SYM_CURVE25519)
		#endif
		#ifdef MBEDTLS_ECP_DP_CURVE448_ENABLED
		add_ec_word(SYM_CURVE448)
		#endif
	}
}


/***********************************************************************
**
*/	void Dispose_Crypt(void)
/*
***********************************************************************/
{
	mbedtls_ctr_drbg_free(&ctr_drbg);
	mbedtls_entropy_free(&entropy);
	ctr_drbg_seeded = FALSE;
}

/***********************************************************************
**
*/	REBNATIVE(rc4)
/*
//	rc4: native [
//		"Encrypt/decrypt data (modifies) using RC4 algorithm."
//
//		/key "Provided only for the first time to get stream HANDLE!"
//			crypt-key [binary!]  "Crypt key."
//		/stream
//			ctx  [handle!] "Stream cipher context."
//			data [binary!] "Data to encrypt/decrypt."
//	]
***********************************************************************/
{
#ifndef INCLUDE_RC4
	Trap0(RE_FEATURE_NA);
	return R_UNSET; // just to silent a warning
#else
    REBOOL  ref_key       = D_REF(1);
    REBVAL *val_crypt_key = D_ARG(2); 
    REBOOL  ref_stream    = D_REF(3);
    REBVAL *val_ctx       = D_ARG(4);
    REBVAL *val_data      = D_ARG(5);

    REBVAL *ret = D_RET;

    if(ref_stream) {
    	if (NOT_VALID_CONTEXT_HANDLE(val_ctx, SYM_RC4)) Trap0(RE_INVALID_HANDLE);

    	REBYTE *data = VAL_BIN_AT(val_data);
    	RC4_crypt((RC4_CTX*)VAL_HANDLE_CONTEXT_DATA(val_ctx), data, data, VAL_LEN(val_data));
    	DS_RET_VALUE(val_data);

    } else if (ref_key) {
    	//key defined - setup new context
		MAKE_HANDLE(ret, SYM_RC4);
		RC4_setup(
			(RC4_CTX*)VAL_HANDLE_CONTEXT_DATA(ret),
            VAL_BIN_AT(val_crypt_key),
            VAL_LEN(val_crypt_key)
        );
    }
    return R_RET;
#endif //INCLUDE_RC4
}


/***********************************************************************
**
*/	REBNATIVE(rsa_init)
/*
//  rsa-init: native [
//		"Creates a context which is than used to encrypt or decrypt data using RSA"
//		n  [binary!]  "Modulus"
//		e  [binary!]  "Public exponent"
//		/private "Init also private values"
//			d [binary!] "Private exponent"
//			p [binary!] "Prime number 1"
//			q [binary!] "Prime number 2"
//  ]
***********************************************************************/
{
#ifndef INCLUDE_RSA
	Trap0(RE_FEATURE_NA);
	return R_NONE; // just to silent a warning
#else
	REBVAL *n       = D_ARG(1);
	REBVAL *e       = D_ARG(2);
	REBOOL  ref_private =        D_REF(3);
	REBVAL *d       = D_ARG(4);
	REBVAL *p       = D_ARG(5);
	REBVAL *q       = D_ARG(6);

	int err = 0;
	REBVAL *ret = D_RET;
	RSA_CTX *rsa_ctx;

	MAKE_HANDLE(ret, SYM_RSA);
	rsa_ctx = (RSA_CTX*)VAL_HANDLE_CONTEXT_DATA(ret);

	mbedtls_rsa_init(rsa_ctx);

	if (ref_private) {
		err = mbedtls_rsa_import_raw(
			rsa_ctx,
			VAL_BIN_AT(n), VAL_LEN(n),
			VAL_BIN_AT(p), VAL_LEN(p),
			VAL_BIN_AT(q), VAL_LEN(q),
			VAL_BIN_AT(d), VAL_LEN(d),
			VAL_BIN_AT(e), VAL_LEN(e)
		);
		if (err != 0 
			|| mbedtls_rsa_complete(rsa_ctx) != 0
			|| mbedtls_rsa_check_privkey(rsa_ctx) != 0 
		) goto error;
	} else {
		err = mbedtls_rsa_import_raw(
			rsa_ctx,
			VAL_BIN_AT(n), VAL_LEN(n),
			NULL, 0,
			NULL, 0,
			NULL, 0,
			VAL_BIN_AT(e), VAL_LEN(e)
		);
		if (err != 0 
			|| mbedtls_rsa_complete(rsa_ctx) != 0
			|| mbedtls_rsa_check_pubkey(rsa_ctx) != 0 
		) goto error;
	}
	return R_RET;

error:
	// release the handle (and its mbedtls data) now; don't wait for GC
	Free_Hob(VAL_HANDLE_CTX(ret));
	return R_NONE;
#endif //INCLUDE_RSA
}

/***********************************************************************
**
*/	REBNATIVE(rsa)
/*
//  rsa: native [
//    "Encrypt, decrypt, sign, or verify data using the RSA cryptosystem."
//    "Only one of the action refinements may be used per call."
//    rsa-key   [handle!]             "RSA context created via rsa-init"
//    data      [binary! any-string!] "Input data or ciphertext"
//    /encrypt                        "Encrypt with public key (PKCS#1 v1.5 or RSAES-OAEP if /oaep)"
//    /decrypt                        "Decrypt with private key (PKCS#1 v1.5 or RSAES-OAEP if /oaep)"
//    /sign                           "Sign with private key"
//    /verify                         "Verify with public key (returns TRUE or FALSE)"
//     signature [binary!]            "Signature for /verify"
//    /hash                           "Specify digest algorithm (for sign/verify)"
//     algorithm [word! none!]        "Hash algorithm (e.g. SHA256) or NONE"
//    /oaep                           "Enable RSAES-OAEP for encrypt/decrypt"
//    /pss                            "Enable RSASSA-PSS for sign/verify"
//  ]
***********************************************************************/
{
#ifndef INCLUDE_RSA
	Trap0(RE_FEATURE_NA);
	return R_NONE; // just to silent a warning
#else
	REBVAL *key         = D_ARG(1);
	REBVAL *val_data    = D_ARG(2);
	REBOOL  refEncrypt  = D_REF(3);
	REBOOL  refDecrypt  = D_REF(4);
	REBOOL  refSign     = D_REF(5);
	REBOOL  refVerify   = D_REF(6);
	REBVAL *val_sign    = D_ARG(7);
	REBOOL  refHash     = D_REF(8);
	REBVAL *val_hash    = D_ARG(9);
	REBOOL  padding     = D_REF(10) || D_REF(11);

	RSA_CTX *rsa;
	REBSER  *data;
	REBYTE  *inBinary;
	REBYTE  *outBinary;
	REBYTE   hash[64];
	REBCNT   hashSym;
	REBCNT   inBytes;
	REBCNT   outBytes;
	REBINT   err = 0;
	mbedtls_md_type_t md_alg = MBEDTLS_MD_NONE;

	if(
		// make sure that only one refinement is used!
		(refEncrypt && (refDecrypt || refSign    || refVerify || (refHash && !padding))) ||
		(refDecrypt && (refEncrypt || refSign    || refVerify || (refHash && !padding))) ||
		(refSign    && (refDecrypt || refEncrypt || refVerify)) ||
		(refVerify  && (refDecrypt || refSign    || refEncrypt)) ||
		// don't use /pss, /oaep or /hash without main refinements!
		((padding || refHash) && !(refEncrypt || refDecrypt || refSign || refVerify))
	) {
		Trap0(RE_BAD_REFINES);
	}

	if (NOT_VALID_CONTEXT_HANDLE(key, SYM_RSA)) Trap0(RE_INVALID_HANDLE);

	rsa = (RSA_CTX*)VAL_HANDLE_CONTEXT_DATA(key);

	if(
		(mbedtls_rsa_check_pubkey(rsa) != 0) ||
		((refDecrypt || refSign) && (mbedtls_rsa_check_privkey(rsa) != 0))
	) {
		return R_NONE;
	}

	inBinary = VAL_BIN_AT(val_data);
	inBytes  = VAL_LEN(val_data);

	if (refVerify || refSign) {
		if (refHash && IS_NONE(val_hash)) {
			// use none if really requested
			md_alg = MBEDTLS_MD_NONE;
		}
		else {
			// if /hash was not used, make default to SHA256
			hashSym = IS_NONE(val_hash) ? SYM_SHA256 : VAL_WORD_CANON(val_hash);
			md_alg = Sym_To_MD_Type(hashSym);
			if (md_alg == MBEDTLS_MD_NONE) Trap_Arg(val_hash);
			// count message digest off the input data (fails if excluded from this build)
			if (!Message_Digest(hash, inBinary, inBytes, hashSym, &inBytes))
				Trap_Arg(val_hash);
			inBinary = hash;
		}
	}
	else if (padding) {
		hashSym = IS_NONE(val_hash) ? SYM_SHA256 : VAL_WORD_CANON(val_hash);
		md_alg = Sym_To_MD_Type(hashSym);
		if (md_alg == MBEDTLS_MD_NONE) Trap_Arg(val_hash);
	}

	mbedtls_rsa_set_padding(rsa, padding ? MBEDTLS_RSA_PKCS_V21 : MBEDTLS_RSA_PKCS_V15, md_alg);
	if (refVerify) {
		// signature must have exactly the key size (mbedtls reads that many bytes)
		if (VAL_LEN(val_sign) != mbedtls_rsa_get_len(rsa)) return R_FALSE;
		err = mbedtls_rsa_pkcs1_verify(rsa, md_alg, inBytes, inBinary, VAL_BIN_AT(val_sign));
		return (err == 0) ? R_TRUE : R_FALSE;
	}

	//allocate new binary!
	outBytes = (REBLEN)mbedtls_rsa_get_len(rsa);
	// ciphertext must have exactly the key size (mbedtls reads that many bytes)
	if (refDecrypt && inBytes != outBytes) return R_NONE;
	data = Make_Binary(outBytes-1);
	outBinary = BIN_DATA(data);

	if (refSign) {
		err = mbedtls_rsa_pkcs1_sign(rsa, Crypt_Random, &ctr_drbg, md_alg, inBytes, inBinary, outBinary);
	}
	else if (refEncrypt) {
		err = mbedtls_rsa_pkcs1_encrypt(rsa, Crypt_Random, &ctr_drbg, inBytes, inBinary, outBinary);
	}
	else {
		size_t olen = 0;
		err = mbedtls_rsa_pkcs1_decrypt(rsa, Crypt_Random, &ctr_drbg, &olen, inBinary, outBinary, outBytes);
		outBytes = (REBLEN)olen;
	}
	if (err) goto error;

	SET_BINARY(D_RET, data);
	VAL_TAIL(D_RET) = outBytes;

	return R_RET;
error:
	//printf("RSA key init failed with error:: -0x%0x\n", (unsigned int)-err);
	Free_Series(data);
	return R_NONE;
#endif //INCLUDE_RSA
}


/***********************************************************************
**
*/	REBNATIVE(dh_init)
/*
//  dh-init: native [
//		"Generates a new Diffie-Hellman private/public key pair"
//		g [binary!] "Generator"
//		p [binary!] "Field prime"
//  ]
***********************************************************************/
{
	REBVAL *g        = D_ARG(1);
	REBVAL *p        = D_ARG(2);

	REBINT  err = 0;
	DHM_CTX *dhm;

	MAKE_HANDLE(D_RET, SYM_DHM);
	dhm = (DHM_CTX*)VAL_HANDLE_CONTEXT_DATA(D_RET);
	mbedtls_dhm_init(dhm);

	err = mbedtls_mpi_read_binary(&dhm->MBEDTLS_PRIVATE(P), VAL_BIN_AT(p), VAL_SERIES(p)->tail - VAL_INDEX(p) );
	if (err) goto error;
	err = mbedtls_mpi_read_binary( &dhm->MBEDTLS_PRIVATE(G), VAL_BIN_AT(g), VAL_SERIES(g)->tail - VAL_INDEX(g));
	if (err) goto error;

	size_t n = mbedtls_dhm_get_len(dhm);
	if (n < 64 || n > 512) goto error;

	/* Generate private key X as large as possible ( <= P - 2 ) */
	err = dhm_random_below(
		&dhm->MBEDTLS_PRIVATE(X),
		&dhm->MBEDTLS_PRIVATE(P),
		Crypt_Random, &ctr_drbg);
	if (err) goto error;

	/*
	 * Calculate public key (self) GX = G^X mod P
	 */
	err = mbedtls_mpi_exp_mod(
		&dhm->MBEDTLS_PRIVATE(GX),
		&dhm->MBEDTLS_PRIVATE(G),
		&dhm->MBEDTLS_PRIVATE(X),
		&dhm->MBEDTLS_PRIVATE(P),
		&dhm->MBEDTLS_PRIVATE(RP));
	if (err) goto error;

	err = dhm_check_range(
		&dhm->MBEDTLS_PRIVATE(GX),
		&dhm->MBEDTLS_PRIVATE(P));
	if (err) goto error;

	return R_RET;

error:
	//printf("DHM key init failed with error: -0x%0x\n", (unsigned int)-err);
	Free_Hob(VAL_HANDLE_CTX(D_RET));
	return R_NONE;
}

/***********************************************************************
**
*/	REBNATIVE(dh)
/*
//  dh: native [
//		"Diffie-Hellman key exchange"
//		dh-key [handle!] "DH key created using `dh-init` function"
//		/public  "Returns public key as a binary"
//		/secret  "Computes secret result using peer's public key"
//			public-key [binary!] "Peer's public key"
//  ]
***********************************************************************/
{
	REBVAL *key        = D_ARG(1);
	REBOOL  refPublic  = D_REF(2);
	REBOOL  refSecret  = D_REF(3);
	REBVAL *gy         = D_ARG(4);

	REBSER  *out = NULL;
	REBINT   err;
	DHM_CTX *dhm;
	REBLEN   gx_len, gy_len;
	size_t   olen = 0;
	size_t   p_len;

	if (refPublic == refSecret) {
		// exactly one of /public or /secret must be used
		Trap0(RE_BAD_REFINES);
	}

	if (NOT_VALID_CONTEXT_HANDLE(key, SYM_DHM))
		return R_NONE;	//or? Trap0(RE_INVALID_HANDLE);

	dhm = (DHM_CTX *)VAL_HANDLE_CONTEXT_DATA(key);

	if (refPublic) {
		gx_len = (REBLEN)mbedtls_mpi_size(&dhm->MBEDTLS_PRIVATE(GX));
		if (gx_len <= 0) goto error;
		out = Make_Binary(gx_len-1);
		mbedtls_mpi_write_binary(&dhm->MBEDTLS_PRIVATE(GX), BIN_DATA(out), gx_len);
		BIN_LEN(out) = gx_len;
	}
	if (refSecret) {
		// import oposite's side public data...
		gy_len = VAL_SERIES(gy)->tail - VAL_INDEX(gy);
		err = mbedtls_mpi_read_binary(&dhm->MBEDTLS_PRIVATE(GY), VAL_BIN_AT(gy), gy_len);
		if (err) goto error;
		// the secret may be as large as P (not as the peer's key!)
		p_len = mbedtls_dhm_get_len(dhm);
		out = Make_Binary((REBLEN)p_len);
		// and derive the shared secret of these 2 public parts
		err = mbedtls_dhm_calc_secret(dhm, BIN_DATA(out), p_len, &olen, Crypt_Random, &ctr_drbg);
		if (err) goto error;
		BIN_LEN(out) = (REBLEN)olen;
	}
	SET_BINARY(D_RET, out);
	return R_RET;
error:
	if (out != NULL) FREE_SERIES(out);
	return R_NONE;
}

// curve words are in the same order as mbedtls_ecp_group_id (see words.reb)
#define ECP_GROUP_ID_VAL(v) ((mbedtls_ecp_group_id)(VAL_WORD_CANON(v) - SYM_SECP192R1 + 1))

/***********************************************************************
**
*/	REBNATIVE(ecdh)
/*
//  ecdh: native [
//		"Elliptic-curve Diffie-Hellman key exchange"
//		key [handle! binary! none!] "Keypair to work with; with /init NONE (a new key) or a private key"
//		/init   "Initialize ECC keypair."
//			type [word!] "One of supported curves: system/catalog/elliptic-curves"
//		/curve  "Returns handles curve type"
//		/public "Returns public key as a binary"
//		/secret  "Computes secret result using peer's public key"
//			public-key [binary!] "Peer's public key"
//  ]
***********************************************************************/
{
	REBVAL *val_handle  = D_ARG(1);
	REBOOL  ref_init    = D_REF(2);
	REBVAL *val_curve   = D_ARG(3);
	REBOOL  ref_type    = D_REF(4);
	REBOOL  ref_public  = D_REF(5);
	REBOOL  ref_secret  = D_REF(6);
	REBVAL *val_public  = D_ARG(7);


	ECDH_CTX *ctx;
	REBINT err = 0;
	REBSER *bin = NULL;
	mbedtls_ecp_group_id gid;
	mbedtls_ecdh_context_mbed *mbed;
	size_t olen = 0;
	REBYTE priv[MBEDTLS_ECP_MAX_BYTES]; // a copy: the binary may be collected
	REBCNT priv_len = 0;

	// make sure that only valid combination of refinements is used!
	if (
		(ref_type   && (ref_public || ref_secret )) ||
		(ref_public && (ref_type   || ref_secret )) ||
		(ref_secret && (ref_public || ref_type   ))
	) {
		Trap0(RE_BAD_REFINES);
	}

	if (IS_BINARY(val_handle)) {
		// a private key, from which a keypair is made
		priv_len = VAL_LEN(val_handle);
		if (!ref_init || priv_len == 0 || priv_len > sizeof(priv)) Trap_Arg(val_handle);
		COPY_MEM(priv, VAL_BIN_AT(val_handle), priv_len);
	}
	if (ref_init) {
		gid = ECP_GROUP_ID_VAL(val_curve);
		if (gid < 1 || gid >= MBEDTLS_ECP_DP_MAX)
			Trap_Arg(val_curve);
		MAKE_HANDLE(val_handle, SYM_ECDH);
	}
	if (NOT_VALID_CONTEXT_HANDLE(val_handle, SYM_ECDH))
		return R_NONE;	//or? Trap0(RE_INVALID_HANDLE);

	ctx = (ECDH_CTX *)VAL_HANDLE_CONTEXT_DATA(val_handle);

	if (ref_init) {
		mbedtls_ecdh_init(ctx);
		if (priv_len) {
			// the given private key (for example from GENERATE) and its public key
			mbedtls_ecp_keypair kp;
			mbedtls_ecp_keypair_init(&kp);
			err = mbedtls_ecp_read_key(gid, &kp, priv, priv_len);
			if (!err) err = mbedtls_ecp_keypair_calc_public(&kp, Crypt_Random, &ctr_drbg);
			if (!err) err = mbedtls_ecdh_get_params(ctx, &kp, MBEDTLS_ECDH_OURS);
			mbedtls_ecp_keypair_free(&kp);
			CLEAR(priv, sizeof(priv));
			if (err) goto error;
		}
		else {
			err = mbedtls_ecdh_setup(ctx, gid);
			if (err) goto error;
			mbed = &ctx->MBEDTLS_PRIVATE(ctx).MBEDTLS_PRIVATE(mbed_ecdh);
			err = mbedtls_ecdh_gen_public(
				&mbed->MBEDTLS_PRIVATE(grp), &mbed->MBEDTLS_PRIVATE(d), &mbed->MBEDTLS_PRIVATE(Q),
				Crypt_Random, &ctr_drbg);
			if (err) goto error;
		}
		if (!(ref_type || ref_public || ref_secret)) return R_ARG1;
	}

	if (ref_type) {
		gid = ctx->MBEDTLS_PRIVATE(grp_id);
		if (gid < 1) return R_NONE;
		Init_Word(val_curve, gid + SYM_SECP192R1 - 1);
		return R_ARG3;
	}
	if (ref_public) {
		bin = Make_Binary(256);
		mbed = &ctx->MBEDTLS_PRIVATE(ctx).MBEDTLS_PRIVATE(mbed_ecdh);
		mbedtls_ecp_point Q = mbed->MBEDTLS_PRIVATE(Q);
		// generate the public key, if it does not exists yet
		if (Q.MBEDTLS_PRIVATE(X).MBEDTLS_PRIVATE(p) == NULL) {
			err = mbedtls_ecdh_gen_public(
				&mbed->MBEDTLS_PRIVATE(grp), &mbed->MBEDTLS_PRIVATE(d), &mbed->MBEDTLS_PRIVATE(Q),
				Crypt_Random, &ctr_drbg);
			if (err) goto error;
		}
		// and return it.
		err = mbedtls_ecp_point_write_binary(
			&mbed->MBEDTLS_PRIVATE(grp),
			&mbed->MBEDTLS_PRIVATE(Q),
			MBEDTLS_ECP_PF_UNCOMPRESSED,
			&olen, BIN_DATA(bin), 256
		);
		if (err) goto error;
		SET_BINARY(D_RET, bin);
		BIN_LEN(bin) = (REBLEN)olen;
	}
	if (ref_secret) {
		mbed = &ctx->MBEDTLS_PRIVATE(ctx).MBEDTLS_PRIVATE(mbed_ecdh);
		err = mbedtls_ecp_point_read_binary(
			&mbed->MBEDTLS_PRIVATE(grp),
			&mbed->MBEDTLS_PRIVATE(Qp),
			VAL_BIN_AT(val_public),
			VAL_LEN(val_public)
		);
		if (err) goto error;
		bin = Make_Binary(256);
		err = mbedtls_ecdh_calc_secret(ctx, &olen, BIN_DATA(bin), SERIES_REST(bin), Crypt_Random, &ctr_drbg);
		if (err) goto error;
		
		SET_BINARY(D_RET, bin);
		BIN_LEN(bin) = (REBLEN)olen;
	}
	return R_RET;

error:
	//printf("ECDH failed with error: -0x%0x\n", (unsigned int)-err);
	if (ref_init) Free_Hob(VAL_HANDLE_CTX(val_handle));
	if (bin != NULL) Free_Series(bin);
	return R_NONE;
}


/***********************************************************************
**
*/	static void Append_Key_Part(REBSER *blk, REBCNT sym, const REBYTE *data, REBCNT len)
/*
**		Appends `name: #{...}` to a block made by GENERATE.
**
***********************************************************************/
{
	REBVAL *val;
	REBSER *bin = Make_Binary(len);
	COPY_MEM(BIN_DATA(bin), data, len);
	BIN_LEN(bin) = len;

	val = Append_Value(blk);
	Init_Word(val, sym);
	VAL_TYPE(val) = REB_SET_WORD;
	VAL_SET_LINE(val);
	val = Append_Value(blk);
	SET_BINARY(val, bin);
}

#if defined(INCLUDE_RSA) && defined(MBEDTLS_GENPRIME)
/***********************************************************************
**
*/	static REBOOL Append_Mpi(REBSER *blk, REBCNT sym, const mbedtls_mpi *x)
/*
***********************************************************************/
{
	REBYTE buf[MBEDTLS_MPI_MAX_SIZE];
	size_t len = mbedtls_mpi_size(x);
	if (len == 0 || len > sizeof(buf) || mbedtls_mpi_write_binary(x, buf, len)) return FALSE;
	Append_Key_Part(blk, sym, buf, (REBCNT)len);
	CLEAR(buf, len);
	return TRUE;
}
#endif


#ifdef INCLUDE_MLKEM
/***********************************************************************
**
*/	static int MLKEM_Level(const REBVAL *word, MLKEM_SIZES *sizes)
/*
**		Returns 768 or 1024 for ML-KEM-768 or ML-KEM-1024, else 0.
**
***********************************************************************/
{
	int level;
	switch (VAL_WORD_CANON(word)) {
	case SYM_ML_KEM_768:  level = 768;  break;
	case SYM_ML_KEM_1024: level = 1024; break;
	default: return 0;
	}
	return MLKEM_Sizes(level, sizes) ? level : 0;
}

/***********************************************************************
**
*/	static int MLKEM_Level_Of_Key(REBCNT len, REBOOL private_key, MLKEM_SIZES *sizes)
/*
**		The level is known from the key length, as all sizes differ.
**
***********************************************************************/
{
	static const int levels[] = {768, 1024};
	int n;
	for (n = 0; n < 2; n++) {
		if (MLKEM_Sizes(levels[n], sizes)
			&& len == (private_key ? sizes->private_key : sizes->public_key))
			return levels[n];
	}
	return 0;
}
#endif


/***********************************************************************
**
*/	REBNATIVE(generate)
/*
**
**		The private part of a key is never readable from a key handle, so
**		this is the only place where it exists as data. The result is used
**		to make a handle:
**			RSA: [n: e: d: p: q:] -> rsa-init/private n e d p q
**			EC:  [private: public:] -> ecdh/init private curve
**			ML-KEM: [private: public:] -> used directly by MLKEM
**
//  generate: native [
//		"Generates a new key pair and returns its parts as binaries"
//		type [word!] "RSA, ML-KEM-768, ML-KEM-1024, or one of system/catalog/elliptic-curves"
//		/size "RSA modulus size in bits (default 2048)"
//			bits [integer!]
//  ]
***********************************************************************/
{
	REBVAL *val_type = D_ARG(1);
	REBOOL  ref_size = D_REF(2);
	REBVAL *val_bits = D_ARG(3);
	REBSER *blk = NULL;
	REBINT  err = 0;
#ifdef INCLUDE_MLKEM
	MLKEM_SIZES ks;
	int level = MLKEM_Level(val_type, &ks);
#endif

	if (VAL_WORD_CANON(val_type) == SYM_RSA) {
#if !defined(INCLUDE_RSA) || !defined(MBEDTLS_GENPRIME)
		Trap0(RE_FEATURE_NA);
#else
		RSA_CTX rsa;
		mbedtls_mpi N, P, Q, D, E;
		REBI64 bits = ref_size ? VAL_INT64(val_bits) : 2048;

		if (bits < 1024 || bits > 4096 || (bits & 1)) Trap_Arg(val_bits);

		mbedtls_rsa_init(&rsa);
		mbedtls_mpi_init(&N); mbedtls_mpi_init(&P); mbedtls_mpi_init(&Q);
		mbedtls_mpi_init(&D); mbedtls_mpi_init(&E);

		err = mbedtls_rsa_gen_key(&rsa, Crypt_Random, &ctr_drbg, (unsigned int)bits, 65537);
		if (!err) err = mbedtls_rsa_export(&rsa, &N, &P, &Q, &D, &E);
		if (!err) {
			blk = Make_Block(10);
			SAVE_SERIES(blk);
			if (!Append_Mpi(blk, SYM_N, &N) || !Append_Mpi(blk, SYM_E, &E)
			 || !Append_Mpi(blk, SYM_D, &D) || !Append_Mpi(blk, SYM_P, &P)
			 || !Append_Mpi(blk, SYM_Q, &Q)) err = 1;
			UNSAVE_SERIES(blk);
		}
		mbedtls_mpi_free(&N); mbedtls_mpi_free(&P); mbedtls_mpi_free(&Q); // (zeroized)
		mbedtls_mpi_free(&D); mbedtls_mpi_free(&E);
		mbedtls_rsa_free(&rsa);
#endif
	}
#ifdef INCLUDE_MLKEM
	else if (level) {
		REBYTE coins[MLKEM_COINS_KEYPAIR];
		REBSER *pk, *sk;
		if (ref_size) Trap0(RE_BAD_REFINES); // the level sets the size
		pk = Make_Binary(ks.public_key);
		SAVE_SERIES(pk);
		sk = Make_Binary(ks.private_key);
		SAVE_SERIES(sk);
		Crypt_Random_Bytes(coins, sizeof(coins));
		err = MLKEM_Keypair(level, BIN_DATA(pk), BIN_DATA(sk), coins);
		CLEAR(coins, sizeof(coins));
		if (!err) {
			BIN_LEN(pk) = ks.public_key;
			BIN_LEN(sk) = ks.private_key;
			blk = Make_Block(4);
			SAVE_SERIES(blk);
			Append_Key_Part(blk, SYM_PRIVATE, BIN_DATA(sk), ks.private_key);
			Append_Key_Part(blk, SYM_PUBLIC,  BIN_DATA(pk), ks.public_key);
			UNSAVE_SERIES(blk);
		}
		CLEAR(BIN_DATA(sk), ks.private_key);
		UNSAVE_SERIES(sk);
		UNSAVE_SERIES(pk);
	}
#endif
	else {
		mbedtls_ecp_keypair kp;
		mbedtls_ecp_group_id gid = ECP_GROUP_ID_VAL(val_type);
		REBYTE priv[MBEDTLS_ECP_MAX_BYTES];
		REBYTE pub[MBEDTLS_ECP_MAX_PT_LEN];
		size_t priv_len = 0, pub_len = 0;

		if (ref_size) Trap0(RE_BAD_REFINES); // the curve sets the size
		if (gid < 1 || gid >= MBEDTLS_ECP_DP_MAX) Trap_Arg(val_type);

		mbedtls_ecp_keypair_init(&kp);
		err = mbedtls_ecp_gen_key(gid, &kp, Crypt_Random, &ctr_drbg);
		if (!err) err = mbedtls_ecp_write_key_ext(&kp, &priv_len, priv, sizeof(priv));
		if (!err) err = mbedtls_ecp_write_public_key(&kp, MBEDTLS_ECP_PF_UNCOMPRESSED, &pub_len, pub, sizeof(pub));
		if (!err) {
			blk = Make_Block(4);
			SAVE_SERIES(blk);
			Append_Key_Part(blk, SYM_PRIVATE, priv, (REBCNT)priv_len);
			Append_Key_Part(blk, SYM_PUBLIC,  pub,  (REBCNT)pub_len);
			UNSAVE_SERIES(blk);
		}
		CLEAR(priv, sizeof(priv));
		mbedtls_ecp_keypair_free(&kp);
	}
	if (err || !blk) return R_NONE;
	Set_Block(D_RET, blk);
	return R_RET;
}

/***********************************************************************
**
*/	REBNATIVE(mlkem)
/*
**
**		Encapsulation returns [ciphertext: shared:], where the ciphertext
**		is sent to the owner of the private key and the shared secret is
**		kept. Decapsulation returns the same 32 byte shared secret.
**		The level (ML-KEM-768 or ML-KEM-1024) is known from the key length.
**
**		A modified ciphertext is not reported: decapsulation then returns
**		another (pseudorandom) secret, as FIPS 203 requires.
**
//  mlkem: native [
//		"ML-KEM key encapsulation (FIPS 203)"
//		key [binary!] "Public key, or private key with /decaps (both from GENERATE)"
//		/decaps "Recovers the shared secret from a ciphertext"
//			ciphertext [binary!]
//  ]
***********************************************************************/
{
	REBVAL *val_key  = D_ARG(1);
	REBOOL  ref_dec  = D_REF(2);
	REBVAL *val_ct   = D_ARG(3);
#ifndef INCLUDE_MLKEM
	UNUSED(val_key); UNUSED(ref_dec); UNUSED(val_ct);
	Trap0(RE_FEATURE_NA);
	return R_NONE;
#else
	MLKEM_SIZES ks;
	REBYTE ss[MLKEM_SHARED_BYTES];
	REBYTE *key = VAL_BIN_AT(val_key);
	int level = MLKEM_Level_Of_Key(VAL_LEN(val_key), ref_dec, &ks);
	int err;

	if (!level) Trap_Arg(val_key);

	if (ref_dec) {
		if (VAL_LEN(val_ct) != ks.ciphertext) Trap_Arg(val_ct);
		err = MLKEM_Decaps(level, ss, VAL_BIN_AT(val_ct), key);
		// fails only when the private key does not pass its hash check
		if (err) Trap_Arg(val_key);
		SET_BINARY(D_RET, Copy_Bytes(ss, MLKEM_SHARED_BYTES));
	}
	else {
		REBYTE coins[MLKEM_COINS_ENCAPS];
		REBSER *ct = Make_Binary(ks.ciphertext);
		REBSER *blk;
		SAVE_SERIES(ct);
		Crypt_Random_Bytes(coins, sizeof(coins));
		err = MLKEM_Encaps(level, BIN_DATA(ct), ss, key, coins);
		CLEAR(coins, sizeof(coins));
		// fails only when the public key does not pass its modulus check
		if (err) {
			UNSAVE_SERIES(ct);
			Trap_Arg(val_key);
		}
		blk = Make_Block(4);
		SAVE_SERIES(blk);
		Append_Key_Part(blk, SYM_CIPHERTEXT, BIN_DATA(ct), ks.ciphertext);
		Append_Key_Part(blk, SYM_SHARED, ss, MLKEM_SHARED_BYTES);
		UNSAVE_SERIES(blk);
		UNSAVE_SERIES(ct);
		Set_Block(D_RET, blk);
	}
	CLEAR(ss, sizeof(ss));
	return R_RET;
#endif
}

/***********************************************************************
**
*/	static REBOOL Ecdsa_Hash_Fits(mbedtls_ecp_group_id gid, REBCNT len)
/*
**		ECDSA signs a message digest, which mbedtls silently truncates
**		to the curve size. Longer input (for example the message itself
**		instead of its hash) would be signed only by its prefix.
**
***********************************************************************/
{
	const mbedtls_ecp_curve_info *info = mbedtls_ecp_curve_info_from_grp_id(gid);
	return info != NULL && len > 0 && len <= (REBCNT)((info->bit_size + 7) / 8);
}

#ifdef MBEDTLS_ECDSA_DETERMINISTIC
/***********************************************************************
**
*/	static mbedtls_md_type_t Ecdsa_Det_MD(REBCNT len)
/*
**		RFC 6979 derives the nonce using the hash algorithm which made
**		the digest, so it is chosen by the digest length. SHA-256 is used
**		for other lengths or when the matching hash is not in the build
**		(the nonce is still deterministic, just not by the RFC vectors).
**
***********************************************************************/
{
	mbedtls_md_type_t md;
	switch (len) {
	case 20: md = MBEDTLS_MD_SHA1;   break;
	case 28: md = MBEDTLS_MD_SHA224; break;
	case 48: md = MBEDTLS_MD_SHA384; break;
	case 64: md = MBEDTLS_MD_SHA512; break;
	default: md = MBEDTLS_MD_SHA256;
	}
	if (mbedtls_md_info_from_type(md) == NULL) md = MBEDTLS_MD_SHA256;
	return md;
}
#endif

/***********************************************************************
**
*/	REBNATIVE(ecdsa)
/*
**		The HASH argument is a message digest (for example from CHECKSUM),
**		not the message itself. It must not be longer than the curve size
**		(32 bytes for secp256r1, 48 for secp384r1, 66 for secp521r1).
**
//  ecdsa: native [
//		"Elliptic Curve Digital Signature Algorithm"
//		key [handle! binary!] "Keypair to work with, created using ECDH function, or raw binary key (needs /curve)"
//		hash [binary!] "Message digest to sign or verify (at most the curve size)"
//		/sign   "Use private key to sign data, returns ASN1 encoded result"
//		/verify "Use public key to verify signed data, returns true or false"
//			signature [binary!] "ASN1 encoded"
//		/curve "Used if key is just a binary"
//			type [word!] "One of supported curves: system/catalog/elliptic-curves"
//  ]
***********************************************************************/
{
	REBVAL *val_key     = D_ARG(1);
	REBVAL *val_hash    = D_ARG(2);
	REBOOL  ref_sign    = D_REF(3);
	REBOOL  ref_verify  = D_REF(4);
	REBVAL *val_sign    = D_ARG(5);
	REBOOL  ref_curve   = D_REF(6);
	REBVAL *val_curve   = D_ARG(7);

	REBSER *bin = NULL;
	size_t  len = 0;
	REBINT  err = 0;
	mbedtls_ecp_group_id gid;
	ECDH_CTX *ctx_ecdh = NULL;
	mbedtls_ecdh_context_mbed *mbed;
	mbedtls_mpi r, s;

	if (ref_sign && ref_verify) Trap0(RE_BAD_REFINES);
	if (!ref_sign && !ref_verify) ref_sign = TRUE; //using SIGN as a default action

	if (IS_BINARY(val_key)) {
		// raw binary key is only a public key (point), so it cannot be used to sign
		if (ref_sign) Trap_Arg(val_key);
		if (!ref_curve) Trap0(RE_MISSING_ARG);
		gid = ECP_GROUP_ID_VAL(val_curve);
		if (gid < 1 || gid >= MBEDTLS_ECP_DP_MAX)
			Trap_Arg(val_curve);
		// checked before the context is allocated
		if (!Ecdsa_Hash_Fits(gid, VAL_LEN(val_hash))) Trap_Arg(val_hash);

		ctx_ecdh = (ECDH_CTX *)malloc(sizeof(ECDH_CTX));
		if (ctx_ecdh == NULL) return R_NONE;
		mbedtls_ecdh_init(ctx_ecdh);
		err = mbedtls_ecdh_setup(ctx_ecdh, gid);
		if (err) goto failed_init;
		mbed = &ctx_ecdh->MBEDTLS_PRIVATE(ctx).MBEDTLS_PRIVATE(mbed_ecdh);
		err = mbedtls_ecp_point_read_binary(
			&mbed->MBEDTLS_PRIVATE(grp),
			&mbed->MBEDTLS_PRIVATE(Q),
			VAL_BIN_AT(val_key),
			VAL_LEN(val_key)
		);
		if (err) {
		failed_init:
			mbedtls_ecdh_free(ctx_ecdh);
			free(ctx_ecdh);
			return R_NONE;
		}
	}
	else {
		if (NOT_VALID_CONTEXT_HANDLE(val_key, SYM_ECDH)) {
			Trap0(RE_INVALID_HANDLE);
		}
		ctx_ecdh = (ECDH_CTX *)VAL_HANDLE_CONTEXT_DATA(val_key);
		gid = ctx_ecdh->MBEDTLS_PRIVATE(grp_id);
		if (!Ecdsa_Hash_Fits(gid, VAL_LEN(val_hash))) Trap_Arg(val_hash);
	}

	if (ref_sign) {
		mbed = &ctx_ecdh->MBEDTLS_PRIVATE(ctx).MBEDTLS_PRIVATE(mbed_ecdh);
		mbedtls_mpi_init(&r);
		mbedtls_mpi_init(&s);
		// sign with the existing private key (never generate a new one!)
		err = mbedtls_ecp_check_privkey(&mbed->MBEDTLS_PRIVATE(grp), &mbed->MBEDTLS_PRIVATE(d));
		if (err) goto done;

#ifdef MBEDTLS_ECDSA_DETERMINISTIC
		// RFC 6979: the nonce is derived from the private key and the hash;
		// the random generator is used only for side-channel blinding
		err = mbedtls_ecdsa_sign_det_ext(
			&mbed->MBEDTLS_PRIVATE(grp),
			&r, &s,
			&mbed->MBEDTLS_PRIVATE(d),
			VAL_BIN_AT(val_hash), VAL_LEN(val_hash),
			Ecdsa_Det_MD(VAL_LEN(val_hash)),
			Crypt_Random, &ctr_drbg);
#else
		err = mbedtls_ecdsa_sign(
			&mbed->MBEDTLS_PRIVATE(grp),
			&r, &s,
			&mbed->MBEDTLS_PRIVATE(d),
			VAL_BIN_AT(val_hash), VAL_LEN(val_hash),
			Crypt_Random, &ctr_drbg);
#endif
		if (err) goto done;

		bin = Make_Binary(300);
		err = ecdsa_signature_to_asn1(&r, &s, BIN_DATA(bin), SERIES_REST(bin), &len);
		if (err) {
			FREE_SERIES(bin);
			goto done;
		}
		SET_BINARY(D_RET, bin);
		BIN_LEN(bin) = (REBLEN)len;
	}
	if (ref_verify) {
		mbed = &ctx_ecdh->MBEDTLS_PRIVATE(ctx).MBEDTLS_PRIVATE(mbed_ecdh);
		unsigned char *p = VAL_BIN_AT(val_sign);
		const unsigned char *end = VAL_BIN_TAIL(val_sign);
		mbedtls_mpi_init(&r);
		mbedtls_mpi_init(&s);
		SET_FALSE(D_RET); // any failure below means an invalid signature
		if (mbedtls_asn1_get_tag(&p, end, &len, MBEDTLS_ASN1_CONSTRUCTED | MBEDTLS_ASN1_SEQUENCE) != 0
			|| p + len != end
			|| mbedtls_asn1_get_mpi(&p, end, &r) != 0
			|| mbedtls_asn1_get_mpi(&p, end, &s) != 0
			|| p != end
			|| mbedtls_ecdsa_verify(
				&mbed->MBEDTLS_PRIVATE(grp),
				VAL_BIN_AT(val_hash), VAL_LEN(val_hash),
				&mbed->MBEDTLS_PRIVATE(Q), &r, &s) != 0
		) goto done;
		SET_TRUE(D_RET);
	}

done:
	mbedtls_mpi_free(&r);
	mbedtls_mpi_free(&s);
	if (IS_BINARY(val_key)) {
		mbedtls_ecdh_free(ctx_ecdh);
		free(ctx_ecdh);
	}
	return err ? R_NONE : R_RET;

}

/***********************************************************************
**
*/	REBNATIVE(random_bytes)
/*
//  random-bytes: native [
//		"Returns a binary of cryptographically secure random bytes"
//		length [integer!]
//  ]
***********************************************************************/
{
	REBI64 length = VAL_INT64(D_ARG(1));
	if (length < 0) Trap1(RE_OUT_OF_RANGE, D_ARG(1));
	REBSER *bin = Make_Binary(MAX(1,length));
	Crypt_Random_Bytes(BIN_DATA(bin), length);
	SET_BINARY(D_RET, bin);
	BIN_LEN(bin) = (REBLEN)length;
	return R_RET;
}
