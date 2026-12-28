//
// Project: Rebol/XTest extension
// SPDX-License-Identifier: Apache-2.0
// ===========================================================================
// Command implementations for the extension interface test module.
//
// One function per command; the enum, the declarations, the dispatch table
// and the `_init` handler are all generated from xtest.reb.
//

#include "gen-xtest.h"
#include "xtest.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stddef.h>   // offsetof

#define ARG_Is_XTest(n)  FRM_IS_HANDLE(n, Handle_XTest)
#define XDEV_REQ(n) RL_PORT_STATE(RXA_PORT(frm, n), (REBCNT)Xtest_Dev_Id)

static const REBYTE* ERR_INVALID_HANDLE = (const REBYTE*)"Invalid XTest handle!";
static const REBYTE* ERR_NO_HANDLE      = (const REBYTE*)"Failed to create the XTest handle!";
static const REBYTE* ERR_BAD_STRUCT     = (const REBYTE*)"Unusable struct argument!";
static const REBYTE* ERR_RAW_STRUCT     = (const REBYTE*)"Struct does not allow raw modification!";
static const REBYTE* ERR_NO_FIELD       = (const REBYTE*)"No such field in the struct!";
static const REBYTE* ERR_NOT_ARRAY      = (const REBYTE*)"The field is not an array!";
static const REBYTE* ERR_NOT_INT_ARRAY  = (const REBYTE*)"The field is not an array of integers!";
static const REBYTE* ERR_NO_PORT_STATE  = (const REBYTE*)"Not a usable port!";
static const REBYTE* ERR_DEVICE_FAIL    = (const REBYTE*)"Device command failed!";


//== callbacks ================================================================

REBCNT Test_Sync_Callback(REBSER *obj, REBCNT word, RXIARG *result) {
	RXICBI cbi;
	RXIARG args[4];
	REBCNT n;

	// These can live on the stack, because the call is synchronous.
	CLEAR(&cbi, sizeof(cbi));
	CLEAR(&args[0], sizeof(args));
	cbi.obj  = obj;
	cbi.word = word;
	cbi.args = args;

	// Pass a single integer arg to the callback function:
	RXI_COUNT(args) = 1;
	RXI_TYPE(args, 1) = RXT_INTEGER;
	args[1].int64 = 123;

	n = RL_CALLBACK(&cbi);

	*result = cbi.result;
	return n;
}

REBCNT Test_Async_Callback(REBSER *obj, REBCNT word) {
	RXICBI *cbi;
	RXIARG *args;
	REBCNT n;

	// These cannot live on the stack - they are used later, when the
	// callback event is finally processed.
	cbi  = MAKE_CLEAR_MEM(sizeof(RXICBI));
	args = MAKE_CLEAR_MEM(sizeof(RXIARG) * 4);
	// Freed in do_callback (f-extension.c) when RXC_ALLOC is set.

	if (!cbi || !args) return 0;
	cbi->obj  = obj;
	cbi->word = word;
	cbi->args = args;
	SET_FLAG(cbi->flags, RXC_ASYNC);
	SET_FLAG(cbi->flags, RXC_ALLOC);

	RXI_COUNT(args) = 1;
	RXI_TYPE(args, 1) = RXT_INTEGER;
	args[1].int64 = 1234;

	n = RL_CALLBACK(cbi); // result is in the cbi struct, if wanted
	return n;
}

COMMAND cmd_xtest_callx(RXIFRM *frm, void *ctx) {
	RXIARG result;
	REBCNT n = Test_Sync_Callback(RXA_OBJECT(frm, 1), RXA_WORD(frm, 2), &result);
	RXA_INT64(frm, 1) = n ? 0 : GET_EXT_ERROR(&result);
	RXA_TYPE(frm, 1)  = RXT_INTEGER;
	return RXR_VALUE;
}

COMMAND cmd_xtest_callav(RXIFRM *frm, void *ctx) {
	RXICBI *cbi  = MAKE_CLEAR_MEM(sizeof(RXICBI));
	RXIARG *args = MAKE_CLEAR_MEM(sizeof(RXIARG) * 2);

	if (!cbi || !args) {
		if (cbi)  FREE_MEM(cbi);
		if (args) FREE_MEM(args);
		return RXR_FALSE;
	}
	cbi->obj  = RXA_OBJECT(frm, 1);
	cbi->word = RXA_WORD(frm, 2);
	cbi->args = args;
	SET_FLAG(cbi->flags, RXC_ASYNC);
	SET_FLAG(cbi->flags, RXC_ALLOC);   // freed by do_callback
	args[1] = RXA_ARG(frm, 3);
	RXI_COUNT(args)   = 1;
	RXI_TYPE(args, 1) = RXA_TYPE(frm, 3);

	if (RL_CALLBACK(cbi)) return RXR_TRUE;
	FREE_MEM(args);
	FREE_MEM(cbi);
	return RXR_FALSE;
}

// Not allocated, so do_callback marks it RXC_DONE instead of freeing it -
// which makes "the cbi was finished" observable from a test.
static RXICBI Xtest_Cb;
static RXIARG Xtest_Cb_Args[2];

COMMAND cmd_xtest_callst(RXIFRM *frm, void *ctx) {
	CLEARS(&Xtest_Cb);
	CLEAR(Xtest_Cb_Args, sizeof(Xtest_Cb_Args));
	Xtest_Cb.obj  = RXA_OBJECT(frm, 1);
	Xtest_Cb.word = RXA_WORD(frm, 2);
	Xtest_Cb.args = Xtest_Cb_Args;
	RXI_COUNT(Xtest_Cb_Args)   = 1;
	RXI_TYPE(Xtest_Cb_Args, 1) = RXT_INTEGER;
	Xtest_Cb_Args[1].int64 = 7;
	SET_FLAG(Xtest_Cb.flags, RXC_ASYNC);
	return RL_CALLBACK(&Xtest_Cb) ? RXR_TRUE : RXR_FALSE;
}

COMMAND cmd_xtest_callstq(RXIFRM *frm, void *ctx) {
	return GET_FLAG(Xtest_Cb.flags, RXC_DONE) ? RXR_TRUE : RXR_FALSE;
}


//== argument passing =========================================================

COMMAND cmd_xtest_xarg0(RXIFRM *frm, void *ctx) {
	RXA_INT64(frm, 1) = 0;
	RXA_TYPE(frm, 1) = RXT_INTEGER;
	return RXR_VALUE;
}

COMMAND cmd_xtest_xarg1(RXIFRM *frm, void *ctx) {
	// returns its argument unchanged
	return RXR_VALUE;
}

COMMAND cmd_xtest_xarg2(RXIFRM *frm, void *ctx) {
	RXA_ARG(frm, 1)  = RXA_ARG(frm, 2);
	RXA_TYPE(frm, 1) = RXA_TYPE(frm, 2);
	return RXR_VALUE;
}

COMMAND cmd_xtest_echo(RXIFRM *frm, void *ctx) {
	return RXR_VALUE;
}

COMMAND cmd_xtest_xtup(RXIFRM *frm, void *ctx) {
	RXA_TUPLE_LEN(frm, 1) = (REBYTE)RXA_INT64(frm, 2);
	return RXR_VALUE;
}

COMMAND cmd_xtest_xsym(RXIFRM *frm, void *ctx) {
	if (RXA_TYPE(frm, 2) == RXT_INTEGER) RXA_WORD(frm, 1) = (i32)RXA_INT64(frm, 2);
	return RXR_VALUE;
}

COMMAND cmd_xtest_xget(RXIFRM *frm, void *ctx) {
	RXIARG v;
	int t = RL_GET_VALUE(RXA_SERIES(frm, 1), RXA_INDEX(frm, 1) + (u32)RXA_INT64(frm, 2), &v);
	RXA_INT64(frm, 1) = t;
	RXA_TYPE(frm, 1)  = RXT_INTEGER;
	return RXR_VALUE;
}

