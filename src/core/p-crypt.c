/***********************************************************************
**
**  REBOL [R3] Language Interpreter and Run-time Environment
**
**  Copyright 2012 REBOL Technologies
**  Copyright 2012-2025 Rebol Open Source Contributors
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
**  Module:  p-crypt.c
**  Summary: Cryptography port interface
**  Section: ports
**  Author:  Oldes
**  Notes:
**
***********************************************************************/

#if !defined(REBOL_OPTIONS_FILE)
#include "opt-config.h"
#else
#include REBOL_OPTIONS_FILE
#endif

#include "sys-crypt.h"
#include "reb-net.h"

#ifdef INCLUDE_MBEDTLS

#ifndef MBEDTLS_GET_UINT32_BE
// including it here as it is defined only for private use in the mbedTLS sources
#define MBEDTLS_GET_UINT32_BE( data , offset )                  \
    (                                                           \
          ( (uint32_t) ( data )[( offset )    ] << 24 )         \
        | ( (uint32_t) ( data )[( offset ) + 1] << 16 )         \
        | ( (uint32_t) ( data )[( offset ) + 2] <<  8 )         \
        | ( (uint32_t) ( data )[( offset ) + 3]       )         \
    )
#endif

// This function was defined as `static` in the mbedtls sources, but I want to use it here as well.


static REBINT Crypt_Init(CRYPT_CTX *ctx);

/***********************************************************************
**
**	Ciphers registered by extensions, and the built-in ones moved to
**	the same path
**
**	A registered name is looked up before the built-in ones, and such a
**	cipher runs through the generic Ext_* path below: the core buffers
**	whole blocks, routes the first aad-length bytes to the AAD, holds back
**	the tag when decrypting and compares it. The extension only transforms
**	the data (see RL_Register_Cipher).
**
***********************************************************************/

typedef struct rebol_cipher_method {
	REBCNT sym;   // canonical word
	REBCIS spec;
} REBCIM;

// Entries are found by name each time: the table may grow (and move).
static REBCIM *Ciphers = NULL;
static REBCNT  Ciphers_Size  = 0;
static REBCNT  Ciphers_Count = 0;


/***********************************************************************
**
**	Built-in block ciphers (ECB and CBC modes)
**
**	They run through the same generic path as the registered ciphers.
**	One context serves all families; `init` gets no key length, so it
**	is wrapped for each key size and mode.
**
***********************************************************************/

typedef struct block_cipher_ctx {
	union {
		mbedtls_aes_context      aes;
#ifdef MBEDTLS_CAMELLIA_C
		mbedtls_camellia_context camellia;
#endif
#ifdef MBEDTLS_ARIA_C
		mbedtls_aria_context     aria;
#endif
#ifdef MBEDTLS_DES_C
		mbedtls_des_context      des;
		mbedtls_des3_context     des3;
#endif
	} c;
	REBYTE iv[16];  // CBC chaining value
	int    cbc;
	int    enc;
} BLOCK_CTX;

#define BLOCK_LOOP(n, call) \
	u32 o; int r; \
	for (o = 0; o < len; o += n) { r = call; if (r) return r; } \
	return 0;

static int aes_start(void *ctx, const REBYTE *key, u32 bits, const REBYTE *iv, int enc, int cbc)
{
	BLOCK_CTX *b = (BLOCK_CTX *)ctx;
	mbedtls_aes_init(&b->c.aes);
	b->enc = enc;
	b->cbc = cbc;
	if (cbc) COPY_MEM(b->iv, iv, 16);
	return enc ? mbedtls_aes_setkey_enc(&b->c.aes, key, bits)
	           : mbedtls_aes_setkey_dec(&b->c.aes, key, bits);
}
static int aes_update(void *ctx, const REBYTE *in, u32 len, REBYTE *out)
{
	BLOCK_CTX *b = (BLOCK_CTX *)ctx;
	int mode = b->enc ? MBEDTLS_AES_ENCRYPT : MBEDTLS_AES_DECRYPT;
#ifdef MBEDTLS_CIPHER_MODE_CBC
	if (b->cbc) return mbedtls_aes_crypt_cbc(&b->c.aes, mode, len, b->iv, in, out);
#endif
	BLOCK_LOOP(16, mbedtls_aes_crypt_ecb(&b->c.aes, mode, in + o, out + o))
}
static void aes_free(void *ctx) { mbedtls_aes_free(&((BLOCK_CTX *)ctx)->c.aes); }

#ifdef MBEDTLS_CAMELLIA_C
static int camellia_start(void *ctx, const REBYTE *key, u32 bits, const REBYTE *iv, int enc, int cbc)
{
	BLOCK_CTX *b = (BLOCK_CTX *)ctx;
	mbedtls_camellia_init(&b->c.camellia);
	b->enc = enc;
	b->cbc = cbc;
	if (cbc) COPY_MEM(b->iv, iv, 16);
	return enc ? mbedtls_camellia_setkey_enc(&b->c.camellia, key, bits)
	           : mbedtls_camellia_setkey_dec(&b->c.camellia, key, bits);
}
static int camellia_update(void *ctx, const REBYTE *in, u32 len, REBYTE *out)
{
	BLOCK_CTX *b = (BLOCK_CTX *)ctx;
	int mode = b->enc ? MBEDTLS_CAMELLIA_ENCRYPT : MBEDTLS_CAMELLIA_DECRYPT;
#ifdef MBEDTLS_CIPHER_MODE_CBC
	if (b->cbc) return mbedtls_camellia_crypt_cbc(&b->c.camellia, mode, len, b->iv, in, out);
#endif
	BLOCK_LOOP(16, mbedtls_camellia_crypt_ecb(&b->c.camellia, mode, in + o, out + o))
}
static void camellia_free(void *ctx) { mbedtls_camellia_free(&((BLOCK_CTX *)ctx)->c.camellia); }
#endif

#ifdef MBEDTLS_ARIA_C
static int aria_start(void *ctx, const REBYTE *key, u32 bits, const REBYTE *iv, int enc, int cbc)
{
	BLOCK_CTX *b = (BLOCK_CTX *)ctx;
	mbedtls_aria_init(&b->c.aria);
	b->enc = enc;
	b->cbc = cbc;
	if (cbc) COPY_MEM(b->iv, iv, 16);
	return enc ? mbedtls_aria_setkey_enc(&b->c.aria, key, bits)
	           : mbedtls_aria_setkey_dec(&b->c.aria, key, bits);
}
static int aria_update(void *ctx, const REBYTE *in, u32 len, REBYTE *out)
{
	BLOCK_CTX *b = (BLOCK_CTX *)ctx;
#ifdef MBEDTLS_CIPHER_MODE_CBC
	if (b->cbc) return mbedtls_aria_crypt_cbc(&b->c.aria,
		b->enc ? MBEDTLS_ARIA_ENCRYPT : MBEDTLS_ARIA_DECRYPT, len, b->iv, in, out);
#endif
	// ECB direction is given by the key schedule
	BLOCK_LOOP(16, mbedtls_aria_crypt_ecb(&b->c.aria, in + o, out + o))
}
static void aria_free(void *ctx) { mbedtls_aria_free(&((BLOCK_CTX *)ctx)->c.aria); }
#endif

#ifdef MBEDTLS_DES_C
static int des_start(void *ctx, const REBYTE *key, u32 bits, const REBYTE *iv, int enc, int cbc)
{
	BLOCK_CTX *b = (BLOCK_CTX *)ctx;
	UNUSED(bits);
	mbedtls_des_init(&b->c.des);
	b->enc = enc;
	b->cbc = cbc;
	if (cbc) COPY_MEM(b->iv, iv, 8);
	return enc ? mbedtls_des_setkey_enc(&b->c.des, key)
	           : mbedtls_des_setkey_dec(&b->c.des, key);
}
static int des_update(void *ctx, const REBYTE *in, u32 len, REBYTE *out)
{
	BLOCK_CTX *b = (BLOCK_CTX *)ctx;
#ifdef MBEDTLS_CIPHER_MODE_CBC
	if (b->cbc) return mbedtls_des_crypt_cbc(&b->c.des,
		b->enc ? MBEDTLS_DES_ENCRYPT : MBEDTLS_DES_DECRYPT, len, b->iv, in, out);
#endif
	BLOCK_LOOP(8, mbedtls_des_crypt_ecb(&b->c.des, in + o, out + o))
}
static void des_free(void *ctx) { mbedtls_des_free(&((BLOCK_CTX *)ctx)->c.des); }

