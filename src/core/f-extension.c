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
**  Module:  f-extension.c
**  Summary: support for extensions
**  Section: functional
**  Author:  Carl Sassenrath, Oldes
**  Notes:
**
***********************************************************************/

#include "sys-core.h"

#include "reb-ext.h" // includes copy of ext-types.h
#include "reb-evtypes.h"

#include "reb-lib.h"

// Extension evaluation categories:
enum {
	RXE_NULL,	// unset
	RXE_HANDLE,	// handle
	RXE_32,		// logic
	RXE_64,		// integer, decimal, etc.
	RXE_SYM,	// word
	RXE_SER,	// string
	RXE_IMAGE,	// image
	RXE_DATE,	// from upper section
	RXE_OBJECT, // any object
	RXE_TUPLE,  // 3-12 bytes tuple value
	RXE_STRUCT,	// structure data and fields spec series
	RXE_VECTOR,
	RXE_EVENT,	// event (travels whole in the argument slot)
	RXE_DATATYPE, // datatype, as its RXT code
	RXE_TYPESET,  // typeset, as a set of RXT codes (bit n = code n)
	RXE_MONEY,    // money, as its deci
	RXE_ERROR,    // error, as its object frame
	RXE_MAX
};

//(*call)(int cmd, RXIFRM *args);

typedef struct reb_ext {
	RXICAL call;				// Call(function) entry point
	void *dll;					// DLL library "handle"
	int  index;					// Index in extension table
	int  object;				// extension object reference
} REBEXT;

#include "gen-exttypes.h"

// reb-ext.h describes the vector info for extensions on its own; it must
// stay identical to the core's encoding in sys-value.h.
#if RXI_VEC_TYPE_MASK != VECT_BB_MASK || RXI_VEC_SIGN_MASK != VECT_SIGN_MASK \
 || RXI_VEC_FLOAT_MASK != VECT_TYPE_MASK || RXI_VEC_ROWS_SHIFT != VECT_INFO_ROWS_SHIFT
#error "reb-ext.h vector info differs from sys-value.h"
#endif

#if RXT_MAX > 64
#error "RXT codes must fit a 64-bit set (typeset! is passed as RXT bits)"
#endif

extern const REBDOF Func_Dispatch[];

// Grows as extensions are loaded. Entries are always reached by index
// (kept in the extension object's lib-base handle), never through a
// pointer held across a call - so moving the list on growth is safe.
REBEXT *Ext_List = NULL;
REBCNT  Ext_Size = 0;
REBCNT  Ext_Next = 0;

// Async callbacks queued and not run yet. The GC marks their objects and
// args from here - not from the event, whose copies may outlive the cbi -
// and DO-CALLBACK runs only a cbi it takes from here, so each runs once.
static RXICBI **Cb_Pending = NULL;
static REBCNT   Cb_Size  = 0;
static REBCNT   Cb_Count = 0;


// Embedded extensions registered by RL_Extend and not loaded yet.
// LOAD-BOOT-EXTS uses /dispatch once for each of them, before any user
// code runs; at zero the refinement is closed for good. (A boot phase
// cannot tell this apart: sys/start also evaluates the user script.)
static REBCNT Boot_Exts_Pending = 0;

/***********************************************************************
**
*/	void Count_Boot_Ext(void)
/*
***********************************************************************/
{
	Boot_Exts_Pending++;
}

/***********************************************************************
**
x*/	static void Grow_Ext_List(void)
/*
***********************************************************************/
{
	REBCNT  size = Ext_Size ? Ext_Size * 2 : 16;
	REBEXT *list = Make_Mem(size * sizeof(REBEXT));

	if (!list) Trap0(RE_NO_MEMORY);
	if (Ext_List) {
		COPY_MEM(list, Ext_List, Ext_Next * sizeof(REBEXT));
		Free_Mem(Ext_List, Ext_Size * sizeof(REBEXT));
	}
	Ext_List = list;
	Ext_Size = size;
}

/***********************************************************************
**
*/	void Dispose_Extensions(void)
/*
**		Calls RX_Quit of every loaded library, once, then closes them and
**		frees the extension table. Runs after all handles were freed (their
**		free callbacks are code in these libraries) and after the series
**		memory is gone, so RX_Quit may release only its own resources.
**
***********************************************************************/
{
	REBCNT n, i;
	int (*quit)(int opts);

	for (n = 0; n < Ext_Next; n++) {
		void *dll = Ext_List[n].dll;
		if (!dll) continue;               // embedded - no RX_Quit
		// The same library loaded twice has the same handle: quit it once.
		for (i = 0; i < n && Ext_List[i].dll != dll; i++);
		if (i < n) continue;
		quit = OS_Find_Function(dll, cs_cast(BOOT_STR(RS_EXTENSION, 1)));
		if (quit) quit(0);
	}
	// Each LOAD-EXTENSION opened the library once - close it as many times.
	for (n = 0; n < Ext_Next; n++) {
		if (Ext_List[n].dll) OS_Close_Library(Ext_List[n].dll);
	}

	if (Ext_List) Free_Mem(Ext_List, Ext_Size * sizeof(REBEXT));
	Ext_List = NULL;
	Ext_Size = Ext_Next = 0;
	Boot_Exts_Pending = 0;
	if (Cb_Pending) Free_Mem(Cb_Pending, Cb_Size * sizeof(RXICBI*));
	Cb_Pending = NULL;
	Cb_Size = Cb_Count = 0;
}