COMMAND cmd_xtest_xwide(RXIFRM *frm, void *ctx) {
	void *p = NULL;
	int len = RL_GET_STRING(RXA_SERIES(frm, 1), RXA_INDEX(frm, 1), &p, RXA_REF(frm, 2));
	i64 first = 0;

	if (len > 0) first = ((REBUNI*)p)[0];
	else if (len < 0) first = ((REBYTE*)p)[0];
	RXA_INT64(frm, 1) = len;    RXA_TYPE(frm, 1) = RXT_INTEGER;
	RXA_INT64(frm, 2) = first;  RXA_TYPE(frm, 2) = RXT_INTEGER;
	RXA_COUNT(frm) = 2;
	return RXR_BLOCK;
}

COMMAND cmd_xtest_xgetc(RXIFRM *frm, void *ctx) {
	u32 next = 0;
	REBU32 c = RL_GET_CHAR(RXA_SERIES(frm, 1), RXA_INDEX(frm, 1) + (u32)RXA_INT64(frm, 2), &next);

	if (c == (REBU32)-1) return RXR_NONE;
	RXA_CHAR(frm, 1)  = c;     RXA_TYPE(frm, 1) = RXT_CHAR;
	RXA_INT64(frm, 2) = next;  RXA_TYPE(frm, 2) = RXT_INTEGER;
	RXA_COUNT(frm) = 2;
	return RXR_BLOCK;
}

COMMAND cmd_xtest_xsetc(RXIFRM *frm, void *ctx) {
	u32 r = RL_SET_CHAR(RXA_SERIES(frm, 1), RXA_INDEX(frm, 1) + (u32)RXA_INT64(frm, 2), (u32)RXA_CHAR(frm, 3));

	if (r == (u32)-1) return RXR_NONE;
	RXA_INT64(frm, 1) = r;
	RXA_TYPE(frm, 1)  = RXT_INTEGER;
	return RXR_VALUE;
}

//== invalid return types =====================================================

// Hands back whatever type code it is given, as a careless extension would:
// 0 is RXT_END (a forgotten RXA_TYPE), unused slots map to no Rebol type,
// and codes past RXT_MAX are outside the tables altogether.
COMMAND cmd_xtest_xbad(RXIFRM *frm, void *ctx) {
	REBCNT code = (REBCNT)RXA_INT64(frm, 1);
	RXA_TYPE(frm, 1) = (REBYTE)code;
	return RXR_VALUE;
}
// What the generated dispatcher returns for an index past CMD_XTEST_MAX.
COMMAND cmd_xtest_xnocmd(RXIFRM *frm, void *ctx) {
	return RXR_NO_COMMAND;
}


//== words and objects ========================================================

COMMAND cmd_xtest_xword0(RXIFRM *frm, void *ctx) {
	RXA_WORD(frm, 1) = AS_WORD("system");
	RXA_TYPE(frm, 1) = RXT_WORD;
	return RXR_VALUE;
}

COMMAND cmd_xtest_xword1(RXIFRM *frm, void *ctx) {
	REBYTE *str = NULL;
	RL_GET_STRING(RXA_SERIES(frm, 1), 0, (void*)(&str), FALSE);
	RXA_WORD(frm, 1) = RL_MAP_WORD(str);
	RXA_TYPE(frm, 1) = RXT_WORD;
	return RXR_VALUE;
}

COMMAND cmd_xtest_xobj1(RXIFRM *frm, void *ctx) {
	RXA_TYPE(frm, 1) = RL_GET_FIELD(RXA_OBJECT(frm, 1), RXA_WORD(frm, 2), &RXA_ARG(frm, 1));
	return RXR_VALUE;
}

COMMAND cmd_xtest_xobj2(RXIFRM *frm, void *ctx) {
	REBSER *obj   = RXA_OBJECT(frm, 1);
	REBCNT *words = RL_WORDS_OF_OBJECT(obj);
	REBCNT type, index;
	RXIARG val;

	// one less, because the first value is the length!
	printf("Object has %u fields:\n", words[0] - 1);
	for (size_t i = 1; words[i] != 0; i++) {
		REBYTE *name = RL_WORD_STRING(words[i]);
		index = RL_FIND_WORD(words, words[i]);
		type  = RL_GET_FIELD(obj, words[i], &val);
		printf(" field %u\ttype: %u\tname: %s\n", index, type, name);
		free(name); // release the name when not needed anymore!
	}
	free(words);

	RXA_TYPE(frm, 1) = RXT_UNSET;
	return RXR_VALUE;
}


//== callbacks ================================================================

COMMAND cmd_xtest_calls(RXIFRM *frm, void *ctx) {
	RXA_TYPE(frm, 1) = Test_Sync_Callback(RXA_OBJECT(frm, 1), RXA_WORD(frm, 2), &RXA_ARG(frm, 1));
	return RXR_VALUE;
}

COMMAND cmd_xtest_calla(RXIFRM *frm, void *ctx) {
	RXA_LOGIC(frm, 1) = Test_Async_Callback(RXA_OBJECT(frm, 1), RXA_WORD(frm, 2));
	RXA_TYPE(frm, 1) = RXT_LOGIC;
	return RXR_VALUE;
}


//== images ===================================================================

COMMAND cmd_xtest_img0(RXIFRM *frm, void *ctx) {
	RXA_TYPE(frm, 1) = RXT_IMAGE;
	RXA_IMAGE(frm, 1) = RL_MAKE_IMAGE(2, 3);
	RXA_IMAGE_WIDTH(frm, 1) = 2;
	RXA_IMAGE_HEIGHT(frm, 1) = 3;
	return RXR_VALUE;
}


//== command context ==========================================================

COMMAND cmd_xtest_cec0(RXIFRM *frm, void *ctx) {
	REBCEC cec;
	cec.envr  = 0;
	cec.block = RXA_SERIES(frm, 1);
	cec.index = 0;
	RL_DO_COMMANDS(RXA_SERIES(frm, 1), 0, &cec);
	return RXR_UNSET;
}

COMMAND cmd_xtest_cec1(RXIFRM *frm, void *ctx) {
	REBCEC *cec = (REBCEC*)ctx;
	RXA_INT64(frm, 1) = cec ? (i64)cec->index : -1;
	RXA_TYPE(frm, 1) = RXT_INTEGER;
	return RXR_VALUE;
}


//== plain handles ============================================================

COMMAND cmd_xtest_hndl1(RXIFRM *frm, void *ctx) {
	RXA_HANDLE(frm, 1) = (void*)(intptr_t)42;
	RXA_HANDLE_TYPE(frm, 1) = AS_WORD("xtest_plain");
	RXA_TYPE(frm, 1) = RXT_HANDLE;
	return RXR_VALUE;
}

COMMAND cmd_xtest_hndl2(RXIFRM *frm, void *ctx) {
	i64 i = (i64)(intptr_t)RXA_HANDLE(frm, 1);
	RXA_INT64(frm, 1) = i;
	RXA_TYPE(frm, 1) = RXT_INTEGER;
	return RXR_VALUE;
}


//== vectors ==================================================================

COMMAND cmd_xtest_vec0(RXIFRM *frm, void *ctx) {
	REBSER *vec  = RXA_VECTOR_SERIES(frm, 1);
	REBCNT  info = RXA_VECTOR_INFO(frm, 1);
	REBCNT  bits = RXI_VECTOR_BITS(info);
	REBCNT  tail = (REBCNT)RL_SERIES(vec, RXI_SER_TAIL);

	RXA_TYPE(frm, 1) = RXT_INTEGER;
	RXA_INT64(frm, 1) = (bits / 8) * tail;
	return RXR_VALUE;
}

