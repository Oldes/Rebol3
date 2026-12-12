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
**  Summary: Extensions Include File
**  Module:  reb-ext.h
**  Author:  Carl Sassenrath, Oldes
**  Notes:
**
***********************************************************************/

#include "reb-defs.h"
#include "ext-types.h"
#include "sys-value.h"
#include "reb-evtypes.h"
#include "reb-ext-handler.h"

// RXIARG has 16bytes and so there is room only for 15 args, because
// the first RXIARG in the RXIFRM contains types of all used command args.
#define MAX_RXI_ARGS 15

/* Prefix naming conventions:

  RL:  REBOL library API function (or function access macro)
  RXI: REBOL eXtensions Interface (general constructs)
  RXA: REBOL eXtensions function Argument (value)
  RXR: REBOL eXtensions function Return types
  RXE: REBOL eXtensions Error codes
  RXC: REBOL eXtensions Callback flag

*/

// RX_Init's `opts`: when RXI_OPT_LIB_SIZE is set, the upper 16 bits hold the
// size of the host's function table (sizeof(RL_LIB) as the host sees it).
// Hosts before this pass 0, so a missing flag means "size unknown".
#define RXI_OPT_LIB_SIZE      0x0001
#define RXI_LIB_SIZE(opts)    (((opts) & RXI_OPT_LIB_SIZE) ? ((u32)(opts) >> 16) : 0)

// Value structure (for passing args to and from):
// o: originaly (before 64bit) it was designed to fit to 8bytes
// o: but tuple was still allowed to have 10 bytes, so one could not receive
// o: all possible tuple values in the extension side!!
// Now, when there can be stored all 12 allowed tuple bytes, the value must have 16bytes
// on both (32 and 64bit) targets, so maximum number of arguments could be extended (from 7 to 15)
#pragma pack(4)
typedef union rxi_arg_val {
	void *addr;
	i64    int64;
	u64    uint64;
	double dec64;
	REBXYF pair;
	REBYTE bytes[MAX_RXI_ARGS+1];
	struct {
		i32 int32a;
		i32 int32b;
	};
	struct {
		REBD32 dec32a;
		REBD32 dec32b;
	};
	struct {
		void *series;
		u32 index;
	};
	struct {
		void *image;
		REBCNT width:16;
		REBCNT height:16;
		REBCNT image_index;
	};
	struct {
		union {
			void  *ptr;
			REBHOB *hob;    // Handle's context object
		};
		REBCNT type;      // Handle's name (symbol)
		REBFLG flags:16;  // Handle_Flags
		REBCNT index:16;  // reserved (unused, always 0)
	} handle;
	struct {
		// keeping the same layout how it was before (first byte is size)
		// There could be a more optimal way how to pass colors!
		REBYTE tuple_len;
		REBYTE tuple_bytes[MAX_TUPLE];
	};
	struct {
		REBSER *series; // Rebol series where struct's data are stored
		REBCNT offset;  // like series' index (used with nested structs)
		REBCNT id;      // unique struct id counted as a hash of its specification
	} structure;
	struct {
		REBSER *series;
		REBCNT index;
		REBCNT info;
	} vector;
	// An event is 16 bytes (12 on 32-bit) - it fits whole into the slot,
	// which is why it needs no series and no spec id like struct/vector.
	REBEVT event;
	struct {
		i64 time;   // nanoseconds, NO_TIME if none
		i32 date;   // REBYMD bits
	} datetime;
	deci money;   // money! - 12 bytes, see sys-deci.h
} RXIARG;

// For direct access to arg array:
#define RXI_COUNT(a)	(a[0].bytes[0])
#define RXI_TYPE(a,n)	(a[0].bytes[n])

// Command function call frame:
typedef struct rxi_cmd_frame {
	RXIARG args[MAX_RXI_ARGS+1];	// arg values (128 bits each)
} RXIFRM;

typedef struct rxi_cmd_context {
	void *envr;		// for holding a reference to your environment
	REBSER *block;	// block being evaluated
	REBCNT index;	// 0-based index of current command in block
} REBCEC;

typedef int (*RXICAL)(int cmd, RXIFRM *args, REBCEC *ctx);

#pragma pack()