/***********************************************************************
**
x*/	REBFLG Add_Pending_Callback(RXICBI *cbi)
/*
**		Called from extension code - reports failure instead of trapping.
**
***********************************************************************/
{
	if (Cb_Count >= Cb_Size) {
		REBCNT   size = Cb_Size ? Cb_Size * 2 : 16;
		RXICBI **list = Make_Mem(size * sizeof(RXICBI*));
		if (!list) return FALSE;
		if (Cb_Pending) {
			COPY_MEM(list, Cb_Pending, Cb_Count * sizeof(RXICBI*));
			Free_Mem(Cb_Pending, Cb_Size * sizeof(RXICBI*));
		}
		Cb_Pending = list;
		Cb_Size = size;
	}
	Cb_Pending[Cb_Count++] = cbi;
	return TRUE;
}


/***********************************************************************
**
x*/	REBFLG Take_Pending_Callback(RXICBI *cbi)
/*
**		TRUE when cbi was pending (it is not any more).
**
***********************************************************************/
{
	REBCNT n;
	for (n = 0; n < Cb_Count; n++) {
		if (Cb_Pending[n] == cbi) {
			Cb_Pending[n] = Cb_Pending[--Cb_Count];
			return TRUE;
		}
	}
	return FALSE;
}


/***********************************************************************
**
x*/	static REBFLG Is_Valid_Vector_RXI(RXIARG *arg)
/*
**		The element type must match the series: numeric types by width,
**		struct elements by the field list kept in the series link.
**
***********************************************************************/
{
	REBSER *ser  = arg->vector.series;
	REBCNT  type = arg->vector.info & VECT_INFO_TYPE_MASK;
	REBSER *fields;

	if (!ser || SERIES_FREED(ser)) return FALSE;
	if (type < VT_MAX) {
		// No getters/setters exist for these - the jump tables hold NULL.
		if (type == VTSF08 || type == VTSF16) return FALSE;
		return SERIES_WIDE(ser) == VECT_WIDE(type);
	}
	if (!VECT_IS_STRUCT(type)) return FALSE;
	// A numeric vector's link is NULL (see Make_Series), so relabeling
	// one as a vector of structs is caught here.
	fields = ser->series;
	return fields
		&& IS_BARE_SERIES(ser)
		&& FIELDS_INFO(fields)->size == SERIES_WIDE(ser)
		&& !FIELDS_NEED_MARK(fields);
}


/***********************************************************************
**
x*/	static REBFLG Is_Valid_Struct_RXI(RXIARG *arg)
/*
**		The view must fit into its data, and a spec holding Rebol values
**		must sit on data whose root field list holds values too - the GC
**		marks them from that root, so any other data would be marked as
**		values byte by byte.
**
***********************************************************************/
{
	REBSER *data = arg->structure.series;
	REBSER *root;
	RXISTRU info;

	if (!data || SERIES_FREED(data)) return FALSE;
	if (!RL_Struct_Info(arg, &info, sizeof(info))) return FALSE; // known spec, view fits
	if (info.flags & STRUCT_FLAG_MARK) {
		root = data->series;   // NULL for plain data (see Make_Series)
		if (!root
			|| !FIELDS_NEED_MARK(root)
			|| FIELDS_INFO(root)->size != SERIES_TAIL(data) * SERIES_WIDE(data)
		) return FALSE;
	}
	return TRUE;
}


/***********************************************************************
**
x*/	static REBFLG Is_Valid_Handle_RXI(RXIARG *arg)
/*
**		A context handle must refer to a hob which is still allocated
**		(used, or released but still referenced), of the declared type.
**		A freed hob is back in the pool: the GC would mark a free node
**		and follow its stale series. Other handles carry an opaque
**		pointer or index, which cannot be checked.
**
***********************************************************************/
{
	REBHOB *hob;

	if (!(arg->handle.flags & HANDLE_CONTEXT)) return TRUE;
	hob = arg->handle.hob;
	return hob
		&& IS_ALLOCATED_HOB(hob)
		&& hob->sym == arg->handle.type;
}

/***********************************************************************
**
x*/	static REBFLG Is_Valid_Error_RXI(RXIARG *arg)
/*
**		The frame must hold at least the fields of the standard error
**		object, with an integer code - error values are read through
**		ERR_VALUES, so a plain object would be read past its end.
**
***********************************************************************/
{
	REBSER *frame = (REBSER *)arg->addr;

	if (!frame || SERIES_FREED(frame)) return FALSE;
	if (SERIES_TAIL(frame) < SERIES_TAIL(VAL_OBJ_FRAME(ROOT_ERROBJ))) return FALSE;
	return IS_INTEGER(&ERR_VALUES(frame)->code);
}

/***********************************************************************
**
x*/	static REBFLG Is_Valid_Block_RXI(RXIARG *arg, REBCNT type)
/*
**		A map's series must stay a map and nothing else may become one:
**		block actions would break its pairs and hash table, and map code
**		would trust a block which is not a map.
**
***********************************************************************/
{
	REBSER *ser = arg->series;

	if (!ser || SERIES_FREED(ser)) return FALSE;
	if (RXT_To_Reb[type] == REB_MAP)
		return IS_MAP_SERIES(ser) && arg->index == 0;
	return !IS_MAP_SERIES(ser);
}