COMMAND cmd_xtest_vec1(RXIFRM *frm, void *ctx) {
	RXIARG vec;
	REBCNT type = RL_GET_FIELD(RXA_OBJECT(frm, 1), AS_WORD("v"), &vec);

	if (type != RXT_VECTOR) return RXR_FALSE;
	{
		REBSER *vecs = vec.vector.series;
		REBCNT  info = vec.vector.info;
		REBCNT  tail = (REBCNT)RL_SERIES(vecs, RXI_SER_TAIL);
		REBCNT  rows = RXI_VECTOR_ROWS(info);
		REBCNT  cols = RXI_VECTOR_COLS(tail, info);

		// The whole point of this test is that the packed info survives
		// the crossing, so report it instead of peeking at raw bytes
		// through a hardcoded element width.
		printf("vector: %u-bit %s%s  shape: %ux%u\n",
			RXI_VECTOR_BITS(info),
			RXI_VECTOR_SIGNED(info) ? "signed" : "unsigned",
			RXI_VECTOR_FLOAT(info)  ? " float" : "",
			cols, rows);

		RXA_TYPE(frm, 1) = RXT_INTEGER;
		RXA_INT64(frm, 1) = (i64)(rows * cols);
	}
	return RXR_VALUE;
}

// Relabels a vector's element type, as a careless extension might: same
// width is a legal reinterpretation, anything else must be refused.
COMMAND cmd_xtest_xvec(RXIFRM *frm, void *ctx) {
	REBCNT info = RXA_VECTOR_INFO(frm, 1);
	RXA_VECTOR_INFO(frm, 1) = (info & ~0xFFu) | ((REBCNT)RXA_INT64(frm, 2) & 0xFFu);
	return RXR_VALUE;
}

COMMAND cmd_xtest_xvsi(RXIFRM *frm, void *ctx) {
	RXISTRU info;
	if (!RXA_VECTOR_STRUCT_INFO(frm, 1, (REBCNT)RXA_INT64(frm, 2), &info))
		return RXR_NONE;
	if (RXI_STRUCT_WRITABLE(&info)) info.data[0] = 42;
	RXA_INT64(frm, 1) = info.size;
	RXA_TYPE(frm, 1)  = RXT_INTEGER;
	return RXR_VALUE;
}

COMMAND cmd_xtest_xmkvs(RXIFRM *frm, void *ctx) {
	REBCNT id = RXA_STRUCT_ID(frm, 1);
	if (!RL_MAKE_STRUCT_VECTOR(&RXA_ARG(frm, 1), id,
			(REBINT)RXA_INT64(frm, 2), (REBINT)RXA_INT64(frm, 3)))
		return RXR_NONE;
	RXA_TYPE(frm, 1) = RXT_VECTOR;
	return RXR_VALUE;
}

// The shape of a vector as an extension sees it - must equal `v/shape`.
COMMAND cmd_xtest_xvshape(RXIFRM *frm, void *ctx) {
	RXIARG *v   = &RXA_ARG(frm, 1);
	REBCNT tail = (REBCNT)RL_SERIES(RXA_VECTOR_SERIES(frm, 1), RXI_SER_TAIL);
	REBCNT rows = RXI_VECTOR_VIEW_ROWS(v, tail);
	REBCNT cols = RXI_VECTOR_VIEW_COLS(v, tail);
	RXA_PAIR(frm, 1).x = (float)cols;
	RXA_PAIR(frm, 1).y = (float)rows;
	RXA_TYPE(frm, 1) = RXT_PAIR;
	return RXR_VALUE;
}


//== blocks ===================================================================

COMMAND cmd_xtest_blk1(RXIFRM *frm, void *ctx) {
	REBSER *blk = RXA_SERIES(frm, 1);
	REBCNT n, type;
	RXIARG val;

	printf("\nBlock with %u values:\n", (REBLEN)RL_SERIES(blk, RXI_SER_TAIL));
	for (n = 0; (type = RL_GET_VALUE(blk, n, &val)); n++) {
		if (type == RXT_END) break;
		printf("\t%i -> %i\n", n, type);
	}
	RL_MAP_WORDS(RXA_SERIES(frm, 1));
	return RXR_UNSET;
}


//== context handles ==========================================================

COMMAND cmd_xtest_hob1(RXIFRM *frm, void *ctx) {
	REBHOB *hob = RL_MAKE_HANDLE_CONTEXT(Handle_XTest);
	REBSER *bin = RXA_SERIES(frm, 1);
	XTEST  *data;

	if (hob == NULL) RETURN_ERROR(ERR_NO_HANDLE);
	data = (XTEST*)HOB_DATA(hob);

	if (SERIES_REST(bin) < 1) {
		RL_EXPAND_SERIES(bin, SERIES_TAIL(bin), 1);
	}

	if (RXA_REF(frm, 2)) {
		hob->series = RL_MAKE_BLOCK(2);
		data->flags = 1;
		RL_SET_VALUE(hob->series, 0, RXA_ARG(frm, 1), RXT_BINARY);
		RL_SET_VALUE(hob->series, 1, RXA_ARG(frm, 3), RXT_HANDLE);
	} else {
		hob->series = bin;
		data->flags = 0;
	}

	//printf("data=> id: %u flags: %i\n", data->id, data->flags);
	data->id = 1;
	//printf("data=> id: %u flags: %i\n", data->id, data->flags);

	RXA_HANDLE(frm, 1) = hob;
	RXA_HANDLE_TYPE(frm, 1) = hob->sym;
	RXA_HANDLE_FLAGS(frm, 1) = hob->flags;
	RXA_TYPE(frm, 1) = RXT_HANDLE;
	return RXR_VALUE;
}

COMMAND cmd_xtest_hob2(RXIFRM *frm, void *ctx) {
	REBHOB *hob = RXA_HANDLE(frm, 1);

	if (!ARG_Is_XTest(1)) RETURN_ERROR(ERR_INVALID_HANDLE);
	{
		XTEST *data = (XTEST*)HOB_DATA(hob);
		REBSER *bin;
		REBCNT type;

		if (data->flags == 1) {
			type = RL_GET_VALUE(hob->series, 0, &RXA_ARG(frm, 2));
			if (type != RXT_BINARY) return RXR_FALSE;
			bin = RXA_SERIES(frm, 2);
		} else {
			bin = hob->series;
		}

		SERIES_DATA(bin)[0] = SERIES_DATA(bin)[0] + 1;
		printf("data=> id: %u flags: %i b: %i\n", data->id, data->flags, (u8)SERIES_DATA(bin)[0]);
		RXA_INT64(frm, 1) = SERIES_DATA(bin)[0];
		RXA_TYPE(frm, 1) = RXT_INTEGER;
	}
	return RXR_VALUE;
}

COMMAND cmd_xtest_xhnd(RXIFRM *frm, void *ctx) {
	if (RXA_REF(frm, 2)) RXA_HANDLE_TYPE(frm, 1) = RXA_WORD(frm, 3);
	return RXR_VALUE;
}

// Keeps a raw handle across calls, as an extension caching a pointer would -
// once Rebol drops the handle, the cached copy is stale.
static RXIARG Xtest_Kept;

COMMAND cmd_xtest_xkeep(RXIFRM *frm, void *ctx) {
	if (RXA_TYPE(frm, 1) == RXT_HANDLE) {
		Xtest_Kept = RXA_ARG(frm, 1);
		return RXR_UNSET;
	}
	RXA_ARG(frm, 1)  = Xtest_Kept;
	RXA_TYPE(frm, 1) = RXT_HANDLE;
	return RXR_VALUE;
}


//== strings and paths ========================================================