// Resolved description of a struct argument, filled by RL_Struct_Info().
//
// A struct value is only a view into a data series: the root struct and every
// (nested) struct field share one data series and differ just in the spec and
// the offset. So the size of THIS struct can never be derived from the data
// series - it lives in the specification and must be looked up by the id.
typedef struct rxi_struct_info {
	REBYTE *data;   // first byte of THIS struct (root data + offset)
	REBCNT  size;   // size of THIS struct, in bytes
	REBCNT  count;  // number of fields
	REBCNT  id;     // spec id (hash of the specification block)
	REBCNT  flags;  // STRUCT_FLAG_MARK | STRUCT_FLAG_PROTECTED
	REBSER *fields; // field list series: REBSTI header + REBSTF[count]
} RXISTRU;

// Field list of a resolved struct (the REBSTI header is skipped).
#define RXI_STRUCT_FIELDS(i)    ((REBSTF *)BLK_HEAD((i)->fields) + 1)

// TRUE when an extension may write raw bytes into the struct's data.
// STRUCT_FLAG_MARK data holds real REBVALs which the GC walks, and
// STRUCT_FLAG_PROTECTED forbids raw modification outright. Reading is
// always allowed - this gates writes only.
#define RXI_STRUCT_WRITABLE(i)  \
	(((i)->flags & (STRUCT_FLAG_MARK | STRUCT_FLAG_PROTECTED)) == 0)


// Access macros (indirect access via RXIFRM pointer):
#define RXA_ARG(f,n)            ((f)->args[n])
#define RXA_COUNT(f)            (RXA_ARG(f,0).bytes[0]) // number of args
#define RXA_TYPE(f,n)           (RXA_ARG(f,0).bytes[n]) // types (of first 7 args)
#define RXA_REF(f,n)            (RXA_ARG(f,n).int32a)

#define RXA_INT64(f,n)          (RXA_ARG(f,n).int64)
#define RXA_INT32(f,n)          (i32)(RXA_ARG(f,n).int64)
#define RXA_UINT64(f,n)         (RXA_ARG(f,n).uint64)
#define RXA_DEC64(f,n)          (RXA_ARG(f,n).dec64)
#define RXA_MONEY(f,n)          (RXA_ARG(f,n).money)
#define RXA_LOGIC(f,n)          (RXA_ARG(f,n).int32a)
#define RXA_CHAR(f,n)           (RXA_ARG(f,n).int32a)
#define RXA_TIME(f,n)           (RXA_ARG(f,n).int64)
#define RXA_DATE(f,n)           (RXA_ARG(f,n).datetime.date)
#define RXA_DATE_TIME(f,n)      (RXA_ARG(f,n).datetime.time)
#define RXA_WORD(f,n)           (RXA_ARG(f,n).int32a)
#define RXA_PAIR(f,n)           (RXA_ARG(f,n).pair)
#define RXA_TUPLE(f,n)          (RXA_ARG(f,n).tuple_bytes)
#define RXA_TUPLE_LEN(f,n)      (RXA_ARG(f,n).tuple_len)
#define RXA_SERIES(f,n)         (RXA_ARG(f,n).series)
#define RXA_INDEX(f,n)          (RXA_ARG(f,n).index)
#define RXA_OBJECT(f,n)         (RXA_ARG(f,n).addr)
#define RXA_MODULE(f,n)         (RXA_ARG(f,n).addr)
#define RXA_PORT(f,n)           (RXA_ARG(f,n).addr)
#define RXA_ERROR(f,n)          ((REBSER *)RXA_ARG(f,n).addr)  // error! object frame (read with RL_Get_Field)
#define RXA_HANDLE(f,n)         (RXA_ARG(f,n).handle.ptr)
#define RXA_HANDLE_CONTEXT(f,n) (RXA_ARG(f,n).handle.hob)
#define RXA_HANDLE_TYPE(f,n)    (RXA_ARG(f,n).handle.type)
#define RXA_HANDLE_FLAGS(f,n)   (RXA_ARG(f,n).handle.flags)
#define RXA_IMAGE(f,n)          (RXA_ARG(f,n).image)
#define RXA_IMAGE_BITS(f,n)     ((REBYTE *)RL_SERIES((RXA_ARG(f,n).image), RXI_SER_DATA))
#define RXA_IMAGE_WIDTH(f,n)    (RXA_ARG(f,n).width)
#define RXA_IMAGE_HEIGHT(f,n)   (RXA_ARG(f,n).height)
#define RXA_IMAGE_INDEX(f,n)    (RXA_ARG(f,n).image_index)
// The pixel the value is AT, and how many pixels are left from there -
// the counterparts of VAL_IMAGE_DATA and VAL_IMAGE_LEN.
#define RXA_IMAGE_DATA(f,n)     (RXA_IMAGE_BITS(f,n) + (RXA_IMAGE_INDEX(f,n) * 4))
#define RXA_IMAGE_LEN(f,n)      (((REBCNT)RXA_IMAGE_WIDTH(f,n) * (REBCNT)RXA_IMAGE_HEIGHT(f,n)) \
                                 - RXA_IMAGE_INDEX(f,n))