/***********************************************************************
**
x*/	REBFLG Is_Valid_RXI(RXIARG *arg, REBCNT type)
/*
**		TRUE when an extension supplied value can be converted safely.
**		The type code must map to a Rebol type (RXT_END, the value of a
**		forgotten RXA_TYPE, and the unused slots do not), and values the
**		core would trust blindly are checked as well.
**
***********************************************************************/
{
	if (type >= RXT_MAX || RXT_To_Reb[type] == REB_END) return FALSE;
	switch (RXT_Eval_Class[type]) {
	case RXE_SER:
		if (ANY_BLOCK_TYPE(RXT_To_Reb[type]) || RXT_To_Reb[type] == REB_MAP)
			return Is_Valid_Block_RXI(arg, type);
		break;
	case RXE_VECTOR: return Is_Valid_Vector_RXI(arg);
	case RXE_STRUCT: return Is_Valid_Struct_RXI(arg);
	case RXE_HANDLE: return Is_Valid_Handle_RXI(arg);
	// The length byte decides how many tuple bytes are read and molded.
	case RXE_TUPLE:  return arg->tuple_len <= MAX_TUPLE;
	// Every symbol lookup indexes the word table with it.
	case RXE_SYM:    return arg->int32a > 0
	                     && (REBCNT)arg->int32a < SERIES_TAIL(PG_Word_Table.series);
	// A datatype must name a type which exists - not RXT_END, a hole or
	// RXT_UNSUPPORTED (which stands for several types).
	case RXE_DATATYPE: return (REBCNT)arg->int32a < RXT_MAX
	                       && RXT_To_Reb[arg->int32a] != REB_END;
	case RXE_ERROR:  return Is_Valid_Error_RXI(arg);
	}
	return TRUE;
}


/***********************************************************************
**
x*/	REBFLG Is_Live_Event_Handle(REBEVT *evt)
/*
**		FALSE for an EVM_HANDLE event whose handle is no longer in use.
**		Extensions hand over raw bytes: a stale handle would be marked -
**		and then freed - as a live context, or after reuse name another.
**
***********************************************************************/
{
	return evt->model != EVM_HANDLE || (evt->hob && IS_USED_HOB(evt->hob));
}


/***********************************************************************
**
x*/	static void Set_Message(REBVAL *out, const REBYTE *msg)
/*
**		A command's C string message as a string! value (none for NULL).
**
***********************************************************************/
{
	if (msg) {
		REBLEN len = LEN_BYTES(msg);
		VAL_SET(out, REB_STRING);
		VAL_SERIES(out) = Make_Binary(len);
		VAL_INDEX(out) = 0;
		VAL_TAIL(out) = len;
		COPY_MEM(VAL_BIN_HEAD(out), msg, len);
	}
	else SET_NONE(out);
}


/***********************************************************************
**
x*/	static void Trap_Command_Fail(REBVAL *out, const REBYTE *msg)
/*
***********************************************************************/
{
	Set_Message(out, msg);
	Trap1(RE_COMMAND_FAIL, out);
}

/***********************************************************************
**
**	Local functions
**
***********************************************************************/

// A typeset as a set of RXT codes and back. Types without an RXT code all
// map to the RXT_UNSUPPORTED bit, which converts back to all of them.
static u64 Typeset_To_RXT(REBU64 bits)
{
	u64 out = 0;
	REBCNT t;
	for (t = 0; t < REB_MAX; t++)
		if (bits & ((REBU64)1 << t)) out |= (u64)1 << Reb_To_RXT[t];
	return out;
}

static REBU64 RXT_To_Typeset(u64 bits)
{
	REBU64 out = 0;
	REBCNT t;
	for (t = 0; t < REB_MAX; t++)
		if (bits & ((u64)1 << Reb_To_RXT[t])) out |= (REBU64)1 << t;
	return out;
}

/***********************************************************************
**
x*/	RXIARG Value_To_RXI(REBVAL *val)
/*
***********************************************************************/
{
	RXIARG arg;
	CLEARS(&arg);

	switch (RXT_Eval_Class[Reb_To_RXT[VAL_TYPE(val)]]) {
	case RXE_64:
		arg.int64 = VAL_INT64(val);
		break;
	case RXE_SER:
		arg.series = VAL_SERIES(val);
		arg.index = VAL_INDEX(val);
		break;
	case RXE_OBJECT:
		arg.addr = VAL_OBJ_FRAME(val);
		break;
	case RXE_HANDLE:
		arg.addr = VAL_HANDLE(val);
		arg.handle.type = VAL_HANDLE_TYPE(val);
		arg.handle.flags = VAL_HANDLE_FLAGS(val);
		break;
	case RXE_32:
		arg.int32a = VAL_I32(val);
		break;
	case RXE_DATE:
		arg.datetime.date = VAL_ALL_BITS(val)[2];
		arg.datetime.time = VAL_TIME(val);
		break;
	case RXE_SYM:
		arg.int32a = VAL_WORD_CANON(val);
		break;
	case RXE_IMAGE:
		arg.series = VAL_SERIES(val);
		arg.width  = VAL_IMAGE_WIDE(val);
		arg.height = VAL_IMAGE_HIGH(val);
		arg.image_index = VAL_INDEX(val);
		break;
	case RXE_TUPLE:
		arg.tuple_len = VAL_TUPLE_LEN(val);
		COPY_MEM(arg.tuple_bytes, VAL_TUPLE(val), MAX_TUPLE);
		break;
	case RXE_STRUCT:
		arg.structure.series = VAL_STRUCT_DATA(val);
		arg.structure.id     = VAL_STRUCT_ID(val);
		arg.structure.offset = VAL_STRUCT_OFFSET(val);
		break;
	case RXE_VECTOR:
		arg.vector.series = VAL_SERIES(val);
		arg.vector.index  = VAL_INDEX(val);
		arg.vector.info   = VAL_VEC_INFO(val);
		break;
	case RXE_EVENT:
		arg.event = val->data.event;
		break;
	case RXE_DATATYPE:
		arg.int32a = Reb_To_RXT[VAL_DATATYPE(val)];
		break;
	case RXE_TYPESET:
		arg.uint64 = Typeset_To_RXT(VAL_TYPESET(val));
		break;
	case RXE_MONEY:
		arg.money = VAL_DECI(val);
		break;
	case RXE_ERROR:
		arg.addr = VAL_ERR_OBJECT(val);
		break;
	case RXE_NULL:
	default:
		break;
	}
	return arg;
}