COMMAND cmd_xtest_str0(RXIFRM *frm, void *ctx) {
	REBSER *str = RL_MAKE_STRING(32, FALSE); // 32 bytes, latin1 (must be large enough!)
	REBYTE ver[8];

	RL_VERSION(ver);
	snprintf(s_cast(SERIES_DATA(str)), SERIES_REST(str), "Version: %i.%i.%i", ver[1], ver[2], ver[3]);
	SERIES_TAIL(str) = LEN_BYTES(SERIES_DATA(str));

	RXA_SERIES(frm, 1) = str;
	RXA_TYPE(frm, 1) = RXT_STRING;
	RXA_INDEX(frm, 1) = 0;
	return RXR_VALUE;
}

COMMAND cmd_xtest_path(RXIFRM *frm, void *ctx) {
	// The input series is now always encoded as UTF8.
	REBSER *ser = RL_TO_LOCAL_PATH(&RXA_ARG(frm, 1), RXA_REF(frm, 2), 1);
	RXA_SERIES(frm, 1) = ser;
	RXA_TYPE(frm, 1) = RXT_STRING;
	RXA_INDEX(frm, 1) = 0;
	return RXR_VALUE;
}

COMMAND cmd_xtest_xform(RXIFRM *frm, void *ctx) {
	REBCNT  flags = 0;
	REBCNT  limit = RXA_REF(frm, 3) ? (REBCNT)RXA_INT64(frm, 4) : 0;
	REBSER *dst;

	if (RXA_REF(frm, 2)) flags |= RXF_MOLD;
	if (RXA_REF(frm, 5)) {
		dst = RXA_SERIES(frm, 6);
		flags |= RXF_APPEND;
	}
	else dst = RL_MAKE_STRING(64, FALSE);

	if (RL_FORM_VALUE(dst, RXA_ARG(frm, 1), RXA_TYPE(frm, 1), limit, flags) < 0)
		return RXR_NONE;

	RXA_SERIES(frm, 1) = dst;
	RXA_INDEX(frm, 1)  = 0;
	RXA_TYPE(frm, 1)   = RXT_STRING;
	return RXR_VALUE;
}

//== structs ==================================================================

COMMAND cmd_xtest_stru(RXIFRM *frm, void *ctx) {
	RXISTRU stru;
	REBSTF *field;
	REBYTE *word;

	// One lookup gives the bytes of THIS struct, its real size and its flags.
	// It also rejects a view which does not fit into the data series.
	if (!RXA_STRUCT_INFO(frm, 1, &stru)) RETURN_ERROR(ERR_BAD_STRUCT);

	printf("struct id: %u size: %u fields: %u flags: %u offset: %u\n",
		stru.id, stru.size, stru.count, stru.flags,
		RXA_STRUCT_OFFSET(frm, 1));

	field = RXI_STRUCT_FIELDS(&stru);
	for (REBCNT i = 0; i < stru.count; ++i, ++field) {
		word = RL_WORD_STRING(field->sym); // allocates a new string!
		printf(" field name: %s\n", word);
		printf("       type: %i size: %u offset: %u dim: %u total: %u\n",
			field->type, field->size, field->offset,
			field->dimension, field->size * field->dimension);
		free(word); // release the string
	}

	// Inspection is always safe, so /read stops here.
	if (RXA_REF(frm, 2)) return RXR_VALUE;

	// Writing raw bytes is not: MARK data holds real REBVALs which the GC
	// walks, and PROTECTED forbids raw modification. Refuse loudly rather
	// than corrupt the data - this is the guard every extension touching
	// struct bytes must make.
	if (!RXI_STRUCT_WRITABLE(&stru)) RETURN_ERROR(ERR_RAW_STRUCT);

	if (stru.size > 0) stru.data[0] = stru.data[0] + 1;

	return RXR_VALUE;
}

COMMAND cmd_xtest_stru0(RXIFRM *frm, void *ctx) {
	RXISTRU stru;
	// Read the id BEFORE overwriting the argument slot with the new struct.
	REBCNT id = RXA_STRUCT_ID(frm, 1);

	if (!RL_MAKE_STRUCT(&RXA_ARG(frm, 1), id, &stru, sizeof(stru)))
		RETURN_ERROR(ERR_BAD_STRUCT);

	printf("new struct id: %u size: %u fields: %u flags: %u\n",
		stru.id, stru.size, stru.count, stru.flags);

	// Nothing to initialize: the data are zeroed, which is also what makes
	// a struct with `rebval!` fields safe to hand back to the GC.
	RXA_TYPE(frm, 1) = RXT_STRUCT;
	return RXR_VALUE;
}

// Sum the elements of an integer array field, addressed the way an
// extension must: base + field->offset + n * field->size. The data are
// packed, so an element may be misaligned and has to be copied out - never
// read through a typed pointer (undefined behavior).
#define SUM_ELEMENT(type) { type v; COPY_MEM(&v, el, sizeof(v)); sum += (i64)v; break; }

COMMAND cmd_xtest_strua(RXIFRM *frm, void *ctx) {
	RXISTRU stru;
	REBSTF *field;
	REBCNT  sym = RXA_WORD(frm, 2); // canon symbol, same id as field->sym
	REBCNT  i, n;
	i64     sum = 0;

	if (!RXA_STRUCT_INFO(frm, 1, &stru)) RETURN_ERROR(ERR_BAD_STRUCT);

	field = RXI_STRUCT_FIELDS(&stru);
	for (i = 0; i < stru.count; ++i, ++field) {
		if (field->sym == sym) break;
	}
	if (i >= stru.count) RETURN_ERROR(ERR_NO_FIELD);
	if (!field->array)   RETURN_ERROR(ERR_NOT_ARRAY);

	printf("array field: type: %i size: %u dim: %u offset: %u total: %u\n",
		field->type, field->size, field->dimension, field->offset,
		field->size * field->dimension);

	for (n = 0; n < field->dimension; ++n) {
		REBYTE *el = stru.data + field->offset + n * field->size;
		switch (field->type) {
		case STRUCT_TYPE_UINT8:  SUM_ELEMENT(u8)
		case STRUCT_TYPE_INT8:   SUM_ELEMENT(i8)
		case STRUCT_TYPE_UINT16: SUM_ELEMENT(u16)
		case STRUCT_TYPE_INT16:  SUM_ELEMENT(i16)
		case STRUCT_TYPE_UINT32: SUM_ELEMENT(u32)
		case STRUCT_TYPE_INT32:  SUM_ELEMENT(i32)
		case STRUCT_TYPE_UINT64: SUM_ELEMENT(u64)
		case STRUCT_TYPE_INT64:  SUM_ELEMENT(i64)
		default: RETURN_ERROR(ERR_NOT_INT_ARRAY);
		}
	}

	RXA_INT64(frm, 1) = sum;
	RXA_TYPE(frm, 1) = RXT_INTEGER;
	return RXR_VALUE;
}

// Moves a struct view and swaps its spec, as a careless extension might.
COMMAND cmd_xtest_xstrux(RXIFRM *frm, void *ctx) {
	RXA_STRUCT_OFFSET(frm, 1) = (REBCNT)RXA_INT64(frm, 2);
	if (RXA_REF(frm, 3)) RXA_STRUCT_ID(frm, 1) = RXA_STRUCT_ID(frm, 4);
	if (RXA_REF(frm, 5)) RXA_STRUCT_ID(frm, 1) = (REBCNT)RXA_INT64(frm, 6);
	return RXR_VALUE;
}

//== struct spec by name ======================================================

COMMAND cmd_xtest_xstructid(RXIFRM *frm, void *ctx) {
	RXA_INT64(frm, 1) = (i64)RL_STRUCT_ID(RXA_WORD(frm, 1));
	RXA_TYPE(frm, 1)  = RXT_INTEGER;
	return RXR_VALUE;
}