static int des3_start(void *ctx, const REBYTE *key, u32 bits, const REBYTE *iv, int enc, int cbc)
{
	BLOCK_CTX *b = (BLOCK_CTX *)ctx;
	UNUSED(bits);
	mbedtls_des3_init(&b->c.des3);
	b->enc = enc;
	b->cbc = cbc;
	if (cbc) COPY_MEM(b->iv, iv, 8);
	return enc ? mbedtls_des3_set3key_enc(&b->c.des3, key)
	           : mbedtls_des3_set3key_dec(&b->c.des3, key);
}
static int des3_update(void *ctx, const REBYTE *in, u32 len, REBYTE *out)
{
	BLOCK_CTX *b = (BLOCK_CTX *)ctx;
#ifdef MBEDTLS_CIPHER_MODE_CBC
	if (b->cbc) return mbedtls_des3_crypt_cbc(&b->c.des3,
		b->enc ? MBEDTLS_DES_ENCRYPT : MBEDTLS_DES_DECRYPT, len, b->iv, in, out);
#endif
	BLOCK_LOOP(8, mbedtls_des3_crypt_ecb(&b->c.des3, in + o, out + o))
}
static void des3_free(void *ctx) { mbedtls_des3_free(&((BLOCK_CTX *)ctx)->c.des3); }
#endif

#ifdef MBEDTLS_CHACHA20_C
/***********************************************************************
**
**	ChaCha20 (stream): a 12 byte nonce starts with counter 0, or 16 bytes
**	are the nonce followed by the initial counter (big endian).
**
***********************************************************************/
static int chacha20_init(void *ctx, const REBYTE *key, const REBYTE *iv, u32 iv_len, int enc)
{
	mbedtls_chacha20_context *c = (mbedtls_chacha20_context *)ctx;
	int r;
	UNUSED(enc); // the same operation both ways
	if (iv_len != 12 && iv_len != 16) return MBEDTLS_ERR_CHACHA20_BAD_INPUT_DATA;
	mbedtls_chacha20_init(c);
	r = mbedtls_chacha20_setkey(c, key);
	if (r) return r;
	return mbedtls_chacha20_starts(c, iv, iv_len == 16 ? MBEDTLS_GET_UINT32_BE(iv, 12) : 0);
}
static int chacha20_update(void *ctx, const REBYTE *in, u32 len, REBYTE *out)
{
	return mbedtls_chacha20_update((mbedtls_chacha20_context *)ctx, len, in, out);
}
static void chacha20_free(void *ctx) { mbedtls_chacha20_free((mbedtls_chacha20_context *)ctx); }
#endif

#ifdef MBEDTLS_GCM_C
/***********************************************************************
**
**	GCM (AES, Camellia, ARIA): IV of 1 to 16 bytes, tag of 4 to 16 bytes
**
***********************************************************************/
static int gcm_start(void *ctx, mbedtls_cipher_id_t id, const REBYTE *key, u32 bits, const REBYTE *iv, u32 iv_len, int enc)
{
	mbedtls_gcm_context *g = (mbedtls_gcm_context *)ctx;
	int r;
	mbedtls_gcm_init(g);
	r = mbedtls_gcm_setkey(g, id, key, bits);
	if (r) return r;
	return mbedtls_gcm_starts(g, enc ? MBEDTLS_GCM_ENCRYPT : MBEDTLS_GCM_DECRYPT, iv, iv_len);
}
static int gcm_aad(void *ctx, const REBYTE *data, u32 len)
{
	return mbedtls_gcm_update_ad((mbedtls_gcm_context *)ctx, data, len);
}
static int gcm_update(void *ctx, const REBYTE *in, u32 len, REBYTE *out)
{
	size_t olen;  // GCM outputs all input at once
	return mbedtls_gcm_update((mbedtls_gcm_context *)ctx, in, len, out, len, &olen);
}
static int gcm_finish(void *ctx, REBYTE *tag, u32 tag_len)
{
	size_t olen;
	return mbedtls_gcm_finish((mbedtls_gcm_context *)ctx, NULL, 0, &olen, tag, tag_len);
}
static void gcm_free(void *ctx) { mbedtls_gcm_free((mbedtls_gcm_context *)ctx); }

#define GCM_INIT(fam, id, bits) \
	static int fam##_##bits##_gcm_init(void *ctx, const REBYTE *key, const REBYTE *iv, u32 iv_len, int enc) \
	{ return gcm_start(ctx, id, key, bits, iv, iv_len, enc); }

GCM_INIT(aes, MBEDTLS_CIPHER_ID_AES, 128) GCM_INIT(aes, MBEDTLS_CIPHER_ID_AES, 192) GCM_INIT(aes, MBEDTLS_CIPHER_ID_AES, 256)
#ifdef MBEDTLS_CAMELLIA_C
GCM_INIT(camellia, MBEDTLS_CIPHER_ID_CAMELLIA, 128) GCM_INIT(camellia, MBEDTLS_CIPHER_ID_CAMELLIA, 192) GCM_INIT(camellia, MBEDTLS_CIPHER_ID_CAMELLIA, 256)
#endif
#ifdef MBEDTLS_ARIA_C
GCM_INIT(aria, MBEDTLS_CIPHER_ID_ARIA, 128) GCM_INIT(aria, MBEDTLS_CIPHER_ID_ARIA, 192) GCM_INIT(aria, MBEDTLS_CIPHER_ID_ARIA, 256)
#endif