/***********************************************************************
**
x*/	void RXI_To_Value(REBVAL *val, RXIARG arg, REBCNT type)
/*
***********************************************************************/
{
	if (!Is_Valid_RXI(&arg, type)) {
		SET_NONE(val);
		return;
	}
	VAL_SET(val, RXT_To_Reb[type]);
	switch (RXT_Eval_Class[type]) {
	case RXE_64:
		VAL_INT64(val) = arg.int64;
		break;
	case RXE_SER:
		VAL_SERIES(val) = arg.series;
		VAL_INDEX(val) = arg.index;
		break;
	case RXE_OBJECT:
		VAL_OBJ_FRAME(val) = arg.addr;
		break;
	case RXE_HANDLE:
		VAL_HANDLE(val) = arg.addr;
		VAL_HANDLE_TYPE(val) = arg.handle.type;
		// RETURN_HANDLE passes hob->flags, which include the context's
		// bookkeeping (USED, MARKED) - a value keeps only what it IS.
		VAL_HANDLE_FLAGS(val) = arg.handle.flags & HANDLE_VALUE_FLAGS;
		break;
	case RXE_32:
		VAL_I32(val) = arg.int32a;
		break;
	case RXE_DATE:
		VAL_ALL_BITS(val)[2] = arg.datetime.date;
		VAL_TIME(val)        = arg.datetime.time;
		break;
	case RXE_SYM:
		VAL_WORD_SYM(val) = arg.int32a;
		VAL_WORD_FRAME(val) = 0;
		VAL_WORD_INDEX(val) = 0;
		break;
	case RXE_IMAGE:
		VAL_SERIES(val) = arg.series;
		VAL_IMAGE_WIDE(val) = arg.width;
		VAL_IMAGE_HIGH(val) = arg.height;
		VAL_INDEX(val) = arg.image_index;
		break;
	case RXE_TUPLE:
		VAL_TUPLE_LEN(val) = arg.tuple_len;
		COPY_MEM(VAL_TUPLE(val), arg.tuple_bytes, MAX_TUPLE);
		break;
	case RXE_STRUCT:
	{
		// RXIARG is too small to hold all neccessary values...
		// so we must use central struct spec container when creating a struct value from external source
		// Avoid returning structs from the extension unless they are newly created, to prevent this lookup.
		REBSER *spec = RL_Struct_Spec(arg.structure.id);
		if (!spec) {
			SET_NONE(val); // or error instead?!
		}
		else {
			VAL_STRUCT_SPEC(val) = spec;
			VAL_STRUCT_DATA(val) = arg.structure.series;
			VAL_STRUCT_OFFSET(val) = arg.structure.offset;
		}
		break;
	}
	case RXE_VECTOR:
		VAL_SERIES(val)   = arg.vector.series;
		VAL_INDEX(val)    = arg.vector.index;
		VAL_VEC_INFO(val) = arg.vector.info;
		break;
	case RXE_EVENT:
		val->data.event = arg.event;
		if (!Is_Live_Event_Handle(&val->data.event)) {
			VAL_EVENT_MODEL(val) = EVM_DEVICE;
			VAL_EVENT_SER(val) = 0;
		}
		break;
	case RXE_DATATYPE:
		*val = *Get_Type(RXT_To_Reb[arg.int32a]);  // checked by Is_Valid_RXI
		break;
	case RXE_TYPESET:
		CLEAR(&val->data, sizeof(val->data));
		VAL_TYPESET(val) = RXT_To_Typeset(arg.uint64);
		break;
	case RXE_MONEY:
		VAL_DECI(val) = arg.money;
		break;
	case RXE_ERROR: {
		REBSER *frame = (REBSER *)arg.addr;
		REBINT num = VAL_INT32(&ERR_VALUES(frame)->code);
		// A throw's error object keeps its category code (break, throw,
		// halt, quit...); as the value's number that would act as the real
		// THROW or QUIT - it must stay disarmed, like Disarm_Throw_Error does.
		if (num < RE_THROW_MAX) num += THROWN_DISARM_OFFSET;
		SET_ERROR(val, num, frame);
		break;
	}
	case RXE_NULL:
		VAL_INT64(val) = 0;
		break;
	default:
		SET_NONE(val);
	}
}

/***********************************************************************
**
x*/	void RXI_To_Block(RXIFRM *frm, REBVAL *out) {
/*
***********************************************************************/
	REBCNT n;
	REBSER *blk;
	REBVAL *val;
	REBCNT len;

	blk = Make_Block(len = RXA_COUNT(frm));
	for (n = 1; n <= len; n++) {
		val = Append_Value(blk);
		RXI_To_Value(val, frm->args[n], RXA_TYPE(frm, n));
	}
	Set_Block(out, blk);
}


