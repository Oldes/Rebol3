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
extern int mbedtls_ccm_compare_tags(const unsigned char *tag1, const unsigned char *tag2, size_t tag_len);


static REBINT Crypt_Init(CRYPT_CTX *ctx);

/***********************************************************************
**
**	Ciphers registered by extensions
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
x*/	static REBCIM *Find_Cipher(REBCNT sym)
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

	m = Find_Cipher(sym);
	if (m) {
		// The same extension again (loaded twice, its init run again) gives
		// the same spec; anything else is another cipher of the same name.
		if (m->spec.ctx_size != spec->ctx_size || m->spec.key_size   != spec->key_size
		 || m->spec.iv_min   != spec->iv_min   || m->spec.iv_max     != spec->iv_max
		 || m->spec.block_size != spec->block_size || m->spec.tag_size != spec->tag_size
		 || m->spec.flags    != spec->flags
		 || m->spec.init   != spec->init   || m->spec.aad  != spec->aad
		 || m->spec.update != spec->update || m->spec.finish != spec->finish
		 || m->spec.free   != spec->free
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
	REBCIM *c = Find_Cipher(ctx->cipher_type);
	if (!ctx->cipher_ctx) return;
	if (c && c->spec.free) c->spec.free(ctx->cipher_ctx);
	CLEAR(ctx->cipher_ctx, ctx->ext_ctx_size);
	free(ctx->cipher_ctx);
	ctx->cipher_ctx = NULL;
	ctx->ext_ctx_size = 0;
}


/***********************************************************************
**
x*/	static REBINT Ext_Init(CRYPT_CTX *ctx)
/*
**		Checks the parameters against the spec - wrong lengths are refused,
**		never padded - and starts a new message.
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
		if (ctx->tag_len == 0) ctx->tag_len = s->tag_size;
		if (ctx->tag_len > s->tag_size) return CRYPT_ERROR_BAD_TAG_LENGTH;
	}
	else {
		if (ctx->tag_len) return CRYPT_ERROR_BAD_TAG_LENGTH;
		if (ctx->aad_len) return CRYPT_ERROR_BAD_AAD;
	}

	Ext_Free(ctx); // a previous message
	ctx->cipher_ctx = calloc(1, s->ctx_size);
	if (!ctx->cipher_ctx) return CRYPT_ERROR_NO_MEMORY;
	ctx->ext_ctx_size = s->ctx_size;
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
	REBCIM *c = Find_Cipher(ctx->cipher_type);
	REBCIS *s;
	REBCNT  n, total, from_held;
	REBINT  ret;

	if (!c) return CRYPT_ERROR_CIPHER;
	s = &c->spec;
	if (ctx->ext_done) return CRYPT_ERROR_FINISHED;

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
x*/	static REBINT Ext_Update(CRYPT_CTX *ctx)
/*
**		Ends the message: the last (zero padded) block, then the tag -
**		appended when encrypting, compared when decrypting.
**
***********************************************************************/
{
	REBCIM *c = Find_Cipher(ctx->cipher_type);
	REBCIS *s;
	REBSER *bin = ctx->buffer;
	REBYTE  tag[CIPHER_MAX_TAG];
	REBYTE  diff = 0;
	REBCNT  n;
	REBINT  ret;

	if (!c) return CRYPT_ERROR_CIPHER;
	s = &c->spec;
	if (ctx->state == CRYPT_PORT_NEEDS_INIT) {
		ret = Crypt_Init(ctx);     // an empty message
		if (ret) return ret;
	}
	if (ctx->ext_done) return CRYPT_OK;
	ctx->ext_done = TRUE;          // also when failing below: a new message needs a new init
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


/***********************************************************************
**
*/	static mbedtls_cipher_id_t get_cipher_id(REBCNT sym)
/*
**  Note: requires exact word order defined in boot/words.reb file
**
***********************************************************************/
{
	if (sym >= SYM_AES_128_ECB && sym <= SYM_AES_256_GCM) {
		return MBEDTLS_CIPHER_ID_AES;
	}
	if (sym >= SYM_CAMELLIA_128_ECB && sym <= SYM_CAMELLIA_256_GCM) {
		return MBEDTLS_CIPHER_ID_CAMELLIA;
	}
	if (sym >= SYM_ARIA_128_ECB && sym <= SYM_ARIA_256_GCM) {
		return MBEDTLS_CIPHER_ID_ARIA;
	}
	if (sym >= SYM_CHACHA20 && sym <= SYM_CHACHA20_POLY1305) {
		return MBEDTLS_CIPHER_ID_CHACHA20;
	}
#ifdef MBEDTLS_DES_C
	if (sym == SYM_DES_ECB || sym == SYM_DES_CBC) {
		return MBEDTLS_CIPHER_ID_DES;
	}
	if (sym == SYM_DES3_ECB || sym == SYM_DES3_CBC) {
		return MBEDTLS_CIPHER_ID_3DES;
	}
#endif
	return MBEDTLS_CIPHER_ID_NULL;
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
	case SYM_AES_128_ECB:
	case SYM_AES_192_ECB:
	case SYM_AES_256_ECB:
	case SYM_AES_128_CBC:
	case SYM_AES_192_CBC:
	case SYM_AES_256_CBC:
		mbedtls_aes_free((mbedtls_aes_context *)ctx->cipher_ctx);
		break;


#ifdef MBEDTLS_CAMELLIA_C
	case SYM_CAMELLIA_128_ECB:
	case SYM_CAMELLIA_192_ECB:
	case SYM_CAMELLIA_256_ECB:
	case SYM_CAMELLIA_128_CBC:
	case SYM_CAMELLIA_192_CBC:
	case SYM_CAMELLIA_256_CBC:
		mbedtls_camellia_free((mbedtls_camellia_context *)ctx->cipher_ctx);
		break;
#endif


#ifdef MBEDTLS_ARIA_C
	case SYM_ARIA_128_ECB:
	case SYM_ARIA_192_ECB:
	case SYM_ARIA_256_ECB:
	case SYM_ARIA_128_CBC:
	case SYM_ARIA_192_CBC:
	case SYM_ARIA_256_CBC:
		mbedtls_aria_free((mbedtls_aria_context *)ctx->cipher_ctx);
		break;
#endif


#ifdef MBEDTLS_CHACHA20_C
	case SYM_CHACHA20:
		mbedtls_chacha20_free((mbedtls_chacha20_context *)ctx->cipher_ctx);
		break;
#endif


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

	case SYM_AES_128_ECB:
	case SYM_AES_192_ECB:
	case SYM_AES_256_ECB:
#ifdef MBEDTLS_CIPHER_MODE_CBC
	case SYM_AES_128_CBC:
	case SYM_AES_192_CBC:
	case SYM_AES_256_CBC:
#endif
		if (ctx->cipher_ctx == NULL)
			ctx->cipher_ctx = malloc(sizeof(mbedtls_aes_context));
		mbedtls_aes_init((mbedtls_aes_context*)ctx->cipher_ctx);
		switch (type) {
		case SYM_AES_128_ECB:
		case SYM_AES_128_CBC: ctx->key_bitlen = 128; break;
		case SYM_AES_192_ECB:
		case SYM_AES_192_CBC: ctx->key_bitlen = 192; break;
		case SYM_AES_256_ECB:
		case SYM_AES_256_CBC: ctx->key_bitlen = 256; break;
		}
		ctx->cipher_block_size = 16;
		break;

#ifdef MBEDTLS_CCM_C
	case SYM_AES_128_CCM:
	case SYM_AES_192_CCM:
	case SYM_AES_256_CCM:
#ifdef MBEDTLS_CAMELLIA_C
	case SYM_CAMELLIA_128_CCM:
	case SYM_CAMELLIA_192_CCM:
	case SYM_CAMELLIA_256_CCM:
#endif
#ifdef MBEDTLS_ARIA_C
	case SYM_ARIA_128_CCM:
	case SYM_ARIA_192_CCM:
	case SYM_ARIA_256_CCM:
#endif
		if (ctx->cipher_ctx == NULL)
			ctx->cipher_ctx = malloc(sizeof(mbedtls_ccm_context));
		ctx->cipher_mode = MBEDTLS_MODE_CCM;
		mbedtls_ccm_init((mbedtls_ccm_context*)ctx->cipher_ctx);
		switch (type) {
		case SYM_AES_128_CCM:
		case SYM_ARIA_128_CCM:
		case SYM_CAMELLIA_128_CCM: ctx->key_bitlen = 128; break;
		case SYM_AES_192_CCM:
		case SYM_ARIA_192_CCM:
		case SYM_CAMELLIA_192_CCM: ctx->key_bitlen = 192; break;
		case SYM_AES_256_CCM:
		case SYM_ARIA_256_CCM:
		case SYM_CAMELLIA_256_CCM: ctx->key_bitlen = 256; break;
		}
		ctx->cipher_block_size = 0;
		break;

#endif

#ifdef MBEDTLS_GCM_C
	case SYM_AES_128_GCM:
	case SYM_AES_192_GCM:
	case SYM_AES_256_GCM:
#ifdef MBEDTLS_CAMELLIA_C
	case SYM_CAMELLIA_128_GCM:
	case SYM_CAMELLIA_192_GCM:
	case SYM_CAMELLIA_256_GCM:
#endif
#ifdef MBEDTLS_ARIA_C
	case SYM_ARIA_128_GCM:
	case SYM_ARIA_192_GCM:
	case SYM_ARIA_256_GCM:
#endif
		if (ctx->cipher_ctx == NULL)
			ctx->cipher_ctx = malloc(sizeof(mbedtls_gcm_context));
		mbedtls_gcm_init((mbedtls_gcm_context *)ctx->cipher_ctx);
		ctx->cipher_mode = MBEDTLS_MODE_GCM;
		switch (type) {
		case SYM_AES_128_GCM:
		case SYM_ARIA_128_GCM:
		case SYM_CAMELLIA_128_GCM: ctx->key_bitlen = 128; break;
		case SYM_AES_192_GCM:
		case SYM_ARIA_192_GCM:
		case SYM_CAMELLIA_192_GCM: ctx->key_bitlen = 192; break;
		case SYM_AES_256_GCM:
		case SYM_ARIA_256_GCM:
		case SYM_CAMELLIA_256_GCM: ctx->key_bitlen = 256; break;
		}
		ctx->cipher_block_size = 0;
		break;
#endif

#ifdef MBEDTLS_CAMELLIA_C
	case SYM_CAMELLIA_128_ECB:
	case SYM_CAMELLIA_192_ECB:
	case SYM_CAMELLIA_256_ECB:
#ifdef MBEDTLS_CIPHER_MODE_CBC
	case SYM_CAMELLIA_128_CBC:
	case SYM_CAMELLIA_192_CBC:
	case SYM_CAMELLIA_256_CBC:
#endif
		if (ctx->cipher_ctx == NULL)
			ctx->cipher_ctx = malloc(sizeof(mbedtls_camellia_context));
		switch (type) {
		case SYM_CAMELLIA_128_ECB:
		case SYM_CAMELLIA_128_CBC: ctx->key_bitlen = 128; break;
		case SYM_CAMELLIA_192_ECB:
		case SYM_CAMELLIA_192_CBC: ctx->key_bitlen = 192; break;
		case SYM_CAMELLIA_256_ECB:
		case SYM_CAMELLIA_256_CBC: ctx->key_bitlen = 256; break;
		}
		ctx->cipher_block_size = 16;
		break;
#endif


#ifdef MBEDTLS_ARIA_C
	case SYM_ARIA_128_ECB:
	case SYM_ARIA_192_ECB:
	case SYM_ARIA_256_ECB:
#ifdef MBEDTLS_CIPHER_MODE_CBC
	case SYM_ARIA_128_CBC:
	case SYM_ARIA_192_CBC:
	case SYM_ARIA_256_CBC:
#endif
		if (ctx->cipher_ctx == NULL)
			ctx->cipher_ctx = malloc(sizeof(mbedtls_camellia_context));
		switch (type) {
		case SYM_ARIA_128_ECB:
		case SYM_ARIA_128_CBC: ctx->key_bitlen = 128; break;
		case SYM_ARIA_192_ECB:
		case SYM_ARIA_192_CBC: ctx->key_bitlen = 192; break;
		case SYM_ARIA_256_ECB:
		case SYM_ARIA_256_CBC: ctx->key_bitlen = 256; break;
		}
		ctx->cipher_block_size = 16;
		break;
#endif


#ifdef MBEDTLS_CHACHA20_C
	case SYM_CHACHA20:
		if (ctx->cipher_ctx == NULL)
			ctx->cipher_ctx = malloc(sizeof(mbedtls_chacha20_context));
		mbedtls_chacha20_init((mbedtls_chacha20_context *)ctx->cipher_ctx);
		ctx->cipher_block_size = 16U;
		break;
#endif


#ifdef MBEDTLS_CHACHAPOLY_C
	case SYM_CHACHA20_POLY1305:
		if (ctx->cipher_ctx == NULL)
			ctx->cipher_ctx = malloc(sizeof(CHACHAPOLY_CTX));
		mbedtls_chachapoly_init((CHACHAPOLY_CTX *)ctx->cipher_ctx);
		ctx->cipher_block_size = 0;
		break;
#endif

#ifdef MBEDTLS_DES_C
	case SYM_DES_ECB:
	case SYM_DES_CBC:
		if (ctx->cipher_ctx == NULL)
			ctx->cipher_ctx = malloc(sizeof(mbedtls_des_context));
		mbedtls_des_init((mbedtls_des_context *)ctx->cipher_ctx);
		ctx->cipher_block_size = 8;
		break;
	case SYM_DES3_ECB:
	case SYM_DES3_CBC:
		if (ctx->cipher_ctx == NULL)
			ctx->cipher_ctx = malloc(sizeof(mbedtls_des3_context));
		mbedtls_des3_init((mbedtls_des3_context *)ctx->cipher_ctx);
		ctx->cipher_block_size = 8;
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
	REBCNT  blk, ofs;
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

	case SYM_AES_128_ECB:
	case SYM_AES_192_ECB:
	case SYM_AES_256_ECB:
		for (ofs = 0; ofs <= len - blk; ofs += blk) {
			err = mbedtls_aes_crypt_ecb((mbedtls_aes_context *)ctx->cipher_ctx, ctx->operation, input, BIN_TAIL(bin));
			if (err) return err;
			SERIES_TAIL(bin) += blk;
			ctx->state = CRYPT_PORT_HAS_DATA;
			input += blk;
		}
		break;
#ifdef MBEDTLS_CIPHER_MODE_CBC
	case SYM_AES_128_CBC:
	case SYM_AES_192_CBC:
	case SYM_AES_256_CBC:
		blk = len - (len % 16);
		err = mbedtls_aes_crypt_cbc((mbedtls_aes_context *)ctx->cipher_ctx, ctx->operation, blk, ctx->IV, input, BIN_TAIL(bin));
		if (err) return err;
		SERIES_TAIL(bin) += blk;
		ctx->state = CRYPT_PORT_HAS_DATA;
		input += blk;
		break;
#endif

#ifdef MBEDTLS_CCM_C
	case SYM_AES_128_CCM:
	case SYM_AES_192_CCM:
	case SYM_AES_256_CCM:
#ifdef MBEDTLS_CAMELLIA_C
	case SYM_CAMELLIA_128_CCM:
	case SYM_CAMELLIA_192_CCM:
	case SYM_CAMELLIA_256_CCM:
#endif
#ifdef MBEDTLS_ARIA_C
	case SYM_ARIA_128_CCM:
	case SYM_ARIA_192_CCM:
	case SYM_ARIA_256_CCM:
#endif
	{
		size_t out_bytes = 0;
		REBLEN plaintext_len = len - ctx->aad_len;
		mbedtls_ccm_context* ccm = (mbedtls_ccm_context*)ctx->cipher_ctx;

		if (ctx->operation == MBEDTLS_DECRYPT) {
			plaintext_len -= ctx->tag_len;
		}

		if (plaintext_len < 0) return -0x0001;
		err = mbedtls_ccm_set_lengths(ccm, ctx->aad_len, plaintext_len, ctx->tag_len);
		if (err) return err;
		if (ctx->aad_len) {
			err = mbedtls_ccm_update_ad(ccm, input, ctx->aad_len);
			if (err) return err;
			input += ctx->aad_len;
			len   -= ctx->aad_len;
		}
		err = mbedtls_ccm_update(ccm, input, plaintext_len, BIN_TAIL(bin), len, &out_bytes);
		if (err) return err;
		SERIES_TAIL(bin) += (REBLEN)out_bytes;
		ctx->state = CRYPT_PORT_HAS_DATA;
		input += out_bytes;

		if (ctx->tag_len) {
			// compute tag
			Extend_Series(bin, ctx->tag_len);
			err = mbedtls_ccm_finish(ccm, BIN_TAIL(bin), ctx->tag_len);
			if (err) return err;
			if (ctx->operation == MBEDTLS_DECRYPT) {
				err = mbedtls_ccm_compare_tags(input, BIN_TAIL(bin), ctx->tag_len);
				if (err) return err;
				input += ctx->tag_len;
			}
			else {
				SERIES_TAIL(bin) += ctx->tag_len;
			}
		}
		else {
			err = mbedtls_ccm_finish(ccm, NULL, 0);
			if (err) return err;
		}
		ctx->state = CRYPT_PORT_HAS_DATA;
		
		break;
	}
#endif

#ifdef MBEDTLS_GCM_C
	case SYM_AES_128_GCM:
	case SYM_AES_192_GCM:
	case SYM_AES_256_GCM:
#ifdef MBEDTLS_CAMELLIA_C
	case SYM_CAMELLIA_128_GCM:
	case SYM_CAMELLIA_192_GCM:
	case SYM_CAMELLIA_256_GCM:
#endif
#ifdef MBEDTLS_ARIA_C
	case SYM_ARIA_128_GCM:
	case SYM_ARIA_192_GCM:
	case SYM_ARIA_256_GCM:
#endif
	{
		size_t out_bytes = 0;

		if (ctx->state == CRYPT_PORT_NO_DATA && ctx->aad_len) {
			if (len < ctx->aad_len) return 1;
			err = mbedtls_gcm_update_ad((mbedtls_gcm_context *)ctx->cipher_ctx, input, ctx->aad_len);
			if (err) return err;
			input += ctx->aad_len;
			len -= ctx->aad_len;
			if (len == 0) {
				ctx->state = CRYPT_PORT_HAS_DATA;
				break;
			}
		}
		err = mbedtls_gcm_update((mbedtls_gcm_context *)ctx->cipher_ctx, input, len, BIN_TAIL(bin), len, &out_bytes);
		if (err) return err;
		SERIES_TAIL(bin) += (REBLEN)out_bytes;
		ctx->state = CRYPT_PORT_HAS_DATA;
		input += out_bytes;
		break;
	}
#endif

#ifdef MBEDTLS_CAMELLIA_C
	case SYM_CAMELLIA_128_ECB:
	case SYM_CAMELLIA_192_ECB:
	case SYM_CAMELLIA_256_ECB:
		for (ofs = 0; ofs <= len - blk; ofs += blk) {
			err = mbedtls_camellia_crypt_ecb((mbedtls_camellia_context *)ctx->cipher_ctx, ctx->operation, input, BIN_TAIL(bin));
			if (err) return err;
			SERIES_TAIL(bin) += blk;
			ctx->state = CRYPT_PORT_HAS_DATA;
			input += blk;
		}
		break;
#ifdef MBEDTLS_CIPHER_MODE_CBC
	case SYM_CAMELLIA_128_CBC:
	case SYM_CAMELLIA_192_CBC:
	case SYM_CAMELLIA_256_CBC:
		blk = len - (len % blk);
		err = mbedtls_camellia_crypt_cbc((mbedtls_camellia_context *)ctx->cipher_ctx, ctx->operation, blk, ctx->nonce, input, BIN_TAIL(bin));
		if (err) return err;
		SERIES_TAIL(bin) += blk;
		ctx->state = CRYPT_PORT_HAS_DATA;
		input += blk;
		break;
#endif
#endif


#ifdef MBEDTLS_ARIA_C
	case SYM_ARIA_128_ECB:
	case SYM_ARIA_192_ECB:
	case SYM_ARIA_256_ECB:
		for (ofs = 0; ofs <= len - blk; ofs += blk) {
			err = mbedtls_aria_crypt_ecb((mbedtls_aria_context *)ctx->cipher_ctx, input, BIN_TAIL(bin));
			if (err) return err;
			SERIES_TAIL(bin) += blk;
			ctx->state = CRYPT_PORT_HAS_DATA;
			input += blk;
		}
		break;
#ifdef MBEDTLS_CIPHER_MODE_CBC
	case SYM_ARIA_128_CBC:
	case SYM_ARIA_192_CBC:
	case SYM_ARIA_256_CBC:
		blk = len - (len % blk);
		err = mbedtls_aria_crypt_cbc((mbedtls_aria_context *)ctx->cipher_ctx, ctx->operation, blk, ctx->nonce, input, BIN_TAIL(bin));
		if (err) return err;
		SERIES_TAIL(bin) += blk;
		ctx->state = CRYPT_PORT_HAS_DATA;
		input += blk;
		break;
#endif
#endif


#ifdef MBEDTLS_CHACHA20_C
	case SYM_CHACHA20:
		err = mbedtls_chacha20_update((mbedtls_chacha20_context *)ctx->cipher_ctx, len, input, BIN_TAIL(bin));
		if (err) return err;
		SERIES_TAIL(bin) += len;
		ctx->state = CRYPT_PORT_HAS_DATA;
		input += len;
		break;
#endif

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
#ifdef MBEDTLS_DES_C
	case SYM_DES_ECB:
		for (ofs = 0; ofs <= len - blk; ofs += blk) {
			err = mbedtls_des_crypt_ecb((mbedtls_des_context *)ctx->cipher_ctx, input, BIN_TAIL(bin));
			if (err) return err;
			SERIES_TAIL(bin) += blk;
			ctx->state = CRYPT_PORT_HAS_DATA;
			input += blk;
		}
		break;
	case SYM_DES3_ECB:
		for (ofs = 0; ofs <= len - blk; ofs += blk) {
			err = mbedtls_des3_crypt_ecb((mbedtls_des3_context *)ctx->cipher_ctx, input, BIN_TAIL(bin));
			if (err) return err;
			SERIES_TAIL(bin) += blk;
			ctx->state = CRYPT_PORT_HAS_DATA;
			input += blk;
		}
		break;
#ifdef MBEDTLS_CIPHER_MODE_CBC
	case SYM_DES_CBC:
		blk = len - (len % blk);
		err = mbedtls_des_crypt_cbc((mbedtls_des_context *)ctx->cipher_ctx, ctx->operation, blk, ctx->IV, input, BIN_TAIL(bin));
		if (err) return err;
		SERIES_TAIL(bin) += blk;
		ctx->state = CRYPT_PORT_HAS_DATA;
		input += blk;
		break;
	case SYM_DES3_CBC:
		blk = len - (len % blk);
		err = mbedtls_des3_crypt_cbc((mbedtls_des3_context *)ctx->cipher_ctx, ctx->operation, blk, ctx->IV, input, BIN_TAIL(bin));
		if (err) return err;
		SERIES_TAIL(bin) += blk;
		ctx->state = CRYPT_PORT_HAS_DATA;
		input += blk;
		break;
#endif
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

	if (ctx->ext) return Ext_Init(ctx);

	switch (ctx->cipher_type) {

	case SYM_AES_128_ECB:
	case SYM_AES_192_ECB:
	case SYM_AES_256_ECB:
	case SYM_AES_128_CBC:
	case SYM_AES_192_CBC:
	case SYM_AES_256_CBC:
		if (ctx->operation == MBEDTLS_ENCRYPT) {
			ret = mbedtls_aes_setkey_enc((mbedtls_aes_context *)ctx->cipher_ctx, ctx->key, ctx->key_bitlen);
		}
		else {
			ret = mbedtls_aes_setkey_dec((mbedtls_aes_context *)ctx->cipher_ctx, ctx->key, ctx->key_bitlen);
		}
		break;

	#ifdef MBEDTLS_CCM_C
	case SYM_AES_128_CCM:
	case SYM_AES_192_CCM:
	case SYM_AES_256_CCM:
	#ifdef MBEDTLS_CAMELLIA_C
	case SYM_CAMELLIA_128_CCM:
	case SYM_CAMELLIA_192_CCM:
	case SYM_CAMELLIA_256_CCM:
	#endif
	#ifdef MBEDTLS_ARIA_C
	case SYM_ARIA_128_CCM:
	case SYM_ARIA_192_CCM:
	case SYM_ARIA_256_CCM:
	#endif
	{
		mbedtls_ccm_context* ccm = (mbedtls_ccm_context*)ctx->cipher_ctx;
		ret = mbedtls_ccm_setkey(ccm, get_cipher_id(ctx->cipher_type), ctx->key, ctx->key_bitlen);
		if (ret) return ret;
		ctx->IV_len = MAX(7, MIN(13, ctx->IV_len));
		ret = mbedtls_ccm_starts(ccm, ctx->operation, ctx->IV, ctx->IV_len);
		if (!ctx->tag_len && !ctx->aad_len) {
			// if there was not defined size of tag and aad, than we must  use STAR variant,
			// which ignores them correctly
			ccm->private_mode = ctx->operation == MBEDTLS_ENCRYPT ? MBEDTLS_CCM_STAR_ENCRYPT : MBEDTLS_CCM_STAR_DECRYPT;
		}
		ctx->unprocessed_len = 0;
		break;
	}
	#endif

	#ifdef MBEDTLS_GCM_C
	case SYM_AES_128_GCM:
	case SYM_AES_192_GCM:
	case SYM_AES_256_GCM:
	#ifdef MBEDTLS_CAMELLIA_C
	case SYM_CAMELLIA_128_GCM:
	case SYM_CAMELLIA_192_GCM:
	case SYM_CAMELLIA_256_GCM:
	#endif
	#ifdef MBEDTLS_ARIA_C
	case SYM_ARIA_128_GCM:
	case SYM_ARIA_192_GCM:
	case SYM_ARIA_256_GCM:
	#endif
	{
		mbedtls_gcm_context *gcm = (mbedtls_gcm_context *)ctx->cipher_ctx;
		ret = mbedtls_gcm_setkey(gcm, get_cipher_id(ctx->cipher_type), ctx->key, ctx->key_bitlen);
		if (ret) return ret;
		ret = mbedtls_gcm_starts(gcm, ctx->operation, ctx->IV, ctx->IV_len);
		ctx->unprocessed_len = 0;
		break;
	}
	#endif

	#ifdef MBEDTLS_CAMELLIA_C
	case SYM_CAMELLIA_128_ECB:
	case SYM_CAMELLIA_192_ECB:
	case SYM_CAMELLIA_256_ECB:
	case SYM_CAMELLIA_128_CBC:
	case SYM_CAMELLIA_192_CBC:
	case SYM_CAMELLIA_256_CBC:
		mbedtls_camellia_init((mbedtls_camellia_context *)ctx->cipher_ctx);
		if (ctx->operation == MBEDTLS_ENCRYPT) {
			ret = mbedtls_camellia_setkey_enc((mbedtls_camellia_context *)ctx->cipher_ctx, ctx->key, ctx->key_bitlen);
		}
		else {
			ret = mbedtls_camellia_setkey_dec((mbedtls_camellia_context *)ctx->cipher_ctx, ctx->key, ctx->key_bitlen);
		}
		COPY_MEM(ctx->nonce, ctx->IV, MBEDTLS_MAX_IV_LENGTH);
		break;
	#endif

	#ifdef MBEDTLS_ARIA_C
	case SYM_ARIA_128_ECB:
	case SYM_ARIA_192_ECB:
	case SYM_ARIA_256_ECB:
	case SYM_ARIA_128_CBC:
	case SYM_ARIA_192_CBC:
	case SYM_ARIA_256_CBC:
		mbedtls_aria_init((mbedtls_aria_context *)ctx->cipher_ctx);
		if (ctx->operation == MBEDTLS_ENCRYPT) {
			ret = mbedtls_aria_setkey_enc((mbedtls_aria_context *)ctx->cipher_ctx, ctx->key, ctx->key_bitlen);
		}
		else {
			ret = mbedtls_aria_setkey_dec((mbedtls_aria_context *)ctx->cipher_ctx, ctx->key, ctx->key_bitlen);
		}
		COPY_MEM(ctx->nonce, ctx->IV, MBEDTLS_MAX_IV_LENGTH);
		break;
#endif

	#ifdef MBEDTLS_CHACHA20_C
	case SYM_CHACHA20:
		ret = mbedtls_chacha20_setkey((mbedtls_chacha20_context *)ctx->cipher_ctx, ctx->key);
		if (ret) return ret;
		REBCNT counter = MBEDTLS_GET_UINT32_BE(ctx->IV, 12);
		ret = mbedtls_chacha20_starts((mbedtls_chacha20_context *)ctx->cipher_ctx, ctx->IV, counter);
		break;
	#endif

#ifdef MBEDTLS_DES_C
	case SYM_DES_ECB:
	case SYM_DES_CBC:
		if (ctx->operation == MBEDTLS_ENCRYPT) {
			ret = mbedtls_des_setkey_enc((mbedtls_des_context *)ctx->cipher_ctx, ctx->key);
		}
		else {
			ret = mbedtls_des_setkey_dec((mbedtls_des_context *)ctx->cipher_ctx, ctx->key);
		}
		break;
	case SYM_DES3_ECB:
	case SYM_DES3_CBC:
		if (ctx->operation == MBEDTLS_ENCRYPT) {
			ret = mbedtls_des3_set3key_enc((mbedtls_des3_context *)ctx->cipher_ctx, ctx->key);
		}
		else {
			ret = mbedtls_des3_set3key_dec((mbedtls_des3_context *)ctx->cipher_ctx, ctx->key);
		}
		break;
#endif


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
	size_t  olen = 0;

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

#ifdef MBEDTLS_CCM_C
	if (ctx->cipher_mode == MBEDTLS_MODE_CCM) {
		// the tag is computed immediatelly, so no need to finish CCM
		return CRYPT_OK;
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
	if (ctx->tag_len) {
		#ifdef MBEDTLS_GCM_C
		if (ctx->cipher_mode == MBEDTLS_MODE_GCM) {
			// compute tag
			Extend_Series(bin, ctx->tag_len);
			ret = mbedtls_gcm_finish((mbedtls_gcm_context*)ctx->cipher_ctx, NULL, 0, &olen, BIN_TAIL(bin), ctx->tag_len);
			if (ret) return ret;
			SERIES_TAIL(bin) += ctx->tag_len; // don't use olen, because it is not set!!!
			ctx->state = CRYPT_PORT_FINISHED;
		}
		#endif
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

	if (len == 0) {
		// it is valid to encrypt empty message
		if (ctx->cipher_mode == MBEDTLS_MODE_GCM) {
			ret = Crypt_Crypt(ctx, input, 0, &olen);
		}
		return ret;
	}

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