COMMAND cmd_xtest_xstructmake(RXIFRM *frm, void *ctx) {
	REBCNT id = (REBCNT)RXA_INT64(frm, 1);
	if (!RL_MAKE_STRUCT(&RXA_ARG(frm, 1), id, NULL, 0)) RETURN_ERROR(ERR_BAD_STRUCT);
	RXA_TYPE(frm, 1) = RXT_STRUCT;
	return RXR_VALUE;
}

//== handle callbacks =========================================================

int XTestContext_free(void *hndl) {
	REBHOB *hob;
	XTEST  *data;

	if (!hndl) return 0;
	hob  = (REBHOB*)hndl;
	data = (XTEST*)HOB_DATA(hob);
	if (!data) return 0;

	debug_print("releasing XTest handle: %p id: %u flags: %i\n", (void*)data, data->id, data->flags);
	CLEARS(data);
	UNMARK_HOB(hob);
	return 0;
}

int XTestContext_get_path(REBHOB *hob, REBCNT word, REBCNT *type, RXIARG *arg) {
	XTEST *xtest = (XTEST*)HOB_DATA(hob);
	word = RL_FIND_WORD(Xtest_arg_words, word);
	switch (word) {
	case W_XTEST_ARG_ID:
		*type = RXT_INTEGER;
		arg->int64 = xtest->id;
		break;
	case W_XTEST_ARG_DATA:
		arg->series = hob->series;
		arg->index = 0;
		*type = (xtest->flags == 1) ? RXT_BLOCK : RXT_BINARY;
		break;
	case W_XTEST_ARG_LENGTH:
		*type = RXT_INTEGER;
		arg->int64 = SERIES_TAIL(hob->series);
		break;
	default:
		return PE_BAD_SELECT;
	}
	return PE_USE;
}

int XTestContext_set_path(REBHOB *hob, REBCNT word, REBCNT *type, RXIARG *arg) {
	XTEST *xtest = (XTEST*)HOB_DATA(hob);
	word = RL_FIND_WORD(Xtest_arg_words, word);
	switch (word) {
	case W_XTEST_ARG_ID:
		if (*type != RXT_INTEGER) return PE_BAD_SET_TYPE;
		xtest->id = arg->int64;
		break;
	case W_XTEST_ARG_DATA:
		if (*type != RXT_BINARY) return PE_BAD_SET_TYPE;
		hob->series = arg->series;
		break;
	default:
		return PE_BAD_SET;
	}
	return PE_OK;
}

int XTestContext_mold(REBHOB *hob, REBSER *str) {
	int len;
	XTEST *xtest;

	if (!str || !hob || !(xtest = (XTEST*)HOB_DATA(hob))) return 0;

	SERIES_TAIL(str) = 0;
	APPEND_STRING(str, "0#%lx id: %u", (unsigned long)(uintptr_t)HOB_DATA(hob), xtest->id);
	return len;
}

//== device registration ======================================================

COMMAND cmd_xtest_xdev(RXIFRM *frm, void *ctx) {
	RXA_INT64(frm, 1) = (i64)Xtest_Dev_Id;
	RXA_TYPE(frm, 1) = RXT_INTEGER;
	return RXR_VALUE;
}

COMMAND cmd_xtest_xdev_poll(RXIFRM *frm, void *ctx) {
	RXA_INT64(frm, 1) = (i64)Xtest_Dev_Polls;
	RXA_TYPE(frm, 1) = RXT_INTEGER;
	return RXR_VALUE;
}

// Registration must refuse a device already in the table and a caller whose
// REBDEV does not match the host's - and neither refusal may consume a slot,
// which is what the unchanged id in the test afterwards checks.
COMMAND cmd_xtest_xdev_err(RXIFRM *frm, void *ctx) {
	u32 size = (u32)RXA_INT64(frm, 1);
	if (size == 0) size = sizeof(REBDEV);
	RXA_INT64(frm, 1) = (i64)RL_REGISTER_DEVICE(&Dev_XTest, size);
	RXA_TYPE(frm, 1) = RXT_INTEGER;
	return RXR_VALUE;
}

COMMAND cmd_xtest_xdev_open(RXIFRM *frm, void *ctx) {
	REBREQ *req = XDEV_REQ(1);
	if (!req) RETURN_ERROR(ERR_NO_PORT_STATE);
	if (RL_DO_DEVICE(req, RDC_OPEN) < 0) RETURN_ERROR(ERR_DEVICE_FAIL);
	return RXR_VALUE; // the port, unchanged
}

COMMAND cmd_xtest_xdev_close(RXIFRM *frm, void *ctx) {
	REBREQ *req = XDEV_REQ(1);
	if (!req) RETURN_ERROR(ERR_NO_PORT_STATE);
	if (RL_DO_DEVICE(req, RDC_CLOSE) < 0) RETURN_ERROR(ERR_DEVICE_FAIL);
	return RXR_VALUE;
}

COMMAND cmd_xtest_xdev_read(RXIFRM *frm, void *ctx) {
	REBREQ *req = XDEV_REQ(1);
	if (!req) RETURN_ERROR(ERR_NO_PORT_STATE);
	if (RL_DO_DEVICE(req, RDC_READ) < 0) RETURN_ERROR(ERR_DEVICE_FAIL);
	RXA_INT64(frm, 1) = (i64)req->actual;
	RXA_TYPE(frm, 1) = RXT_INTEGER;
	return RXR_VALUE;
}

// A built-in device must be refused: those carry a security policy that
// only their own scheme applies.
COMMAND cmd_xtest_xdev_forbid(RXIFRM *frm, void *ctx) {
	REBREQ req;
	CLEARS(&req);
	req.device = RDI_FILE;
	RXA_INT64(frm, 1) = (i64)RL_DO_DEVICE(&req, RDC_QUERY);
	RXA_TYPE(frm, 1) = RXT_INTEGER;
	return RXR_VALUE;
}

// Arm the device to produce `count` read events from its poll callback.
COMMAND cmd_xtest_xdev_emit(RXIFRM *frm, void *ctx) {
	Xtest_Dev_Emit = (REBCNT)RXA_INT64(frm, 1);
	return RXR_UNSET;
}

//== events ===================================================================

// An event travels whole in the argument slot, so these need no RL_ call at
// all - they only read and write fields.

COMMAND cmd_xtest_evt0(RXIFRM *frm, void *ctx) {
	RXA_INT64(frm, 1) = (i64)RXA_EVENT_TYPE(frm, 1);
	RXA_TYPE(frm, 1) = RXT_INTEGER;
	return RXR_VALUE;
}

COMMAND cmd_xtest_evt1(RXIFRM *frm, void *ctx) {
	if (!GET_FLAG(RXA_EVENT_FLAGS(frm, 1), EVF_HAS_XY)) {
		RXA_TYPE(frm, 1) = RXT_NONE;
		return RXR_VALUE;
	}
	RXA_PAIR(frm, 1).x = (float)RXA_EVENT_X(frm, 1);
	RXA_PAIR(frm, 1).y = (float)RXA_EVENT_Y(frm, 1);
	RXA_TYPE(frm, 1) = RXT_PAIR;
	return RXR_VALUE;
}

COMMAND cmd_xtest_evt2(RXIFRM *frm, void *ctx) {
	REBINT code = RXA_INT32(frm, 1);
	REBINT x = (REBINT)RXA_PAIR(frm, 2).x;
	REBINT y = (REBINT)RXA_PAIR(frm, 2).y;

	// Zeroed model (EVM_DEVICE) with no request: the only model an
	// extension can fill today without owning a pointer the GC follows.
	CLEARS(&RXA_EVENT(frm, 1));
	RXA_EVENT_TYPE(frm, 1)  = (u8)code;
	RXA_EVENT_FLAGS(frm, 1) = (u8)(1 << EVF_HAS_XY);
	RXA_SET_EVENT_XY(frm, 1, x, y);
	RXA_TYPE(frm, 1) = RXT_EVENT;
	return RXR_VALUE;
}