/***********************************************************************
**
*/	void Mark_Pending_Callbacks(void (*mark)(REBVAL *, REBCNT), REBCNT depth)
/*
**		Called by the GC (m-gc.c), with its Mark_Value.
**
***********************************************************************/
{
	REBVAL  tmp;
	RXICBI *cbi;
	REBCNT  n, i;

	for (n = 0; n < Cb_Count; n++) {
		cbi = Cb_Pending[n];
		if (cbi->obj) {
			VAL_SET(&tmp, REB_OBJECT);
			VAL_OBJ_FRAME(&tmp) = cbi->obj;
			mark(&tmp, depth);
		}
		if (cbi->args) {
			for (i = 1; i <= RXI_COUNT(cbi->args); i++) {
				// Invalid args become none here (Is_Valid_RXI) - no allocation.
				RXI_To_Value(&tmp, cbi->args[i], RXI_TYPE(cbi->args, i));
				mark(&tmp, depth);
			}
		}
	}
}



/***********************************************************************
**
x*/	int Do_Callback(REBSER *obj, u32 name, RXIARG *args, RXIARG *result)
/*
**		Given an object and a word id, call a REBOL function.
**		The arguments are converted from extension format directly
**		to the data stack. The result is passed back in ext format,
**		with the datatype returned or zero if there was a problem.
**
***********************************************************************/
{
	REBVAL *val;
	REBCNT dsf;
	REBCNT len;
	REBCNT n;
	REBCNT dsp = DSP; // to restore stack on errors

	// Find word in object, verify it is a function.
	if (!(val = Find_Word_Value(obj, name))) {
		SET_EXT_ERROR(result, RXE_NO_WORD);
		return 0;
	}
	if (!ANY_FUNC(val)) {
		SET_EXT_ERROR(result, RXE_NOT_FUNC);
		return 0;
	}

	// Get block and index from prior function stack frame:
	dsf = PRIOR_DSF(DSF);

	// Create stack frame (use prior stack frame for location info):
	dsf = Push_Func(0, VAL_SERIES(DSF_BACK(dsf)), VAL_INDEX(DSF_BACK(dsf)), name, val);
	val = DSF_FUNC(dsf);        // for safety from GC
	obj = VAL_FUNC_WORDS(val);  // func words
	len = SERIES_TAIL(obj)-1;	// number of args (may include locals)

	// Push args. Too short or too long arg frames are handled W/O error.
	// Note that refinements args can be set to anything.
	for (n = 1; n <= len && n <= RXI_COUNT(args); n++) {
		DS_SKIP;
		RXI_To_Value(DS_TOP, args[n], RXI_TYPE(args, n));
		// Check type for word at the given offset:
		if (!TYPE_CHECK(BLK_SKIP(obj, n), VAL_TYPE(DS_TOP))) {
			result->int32b = n;
			SET_EXT_ERROR(result, RXE_BAD_ARGS);
			DSP = dsp;
			return 0;
		}
	}
	// Fill with NONE if necessary:
	for (; n <= len; n++) {
		DS_SKIP;
		SET_NONE(DS_TOP);
		if (!TYPE_CHECK(BLK_SKIP(obj, n), VAL_TYPE(DS_TOP))) {
			result->int32b = n;
			SET_EXT_ERROR(result, RXE_BAD_ARGS);
			DSP = dsp;
			return 0;
		}
	}

	// Evaluate the function:
	DSF = dsf;
	Func_Dispatch[VAL_TYPE(val) - REB_NATIVE](val);
	DSF = PRIOR_DSF(dsf);
	DSP = dsf-1;

	// A THROW, BREAK... escaping the callback cannot be passed on through
	// the extension's C code:
	val = DS_VALUE(dsf);
	if (THROWN(val)) {
		SET_EXT_ERROR(result, RXE_THROWN);
		return 0;
	}
	// Nor can a result which has no RXT type (functions, frame!...):
	if (Reb_To_RXT[VAL_TYPE(val)] == RXT_UNSUPPORTED) {
		SET_EXT_ERROR(result, RXE_BAD_RESULT);
		return 0;
	}

	// Return resulting value from TOS1 (volatile location):
	*result = Value_To_RXI(val);
	return Reb_To_RXT[VAL_TYPE(val)];
}


/***********************************************************************
**
x*/	static void Finish_Callback(RXICBI *cbi)
/*
***********************************************************************/
{
	if (GET_FLAG(cbi->flags, RXC_ALLOC)) {
		FREE_MEM(cbi->args);
		FREE_MEM(cbi);
	}
	else SET_FLAG(cbi->flags, RXC_DONE);
}


/***********************************************************************
**
*/	REBNATIVE(do_callback)
/*
**		object word arg1 arg2
**
***********************************************************************/
{
	RXICBI *cbi;
	REBVAL *event = D_ARG(1);
	REBCNT n, err = 0;
	REBOL_STATE state;

	// Sanity check:
	if (VAL_EVENT_TYPE(event) != EVT_CALLBACK || !(cbi = VAL_EVENT_SER(event)))
		return R_NONE;
	// A copy of an event which was handled already - its cbi may be freed.
	if (!Take_Pending_Callback(cbi))
		return R_NONE;

	// An error raised by the callback must not skip releasing the cbi:
	// catch it, finish the cbi and pass the error on unchanged. (HALT and
	// QUIT go to Halt_State, past this - the process is ending anyway.)
	PUSH_STATE(state, Saved_State);
	if (SET_JUMP(state)) {
		POP_STATE(state, Saved_State);
		Catch_Error(DS_NEXT);
		Finish_Callback(cbi);
		Throw_Break(DS_NEXT);
	}
	SET_STATE(state, Saved_State);
	n = Do_Callback(cbi->obj, cbi->word, cbi->args, &(cbi->result));
	POP_STATE(state, Saved_State);

	if (n) RXI_To_Value(ds, cbi->result, n);
	else err = GET_EXT_ERROR(&cbi->result);  // resolve now, the cbi goes next

	Finish_Callback(cbi);

	if (err) Trap_Num(RE_INVALID_ARG, err);
	return R_RET;
}