#define RXA_STRUCT_SER(f,n)     (RXA_ARG(f,n).structure.series)
#define RXA_STRUCT_OFFSET(f,n)  (RXA_ARG(f,n).structure.offset)
#define RXA_STRUCT_ID(f,n)      (RXA_ARG(f,n).structure.id)
#define RXA_STRUCT_SPEC(f,n)    (RL_STRUCT_SPEC(RXA_STRUCT_ID(f,n)))
// Resolve a struct argument in one lookup. Returns FALSE for an unknown spec
// id or a view which does not fit into its data series - ALWAYS check it.
#define RXA_STRUCT_INFO(f,n,i)  (RL_STRUCT_INFO(&RXA_ARG(f,n), (i), sizeof(RXISTRU)))

#define RXA_VECTOR_SERIES(f,n)  (RXA_ARG(f,n).vector.series)
#define RXA_VECTOR_INDEX(f,n)   (RXA_ARG(f,n).vector.index)
#define RXA_VECTOR_INFO(f,n)    (RXA_ARG(f,n).vector.info)
#define RXA_VECTOR_STRUCT_INFO(f,n,e,i)  (RL_VECTOR_STRUCT_INFO(&RXA_ARG(f,n), (e), (i), sizeof(RXISTRU)))
#define RXA_MAKE_STRUCT_VECTOR(f,n,id,cols,rows)  (RL_MAKE_STRUCT_VECTOR(&RXA_ARG(f,n), (id), (cols), (rows)))

// Events cross by value, so these just read and write the fields in place.
// The union member holding a pointer (req/port/ser) is deliberately NOT
// exposed here - see the EVM_HANDLE patch.
#define RXA_EVENT(f,n)          (RXA_ARG(f,n).event)
#define RXA_EVENT_TYPE(f,n)     (RXA_ARG(f,n).event.type)
#define RXA_EVENT_FLAGS(f,n)    (RXA_ARG(f,n).event.flags)
#define RXA_EVENT_WIN(f,n)      (RXA_ARG(f,n).event.win)
#define RXA_EVENT_MODEL(f,n)    (RXA_ARG(f,n).event.model)
#define RXA_EVENT_DATA(f,n)     (RXA_ARG(f,n).event.data)
#define RXA_EVENT_X(f,n)        ((REBINT)(short)(RXA_EVENT_DATA(f,n) & 0xffff))
#define RXA_EVENT_Y(f,n)        ((REBINT)(short)((RXA_EVENT_DATA(f,n) >> 16) & 0xffff))
#define RXA_SET_EVENT_XY(f,n,x,y) (RXA_EVENT_DATA(f,n) = (((y) << 16) | ((x) & 0xffff)))

// An extension-sourced event refers to one of the extension's own context
// handles - a widget, a window, a drop-file payload. The handle keeps the
// state; the event only says which one this happened to.
#define RXA_EVENT_HANDLE(f,n)   (RXA_ARG(f,n).event.hob)
#define RXA_SET_EVENT_HANDLE(f,n,h) \
	(RXA_EVENT_MODEL(f,n) = EVM_HANDLE, RXA_EVENT_HANDLE(f,n) = (h))

#define RXA_DATATYPE(f,n)   (RXA_ARG(f,n).int32a)  // RXT_ code of a datatype! argument
#define RXA_TYPESET(f,n)    (RXA_ARG(f,n).uint64)  // set of RXT_ codes: bit n = code n

// Types without an RXT code (functions...) share the RXT_UNSUPPORTED bit,
// which converts back to all of them.
#define RXI_TYPESET_HAS(bits, rxt)  ((((u64)(bits)) >> (rxt)) & 1)

// Command function return values:
enum rxi_return {
	RXR_UNSET,
	RXR_NONE,
	RXR_TRUE,
	RXR_FALSE,

	RXR_VALUE,
	RXR_BLOCK,
	RXR_ERROR,
	RXR_BAD_ARGS,     // raise script/invalid-arg with the message in slot 1 (like RXR_ERROR)
	RXR_NO_COMMAND,
	RXR_ERROR_VALUE,  // raise the error! in slot 1 (RXA_TYPE must be RXT_ERROR)
};