COMMAND cmd_xtest_evt3(RXIFRM *frm, void *ctx) {
	REBINT  code = RXA_INT32(frm, 1);
	REBHOB *hob  = RXA_HANDLE_CONTEXT(frm, 2);

	if (!ARG_Is_XTest(2)) RETURN_ERROR(ERR_INVALID_HANDLE);

	CLEARS(&RXA_EVENT(frm, 1));
	RXA_EVENT_TYPE(frm, 1) = (u8)code;
	RXA_SET_EVENT_HANDLE(frm, 1, hob);
	RXA_TYPE(frm, 1) = RXT_EVENT;
	return RXR_VALUE;
}

COMMAND cmd_xtest_evt4(RXIFRM *frm, void *ctx) {
	REBHOB *hob;
	if (RXA_EVENT_MODEL(frm, 1) != EVM_HANDLE) return RXR_NONE;
	hob = RXA_EVENT_HANDLE(frm, 1);
	RXA_HANDLE(frm, 1)       = hob;
	RXA_HANDLE_TYPE(frm, 1)  = hob->sym;
	RXA_HANDLE_FLAGS(frm, 1) = hob->flags;
	RXA_TYPE(frm, 1) = RXT_HANDLE;
	return RXR_VALUE;
}

COMMAND cmd_xtest_xpost(RXIFRM *frm, void *ctx) {
	REBEVT evt;
	CLEARS(&evt);
	evt.type  = (u8)RXA_INT32(frm, 1);
	evt.model = EVM_HANDLE;
	evt.hob   = RXA_HANDLE_CONTEXT(frm, 2);
	RXA_INT64(frm, 1) = RL_EVENT(&evt);
	RXA_TYPE(frm, 1)  = RXT_INTEGER;
	return RXR_VALUE;
}


//-- Date and time ----------------------------------------------------------

COMMAND cmd_xtest_date0(RXIFRM *frm, void *ctx) {
	i64 time = RXA_DATE_TIME(frm, 1);
	if (time == NO_TIME) return RXR_NONE;
	RXA_TIME(frm, 1) = time;
	RXA_TYPE(frm, 1) = RXT_TIME;
	return RXR_VALUE;
}

COMMAND cmd_xtest_date1(RXIFRM *frm, void *ctx) {
	REBDAT dat;
	i64 time = (RXA_TYPE(frm, 4) == RXT_TIME) ? RXA_TIME(frm, 4) : NO_TIME;
	dat.bits = 0;
	dat.date.year  = (REBCNT)RXA_INT64(frm, 1);
	dat.date.month = (REBCNT)RXA_INT64(frm, 2);
	dat.date.day   = (REBCNT)RXA_INT64(frm, 3);
	RXA_DATE(frm, 1)      = (i32)dat.bits;
	RXA_DATE_TIME(frm, 1) = time;
	RXA_TYPE(frm, 1) = RXT_DATE;
	return RXR_VALUE;
}


//-- Other ------------------------------------------------------------------
// Registers a handle type as an extension built against another REBHSP
// would: an older one passes a shorter spec, a newer one a longer spec.
static int Xtest_Other_Free(void *p) { return 0; }
COMMAND cmd_xtest_xreg(RXIFRM *frm, void *ctx) {
	struct { REBHSP spec; REBYTE extra[8]; } buf;
	REBYTE *name = NULL;
	u32 size;

	CLEARS(&buf);
	buf.spec.size = sizeof(void*);
	switch (RXA_INT64(frm, 2)) {
	case 0:  size = (u32)offsetof(REBHSP, mold); break;  // before `mold` was added
	case 1:  size = sizeof(REBHSP); break;
	case 2:  size = sizeof(buf); break;                  // newer, its extra fields unset
	case 4:  size = sizeof(REBHSP); buf.spec.size = 2 * sizeof(void*); break; // other size
	case 5:  size = sizeof(REBHSP); buf.spec.free = Xtest_Other_Free;  break; // other callback
	default: size = sizeof(buf); buf.extra[0] = 1;       // newer, an extra field set
	}
	RL_GET_STRING(RXA_SERIES(frm, 1), 0, (void**)&name, FALSE);
	RXA_LOGIC(frm, 1) = RL_REGISTER_HANDLE_SPEC(name, &buf.spec, size) != (REBCNT)-1;
	RXA_TYPE(frm, 1)  = RXT_LOGIC;
	return RXR_VALUE;
}

// Passes a buffer one field short of RXISTRU, as an older extension would,
// and checks that the field past it is left untouched.
COMMAND cmd_xtest_xinfo(RXIFRM *frm, void *ctx) {
	struct { RXISTRU info; REBYTE guard[8]; } buf;
	memset(&buf, 0xAB, sizeof(buf));
	if (!RL_STRUCT_INFO(&RXA_ARG(frm, 1), &buf.info, (u32)offsetof(RXISTRU, fields)))
		return RXR_FALSE;
	return (((REBYTE*)&buf.info.fields)[0] == 0xAB && buf.info.size > 0)
		? RXR_TRUE : RXR_FALSE;
}

COMMAND cmd_xtest_xdt(RXIFRM *frm, void *ctx) {
	i32 code = RXA_DATATYPE(frm, 1);
	RXA_INT64(frm, 1) = code;
	RXA_TYPE(frm, 1)  = RXT_INTEGER;
	return RXR_VALUE;
}

COMMAND cmd_xtest_xdtr(RXIFRM *frm, void *ctx) {
	i32 code = (i32)RXA_INT64(frm, 1);
	RXA_DATATYPE(frm, 1) = code;
	RXA_TYPE(frm, 1)     = RXT_DATATYPE;
	return RXR_VALUE;
}

COMMAND cmd_xtest_xts(RXIFRM *frm, void *ctx) {
	if (RXA_REF(frm, 2)) RXA_TYPESET(frm, 1) |= (u64)1 << (RXA_INT64(frm, 3) & 63);
	return RXR_VALUE;   // still RXT_TYPESET
}

//-- money! ---------------------------------------------------
COMMAND cmd_xtest_xmoney(RXIFRM *frm, void *ctx) {
	if (RXA_REF(frm, 2)) {
		double d = RL_MONEY_TO_DECIMAL(&RXA_ARG(frm, 1));
		RXA_DEC64(frm, 1) = d;
		RXA_TYPE(frm, 1)  = RXT_DECIMAL;
	}
	return RXR_VALUE;   // else still the same money!
}

COMMAND cmd_xtest_xtomoney(RXIFRM *frm, void *ctx) {
	double d = RXA_DEC64(frm, 1);
	RL_DECIMAL_TO_MONEY(&RXA_ARG(frm, 1), d);
	RXA_TYPE(frm, 1) = RXT_MONEY;
	return RXR_VALUE;
}

//-- error! ---------------------------------------------------
COMMAND cmd_xtest_xerr(RXIFRM *frm, void *ctx) {
	if (RXA_REF(frm, 2)) {
		RXIARG id;
		REBCNT t = RL_GET_FIELD(RXA_ERROR(frm, 1), AS_WORD("id"), &id);
		if (!t) return RXR_NONE;
		RXA_ARG(frm, 1)  = id;
		RXA_TYPE(frm, 1) = (REBYTE)t;
	}
	return RXR_VALUE;   // else still the same error!
}

COMMAND cmd_xtest_xobjerr(RXIFRM *frm, void *ctx) {
	RXA_TYPE(frm, 1) = RXT_ERROR;   // a careless (or wrong) relabel
	return RXR_VALUE;
}