#define GCM_SPEC(sym, fam, bits) \
	{sym, {sizeof(mbedtls_gcm_context), bits / 8, 1, 16, 0, 16, 0, \
	       fam##_##bits##_gcm_init, gcm_aad, gcm_update, gcm_finish, gcm_free}}
#endif

#ifdef MBEDTLS_CCM_C
/***********************************************************************
**
**	CCM (AES, Camellia, ARIA): IV of 7 to 13 bytes, tag of 4 to 16 bytes
**	(even), or CCM* with no tag (an explicit tag-length 0).
**
**	CCM must know all lengths before the first byte, so it has the
**	`lengths` callback: the core collects the whole message first.
**
***********************************************************************/
typedef struct ccm_cipher_ctx {
	mbedtls_ccm_context ccm;
	REBYTE iv[16];
	u32    iv_len;
	int    enc;
} CCM_CTX;

static int ccm_start(void *ctx, mbedtls_cipher_id_t id, const REBYTE *key, u32 bits, const REBYTE *iv, u32 iv_len, int enc)
{
	CCM_CTX *c = (CCM_CTX *)ctx;
	mbedtls_ccm_init(&c->ccm);
	COPY_MEM(c->iv, iv, iv_len);
	c->iv_len = iv_len;
	c->enc = enc;
	return mbedtls_ccm_setkey(&c->ccm, id, key, bits);
}
static int ccm_lengths(void *ctx, u32 aad_len, u32 data_len, u32 tag_len)
{
	CCM_CTX *c = (CCM_CTX *)ctx;
	int mode = tag_len
		? (c->enc ? MBEDTLS_CCM_ENCRYPT      : MBEDTLS_CCM_DECRYPT)
		: (c->enc ? MBEDTLS_CCM_STAR_ENCRYPT : MBEDTLS_CCM_STAR_DECRYPT);
	int r = mbedtls_ccm_starts(&c->ccm, mode, c->iv, c->iv_len);
	if (r) return r;
	return mbedtls_ccm_set_lengths(&c->ccm, aad_len, data_len, tag_len);
}
static int ccm_aad(void *ctx, const REBYTE *data, u32 len)
{
	return mbedtls_ccm_update_ad(&((CCM_CTX *)ctx)->ccm, data, len);
}
static int ccm_update(void *ctx, const REBYTE *in, u32 len, REBYTE *out)
{
	size_t olen;
	return mbedtls_ccm_update(&((CCM_CTX *)ctx)->ccm, in, len, out, len, &olen);
}
static int ccm_finish(void *ctx, REBYTE *tag, u32 tag_len)
{
	return mbedtls_ccm_finish(&((CCM_CTX *)ctx)->ccm, tag, tag_len);
}
static void ccm_free(void *ctx) { mbedtls_ccm_free(&((CCM_CTX *)ctx)->ccm); }

#define CCM_INIT(fam, id, bits) \
	static int fam##_##bits##_ccm_init(void *ctx, const REBYTE *key, const REBYTE *iv, u32 iv_len, int enc) \
	{ return ccm_start(ctx, id, key, bits, iv, iv_len, enc); }

CCM_INIT(aes, MBEDTLS_CIPHER_ID_AES, 128) CCM_INIT(aes, MBEDTLS_CIPHER_ID_AES, 192) CCM_INIT(aes, MBEDTLS_CIPHER_ID_AES, 256)
#ifdef MBEDTLS_CAMELLIA_C
CCM_INIT(camellia, MBEDTLS_CIPHER_ID_CAMELLIA, 128) CCM_INIT(camellia, MBEDTLS_CIPHER_ID_CAMELLIA, 192) CCM_INIT(camellia, MBEDTLS_CIPHER_ID_CAMELLIA, 256)
#endif
#ifdef MBEDTLS_ARIA_C
CCM_INIT(aria, MBEDTLS_CIPHER_ID_ARIA, 128) CCM_INIT(aria, MBEDTLS_CIPHER_ID_ARIA, 192) CCM_INIT(aria, MBEDTLS_CIPHER_ID_ARIA, 256)
#endif

#define CCM_SPEC(sym, fam, bits) \
	{sym, {sizeof(CCM_CTX), bits / 8, 7, 13, 0, 16, 0, \
	       fam##_##bits##_ccm_init, ccm_aad, ccm_update, ccm_finish, ccm_free, ccm_lengths}}
#endif

// init wrappers: one per family, key size and mode
#define BLOCK_INIT(fam, bits, cbc) \
	static int fam##_##bits##_##cbc##_init(void *ctx, const REBYTE *key, const REBYTE *iv, u32 iv_len, int enc) \
	{ UNUSED(iv_len); return fam##_start(ctx, key, bits, iv, enc, cbc); }

BLOCK_INIT(aes, 128, 0) BLOCK_INIT(aes, 192, 0) BLOCK_INIT(aes, 256, 0)
#ifdef MBEDTLS_CIPHER_MODE_CBC
BLOCK_INIT(aes, 128, 1) BLOCK_INIT(aes, 192, 1) BLOCK_INIT(aes, 256, 1)
#endif
#ifdef MBEDTLS_CAMELLIA_C
BLOCK_INIT(camellia, 128, 0) BLOCK_INIT(camellia, 192, 0) BLOCK_INIT(camellia, 256, 0)
#ifdef MBEDTLS_CIPHER_MODE_CBC
BLOCK_INIT(camellia, 128, 1) BLOCK_INIT(camellia, 192, 1) BLOCK_INIT(camellia, 256, 1)
#endif
#endif
#ifdef MBEDTLS_ARIA_C
BLOCK_INIT(aria, 128, 0) BLOCK_INIT(aria, 192, 0) BLOCK_INIT(aria, 256, 0)
#ifdef MBEDTLS_CIPHER_MODE_CBC
BLOCK_INIT(aria, 128, 1) BLOCK_INIT(aria, 192, 1) BLOCK_INIT(aria, 256, 1)
#endif
#endif
#ifdef MBEDTLS_DES_C
BLOCK_INIT(des, 64, 0) BLOCK_INIT(des3, 192, 0)
#ifdef MBEDTLS_CIPHER_MODE_CBC
BLOCK_INIT(des, 64, 1) BLOCK_INIT(des3, 192, 1)
#endif
#endif

// {sym, {ctx_size, key_size, iv_min, iv_max, block_size, tag_size, flags, init, aad, update, finish, free}}
#define BLOCK_SPEC(sym, fam, bits, cbc, blk) \
	{sym, {sizeof(BLOCK_CTX), bits / 8, cbc ? blk : 0, cbc ? blk : 0, blk, 0, 0, \
	       fam##_##bits##_##cbc##_init, NULL, fam##_update, NULL, fam##_free}}

static REBCIM Builtin_Ciphers[] = {
	BLOCK_SPEC(SYM_AES_128_ECB, aes, 128, 0, 16),
	BLOCK_SPEC(SYM_AES_192_ECB, aes, 192, 0, 16),
	BLOCK_SPEC(SYM_AES_256_ECB, aes, 256, 0, 16),
#ifdef MBEDTLS_CIPHER_MODE_CBC
	BLOCK_SPEC(SYM_AES_128_CBC, aes, 128, 1, 16),
	BLOCK_SPEC(SYM_AES_192_CBC, aes, 192, 1, 16),
	BLOCK_SPEC(SYM_AES_256_CBC, aes, 256, 1, 16),
#endif
#ifdef MBEDTLS_CAMELLIA_C
	BLOCK_SPEC(SYM_CAMELLIA_128_ECB, camellia, 128, 0, 16),
	BLOCK_SPEC(SYM_CAMELLIA_192_ECB, camellia, 192, 0, 16),
	BLOCK_SPEC(SYM_CAMELLIA_256_ECB, camellia, 256, 0, 16),
#ifdef MBEDTLS_CIPHER_MODE_CBC
	BLOCK_SPEC(SYM_CAMELLIA_128_CBC, camellia, 128, 1, 16),
	BLOCK_SPEC(SYM_CAMELLIA_192_CBC, camellia, 192, 1, 16),
	BLOCK_SPEC(SYM_CAMELLIA_256_CBC, camellia, 256, 1, 16),
#endif
#endif
#ifdef MBEDTLS_ARIA_C
	BLOCK_SPEC(SYM_ARIA_128_ECB, aria, 128, 0, 16),
	BLOCK_SPEC(SYM_ARIA_192_ECB, aria, 192, 0, 16),
	BLOCK_SPEC(SYM_ARIA_256_ECB, aria, 256, 0, 16),
#ifdef MBEDTLS_CIPHER_MODE_CBC
	BLOCK_SPEC(SYM_ARIA_128_CBC, aria, 128, 1, 16),
	BLOCK_SPEC(SYM_ARIA_192_CBC, aria, 192, 1, 16),
	BLOCK_SPEC(SYM_ARIA_256_CBC, aria, 256, 1, 16),
#endif
#endif
#ifdef MBEDTLS_DES_C
	BLOCK_SPEC(SYM_DES_ECB,  des,  64,  0, 8),
	BLOCK_SPEC(SYM_DES3_ECB, des3, 192, 0, 8),
#ifdef MBEDTLS_CIPHER_MODE_CBC
	BLOCK_SPEC(SYM_DES_CBC,  des,  64,  1, 8),
	BLOCK_SPEC(SYM_DES3_CBC, des3, 192, 1, 8),
#endif
#endif
#ifdef MBEDTLS_GCM_C
	GCM_SPEC(SYM_AES_128_GCM, aes, 128),
	GCM_SPEC(SYM_AES_192_GCM, aes, 192),
	GCM_SPEC(SYM_AES_256_GCM, aes, 256),
#ifdef MBEDTLS_CAMELLIA_C
	GCM_SPEC(SYM_CAMELLIA_128_GCM, camellia, 128),
	GCM_SPEC(SYM_CAMELLIA_192_GCM, camellia, 192),
	GCM_SPEC(SYM_CAMELLIA_256_GCM, camellia, 256),
#endif
#ifdef MBEDTLS_ARIA_C
	GCM_SPEC(SYM_ARIA_128_GCM, aria, 128),
	GCM_SPEC(SYM_ARIA_192_GCM, aria, 192),
	GCM_SPEC(SYM_ARIA_256_GCM, aria, 256),
#endif
#endif
#ifdef MBEDTLS_CCM_C
	CCM_SPEC(SYM_AES_128_CCM, aes, 128),
	CCM_SPEC(SYM_AES_192_CCM, aes, 192),
	CCM_SPEC(SYM_AES_256_CCM, aes, 256),
#ifdef MBEDTLS_CAMELLIA_C
	CCM_SPEC(SYM_CAMELLIA_128_CCM, camellia, 128),
	CCM_SPEC(SYM_CAMELLIA_192_CCM, camellia, 192),
	CCM_SPEC(SYM_CAMELLIA_256_CCM, camellia, 256),
#endif
#ifdef MBEDTLS_ARIA_C
	CCM_SPEC(SYM_ARIA_128_CCM, aria, 128),
	CCM_SPEC(SYM_ARIA_192_CCM, aria, 192),
	CCM_SPEC(SYM_ARIA_256_CCM, aria, 256),
#endif
#endif
#ifdef MBEDTLS_CHACHA20_C
	{SYM_CHACHA20, {sizeof(mbedtls_chacha20_context), 32, 12, 16, 0, 0, 0,
	                chacha20_init, NULL, chacha20_update, NULL, chacha20_free}},
#endif
	{0}
};


/***********************************************************************
**
x*/	static REBCIM *Find_Registered_Cipher(REBCNT sym)
/*
***********************************************************************/
{
	REBCNT n;
	for (n = 0; n < Ciphers_Count; n++) {
		if (Ciphers[n].sym == sym) return &Ciphers[n];
	}
	return NULL;
}


/***********************************************************************
**
x*/	static REBCIM *Find_Cipher(REBCNT sym)
/*
**		A registered cipher first (it may replace a built-in one).
**
***********************************************************************/
{
	REBCIM *m = Find_Registered_Cipher(sym);
	if (m) return m;
	for (m = Builtin_Ciphers; m->sym; m++) {
		if (m->sym == sym) return m;
	}
	return NULL;
}


/***********************************************************************
**
x*/	static REBFLG Is_Listed_Cipher(REBCNT sym)
/*
**		TRUE when the name is in system/catalog/ciphers (a built-in cipher
**		of this build, or one registered already).
**
***********************************************************************/
{
	REBVAL *blk = Get_System(SYS_CATALOG, CAT_CIPHERS);
	REBVAL *val;
	if (!blk || !IS_BLOCK(blk)) return FALSE;
	for (val = VAL_BLK_DATA(blk); NOT_END(val); val++) {
		if (IS_WORD(val) && VAL_WORD_CANON(val) == sym) return TRUE;
	}
	return FALSE;
}


/***********************************************************************
**
*/	REBCNT Register_Cipher(REBCNT sym, REBCIS *spec)
/*
**		Registers a cipher (see RL_Register_Cipher). Returns its registry
**		index, or NOT_FOUND when refused. Reports failure instead of
**		trapping: extensions register from their init command.
**
***********************************************************************/
{
	REBCIM *m;
	REBCIM *table;
	REBCNT  size;
	REBVAL *blk;
	REBVAL  word;

	if (!sym || !spec) return NOT_FOUND;
	sym = SYMBOL_TO_CANON(sym);

	if (spec->ctx_size < 1
	 || spec->key_size < 1 || spec->key_size > MBEDTLS_MAX_KEY_LENGTH
	 || spec->iv_min > spec->iv_max || spec->iv_max > MBEDTLS_MAX_IV_LENGTH
	 || spec->block_size > MBEDTLS_MAX_BLOCK_LENGTH
	 || spec->tag_size > CIPHER_MAX_TAG
	 || (spec->flags & ~CIPHER_KNOWN_FLAGS)
	 || !spec->init || !spec->update
	 || (spec->tag_size && (!spec->aad || !spec->finish))
	) return NOT_FOUND;

	m = Find_Registered_Cipher(sym);
	if (m) {
		// The same extension again (loaded twice, its init run again) gives
		// the same spec; anything else is another cipher of the same name.
		if (m->spec.ctx_size != spec->ctx_size || m->spec.key_size   != spec->key_size
		 || m->spec.iv_min   != spec->iv_min   || m->spec.iv_max     != spec->iv_max
		 || m->spec.block_size != spec->block_size || m->spec.tag_size != spec->tag_size
		 || m->spec.flags    != spec->flags
		 || m->spec.init   != spec->init   || m->spec.aad  != spec->aad
		 || m->spec.update != spec->update || m->spec.finish != spec->finish
		 || m->spec.free   != spec->free   || m->spec.lengths != spec->lengths
		) return NOT_FOUND;
		return (REBCNT)(m - Ciphers);
	}
	// A built-in cipher wins, unless replacing it is asked for. (A name
	// compiled out of this build is not listed, so it may be provided.)
	if (Is_Listed_Cipher(sym) && !(spec->flags & CIPHER_REPLACE)) return NOT_FOUND;

	if (Ciphers_Count >= Ciphers_Size) {
		size  = Ciphers_Size ? Ciphers_Size * 2 : 8;
		table = (REBCIM *)Make_Clear_Mem(size, sizeof(REBCIM));
		if (!table) return NOT_FOUND;
		if (Ciphers) {
			COPY_MEM(table, Ciphers, Ciphers_Count * sizeof(REBCIM));
			Free_Mem(Ciphers, Ciphers_Size * sizeof(REBCIM));
		}
		Ciphers = table;
		Ciphers_Size = size;
	}
	Ciphers[Ciphers_Count].sym  = sym;
	Ciphers[Ciphers_Count].spec = *spec;

	if (!Is_Listed_Cipher(sym)) {
		blk = Get_System(SYS_CATALOG, CAT_CIPHERS);
		if (blk && IS_BLOCK(blk)) {
			Init_Word(&word, sym);
			VAL_SET_LINE(&word);
			Append_Val(VAL_SERIES(blk), &word);
		}
	}
	return Ciphers_Count++;
}


/***********************************************************************
**
*/	void Dispose_Ciphers(void)
/*
***********************************************************************/
{
	if (Ciphers) Free_Mem(Ciphers, Ciphers_Size * sizeof(REBCIM));
	Ciphers = NULL;
	Ciphers_Size = Ciphers_Count = 0;
}


/***********************************************************************
**
x*/	static void Ext_Free(CRYPT_CTX *ctx)
/*
***********************************************************************/
{
	if (!ctx->cipher_ctx) return;
	if (ctx->cis.free) ctx->cis.free(ctx->cipher_ctx);
	CLEAR(ctx->cipher_ctx, ctx->cis.ctx_size);
	free(ctx->cipher_ctx);
	ctx->cipher_ctx = NULL;
}


/***********************************************************************
**
x*/	static REBINT Ext_Init(CRYPT_CTX *ctx)
/*
**		Checks the parameters against the spec - wrong lengths are refused,
**		never padded - and starts a new message. The spec is copied, so
**		a running message keeps its cipher even if the name is replaced.
**
***********************************************************************/
{
	REBCIM *c = Find_Cipher(ctx->cipher_type);
	REBCIS *s;

	if (!c) return CRYPT_ERROR_CIPHER;
	s = &c->spec;
	if (ctx->key_given != s->key_size) return CRYPT_ERROR_BAD_KEY;
	if (ctx->iv_given < s->iv_min || ctx->iv_given > s->iv_max) return CRYPT_ERROR_BAD_IV;
	if (s->tag_size) {
		// tag-length defaults to the full tag; an explicit 0 means no tag
		// (no authentication), so `finish` is not called
		if (!ctx->tag_set) ctx->tag_len = s->tag_size;
		if (ctx->tag_len > s->tag_size) return CRYPT_ERROR_BAD_TAG_LENGTH;
	}
	else {
		if (ctx->tag_set && ctx->tag_len) return CRYPT_ERROR_BAD_TAG_LENGTH;
		if (ctx->aad_len) return CRYPT_ERROR_BAD_AAD;
		ctx->tag_len = 0;
	}

	Ext_Free(ctx); // a previous message
	ctx->cis = *s;
	ctx->cipher_ctx = calloc(1, s->ctx_size);
	if (!ctx->cipher_ctx) return CRYPT_ERROR_NO_MEMORY;
	ctx->cipher_block_size = s->block_size;
	ctx->aad_left = ctx->aad_len;
	ctx->held_len = 0;
	ctx->ext_done = FALSE;
	ctx->state = CRYPT_PORT_NO_DATA;

	if (s->init(ctx->cipher_ctx, ctx->key, ctx->iv_given ? ctx->IV : NULL,
			ctx->iv_given, ctx->operation == MBEDTLS_ENCRYPT))
		return CRYPT_ERROR_CIPHER;
	return CRYPT_OK;
}


/***********************************************************************
**
x*/	static REBINT Ext_Feed(CRYPT_CTX *ctx, REBCIS *s, const REBYTE *in, REBCNT len)
/*
**		Passes data to the cipher in whole blocks; the rest waits in
**		unprocessed_data. The output is appended to the port's buffer.
**
***********************************************************************/
{
	REBSER *bin = ctx->buffer;
	REBCNT  blk = s->block_size;
	REBCNT  n;

	if (len == 0) return CRYPT_OK;
	if (blk <= 1) {
		Extend_Series(bin, len);
		if (s->update(ctx->cipher_ctx, in, len, BIN_TAIL(bin))) return CRYPT_ERROR_CIPHER;
		SERIES_TAIL(bin) += len;
		ctx->state = CRYPT_PORT_HAS_DATA;
		return CRYPT_OK;
	}
	if (ctx->unprocessed_len > 0) {
		n = MIN(blk - ctx->unprocessed_len, len);
		COPY_MEM(ctx->unprocessed_data + ctx->unprocessed_len, in, n);
		ctx->unprocessed_len += n;
		in  += n;
		len -= n;
		if (ctx->unprocessed_len < blk) return CRYPT_OK;
		Extend_Series(bin, blk);
		if (s->update(ctx->cipher_ctx, ctx->unprocessed_data, blk, BIN_TAIL(bin))) return CRYPT_ERROR_CIPHER;
		SERIES_TAIL(bin) += blk;
		ctx->unprocessed_len = 0;
		ctx->state = CRYPT_PORT_HAS_DATA;
	}
	n = len - (len % blk);
	if (n > 0) {
		Extend_Series(bin, n);
		if (s->update(ctx->cipher_ctx, in, n, BIN_TAIL(bin))) return CRYPT_ERROR_CIPHER;
		SERIES_TAIL(bin) += n;
		in  += n;
		len -= n;
		ctx->state = CRYPT_PORT_HAS_DATA;
	}
	if (len > 0) {
		COPY_MEM(ctx->unprocessed_data, in, len);
		ctx->unprocessed_len = len;
	}
	return CRYPT_OK;
}


/***********************************************************************
**
x*/	static REBINT Ext_Write(CRYPT_CTX *ctx, const REBYTE *input, REBCNT len)
/*
***********************************************************************/
{
	REBCIS *s = &ctx->cis;
	REBCNT  n, total, from_held;
	REBINT  ret;

	if (ctx->ext_done) {
		// a new message needs a new IV; without an IV it just starts
		if (s->iv_max > 0) return CRYPT_ERROR_FINISHED;
		ret = Ext_Init(ctx);
		if (ret) return ret;
		if (SERIES_TAIL(ctx->buffer) > 0) ctx->state = CRYPT_PORT_HAS_DATA; // not read yet
	}

	if (s->lengths) {
		// collected in the output buffer (empty since init), see Ext_One_Shot
		Extend_Series(ctx->buffer, len);
		COPY_MEM(BIN_TAIL(ctx->buffer), input, len);
		SERIES_TAIL(ctx->buffer) += len;
		return CRYPT_OK;
	}

	// The first aad-length bytes are the additional authenticated data.
	if (ctx->aad_left > 0) {
		n = MIN(ctx->aad_left, len);
		if (s->aad(ctx->cipher_ctx, input, n)) return CRYPT_ERROR_CIPHER;
		ctx->aad_left -= n;
		input += n;
		len   -= n;
	}
	if (len == 0) return CRYPT_OK;

	if (ctx->operation == MBEDTLS_ENCRYPT || ctx->tag_len == 0)
		return Ext_Feed(ctx, s, input, len);

	// Decrypting with a tag: the input ends with it, so the last tag-length
	// bytes seen so far are held back - they may turn out to be the tag.
	total = ctx->held_len + len;
	if (total <= ctx->tag_len) {
		COPY_MEM(ctx->held + ctx->held_len, input, len);
		ctx->held_len = total;
		return CRYPT_OK;
	}
	n = total - ctx->tag_len;               // bytes now known to be ciphertext
	from_held = MIN(ctx->held_len, n);
	ret = Ext_Feed(ctx, s, ctx->held, from_held);
	if (ret) return ret;
	memmove(ctx->held, ctx->held + from_held, ctx->held_len - from_held);
	ctx->held_len -= from_held;
	ret = Ext_Feed(ctx, s, input, n - from_held);
	if (ret) return ret;
	input += n - from_held;
	len   -= n - from_held;
	COPY_MEM(ctx->held + ctx->held_len, input, len);
	ctx->held_len += len;                   // == tag_len
	return CRYPT_OK;
}


/***********************************************************************
**
x*/	static REBINT Ext_One_Shot(CRYPT_CTX *ctx)
/*
**		A cipher with `lengths` gets the whole message at once: the input
**		collected in the buffer is replaced by the output.
**
***********************************************************************/
{
	REBCIS *s   = &ctx->cis;
	REBSER *bin = ctx->buffer;
	REBCNT  total = SERIES_TAIL(bin);
	REBCNT  aad   = ctx->aad_len;
	REBCNT  tag   = ctx->operation == MBEDTLS_ENCRYPT ? 0 : ctx->tag_len; // in the input
	REBCNT  n, i;
	REBYTE *in = NULL;
	REBYTE  computed[CIPHER_MAX_TAG];
	REBYTE  diff = 0;
	REBINT  ret = CRYPT_ERROR_CIPHER;

	if (total < aad) return CRYPT_ERROR_BAD_AAD;
	if (total - aad < tag) return CRYPT_ERROR_AUTH;  // shorter than a tag
	n = total - aad - tag;

	if (total) {
		in = malloc(total);
		if (!in) return CRYPT_ERROR_NO_MEMORY;
		COPY_MEM(in, BIN_HEAD(bin), total);
		CLEAR(BIN_HEAD(bin), total);
	}
	SERIES_TAIL(bin) = 0;
	Extend_Series(bin, n + ctx->tag_len);

	if (s->lengths(ctx->cipher_ctx, aad, n, ctx->tag_len)) goto done;
	if (aad && s->aad(ctx->cipher_ctx, in, aad)) goto done;
	if (n && s->update(ctx->cipher_ctx, in + aad, n, BIN_HEAD(bin))) goto done;
	SERIES_TAIL(bin) = n;
	if (ctx->tag_len > 0) {
		if (s->finish(ctx->cipher_ctx, computed, ctx->tag_len)) goto done;
		if (ctx->operation == MBEDTLS_ENCRYPT) {
			COPY_MEM(BIN_TAIL(bin), computed, ctx->tag_len);
			SERIES_TAIL(bin) += ctx->tag_len;
		}
		else {
			for (i = 0; i < tag; i++) diff |= computed[i] ^ in[aad + n + i]; // constant time
			if (diff) { ret = CRYPT_ERROR_AUTH; goto done; }
		}
	}
	ctx->state = CRYPT_PORT_HAS_DATA;
	ret = CRYPT_OK;
done:
	if (in) { CLEAR(in, total); free(in); }
	CLEAR(computed, sizeof(computed));
	return ret;
}


/***********************************************************************
**
x*/	static REBINT Ext_Update(CRYPT_CTX *ctx)
/*
**		Ends the message: the last (zero padded) block, then the tag -
**		appended when encrypting, compared when decrypting.
**
***********************************************************************/
{
	REBCIS *s = &ctx->cis;
	REBSER *bin = ctx->buffer;
	REBYTE  tag[CIPHER_MAX_TAG];
	REBYTE  diff = 0;
	REBCNT  n;
	REBINT  ret;

	if (ctx->state == CRYPT_PORT_NEEDS_INIT) {
		ret = Crypt_Init(ctx);     // an empty message
		if (ret) return ret;
	}
	if (ctx->ext_done) return CRYPT_OK;
	ctx->ext_done = TRUE;          // also when failing below: a new message needs a new init
	if (s->lengths) return Ext_One_Shot(ctx);
	if (ctx->aad_left > 0) return CRYPT_ERROR_BAD_AAD;

	if (ctx->unprocessed_len > 0) {
		// pad with zeros (as the built-in block ciphers do)
		CLEAR(ctx->unprocessed_data + ctx->unprocessed_len, s->block_size - ctx->unprocessed_len);
		Extend_Series(bin, s->block_size);
		if (s->update(ctx->cipher_ctx, ctx->unprocessed_data, s->block_size, BIN_TAIL(bin)))
			return CRYPT_ERROR_CIPHER;
		SERIES_TAIL(bin) += s->block_size;
		ctx->unprocessed_len = 0;
	}
	if (ctx->tag_len > 0) {
		if (s->finish(ctx->cipher_ctx, tag, ctx->tag_len)) return CRYPT_ERROR_CIPHER;
		if (ctx->operation == MBEDTLS_ENCRYPT) {
			Extend_Series(bin, ctx->tag_len);
			COPY_MEM(BIN_TAIL(bin), tag, ctx->tag_len);
			SERIES_TAIL(bin) += ctx->tag_len;
		}
		else {
			if (ctx->held_len != ctx->tag_len) diff = 1;  // input shorter than a tag
			for (n = 0; n < ctx->held_len && n < ctx->tag_len; n++)
				diff |= tag[n] ^ ctx->held[n];             // constant time
		}
		CLEAR(tag, sizeof(tag));
		if (diff) return CRYPT_ERROR_AUTH;
	}
	ctx->state = CRYPT_PORT_HAS_DATA;  // also when there is no output (empty message)
	return CRYPT_OK;
}


/***********************************************************************
**
x*/	static void Ext_Raise(CRYPT_CTX *ctx)
/*
**		Errors of an extension cipher are raised, not left for READ to
**		report as none.
**
***********************************************************************/
{
	REBCNT why;

	switch (ctx->error) {
	case CRYPT_ERROR_AUTH:
		// Output which failed authentication must not be handed out.
		CLEAR(BIN_HEAD(ctx->buffer), SERIES_TAIL(ctx->buffer));
		SERIES_TAIL(ctx->buffer) = 0;
		ctx->state = CRYPT_PORT_NO_DATA;
		Trap0(RE_CRYPT_AUTH);
	case CRYPT_ERROR_NO_MEMORY:
		Trap0(RE_NO_MEMORY);
	case CRYPT_ERROR_BAD_KEY:        why = SYM_KEY; break;
	case CRYPT_ERROR_BAD_IV:
	case CRYPT_ERROR_FINISHED:       why = SYM_INIT_VECTOR; break; // a new message needs a new IV
	case CRYPT_ERROR_BAD_TAG_LENGTH: why = SYM_TAG_LENGTH; break;
	case CRYPT_ERROR_BAD_AAD:        why = SYM_AAD_LENGTH; break;
	default:                         why = SYM_ALGORITHM;
	}
	DS_SKIP;
	Init_Word(DS_TOP, ctx->cipher_type);
	DS_SKIP;
	Init_Word(DS_TOP, why);
	Trap2(RE_CRYPT_FAILED, DS_TOP - 1, DS_TOP);
}


static void free_crypt_cipher_context(CRYPT_CTX *ctx);


/***********************************************************************
**
*/	void crypt_context_free(void *ctx)
/*
***********************************************************************/
{
	CRYPT_CTX *crypt;
	if (ctx == NULL) return;
	crypt = (CRYPT_CTX *)ctx;
	if (crypt->buffer) {
		CLEAR(crypt->buffer->data, crypt->buffer->rest);
		Free_Series(crypt->buffer);
	}
	free_crypt_cipher_context(crypt);
	CLEARS(crypt);
}


/***********************************************************************
**
*/	static REBOOL init_crypt_key(CRYPT_CTX *ctx, REBVAL *val)
/*
***********************************************************************/
{
	REBCNT  len = 0;
	REBYTE *bin = NULL;
	if (val == NULL) return FALSE;
	ctx->state = CRYPT_PORT_NEEDS_INIT;
	if (IS_NONE(val)) {
		CLEAR(&ctx->key, MBEDTLS_MAX_KEY_LENGTH);
		ctx->key_given = 0;
		return TRUE;
	}
	if (IS_STRING(val) || IS_BINARY(val)) {
		len = VAL_LEN(val);
		bin = VAL_BIN_AT(val);
	}
	if (bin && len > 0) {
		ctx->key_given = len; // as given: extension ciphers refuse a wrong length
		if (len > MBEDTLS_MAX_KEY_LENGTH)
			len = MBEDTLS_MAX_KEY_LENGTH;
		CLEAR(&ctx->key, MBEDTLS_MAX_KEY_LENGTH);
		COPY_MEM(&ctx->key, bin, len);
		return TRUE;
	}
	return FALSE;
}

/***********************************************************************
**
*/	static REBOOL init_crypt_iv(CRYPT_CTX *ctx, REBVAL *val)
/*
***********************************************************************/
{
	REBCNT len;
	if (val == NULL) return FALSE;
	ctx->state = CRYPT_PORT_NEEDS_INIT;
	if (IS_NONE(val)) {
		CLEAR(&ctx->IV, MBEDTLS_MAX_IV_LENGTH);
		CLEAR(&ctx->nonce, MBEDTLS_MAX_IV_LENGTH);
		ctx->IV_len = 0;
		ctx->iv_given = 0;
		return TRUE;
	}
	if (IS_BINARY(val)) {
		len = VAL_LEN(val);
		ctx->iv_given = len; // as given: extension ciphers refuse a wrong length
		if (len > 0) {
			if (len > MBEDTLS_MAX_IV_LENGTH)
				len = MBEDTLS_MAX_IV_LENGTH;
			CLEAR(&ctx->IV, MBEDTLS_MAX_IV_LENGTH);
			CLEAR(&ctx->nonce, MBEDTLS_MAX_IV_LENGTH);
			COPY_MEM(&ctx->IV, VAL_BIN_AT(val), len);
			ctx->IV_len = len;
		}
		return TRUE;
	}
	return FALSE;
}

/***********************************************************************
**
*/	static REBOOL init_crypt_direction(CRYPT_CTX *ctx, REBVAL *val)
/*
***********************************************************************/
{
	if (!val || !IS_WORD(val)) return FALSE;
	ctx->state = CRYPT_PORT_NEEDS_INIT;
	switch (VAL_WORD_CANON(val)) {
	case SYM_ENCRYPT:
		ctx->operation = MBEDTLS_ENCRYPT;
		break;
	case SYM_DECRYPT:
		ctx->operation = MBEDTLS_DECRYPT;
		break;
	default:
		return FALSE;
	}
	return TRUE;
}

/***********************************************************************
**
*/	static void free_crypt_cipher_context(CRYPT_CTX *ctx)
/*
***********************************************************************/
{
	REBCNT type = ctx->cipher_type;
	if (ctx->cipher_ctx == NULL) return;
	ctx->state = CRYPT_PORT_CLOSED;
	if (ctx->ext) {
		Ext_Free(ctx);
		return;
	}
	switch (type) {
#ifdef MBEDTLS_CHACHAPOLY_C
	case SYM_CHACHA20_POLY1305:
		mbedtls_chachapoly_free((mbedtls_chachapoly_context *)ctx->cipher_ctx);
		break;
#endif
	}
	free(ctx->cipher_ctx);
	ctx->cipher_ctx = NULL;
}



/***********************************************************************
**
*/	static REBOOL init_crypt_algorithm(CRYPT_CTX *ctx, REBVAL *val)
/*
***********************************************************************/
{
	REBCNT type;

	if (!IS_WORD(val)) return FALSE;
	type = VAL_WORD_CANON(val);
	if (type != ctx->cipher_type) {
		free_crypt_cipher_context(ctx);
	}
	ctx->state = CRYPT_PORT_NEEDS_INIT;

	// A registered cipher is looked up first (it may replace a built-in one).
	if (Find_Cipher(type)) {
		ctx->ext = TRUE;
		ctx->cipher_type = type;
		ctx->cipher_block_size = Find_Cipher(type)->spec.block_size;
		return TRUE;
	}
	ctx->ext = FALSE;

	switch (type) {

#ifdef MBEDTLS_CHACHAPOLY_C
	case SYM_CHACHA20_POLY1305:
		if (ctx->cipher_ctx == NULL)
			ctx->cipher_ctx = malloc(sizeof(CHACHAPOLY_CTX));
		mbedtls_chachapoly_init((CHACHAPOLY_CTX *)ctx->cipher_ctx);
		ctx->cipher_block_size = 0;
		break;
#endif

	default:
		return FALSE;
	}
	ctx->cipher_type = type;
	return TRUE;
}


/***********************************************************************
**
*/	static REBOOL Crypt_Open(REBSER *port)
/*
***********************************************************************/
{
	REBVAL *spec;
	REBVAL *state;
	REBVAL *val;
	REBINT  err = 0;
	CRYPT_CTX *ctx;

	spec = BLK_SKIP(port, STD_PORT_SPEC);
	if (!IS_OBJECT(spec)) Trap1(RE_INVALID_SPEC, spec);

	state = BLK_SKIP(port, STD_PORT_STATE);
	MAKE_HANDLE(state, SYM_CRYPT);
	ctx = (CRYPT_CTX *)VAL_HANDLE_CONTEXT_DATA(state);
	
	if (NOT_VALID_CONTEXT_HANDLE(state, SYM_CRYPT)) {
		Trap0(RE_INVALID_HANDLE);
		return FALSE;
	}

	val = Obj_Value(spec, STD_PORT_SPEC_CRYPT_ALGORITHM);
	if (!init_crypt_algorithm(ctx, val)) { err = 1;  goto failed; }

	val = Obj_Value(spec, STD_PORT_SPEC_CRYPT_INIT_VECTOR);
	if (!init_crypt_iv(ctx, val)) { err = 1; goto failed; }
	SET_NONE(val); // as we have a copy, make it invisible from the spec

	val = Obj_Value(spec, STD_PORT_SPEC_CRYPT_KEY);
	if(!init_crypt_key(ctx, val)) { err = 1; goto failed; }
	SET_NONE(val); // as we have a copy, make it invisible from the spec

	val = Obj_Value(spec, STD_PORT_SPEC_CRYPT_DIRECTION);
	if (!init_crypt_direction(ctx, val)) { err = 1; goto failed; }

	ctx->buffer = Make_Binary(256);
	// buffer is extended when needed.
	// protected using KEEP, because it is not accesible from any real Rebol value!
	KEEP_SERIES(ctx->buffer, "crypt");

	ctx->state = CRYPT_PORT_NEEDS_INIT;

	return TRUE;

failed:
	if (IS_HANDLE(spec))
		Free_Hob(VAL_HANDLE_CTX(spec));
	if (err == 1) {
		Trap1(RE_INVALID_SPEC, spec);
	}
	Trap_Port(RE_CANNOT_OPEN, port, err);
}


/***********************************************************************
**
*/	static REBINT Crypt_Crypt(CRYPT_CTX *ctx, REBYTE *input, REBCNT len, REBCNT *olen)
/*
***********************************************************************/
{
	REBINT  err;
	REBSER *bin;
	REBCNT  blk;
	REBYTE *start = input;

	*olen = 0;

	bin = ctx->buffer;
	blk = ctx->cipher_block_size;

	// make sure, that input is not less than required block size
	// unhandled input data are stored later in the ctx->unprocessed_data
	if (blk > 0 && len < blk) return 0;

	// make space at tail if needed...
	Extend_Series(bin, len);

	switch (ctx->cipher_type) {

#ifdef MBEDTLS_CHACHAPOLY_C
	case SYM_CHACHA20_POLY1305:
		if (ctx->state == CRYPT_PORT_NO_DATA) {
			size_t i;
			size_t dynamic_iv_len = len < 8 ? len : 8;
			unsigned char *dst_iv;
			dst_iv = ctx->nonce;
			memset(dst_iv, 0, 12);
			memcpy(dst_iv, ctx->IV, 12);
			dst_iv += 12 - dynamic_iv_len;
			for (i = 0; i < dynamic_iv_len; i++)
				dst_iv[i] ^= input[i];

			// https://github.com/ARMmbed/mbedtls/issues/5474
			mbedtls_chachapoly_mode_t mode = ctx->operation == MBEDTLS_ENCRYPT ? MBEDTLS_CHACHAPOLY_ENCRYPT : MBEDTLS_CHACHAPOLY_DECRYPT;
			
			err = mbedtls_chachapoly_starts((CHACHAPOLY_CTX *)ctx->cipher_ctx, ctx->nonce, mode);
			if (err) return err;

			err = mbedtls_chachapoly_update_aad((mbedtls_chachapoly_context *)ctx->cipher_ctx, input, len);
			if (err) return err;
			*olen = len;
			ctx->state = CRYPT_PORT_READY;
			// exit, because aad is not part of the output
			return CRYPT_OK;
		}
		else {
			err = mbedtls_chachapoly_update((CHACHAPOLY_CTX *)ctx->cipher_ctx, len, input, BIN_TAIL(bin));
		}
		if (err) return err;
		SERIES_TAIL(bin) += len;
		ctx->state = CRYPT_PORT_HAS_DATA;
		input += len;
		break;
#endif
	}


	*olen = input - start;
	return CRYPT_OK;
}


/***********************************************************************
**
*/	static REBINT Crypt_Init(CRYPT_CTX *ctx)
/*
***********************************************************************/
{
	REBINT  ret = CRYPT_OK;

	CLEAR_SERIES(ctx->buffer);
	SERIES_TAIL(ctx->buffer) = 0;
	CLEAR(ctx->unprocessed_data, MBEDTLS_MAX_BLOCK_LENGTH);
	ctx->unprocessed_len = 0;
	ctx->state = CRYPT_PORT_NO_DATA;
	ctx->error = 0;

	if (!ctx->ext && !ctx->tag_set) ctx->tag_len = 0; // not a default from an AEAD used before
	if (ctx->ext) {
		ret = Ext_Init(ctx);
		if (ret) ctx->state = CRYPT_PORT_NEEDS_INIT; // no usable cipher state
		return ret;
	}

	switch (ctx->cipher_type) {

	#ifdef MBEDTLS_CHACHAPOLY_C
	case SYM_CHACHA20_POLY1305:
		ret = mbedtls_chachapoly_setkey((CHACHAPOLY_CTX *)ctx->cipher_ctx, ctx->key);
		break;
	#endif

	}
	return ret;
}

/***********************************************************************
**
*/	static REBINT Crypt_Update(CRYPT_CTX* ctx)
/*
***********************************************************************/
{
	REBSER* bin;
	REBCNT  len, ofs, blk;
	REBINT  ret = CRYPT_OK;

	if (ctx->ext) return Ext_Update(ctx);

	bin = ctx->buffer;

#ifdef MBEDTLS_CHACHAPOLY_C
	if (ctx->cipher_type == SYM_CHACHA20_POLY1305) {
		Extend_Series(bin, 16);
		ret = mbedtls_chachapoly_finish((mbedtls_chachapoly_context*)ctx->cipher_ctx, BIN_TAIL(bin));
		SERIES_TAIL(bin) += 16;
		ctx->state = CRYPT_PORT_FINISHED;
		return ret;
	}
#endif

	if (ctx->unprocessed_len > 0) {
		blk = ctx->cipher_block_size;
		Extend_Series(bin, blk);

		if (ctx->unprocessed_len > blk) abort();
		len = blk - ctx->unprocessed_len;
		// pad with zeros...
		CLEAR(ctx->unprocessed_data + ctx->unprocessed_len, len);

		ret = Crypt_Crypt(ctx, ctx->unprocessed_data, blk, &ofs);
		ctx->unprocessed_len = 0;
	}
	return ret;
}

/***********************************************************************
**
*/	static REBINT Crypt_Write(CRYPT_CTX *ctx, REBYTE *input, REBCNT len)
/*
***********************************************************************/
{
	REBINT ret = CRYPT_OK;
	REBCNT blk, olen;
	REBCNT unprocessed_free;

	if (ctx->state == CRYPT_PORT_NEEDS_INIT) {
		ret = Crypt_Init(ctx);
		if (ret) return ret;
	}

	if (ctx->ext) return Ext_Write(ctx, input, len);

	if (len == 0) return ret;

	blk = ctx->cipher_block_size;
	if (blk > MBEDTLS_MAX_BLOCK_LENGTH) return CRYPT_ERROR_BAD_BLOCK_SIZE;


	unprocessed_free = blk - ctx->unprocessed_len;
	if (len < unprocessed_free) {
		// input has not enough bytes to fill the block!
		COPY_MEM(ctx->unprocessed_data + ctx->unprocessed_len, input, len);
		ctx->unprocessed_len += len;
		if (ctx->unprocessed_len < blk)	return CRYPT_OK;
	}

	if (ctx->unprocessed_len > 0) {
		if (ctx->unprocessed_len > blk)
			return CRYPT_ERROR_BAD_UNPROCESSED_SIZE;
		// complete the block using the current input
		COPY_MEM(ctx->unprocessed_data + ctx->unprocessed_len, input, unprocessed_free);
		// complete the block
		ret = Crypt_Crypt(ctx, ctx->unprocessed_data, blk, &olen);
		input += unprocessed_free;
		len -= unprocessed_free;
		// make the processed block empty again
		ctx->unprocessed_len = 0;
	}
	// input data could be already consumed on the unprocessed buffer
	if (len == 0) {
		return ret;
	}
	// test if input have enough data to do the block crypt
	if (len >= blk) {
		// we have enough data to call crypt
		ret = Crypt_Crypt(ctx, input, len, &olen);
		if (ret) return ret;
		if (olen > len) return CRYPT_ERROR_BAD_PROCESSED_SIZE;
		input += olen;
		len -= olen;
	}
	// test if there are some unprocessed data
	if (len > 0) {
		if (len > MBEDTLS_MAX_BLOCK_LENGTH) return CRYPT_ERROR_BAD_UNPROCESSED_SIZE;
		COPY_MEM(ctx->unprocessed_data, input, len);
		ctx->unprocessed_len = len;
	}
	// done
	return ret;
}


/***********************************************************************
**
*/	static int Crypt_Actor(REBVAL *ds, REBVAL *port_value, REBCNT action)
/*
***********************************************************************/
{
	REBSER *port;
	REBVAL *state;
	REBVAL *arg1;
	REBVAL *arg2;
	REBSER *bin;
	REBSER *out;
	REBCNT  len;
	CRYPT_CTX *ctx = NULL;

	port = Validate_Port_Value(port_value);
	
	state = BLK_SKIP(port, STD_PORT_STATE);
	if (IS_HANDLE(state)) {
		if (VAL_HANDLE_TYPE(state) != SYM_CRYPT)
			Trap_Port(RE_INVALID_PORT, port, 0);
		ctx = (CRYPT_CTX *)VAL_HANDLE_CONTEXT_DATA(state);
	}

	if (action == A_OPEN) {
		if (ctx) {
			Trap_Port(RE_ALREADY_OPEN, port, 0);
		}
		if (!Crypt_Open(port)) {
			Trap_Port(RE_CANNOT_OPEN, port, 0);
		}
		return R_ARG1;
	}
	if (!ctx) {
		Trap_Port(RE_NOT_OPEN, port, 0);
		return R_NONE;
	}

	bin = ctx->buffer;

	switch (action) {
	case A_WRITE:
		arg1 = D_ARG(2);
		if (!IS_BINARY(arg1)) {
			Trap_Port(RE_FEATURE_NA, port, 0);
		}
		ctx->error = Crypt_Write(ctx, VAL_BIN_AT(arg1), VAL_LEN(arg1));
		if (ctx->ext && ctx->error) Ext_Raise(ctx);
		break;

	case A_TAKE:
		// `take` is same like `read`, but also calls `update` to process also
		//  yet not processed data from the unprocessed buffer
		ctx->error = Crypt_Update(ctx);
		if (ctx->ext && ctx->error) Ext_Raise(ctx);
	case A_READ:
		if (ctx->state == CRYPT_PORT_FINISHED) {
			// result of chacha20-poly1305 is in two steps...
			// TODO: make it in one as with the CCM mode?
			ctx->state = CRYPT_PORT_HAS_DATA;
		}
		if (ctx->state != CRYPT_PORT_HAS_DATA || ctx->error) {
			return R_NONE;
		}
		ctx->state = CRYPT_PORT_NO_DATA;

		len = BIN_LEN(bin);
		out = Make_Binary(len);
		if (len > 0) {
			COPY_MEM(BIN_DATA(out), BIN_DATA(bin), len);
		}
		SET_BINARY(D_RET, out);
		BIN_LEN(out) = len;
		BIN_LEN(bin) = 0;
		return R_RET;

	case A_UPDATE:
		ctx->error = Crypt_Update(ctx);
		if (ctx->ext && ctx->error) Ext_Raise(ctx);
		return R_ARG1;

	case A_CLOSE:
		if (ctx) {
			UNPROTECT_SERIES(ctx->buffer);
			Free_Hob(VAL_HANDLE_CTX(state));
			SET_NONE(state);
			ctx = NULL;
		}
		break;

	case A_OPENQ:
		return (ctx) ? R_TRUE : R_FALSE;

	case A_MODIFY:
		arg1 = D_ARG(2); // field
		arg2 = D_ARG(3); // value
		if (!IS_WORD(arg1)) break;
		switch (VAL_WORD_CANON(arg1)) {
		case SYM_ALGORITHM:
			if (!init_crypt_algorithm(ctx, arg2)) return R_FALSE;
			break;
		case SYM_DIRECTION:
			if (!init_crypt_direction(ctx, arg2)) return R_FALSE;
			break;
		case SYM_KEY:
			if (!init_crypt_key(ctx, arg2)) return R_FALSE;
			break;
		case SYM_IV:
		case SYM_INIT_VECTOR:
			if (!init_crypt_iv(ctx, arg2)) return R_FALSE;
			break;
		case SYM_TAG_LENGTH:
			if (!ctx) return R_FALSE;
			ctx->tag_len = VAL_UNT32(arg2);
			ctx->tag_set = TRUE;
			ctx->state = CRYPT_PORT_NEEDS_INIT;
			break;
		case SYM_AAD_LENGTH:
			if (!ctx) return R_FALSE;
			ctx->aad_len = VAL_UNT32(arg2);
			break;
		default:
			Trap1(RE_INVALID_ARG, arg1);
		}
		break;
	default:
		Trap1(RE_NO_PORT_ACTION, Get_Action_Word(action));
	}
	return R_ARG1;
}


/***********************************************************************
**
*/	void Init_Crypt_Scheme(void)
/*
***********************************************************************/
{
	Register_Scheme(SYM_CRYPT, 0, Crypt_Actor);
}

/* DEFINE_DEV would normally be in os/dev-crypt.c but I'm not using it so it is here */
DEFINE_DEV(Dev_Crypt, "Crypt", 1, NULL, RDC_MAX, 0);

#endif //INCLUDE_MBEDTLS