/***********************************************************************
**
*/	REBNATIVE(load_extension)
/*
**		arg 1: filename | body binary string (UTF-8)
**		arg 2: dispatch
**		arg 3: function handle
**
**	Low level extension loader:
**
**		1. Opens the DLL for the extension
**		2. Calls its Info() command to get its definition header (REBOL)
**		3. Inits an extension structure (dll, Call() function)
**		4. Creates a extension object and returns it
**		5. REBOL code then uses that object to define the extension module
**		   including commands, functions, data, exports, etc.
**
**	Each extension is defined as DLL with:
**
**		init() - init anything needed
**		quit() - cleanup anything needed
**		call() - dispatch a native
**
***********************************************************************/
{
	REBSER* path;
	void *dll;
	REBCNT error;
	REBYTE *code;
	REBYTE *(*info)(REBINT opts, void *lib);
	REBSER *obj;
	REBVAL *val = D_ARG(1);
	REBEXT *ext;
	RXICAL call;
	REBSER *src;
//	int Remove_after_first_run;

	if (Ext_Next >= Ext_Size) Grow_Ext_List();

	if (!D_REF(2)) { // No /dispatch, use the DLL file:
		
		if (!IS_FILE(val)) Trap_Arg(val);
		
		Check_Security(SYM_EXTENSION, POL_EXEC, val);
		
		path = Value_To_OS_Path(val, FALSE);

		// Try to load the DLL file:
		if (!(dll = OS_Open_Library((REBCHR*)SERIES_DATA(path), &error))) {
			DS_PUSH_INTEGER(error);
			Trap2(RE_NO_EXTENSION, val, DS_TOP);
		}

		// Check ABI compatibility before touching anything else in the DLL:
		{
			REBCNT (*abi)(void);
			REBCNT ext_abi = 0; // absent symbol == pre-marker (epoch 0)
			if ((abi = OS_Find_Function(dll, cs_cast(BOOT_STR(RS_EXTENSION, 3)))))
				ext_abi = abi();
			if (ext_abi < RL_MIN_SUPPORTED_ABI || ext_abi > RL_ABI_VERSION) {
				OS_Close_Library(dll);
				DS_PUSH_INTEGER(ext_abi);
				DS_PUSH_INTEGER(RL_MIN_SUPPORTED_ABI);
				Trap3(RE_EXTENSION_ABI, val, DS_TOP - 1, DS_TOP);
			}
		}

		// Call its info() function for header and code body:
		if (!(info = OS_Find_Function(dll, cs_cast(BOOT_STR(RS_EXTENSION, 0))))){
			OS_Close_Library(dll);
			Trap1(RE_BAD_EXTENSION, val);
		}

		// Obtain info string as UTF8. `opts` carries the size of our table,
		// so the extension can refuse a host older than its headers:
		if (!(code = info((REBINT)(RXI_OPT_LIB_SIZE | ((u32)sizeof(RL_LIB) << 16)), Extension_Lib()))) {
			OS_Close_Library(dll);
			Trap1(RE_EXTENSION_INIT, val);
		}

		// Import the string into REBOL-land:
		src = Copy_Bytes(code, UNKNOWN); // Nursery protected
		call = OS_Find_Function(dll, cs_cast(BOOT_STR(RS_EXTENSION, 2))); // zero is allowed
	}
	else {
		// Hosted extension - only those registered by RL_Extend, once each.
		// Any other handle! would be called as an RXICAL.
		if (!Boot_Exts_Pending) Trap_Arg(D_ARG(3));
		Boot_Exts_Pending--;
		src = VAL_SERIES(val);
		call = (RXICAL)VAL_HANDLE(D_ARG(3));
		dll = 0;
	}

	ext = &Ext_List[Ext_Next];
	CLEARS(ext);
	ext->call = call;
	ext->dll = dll;
	ext->index = Ext_Next++;

	// Extension return: dll, info, filename
	obj = VAL_OBJ_FRAME(Get_System(SYS_STANDARD, STD_EXTENSION));
	obj = CLONE_OBJECT(obj);
	Set_Object(D_RET, obj);

	// Set extension fields needed:
	val = FRM_VALUE(obj, STD_EXTENSION_LIB_BASE);
	SET_HANDLE(val, NULL, SYM_EXTENSION, HANDLE_FUNCTION);
	VAL_HANDLE_I32(val) = ext->index;
	if (!D_REF(2)) *FRM_VALUE(obj, STD_EXTENSION_LIB_FILE) = *D_ARG(1);
	Set_Binary(FRM_VALUE(obj, STD_EXTENSION_LIB_BOOT), src);

	return R_RET;
}