COMMAND cmd_xtest_xsetv(RXIFRM *frm, void *ctx) {
	RXIARG v;
	int r;
	v.int64 = RXA_INT64(frm, 3);
	r = RL_SET_VALUE(RXA_SERIES(frm, 1), (u32)RXA_INT64(frm, 2), v, RXT_INTEGER);
	RXA_INT64(frm, 1) = r;
	RXA_TYPE(frm, 1)  = RXT_INTEGER;
	return RXR_VALUE;
}

COMMAND cmd_xtest_xas(RXIFRM *frm, void *ctx) {
	RXA_TYPE(frm, 1) = (REBYTE)RXA_INT64(frm, 2);
	return RXR_VALUE;
}

COMMAND cmd_xtest_xraise(RXIFRM *frm, void *ctx) {
	RXA_TYPE(frm, 1) = RXT_ERROR;
	return RXR_ERROR_VALUE;
}

COMMAND cmd_xtest_xerrid(RXIFRM *frm, void *ctx) {
	REBYTE *type = NULL, *id = NULL;
	RXIARG a[2] = {{0}};

	RL_GET_STRING(RXA_SERIES(frm, 1), 0, (void**)&type, FALSE);
	RL_GET_STRING(RXA_SERIES(frm, 2), 0, (void**)&id, FALSE);
	RXI_COUNT(a) = 0;
	if (RXA_REF(frm, 3)) {
		a[1] = RXA_ARG(frm, 4);
		RXI_COUNT(a) = 1;
		RXI_TYPE(a, 1) = RXA_TYPE(frm, 4);
	}
	if (!RL_MAKE_ERROR(&RXA_ARG(frm, 1), type, id, a)) return RXR_NONE;
	RXA_TYPE(frm, 1) = RXT_ERROR;
	return RXR_ERROR_VALUE;
}

COMMAND cmd_xtest_xrange(RXIFRM *frm, void *ctx) {
	RETURN_ERROR_ID("script", "out-of-range", 1);
}

COMMAND cmd_xtest_xbadargs(RXIFRM *frm, void *ctx) {
	RXA_SERIES(frm, 1) = (REBSER*)"count must be positive";
	return RXR_BAD_ARGS;
}


//-- do block / string ---------------------------------------------------
COMMAND cmd_xtest_xdo(RXIFRM *frm, void *ctx) {
	RXIARG r;
	int t = RL_DO_BLOCK(RXA_SERIES(frm, 1), 0, &r);

	if (RXA_REF(frm, 2)) {
		RXA_INT64(frm, 1) = t;
		RXA_TYPE(frm, 1)  = RXT_INTEGER;
		return RXR_VALUE;
	}
	if (t == 0) return RXR_NONE;
	RXA_ARG(frm, 1)  = r;
	RXA_TYPE(frm, 1) = (REBYTE)(t < 0 ? -t : t);
	return RXR_VALUE;
}

COMMAND cmd_xtest_xdostr(RXIFRM *frm, void *ctx) {
	void   *str = NULL;
	REBYTE *text;
	RXIARG  res;
	int     type;
	REBINT  len = RL_GET_UTF8_STRING((REBSER*)RXA_SERIES(frm, 1), RXA_INDEX(frm, 1), &str);

	if (len < 0) len = 0;
	text = (REBYTE*)MAKE_MEM(len + 1);   // RL_Do_String needs a terminated string
	if (!text) RETURN_ERROR("No memory!");
	if (len) memcpy(text, str, len);
	text[len] = 0;
	type = RL_DO_STRING(text, 0, &res);
	FREE_MEM(text);

	if (RXA_REF(frm, 2)) {
		RXA_INT64(frm, 1) = type;
		RXA_TYPE(frm, 1)  = RXT_INTEGER;
		return RXR_VALUE;
	}
	if (type < 0) type = -type;          // the raised error itself
	if (type == 0 || type == RXT_UNSUPPORTED) return RXR_NONE;
	RXA_ARG(frm, 1)  = res;
	RXA_TYPE(frm, 1) = type;
	return RXR_VALUE;
}


//== checksum method ==========================================================

// FNV-1a 32, big-endian digest - small, with well-known test vectors.
static void Xtest_Fnv_Init(void *c) { *(u32*)c = 0x811C9DC5u; }

static void Xtest_Fnv_Update(void *c, REBYTE *data, REBCNT len) {
	u32 h = *(u32*)c;
	while (len--) { h ^= *data++; h *= 0x01000193u; }
	*(u32*)c = h;
}

static void Xtest_Fnv_Final(void *c, REBYTE *out) {
	u32 h = *(u32*)c;
	out[0] = (REBYTE)(h >> 24); out[1] = (REBYTE)(h >> 16);
	out[2] = (REBYTE)(h >> 8);  out[3] = (REBYTE)h;
}

void Xtest_Fnv_Spec(REBCSP *spec) {
	CLEARS(spec);
	spec->digest_size = 4;
	spec->ctx_size    = sizeof(u32);
	spec->block_size  = 64;
	spec->init   = Xtest_Fnv_Init;
	spec->update = Xtest_Fnv_Update;
	spec->final  = Xtest_Fnv_Final;
}

// Registers a variant of the FNV spec under a name; true when accepted.
COMMAND cmd_xtest_xcsreg(RXIFRM *frm, void *ctx) {
	struct { REBCSP spec; REBYTE extra[8]; } buf;
	REBYTE *name = NULL;
	u32 size = sizeof(REBCSP);

	CLEARS(&buf);
	Xtest_Fnv_Spec(&buf.spec);
	switch (RXA_INT64(frm, 2)) {
	case 1: buf.spec.ctx_size = 8; break;                    // another spec
	case 2: buf.spec.digest_size = 0; break;                 // invalid size
	case 3: buf.spec.block_size = 2; break;                  // block < digest
	case 4: size = sizeof(buf); buf.extra[0] = 1; break;     // unknown field set
	case 5: buf.spec.flags |= CHECKSUM_REPLACE; break;       // replace a built-in
	}
	RL_GET_STRING(RXA_SERIES(frm, 1), 0, (void**)&name, FALSE);
	RXA_LOGIC(frm, 1) = RL_REGISTER_CHECKSUM(name, &buf.spec, size) != (REBCNT)-1;
	RXA_TYPE(frm, 1)  = RXT_LOGIC;
	return RXR_VALUE;
}

//== cipher (a toy - for testing the plumbing only!) ===========================

typedef struct {
	REBYTE key[8];
	REBYTE iv[16];
	u32    iv_len, pos, tag;
	int    encrypt;
} XTEST_XOR;

static void Xor_Absorb(XTEST_XOR *x, const REBYTE *d, u32 len) {
	while (len--) { x->tag ^= *d++; x->tag *= 0x01000193u; }
}
static int Xor_Init(void *c, const REBYTE *key, const REBYTE *iv, u32 iv_len, int encrypt) {
	XTEST_XOR *x = (XTEST_XOR*)c;
	memcpy(x->key, key, 8);
	if (iv_len) memcpy(x->iv, iv, iv_len);
	x->iv_len  = iv_len;
	x->pos     = 0;
	x->tag     = 0x811C9DC5u;
	x->encrypt = encrypt;
	return 0;
}
static int Xor_Aad(void *c, const REBYTE *d, u32 len) {
	Xor_Absorb((XTEST_XOR*)c, d, len);
	return 0;
}
static int Xor_Update(void *c, const REBYTE *in, u32 len, REBYTE *out) {
	XTEST_XOR *x = (XTEST_XOR*)c;
	u32 i;
	for (i = 0; i < len; i++, x->pos++) {
		REBYTE k = x->key[x->pos % 8] ^ (x->iv_len ? x->iv[x->pos % x->iv_len] : 0) ^ (REBYTE)x->pos;
		out[i] = in[i] ^ k;
		Xor_Absorb(x, x->encrypt ? &out[i] : &in[i], 1);  // tag over the ciphertext
	}
	return 0;
}
static int Xor_Finish(void *c, REBYTE *tag, u32 tag_len) {
	XTEST_XOR *x = (XTEST_XOR*)c;
	REBYTE t[4];
	u32 i;
	t[0] = (REBYTE)(x->tag >> 24); t[1] = (REBYTE)(x->tag >> 16);
	t[2] = (REBYTE)(x->tag >> 8);  t[3] = (REBYTE)x->tag;
	for (i = 0; i < tag_len; i++) tag[i] = t[i];
	return 0;
}