// Used with RXI_SERIES_INFO:
enum {
	RXI_SER_DATA,	// pointer to data
	RXI_SER_TAIL,	// series tail index (length of data)
	RXI_SER_SIZE,	// size of series (in units)
	RXI_SER_WIDE,	// width of series (in bytes)
	RXI_SER_LEFT,	// units free in series (past tail)
};

// Vector info. BITS, SIGNED and FLOAT describe numeric elements only;
// for a vector of structs use RL_Vector_Struct_Info.
#define RXI_VEC_TYPE_MASK   0x00000003
#define RXI_VEC_SIGN_MASK   0x00000004
#define RXI_VEC_FLOAT_MASK  0x00000008
#define RXI_VEC_ROWS_SHIFT  8

#define RXI_VECTOR_TYPE(info)   ((info) & 0x000000FF)
#define RXI_VECTOR_BITS(info)   (8 << ((info) & RXI_VEC_TYPE_MASK))
#define RXI_VECTOR_SIGNED(info) (((info) & RXI_VEC_SIGN_MASK) == 0)
#define RXI_VECTOR_FLOAT(info)  (((info) & RXI_VEC_FLOAT_MASK) != 0)
#define RXI_VECTOR_ROWS(info)   ((REBCNT)(info) >> RXI_VEC_ROWS_SHIFT)
#define RXI_VECTOR_COLS(tail, info) \
	(RXI_VECTOR_ROWS(info) ? ((REBCNT)(tail) / RXI_VECTOR_ROWS(info)) : 0)
#define RXI_VECTOR_IS_STRUCT(info) (RXI_VECTOR_TYPE(info) == VTSTRUCT)

// Rows and columns of a vector argument as Rebol's `shape` reports them
// (Vector_Rows_For in t-vector.c): a view not at its head, or an empty one,
// is a single row. The value's info keeps the series' rows, so that HEAD of
// it is shaped again - read the shape through these, not RXI_VECTOR_ROWS.
#define RXI_VECTOR_VIEW_ROWS(arg, tail) \
	(((arg)->vector.index == 0 && (tail) > 0 && RXI_VECTOR_ROWS((arg)->vector.info) > 1) \
		? RXI_VECTOR_ROWS((arg)->vector.info) : 1)
#define RXI_VECTOR_VIEW_COLS(arg, tail) \
	(((REBCNT)(tail) > (arg)->vector.index ? (REBCNT)(tail) - (arg)->vector.index : 0) \
		/ RXI_VECTOR_VIEW_ROWS(arg, tail))

// Error Codes (returned in result value from some API functions):
enum {
	RXE_NO_ERROR,
	RXE_NO_WORD,    // the word cannot be found (e.g. in an object)
	RXE_NOT_FUNC,   // the value is not a function (for callback)
	RXE_BAD_ARGS,   // function arguments to not match
	RXE_FAILED,     // the callback raised an error (see system/state/last-error)
	RXE_THROWN,     // a THROW, BREAK, RETURN... escaped the callback
	RXE_BAD_RESULT, // the callback returned a type extensions cannot receive
};

// Flags of RL_Form_Value (masks - combine them with |):
enum {
	RXF_MOLD   = 1 << 0,  // mold instead of form
	RXF_APPEND = 1 << 1,  // append to dst instead of replacing its content
};

// Flags of RL_Map_Put and RL_Map_Get (masks):
enum {
	RXMF_CASE = 1 << 0,  // keys are compared case-sensitively (like put/case, select/case)
};

#define SET_EXT_ERROR(v,n) ((v)->int32a = (n))
#define GET_EXT_ERROR(v)   ((v)->int32a)

typedef struct rxi_callback_info {
	u32 flags;
	REBSER *obj;	// object that holds the function
	u32 word;		// word id for function (name)
	RXIARG *args;	// argument list for function
	RXIARG result;	// result from function
} RXICBI;

enum {
	RXC_NONE,
	RXC_ASYNC,		// async callback
	RXC_QUEUED,		// pending in event queue
	RXC_DONE,		// call completed, structs can be freed
	RXC_ALLOC,		// callback was allocated and must be freed on done
};


#define AS_WORD(w) RL_MAP_WORD(b_cast(w)) // may be used to awoid warning casting from char* to REBYTE*