/***********************************************************************
**
*/	void Make_Command(REBVAL *value, REBVAL *def)
/*
**		Assumes prior function has already stored the spec and args
**		series. This function validates the body.
**
***********************************************************************/
{
	REBVAL *args = BLK_HEAD(VAL_FUNC_ARGS(value));
	REBCNT n;
	REBVAL *val = VAL_BLK_SKIP(def, 1);

	if (
		VAL_LEN(def) != 3
		|| !(IS_MODULE(val) || IS_OBJECT(val))
		|| !IS_HANDLE(VAL_OBJ_VALUE(val, 1))
		|| VAL_HANDLE_TYPE(VAL_OBJ_VALUE(val, 1)) != SYM_EXTENSION
		|| !IS_INTEGER(val+1)
		|| VAL_INT64(val+1) > 0xffff
	) Trap1(RE_BAD_FUNC_DEF, def);

	val = VAL_OBJ_VALUE(val, 1);
	if (
		(REBCNT)VAL_HANDLE_I32(val) >= Ext_Next
		|| !Ext_List[VAL_HANDLE_I32(val)].call
	) Trap1(RE_BAD_EXTENSION, def);

	// make command! [[arg-spec] handle cmd-index]
	VAL_FUNC_BODY(value) = Copy_Block_Len(VAL_SERIES(def), 1, 2);

	// Refinements and their arguments each take a slot. The frame has
	// MAX_RXI_ARGS of them; checked once here, so neither dispatcher
	// has to - Do_Commands never did, and overflowed frm.args.
	if (SERIES_TAIL(VAL_FUNC_ARGS(value)) - 1 > MAX_RXI_ARGS)
		Trap1(RE_BAD_FUNC_DEF, def);

	// Check for valid command arg datatypes:
	args++; // skip self
	n = 1;
	for (; NOT_END(args); args++, n++) {
		// If the typeset contains args that are not valid:
		// (3 is the default when no args given, for not END and UNSET)
		if (3 != ~VAL_TYPESET(args) && (VAL_TYPESET(args) & ~RXT_ALLOWED_TYPES))
			Trap1(RE_BAD_FUNC_ARG, args);
	}

	VAL_SET(value, REB_COMMAND);
}


/***********************************************************************
**
*/	void Do_Command(REBVAL *value)
/*
**	Evaluates the arguments for a command function and creates
**	a resulting stack frame (struct or object) for command processing.
**
**	A command value consists of:
**		args - same as other funcs
**		spec - same as other funcs
**		body - [ext-obj func-index]
**
***********************************************************************/
{
	REBVAL *val;
	REBEXT *ext;
	REBCNT cmd;
	REBCNT argc;
	REBCNT n;
	RXIFRM frm;	// args stored here

	CLEARS(&frm);

	// All of these were checked above on definition:
	val = BLK_HEAD(VAL_FUNC_BODY(value));
	cmd = (int)VAL_INT64(val+1);
	ext = &Ext_List[VAL_HANDLE_I32(VAL_OBJ_VALUE(val, 1))]; // Handler

	// Copy args to command frame (array of args):
	RXA_COUNT(&frm) = argc = SERIES_TAIL(VAL_FUNC_ARGS(value))-1; // not self
	//if (argc > MAX_RXI_ARGS) Trap0(RE_BAD_COMMAND); // the argument count is now guaranteed by Make_Command
	val = DS_ARG(1);
	for (n = 1; n <= argc; n++, val++) {
		RXA_TYPE(&frm, n) = Reb_To_RXT[VAL_TYPE(val)];
		frm.args[n] = Value_To_RXI(val);
	}

	// Call the command:
	n = ext->call(cmd, &frm, 0);
	val = DS_RETURN;
	switch (n) {
	case RXR_VALUE:
		if (!Is_Valid_RXI(&frm.args[1], RXA_TYPE(&frm, 1))) {
			DS_PUSH_INTEGER(RXA_TYPE(&frm, 1));
			Trap1(RE_BAD_RETURN_TYPE, DS_TOP);
		}
		RXI_To_Value(val, frm.args[1], RXA_TYPE(&frm, 1));
		break;
	case RXR_BLOCK:
		RXI_To_Block(&frm, val);
		break;
	case RXR_UNSET:
		SET_UNSET(val);
		break;
	case RXR_NONE:
		SET_NONE(val);
		break;
	case RXR_TRUE:
		SET_TRUE(val);
		break;
	case RXR_FALSE:
		SET_FALSE(val);
		break;
	case RXR_BAD_ARGS:
		// Wrong arguments - an error id code can test, with the message.
		Set_Message(val, (const REBYTE *)frm.args[1].series);
		Trap1(RE_INVALID_ARG, val);
		break;
	case RXR_ERROR:
		Trap_Command_Fail(val, (const REBYTE *)frm.args[1].series);
		break;
	case RXR_NO_COMMAND:
		Trap0(RE_BAD_COMMAND);
		break;
	case RXR_ERROR_VALUE:
		// Raise the extension's error as it is (its id, args, where...).
		if (RXA_TYPE(&frm, 1) != RXT_ERROR || !Is_Valid_RXI(&frm.args[1], RXT_ERROR)) {
			DS_PUSH_INTEGER(RXA_TYPE(&frm, 1));
			Trap1(RE_BAD_RETURN_TYPE, DS_TOP);
		}
		// Through the value, which keeps a throw's error disarmed.
		RXI_To_Value(val, frm.args[1], RXT_ERROR);
		Throw_Break(val);
		break;
	default:
		SET_UNSET(val);
	}
}