void Xtest_Xor_Spec(REBCIS *spec) {
	CLEARS(spec);
	spec->ctx_size   = sizeof(XTEST_XOR);
	spec->key_size   = 8;
	spec->iv_min     = 0;
	spec->iv_max     = 8;
	spec->block_size = 4;
	spec->tag_size   = 4;
	spec->init   = Xor_Init;
	spec->aad    = Xor_Aad;
	spec->update = Xor_Update;
	spec->finish = Xor_Finish;
}

// Registers a variant of the toy cipher spec under a name; true when accepted.
COMMAND cmd_xtest_xcireg(RXIFRM *frm, void *ctx) {
	struct { REBCIS spec; REBYTE extra[8]; } buf;
	REBYTE *name = NULL;
	u32 size = sizeof(REBCIS);

	CLEARS(&buf);
	Xtest_Xor_Spec(&buf.spec);
	switch (RXA_INT64(frm, 2)) {
	case 1: buf.spec.block_size = 8; break;                 // another spec
	case 2: buf.spec.key_size = 0; break;                   // invalid key size
	case 3: buf.spec.key_size = 100; break;                 // key too long
	case 4: buf.spec.finish = NULL; break;                  // AEAD without finish
	case 5: size = sizeof(buf); buf.extra[0] = 1; break;    // unknown field set
	}
	RL_GET_STRING(RXA_SERIES(frm, 1), 0, (void**)&name, FALSE);
	RXA_LOGIC(frm, 1) = RL_REGISTER_CIPHER(name, &buf.spec, size) != (REBCNT)-1;
	RXA_TYPE(frm, 1)  = RXT_LOGIC;
	return RXR_VALUE;
}


//== random bytes =============================================================

static const REBYTE* ERR_RANDOM_FAIL = (const REBYTE*)"Failed to get random bytes!";

COMMAND cmd_xtest_xrand(RXIFRM *frm, void *ctx) {
	i64 length = RXA_INT64(frm, 1);
	REBSER *bin;

	if (length < 0) RETURN_ERROR_ID("script", "out-of-range", 1);
	bin = RL_MAKE_STRING((REBCNT)MAX(1, length), FALSE); // byte series
	if (RL_RANDOM_BYTES(NULL, SERIES_DATA(bin), (size_t)length))
		RETURN_ERROR(ERR_RANDOM_FAIL);
	SERIES_TAIL(bin) = (REBCNT)length;

	RXA_SERIES(frm, 1) = bin;
	RXA_INDEX(frm, 1)  = 0;
	RXA_TYPE(frm, 1)   = RXT_BINARY;
	return RXR_VALUE;
}

//== maps =====================================================================

static const REBYTE* ERR_MAP_PUT = (const REBYTE*)"RL_Map_Put refused a key or value!";

// Builds the map on the C side, the way a JSON decoder would: no Rebol code
// runs while it is filled, so the new map cannot be collected meanwhile.
COMMAND cmd_xtest_xmap(RXIFRM *frm, void *ctx) {
	REBSER *blk   = RXA_SERIES(frm, 1);
	REBCNT  index = RXA_INDEX(frm, 1);
	REBCNT  tail  = (REBCNT)RL_SERIES(blk, RXI_SER_TAIL);
	u32     flags = RXA_REF(frm, 2) ? RXMF_CASE : 0;
	REBSER *map;
	RXIARG  key, val;
	int     key_type, val_type;

	u32     sym;

	map = RL_MAKE_MAP(index < tail ? (tail - index) / 2 : 0);
	for (; index + 1 < tail; index += 2) {
		key_type = RL_GET_VALUE(blk, index, &key);
		val_type = RL_GET_VALUE(blk, index + 1, &val);
		// RL_Get_Value gives a word's canonical id; keep the spelling.
		if ((sym = RL_GET_WORD_SYM(blk, index))) key.int32a = sym;
		if (RL_MAP_PUT(map, key, key_type, val, val_type, flags) < 0)
			RETURN_ERROR(ERR_MAP_PUT);
	}
	RXA_SERIES(frm, 1) = map;
	RXA_INDEX(frm, 1)  = 0;
	RXA_TYPE(frm, 1)   = RXT_MAP;
	return RXR_VALUE;
}

COMMAND cmd_xtest_xmapput(RXIFRM *frm, void *ctx) {
	u32 flags = RXA_REF(frm, 4) ? RXMF_CASE : 0;
	int result = RL_MAP_PUT(RXA_SERIES(frm, 1),
		RXA_ARG(frm, 2), RXA_TYPE(frm, 2),
		RXA_ARG(frm, 3), RXA_TYPE(frm, 3), flags);
	RXA_INT64(frm, 1) = result;
	RXA_TYPE(frm, 1)  = RXT_INTEGER;
	return RXR_VALUE;
}

COMMAND cmd_xtest_xmapget(RXIFRM *frm, void *ctx) {
	u32 flags = RXA_REF(frm, 3) ? RXMF_CASE : 0;
	RXIARG val;
	int type = RL_MAP_GET(RXA_SERIES(frm, 1), RXA_ARG(frm, 2), RXA_TYPE(frm, 2), &val, flags);

	if (RXA_REF(frm, 4)) {
		RXA_INT64(frm, 1) = type;
		RXA_TYPE(frm, 1)  = RXT_INTEGER;
		return RXR_VALUE;
	}
	if (type <= 0) return RXR_NONE;
	RXA_ARG(frm, 1)  = val;
	RXA_TYPE(frm, 1) = type;
	return RXR_VALUE;
}


//== word spelling ============================================================

COMMAND cmd_xtest_xword(RXIFRM *frm, void *ctx) {
	REBYTE *str = NULL;
	u32 word;
	RL_GET_STRING(RXA_SERIES(frm, 1), RXA_INDEX(frm, 1), (void*)(&str), FALSE);
	word = RL_MAP_WORD(str);
	if (RXA_REF(frm, 2)) word = RL_WORD_CANON(word);
	RXA_WORD(frm, 1) = word;
	RXA_TYPE(frm, 1) = RXT_WORD;
	return RXR_VALUE;
}

COMMAND cmd_xtest_xwordsym(RXIFRM *frm, void *ctx) {
	u32 sym = RL_GET_WORD_SYM(RXA_SERIES(frm, 1), (u32)RXA_INT64(frm, 2));
	if (!sym) return RXR_NONE;
	if (RXA_REF(frm, 3)) sym = RL_WORD_CANON(sym);
	RXA_WORD(frm, 1) = sym;
	RXA_TYPE(frm, 1) = RXT_WORD;
	return RXR_VALUE;
}

COMMAND cmd_xtest_xfieldsym(RXIFRM *frm, void *ctx) {
	u32 sym = RL_GET_FIELD_SYM(RXA_OBJECT(frm, 1), (u32)RXA_INT64(frm, 2));
	if (!sym) return RXR_NONE;
	RXA_WORD(frm, 1) = sym;
	RXA_TYPE(frm, 1) = RXT_WORD;
	return RXR_VALUE;
}