/***********************************************************************
**
*/	void Do_Commands(REBSER *cmds, void *context)
/*
**		Evaluate a block of commands as efficiently as possible.
**		The arguments to each command must already be reduced or
**		use only variable lookup.
**
**		Returns the last evaluated value, if provided.
**
***********************************************************************/
{
	REBVAL *blk;
	REBCNT index = 0;
	REBVAL *set_word = 0;
	REBVAL *cmd_word;
	REBSER *words;
	REBVAL *args;
	REBVAL *val;
	REBVAL *func;
	RXIFRM frm;	// args stored here
	REBCNT n;
	REBEXT *ext;
	REBCEC *ctx;

	if ((ctx = context)) ctx->block = cmds;
	blk = BLK_HEAD(cmds);

	while (NOT_END(blk)) {

		// var: command result
		if IS_SET_WORD(blk) {
			set_word = blk++;
			index++;
		};

		// get command function
		if (IS_WORD(cmd_word = blk)) {
			// Optimized var fetch:
			n = VAL_WORD_INDEX(blk);
			if (n > 0) func = FRM_VALUES(VAL_WORD_FRAME(blk)) + n;
			else func = Get_Var(blk); // fallback
		} else func = blk;

		if (!IS_COMMAND(func)) Trap2(RE_EXPECT_VAL, Get_Type_Word(REB_COMMAND), blk);

		// Advance to next value
		blk++;
		if (ctx) ctx->index = index; // position of function
		index++;

		// get command arguments and body
		words = VAL_FUNC_WORDS(func);
		RXA_COUNT(&frm) = SERIES_TAIL(VAL_FUNC_ARGS(func))-1; // not self

		// collect each argument (arg list already validated on MAKE)
		n = 0;
		for (args = BLK_SKIP(words, 1); NOT_END(args); args++) {

			//Debug_Type(args);
			val = blk++;
			index++;
			if (IS_END(val)) Trap2(RE_NO_ARG, cmd_word, args);
			//Debug_Type(val);

			// actual arg is a word, lookup?
			if (VAL_TYPE(val) >= REB_WORD) {
				if (IS_WORD(val)) {
					if (IS_WORD(args)) val = Get_Var(val);
				}
				else if (IS_PATH(val)) {
					if (IS_WORD(args)) val = Get_Any_Var(val); // volatile value!
				}
				else if (IS_PAREN(val)) {
					val = Do_Blk(VAL_SERIES(val), 0); // volatile value!
				}
				// all others fall through
			}

			// check datatype
			if (!TYPE_CHECK(args, VAL_TYPE(val)))
				Trap3(RE_EXPECT_ARG, cmd_word, args, Of_Type(val));

			// put arg into command frame
			n++;
			RXA_TYPE(&frm, n) = Reb_To_RXT[VAL_TYPE(val)];
			frm.args[n] = Value_To_RXI(val);
		}

		// Call the command (also supports different extension modules):
		func  = BLK_HEAD(VAL_FUNC_BODY(func));
		n = (REBCNT)VAL_INT64(func + 1);
		ext = &Ext_List[VAL_HANDLE_I32(VAL_OBJ_VALUE(func, 1))]; // Handler
		n = ext->call(n, &frm, context);
		val = DS_RETURN;
		switch (n) {
		case RXR_VALUE:
			if (!Is_Valid_RXI(&frm.args[1], RXA_TYPE(&frm, 1))) {
				DS_PUSH_INTEGER(RXA_TYPE(&frm, 1));
				Trap1(RE_BAD_RETURN_TYPE, DS_TOP);
			}
			RXI_To_Value(val, frm.args[1], RXA_TYPE(&frm, 1));
			break;
		case RXR_BLOCK:
			RXI_To_Block(&frm, val);
			break;
		case RXR_UNSET:
			SET_UNSET(val);
			break;
		case RXR_NONE:
			SET_NONE(val);
			break;
		case RXR_TRUE:
			SET_TRUE(val);
			break;
		case RXR_FALSE:
			SET_FALSE(val);
			break;
		case RXR_BAD_ARGS:
			// Wrong arguments - an error id code can test, with the message.
			Set_Message(val, (const REBYTE *)frm.args[1].series);
			Trap1(RE_INVALID_ARG, val);
			break;
		case RXR_ERROR:
			Trap_Command_Fail(val, (const REBYTE *)frm.args[1].series);
			break;
		case RXR_NO_COMMAND:
			Trap0(RE_BAD_COMMAND);
			break;
		case RXR_ERROR_VALUE:
			// Raise the extension's error as it is (its id, args, where...).
			if (RXA_TYPE(&frm, 1) != RXT_ERROR || !Is_Valid_RXI(&frm.args[1], RXT_ERROR)) {
				DS_PUSH_INTEGER(RXA_TYPE(&frm, 1));
				Trap1(RE_BAD_RETURN_TYPE, DS_TOP);
			}
			// Through the value, which keeps a throw's error disarmed.
			RXI_To_Value(val, frm.args[1], RXT_ERROR);
			Throw_Break(val);
			break;
		default:
			SET_UNSET(val);
		}

		if (set_word) {
			Set_Var(set_word, val);
			set_word = 0;
		}
	}
}


/***********************************************************************
**
*/	REBNATIVE(do_commands)
/*
***********************************************************************/
{
	REBCEC ctx;

	ctx.envr = 0;
	ctx.block = VAL_SERIES(D_ARG(1));
	ctx.index = 0;
	Do_Commands(ctx.block, &ctx);

	return R_RET;
}



#ifdef notused
/***********************************************************************
**
xx*/	REBVAL *Prior_Func_Frame(void)
/*
***********************************************************************/
{
	REBCNT dsf = DSF;
	REBVAL *val;

	for (dsf = DSF; dsf > 0; dsf = PRIOR_DSF(dsf)) {
		val = DSF_BACK(dsf);
		if (IS_BLOCK(val) && VAL_SERIES(val))
			return val;
	}

	return 0;
}
#endif

