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
**  Module:  a-lib.c
**  Summary: exported REBOL library functions
**  Section: environment
**  Author:  Carl Sassenrath, Oldes
**  Notes:
**
**		New functions must be added to end for backward compatibility
**		with older extensions! Also existing functions should not
**		be modified for the same reason!
**
***********************************************************************/

#include "sys-core.h"
#include "reb-dialect.h"
#include "reb-ext.h"
#include "reb-evtypes.h"

#include "reb-lib.h"

//#define DUMP_INIT_SCRIPT
#ifdef DUMP_INIT_SCRIPT
#include <fcntl.h>
#include <sys/stat.h>
#include <io.h>
#include <stdio.h>
#endif

extern const REBYTE Reb_To_RXT[REB_MAX];
extern REBFLG Is_Valid_RXI(RXIARG *arg, REBCNT type); // f-extension.c
extern REBFLG Is_Live_Event_Handle(REBEVT *evt); // f-extension.c
extern RXIARG Value_To_RXI(REBVAL *val); // f-extension.c
extern void RXI_To_Value(REBVAL *val, RXIARG arg, REBCNT type); // f-extension.c
extern void RXI_To_Block(RXIFRM *frm, REBVAL *out); // f-extension.c
extern int Do_Callback(REBSER *obj, u32 name, RXIARG *args, RXIARG *result);
extern REBFLG Add_Pending_Callback(RXICBI *cbi);  // f-extension.c
extern REBFLG Take_Pending_Callback(RXICBI *cbi);
// f-deci.c (not collected into gen-funcs.h)
extern REBDEC deci_to_decimal(const deci a);
extern deci   decimal_to_deci(REBDEC a);

/***********************************************************************
**
*/	RL_API void RL_Version(REBYTE vers[])
/*
**	Obtain current REBOL interpreter version information.
**
**	Returns:
**		A byte array containing version, revision, update, and more.
**	Arguments:
**		vers - a byte array to hold the version info. First byte is length,
**			followed by version, revision, update, system, variation.
**	Notes:
**		This function can be called before any other initialization
**		to determine version compatiblity with the caller.
**
***********************************************************************/
{
	// [0] is length
	vers[1] = REBOL_VER;
	vers[2] = REBOL_REV;
	vers[3] = REBOL_UPD;
	vers[4] = REBOL_SYS;
	vers[5] = REBOL_VAR;
}


/***********************************************************************
**
*/	RL_API REBARGS* RL_Init(int argc, char **argv)
/*
**	Initialize the REBOL interpreter.
**
**	Returns:
**		Zero on success, otherwise an error indicating that the
**		host library is not compatible with this release.
**	Arguments:
**		rargs - REBOL command line args and options structure.
**			See the host-args.c module for details.
**		lib - the host lib (OS_ functions) to be used by REBOL.
**			See host-lib.c for details.
**	Notes:
**		This function will allocate and initialize all memory
**		structures used by the REBOL interpreter. This is an
**		extensive process that takes time.
**
***********************************************************************/
{
	int marker;
	REBUPT bounds;
	if (Std_IO) return &Main_Args;

	OS_Parse_Args(argc, (REBCHR **)argv, &Main_Args);

	Std_IO = OS_Open_StdIO(Main_Args.options & RO_CGI);  // also sets up interrupt handler

	bounds = (REBUPT)OS_Config(1, 0);
	if (bounds == 0) bounds = (REBUPT)STACK_BOUNDS;

#ifdef OS_STACK_GROWS_UP
	Stack_Limit = (REBUPT)(&marker) + bounds;
#else
	if (bounds > (REBUPT) &marker) Stack_Limit = 100;
	else Stack_Limit = (REBUPT)&marker - bounds;
#endif

	Init_Core(&Main_Args);
	GC_Active = TRUE; // Turn on GC
	if (Main_Args.options & RO_TRACE) {
		Trace_Level = 9999;
		Trace_Flags = 1;
	}
	return &Main_Args;
}


/***********************************************************************
**
*/	RL_API void RL_Dispose(void)
/*
**	Disposes the REBOL interpreter.
**
**	Returns:
**		nothing
**	Arguments:
**		none
**	Notes:
**		This function will deallocate and release all memory
**		structures used by the REBOL interpreter.
**
***********************************************************************/
{
	Dispose_Core();
}


/***********************************************************************
**
*/	RL_API int RL_Start(REBYTE *bin, REBINT len, REBCNT flags)
/*
**	Evaluate the default boot function.
**
**	Returns:
**		Zero on success, otherwise indicates an error occurred.
**	Arguments:
**		bin - optional startup code (compressed), can be null
**		len - length of above bin
**		flags - special flags
**	Notes:
**		This function completes the startup sequence by calling
**		the sys/start function.
**
***********************************************************************/
{
	REBVAL *val;
	REBSER spec = {0};
	REBSER *ser;

	if (bin) {
#ifdef INCLUDE_DEPRECATED_ZLIB
		spec.data = bin;
		spec.tail = len;
		ser = DecompressZlibDeprecated(&spec, 0, -1, 0, 0);
#else
		REBINT err = 0;
		DecompressZlib(bin, len, -1, &ser, &err);
		if (err) return 1;
#endif
		if (!ser) return 1;
		val = BLK_SKIP(Sys_Context, SYS_CTX_BOOT_HOST);
		Set_Binary(val, ser);
	}

	return Init_Mezz(0);
}


/***********************************************************************
**
*/	RL_API void RL_Reset(void)
/*
**	Does nothing (kept for the function table).
**
**	Returns:
**		nothing
**	Arguments:
**		none
**	Notes:
**		It used to reset the data stack - fatal when called from an
**		extension, while its command is running.
**
***********************************************************************/
{
}


/***********************************************************************
**
*/	RL_API void *RL_Extend(REBYTE *source, RXICAL call)
/*
**	Appends embedded extension to system/catalog/boot-exts.
**
**	Returns:
**		A pointer to the REBOL library (see reb-lib.h).
**	Arguments:
**		source - A pointer to a UTF-8 (or ASCII) string that provides
**			extension module header, function definitions, and other
**			related functions and data.
**		call - A pointer to the extension's command dispatcher.
**	Notes:
**		This function simply adds the embedded extension to the
**		boot-exts list. All other processing and initialization
**		happens later during startup. Each embedded extension is
**		queried and init using LOAD-EXTENSION system native.
**		See c:extensions-embedded
**
***********************************************************************/
{
	REBVAL *value;
	REBSER *ser;

	value = BLK_SKIP(Sys_Context, SYS_CTX_BOOT_EXTS);
	if (IS_BLOCK(value)) ser = VAL_SERIES(value);
	else {
		ser = Make_Block(2);
		Set_Block(value, ser);
	}
	value = Append_Value(ser);
	Set_Binary(value, Copy_Bytes(source, UNKNOWN)); // UTF-8
	value = Append_Value(ser);
	SET_HANDLE(value, call, SYM_EXTENSION, HANDLE_FUNCTION);
	Count_Boot_Ext();

	return Extension_Lib();
}


/***********************************************************************
**
*/	RL_API void RL_Escape(REBINT reserved)
/*
**	Signal that code evaluation needs to be interrupted.
**
**	Returns:
**		nothing
**	Arguments:
**		reserved - must be set to zero.
**	Notes:
**		This function set's a signal that is checked during evaluation
**		and will cause the interpreter to begin processing an escape
**		trap. Note that control must be passed back to REBOL for the
**		signal to be recognized and handled.
**
***********************************************************************/
{
	SET_SIGNAL(SIG_ESCAPE);
}


/***********************************************************************
**
*/	RL_API int RL_Do_String(REBYTE *text, REBCNT flags, RXIARG *result)
/*
**	Load a string and evaluate the resulting block.
**
**	Returns:
**		The datatype of the result (RXT_UNSUPPORTED for a type extensions
**		cannot receive); -RXT_ERROR when the load or the evaluation raised
**		an error (result then holds the error!, which is also stored in
**		system/state/last-error).
**	Arguments:
**		text - A null terminated UTF-8 (or ASCII) string to transcode
**			into a block and evaluate.
**		flags - set to zero for now
**		result - value returned from evaluation (may be NULL)
**	Notes:
**		Called from a command or a callback, an error never unwinds
**		through the caller's C code, and the caller's TRY still works
**		afterwards. HALT and QUIT still stop the evaluation as usual.
**		At the top level (the host's console) it is the handler of
**		HALT and QUIT itself.
**
***********************************************************************/
{
	REBOL_STATE state;
	REBINT dsp = DSP;
	REBSER *code;
	REBVAL *val;

	if (DSF == 0) {
		// Top level: Do_String is the handler of everything here.
		val = Do_String(text, 0);
		if (result) *result = Value_To_RXI(val);
		// On a raised error it returns system/state/last-error itself.
		if (val == Get_System(SYS_STATE, STATE_LAST_ERROR)) return -RXT_ERROR;
		return Reb_To_RXT[VAL_TYPE(val)];
	}

	// Inside an evaluation: Do_String would take over Saved_State, and an
	// error raised later would skip every TRY around the caller.
	PUSH_STATE(state, Saved_State);
	if (SET_JUMP(state)) {
		POP_STATE(state, Saved_State);
		Catch_Error(DS_NEXT);
		val = DS_NEXT;
		*Get_System(SYS_STATE, STATE_LAST_ERROR) = *val;  // also keeps it from the GC
		if (result) *result = Value_To_RXI(val);
		DSP = dsp;
		return -RXT_ERROR;
	}
	SET_STATE(state, Saved_State);
	code = Load_String(text, 0);       // a syntax error is raised here
	POP_STATE(state, Saved_State);
	// Nothing allocates in between; RL_Do_Block protects the block itself.
	return RL_Do_Block(code, 0, result);
}


/***********************************************************************
**
*/	RL_API int RL_Do_Binary(REBYTE *bin, REBINT length, REBCNT flags, REBCNT key, RXIARG *result)
/*
**	Evaluate an encoded binary script such as compressed text.
**
**	Returns:
**		The datatype of the result or zero if error in the encoding.
**	Arguments:
**		bin - by default, a REBOL compressed UTF-8 (or ASCII) script.
**		length - the length of the data.
**		flags - special flags (set to zero at this time).
**		key - encoding, encryption, or signature key.
**		result - value returned from evaluation.
**	Notes:
**		As of A104, only compressed scripts are supported, however,
**		rebin, cloaked, signed, and encrypted formats will be supported.
**
***********************************************************************/
{
	REBSER spec = {0};
	REBSER *text;
	REBVAL *val;
#ifdef DUMP_INIT_SCRIPT
	int f;
#endif

	//Cloak(TRUE, code, NAT_SPEC_SIZE, &key[0], 20, TRUE);
#ifdef INCLUDE_DEPRECATED_ZLIB
	spec.data = bin;
	spec.tail = length;
	text = DecompressZlibDeprecated(&spec, 0, -1, 0, 0);
#else
	REBINT err = 0;
	DecompressZlib(bin, length, -1, &text, &err);
	if (err) return FALSE;
#endif
	if (!text) return FALSE;
	Append_Byte(text, 0);


#ifdef DUMP_INIT_SCRIPT
	f = _open("host-boot.reb", _O_CREAT | _O_RDWR, _S_IREAD | _S_IWRITE );
	_write(f, STR_HEAD(text), LEN_BYTES(STR_HEAD(text)));
	_close(f);
#endif

	SAVE_SERIES(text);
	val = Do_String(text->data, flags);
	UNSAVE_SERIES(text);
	if (IS_ERROR(val)) // && (VAL_ERR_NUM(val) != RE_QUIT)) {
		Print_Value(val, 1000, FALSE, TRUE);

	if (result) {
		*result = Value_To_RXI(val);
		return Reb_To_RXT[VAL_TYPE(val)];
	}
	return 0;
}


/***********************************************************************
**
*/	RL_API int RL_Do_Block(REBSER *blk, REBCNT flags, RXIARG *result)
/*
**	Evaluate a block (from its head).
**
**	Returns:
**		The datatype of the result; -RXT_ERROR when the evaluation raised
**		an error or a throw escaped it (result then holds the error!,
**		which is also stored in system/state/last-error); 0 when blk is
**		not a block.
**	Arguments:
**		blk - A pointer to the block series
**		flags - set to zero for now
**		result - value returned from evaluation (may be NULL)
**	Notes:
**		An error never unwinds through the caller's C code. HALT and QUIT
**		still stop the evaluation as usual.
**
***********************************************************************/
{
	REBOL_STATE state;
	REBINT dsp = DSP;
	REBVAL *val;
	REBINT type;

	if (!blk || SERIES_WIDE(blk) != sizeof(REBVAL) || IS_MAP_SERIES(blk)) return 0;

	SAVE_SERIES(blk);  // it may be referenced by nothing else
	PUSH_STATE(state, Saved_State);
	if (SET_JUMP(state)) {
		POP_STATE(state, Saved_State);
		UNSAVE_SERIES(blk);
		Catch_Error(DS_NEXT);
		val = DS_NEXT;
		goto error;
	}
	SET_STATE(state, Saved_State);
	val = Do_Blk(blk, 0);
	POP_STATE(state, Saved_State);
	UNSAVE_SERIES(blk);

	if (THROWN(val)) {
		// A throw cannot pass the extension: make it a real error.
		Disarm_Throw_Error(val);
		goto error;
	}
	type = Reb_To_RXT[VAL_TYPE(val)];
	if (result) *result = Value_To_RXI(val);
	DSP = dsp;
	return type;

error:
	*Get_System(SYS_STATE, STATE_LAST_ERROR) = *val;  // also keeps it from the GC
	if (result) *result = Value_To_RXI(val);
	DSP = dsp;
	return -RXT_ERROR;
}


/***********************************************************************
**
*/	RL_API void RL_Do_Commands(REBSER *blk, REBCNT flags, REBCEC *context)
/*
**	Evaluate a block of extension commands at high speed.
**
**	Returns:
**		Nothing
**	Arguments:
**		blk - a pointer to the block series
**		flags - set to zero for now
**		context - command evaluation context struct or zero if not used.
**	Notes:
**		For command blocks only, not for other blocks.
**		The context allows passing to each command a struct that is
**		used for back-referencing your environment data or for tracking
**		the evaluation block and its index.
**
***********************************************************************/
{
	Do_Commands(blk, context);
}


/***********************************************************************
**
*/	RL_API void RL_Print(const REBYTE *fmt, ...)
/*
**	Low level print of formatted data to the console.
**
**	Returns:
**		nothing
**	Arguments:
**		fmt - A format string similar but not identical to printf.
**			Special options are available.
**		... - Values to be formatted.
**	Notes:
**		This function is low level and handles only a few C datatypes
**		at this time.
**
***********************************************************************/
{
	va_list args;
	va_start(args, fmt);
	Debug_Buf(NO_LIMIT, fmt, args); // Limits line size
	va_end(args);
}


/***********************************************************************
**
*/	RL_API void RL_Print_TOS(REBCNT flags, REBYTE *marker)
/*
**	Print top REBOL stack value to the console. (pending changes)
**
**	Returns:
**		Nothing
**	Arguments:
**		flags - special flags (set to zero at this time).
**		marker - placed at beginning of line to indicate output.
**	Notes:
**		This function is used for the main console evaluation
**		input loop to print the results of evaluation from stack.
**		The REBOL data stack is an abstract structure that can
**		change between releases. This function allows the host
**		to print the result of processed functions.
**		Note that what is printed is actually TOS+1.
**		Marker is usually "==" to show output.
**		The system/options/result-types determine which values
**		are automatically printed.
**
***********************************************************************/
{
	REBINT dsp = DSP;
	REBVAL *top = DS_VALUE(dsp+1);
	REBOL_STATE state;
	REBVAL *types;
	REBVAL *last;

	if (dsp != 0) Debug_Fmt(Str_Stack_Misaligned, dsp);

	PUSH_STATE(state, Saved_State);
	if (SET_JUMP(state)) {
		POP_STATE(state, Saved_State);
		Catch_Error(DS_NEXT); // Stores error value here
		Out_Value(DS_NEXT, 0, FALSE, 0, TRUE); // error
		DSP = 0;
		return;
	}
	SET_STATE(state, Saved_State);

	if (!IS_UNSET(top)) {
		if (!IS_ERROR(top)) {
			types = Get_System(SYS_OPTIONS, OPTIONS_RESULT_TYPES);
			if (IS_TYPESET(types) && TYPE_CHECK(types, VAL_TYPE(top))) {
				if (marker) {
					DS_SKIP; // protect `top` from modification
					Out_Str(marker, 0, FALSE);
					DS_DROP; 
				}
				Out_Value(top, 500, TRUE, 1, FALSE); // limit, molded
			}
//			else {
//				Out_Str(Get_Type_Name(top), 1);
//			}
		} else {
			if (VAL_ERR_NUM(top) == RE_HALT) {
				// Interrupted (CTRL+C); reported the same way as in the REPL.
#ifdef COLOR_CONSOLE
				Out_Str(cb_cast("\x1B[35m(interrupted)\x1B[0m"), 1, TRUE);
#else
				Out_Str(cb_cast("(interrupted)"), 1, TRUE);
#endif
			} else {
#ifdef COLOR_CONSOLE 
				Out_Str(cb_cast("\x1B[1;35m"), 0, TRUE);
				Out_Value(top, 640, FALSE, 0, TRUE); // error FORMed
				Out_Str(cb_cast("\x1B[0m"), 0, TRUE);
#else
				Out_Value(top, 640, FALSE, 0); // error FORMed
#endif
//				if (VAL_ERR_NUM(top) > RE_THROW_MAX) {
//					Out_Str("** Note: use WHY? for more about this error", 1, TRUE);
//				}
			}
		}
	}
	// store last result in system/state/last-result
	last = Get_System(SYS_STATE, STATE_LAST_RESULT);
	*last = *top;
	POP_STATE(state, Saved_State);
	DSP = 0;
}


/***********************************************************************
**
*/	RL_API int RL_Event(REBEVT *evt)
/*
**	Appends an application event (e.g. GUI) to the event port.
**
**	Returns:
**		Returns TRUE if queued, or FALSE if event queue is full.
**	Arguments:
**		evt - A properly initialized event structure. The
**			contents of this structure are copied as part of
**			the function, allowing use of locals.
**	Notes:
**		Sets a signal to get REBOL attention for WAIT and awake.
**		To avoid environment problems, this function only appends
**		to the event queue (no auto-expand). So if the queue is full
**
***********************************************************************/
{
	REBVAL *event;

	// An event about a dead handle has no recipient - it is dropped, not
	// queued (and still reported as handled, so no one retries it).
	if (!Is_Live_Event_Handle(evt)) return 1;

	event = Append_Event();				// sets signal
	if (event) {						// null if no room left in series
		VAL_SET(event, REB_EVENT);		// (has more space, if we need it)
		event->data.event = *evt;
		return 1;
	}
	return 0;
}

/***********************************************************************
**
*/	RL_API int RL_Update_Event(REBEVT *evt)
/*
**	Updates an application event (e.g. GUI) to the event port.
**
**	Returns:
**		Returns 1 if updated, or 0 if event appended, and -1 if full.
**	Arguments:
**		evt - A properly initialized event structure. The
**			 model and type of the event are used to address 
**           the unhandled event in the queue, when it is found,
**           it will be replaced with this one
**
***********************************************************************/
{
	REBVAL *event;

	if (!Is_Live_Event_Handle(evt)) return 1;   // dropped, see RL_Event

	event = Find_Event(evt->model, evt->type, evt->ser);
	if (event) {
		event->data.event = *evt;
		return 1;
	}
	return RL_Event(evt) - 1;
}

RL_API void *RL_Make_Block(u32 size)
/*
**	Allocate a new block.
**
**	Returns:
**		A pointer to a block series.
**	Arguments:
**		size - the length of the block. The system will add one extra
**			for the end-of-block marker.
**	Notes:
**		Blocks are allocated with REBOL's internal memory manager.
**		Internal structures may change, so NO assumptions should be made!
**		Blocks are automatically garbage collected if there are
**		no references to them from REBOL code (C code does nothing.)
**		However, you can lock blocks to prevent deallocation. (?? default)
*/
{
	return Make_Block(size);
}

RL_API void RL_Expand_Series(REBSER *series, REBCNT index, REBCNT delta)
/*
**	Expand a series at a particular index point by the number
**	number of units specified by delta.
**
**	Returns:
**		
**	Arguments:
**		series - series to expand
**		index - position where to expand
**		delta - number of UNITS to expand from TAIL (keeping terminator)
*/
{
	Expand_Series(series, index, delta);
}


RL_API void *RL_Make_String(u32 size, int unicode)
/*
**	Allocate a new string or binary series.
**
**	Returns:
**		A pointer to a string or binary series.
**	Arguments:
**		size - the length of the string. The system will add one extra
**			for a null terminator (not strictly required, but good for C.)
**		unicode - set FALSE for ASCII/Latin1 strings, set TRUE for Unicode.
**	Notes:
**		Strings can be REBYTE or REBCHR sized (depends on R3 config.)
**		Strings are allocated with REBOL's internal memory manager.
**		Internal structures may change, so NO assumptions should be made!
**		Strings are automatically garbage collected if there are
**		no references to them from REBOL code (C code does nothing.)
**		However, you can lock strings to prevent deallocation. (?? default)
*/
{
	return unicode ? Make_Unicode(size) : Make_Binary(size);
}

RL_API void *RL_Make_Image(u32 width, u32 height)
/*
**	Allocate a new image of the given size.
**
**	Returns:
**		A pointer to an image series, or zero if size is too large.
**	Arguments:
**		width - the width of the image in pixels
**		height - the height of the image in lines
**	Notes:
**		Images are allocated with REBOL's internal memory manager.
**		Image are automatically garbage collected if there are
**		no references to them from REBOL code (C code does nothing.)
*/
{
	return Make_Image(width, height, FALSE);
}

RL_API int RL_Make_Vector(RXIARG *out, REBCNT type, REBINT cols, REBINT rows)
/*
**	Allocate a new vector series with the given element type and shape.
**
**	Returns:
**		1 on success, 0 on failure. On failure `out` is left untouched.
**		Fails if `type` is not a valid element type, if `cols` is
**		negative, if `rows` is less than 1 or too large to encode, or
**		if the total element count cannot be allocated.
**	Arguments:
**		out:  RXIARG to receive the vector (series, index and info)
**		type: element type, one of VTSI08..VTUI64, VTSF32 or VTSF64
**		cols: number of columns (0 makes an empty vector)
**		rows: number of rows; 1 for an unshaped (plain) vector
**	Notes:
**		Contents are zero-filled. The element type and row count are
**		encoded together in `out->vector.info`; use the RXI_VECTOR_*
**		macros (reb-ext.h) rather than unpacking it by hand.
**		The VT* numbering is part of the extension ABI and must not
**		be reordered.
**
**		A vector with more than one row is length-locked, matching
**		vectors shaped from Rebol: rows travel with the value while the
**		buffer length is shared, so APPEND/INSERT/CLEAR on it will error.
**
**		Allocated with REBOL's internal memory manager and garbage
**		collected once no REBOL value references it. Until the returned
**		RXIARG reaches REBOL, nothing references the series -- do not
**		call other RL_ functions that may allocate in between.
*/
{
	// Arguments come from third-party C -- validate before they reach the
	// jump tables, where a bad type would be called as a function pointer.
	if (type >= VT_MAX || type == VTSF08 || type == VTSF16) return 0;
	if (cols < 0 || rows < 1) return 0;
	if ((REBCNT)rows > VECT_INFO_ROWS_MAX) return 0;   // must survive the shift

	REBSER *ser = Make_Vector_Series(cols, VECT_WIDE(type), rows);
	if (!ser) return 0;

	// Match Set_Vector_Shape: a shaped vector's buffer is length-locked,
	// because rows lives in the value while tail is shared.
	if (rows > 1) SERIES_SET_FLAG(ser, SER_SIZEP);

	out->vector.series = ser;
	out->vector.index = 0;
	out->vector.info = (type & VECT_INFO_TYPE_MASK) | (rows << VECT_INFO_ROWS_SHIFT);
	return 1;
}

RL_API void RL_Protect_GC(REBSER *series, u32 flags)
/*
**	Protect memory from garbage collection.
**
**	Returns:
**		nothing
**	Arguments:
**		series - a series to protect (block, string, image, ...)
**		flags - set to 1 to protect, 0 to unprotect
**	Notes:
**		You should only use this function when absolutely necessary,
**		because it bypasses garbage collection for the specified series.
**		Meaning: if you protect a series, it will never be freed.
**		Also, you only need this function if you allocate several series
**		such as strings, blocks, images, etc. within the same command
**		and you don't store those references somewhere where the GC can
**		find them, such as in an existing block or object (variable).
*/
{
	(flags == 1) ? SERIES_SET_FLAG(series, SER_KEEP) : SERIES_CLR_FLAG(series, SER_KEEP);
}

RL_API int RL_Get_String(REBSER *series, u32 index, void **str, REBOOL needs_wide)
/*
**	Obtain a pointer into a string, as UTF-8 bytes or as wide (UTF-16) units.
**
**	Returns:
**		The length and kind of the string: len < 0 means -len UTF-8 bytes,
**		len > 0 means len 16-bit units (REBUNI).
**  Arguments:
**		series - string series pointer
**		index - index from beginning (zero-based, in bytes for UTF-8)
**		str   - receives a pointer to the first byte or unit
**		needs_wide - a wide string is required
**	Notes:
**		Strings are UTF-8, and without needs_wide the pointer is into the
**		series itself. With needs_wide it points into a temporary UTF-16
**		copy (terminated, in native byte order; characters past U+FFFF are
**		surrogate pairs), which is not referenced by anything and lives only
**		until the next garbage collection. The caller's series is never
**		changed. Strings are allowed to move in memory, so copy the data if
**		it is needed later.
*/
{	// ret: len or -len
	int len = (index >= series->tail) ? 0 : series->tail - index;
	REBSER *wide;
#ifdef ENDIAN_LITTLE
	REBFLG little_endian = TRUE;
#else
	REBFLG little_endian = FALSE;
#endif

	if (!BYTE_SIZE(series)) {
		// A wide series (only temporary ones are made now) - as it is.
		*str = UNI_SKIP(series, index);
		return len;
	}
	if (!needs_wide) {
		*str = BIN_SKIP(series, index);
		return -len;
	}
	// A copy - widening the series itself would break the UTF-8 string.
	wide = UTF8_To_UTF16(NULL, BIN_SKIP(series, index), len, little_endian);
	*str = BIN_HEAD(wide);
	return SERIES_TAIL(wide) / sizeof(REBUNI);
}

RL_API int RL_Get_UTF8_String(REBSER *series, u32 index, void **str)
/*
**	Obtain a pointer into an UTF8 encoded string.
**
**	Returns:
**		The length of string is bytes.
**  Arguments:
**		series - string series pointer
**		index - index from beginning (zero-based)
**		str   - pointer to first character
**	Notes:
**		Strings are allowed to move in memory. Therefore, you will want
**		to make a copy of the string if needed.
**
**	All strings are UTF-8, so the pointer is into the series itself; only
**	a (temporary) wide series is converted, into a copy which lives until
**	the next garbage collection.
*/
{
	int len = (index >= series->tail) ? 0 : series->tail - index;

	if (BYTE_SIZE(series)) {
		*str = BIN_SKIP(series, index);
	}
	else {
		REBSER *ser = Encode_UTF8_String((void*)UNI_SKIP(series, index), len, TRUE, 0);
		*str = BIN_HEAD(ser);
		len = BIN_LEN(ser);
	}

	return len;
}

RL_API u32 RL_Map_Word(REBYTE *string)
/*
**	Given a word as a string, return its global word identifier.
**
**	Returns:
**		The word identifier that matches the string.
**	Arguments:
**		string - a valid word as a UTF-8 encoded string.
**	Notes:
**		Word identifiers are persistent, and you can use them anytime.
**		If the word is new (not found in master symbol table)
**		it will be added and the new word identifier is returned.
*/
{
	return Make_Word(string, 0);
}

RL_API u32 *RL_Map_Words(REBSER *series)
/*
**	Given a block of word values, return an array of word ids.
**
**	Returns:
**		An array of global word identifiers (integers). The [0] value is the size.
**	Arguments:
**		series - block of words as values (from REBOL blocks, not strings.)
**	Notes:
**		Word identifiers are persistent, and you can use them anytime.
**		The block can include any kind of word, including set-words, lit-words, etc.
**		If the input block contains non-words, they will be skipped.
**		The array is allocated with OS_MAKE and you can OS_FREE it any time.
*/
{
	REBCNT i = 1;
	u32 *words;
	REBVAL *val = BLK_HEAD(series);

	words = OS_Make((series->tail+2) * sizeof(u32));

	for (; NOT_END(val); val++) {
		if (ANY_WORD(val)) words[i++] = VAL_WORD_CANON(val);
	}

	words[0] = i;
	words[i] = 0;

	return words;
}

RL_API REBYTE *RL_Word_String(u32 word)
/*
**	Return a string related to a given global word identifier.
**
**	Returns:
**		A copy of the word string, null terminated.
**	Arguments:
**		word - a global word identifier
**	Notes:
**		The result is a null terminated copy of the name for your own use.
**		The string is always UTF-8 encoded (chars > 127 are encoded.)
**		Word ids received from Rebol are canonical, so their string may
**		have a different spelling/casing than in the data; the exact
**		spelling's id comes from RL_Get_Word_Sym or RL_Get_Field_Sym.
**		The string is allocated with OS_MAKE and you can OS_FREE it any time.
*/
{
	REBYTE *s1, *s2;
	s1 = Get_Sym_Name(word);
	s2 = OS_Make(strlen(cs_cast(s1)) + 1);
	strcpy(s_cast(s2), cs_cast(s1));
	return s2;
}

RL_API u32 RL_Find_Word(u32 *words, u32 word)
/*
**	Given an array of word ids, return the index of the given word.
**
**	Returns:
**		The index of the given word or zero.
**	Arguments:
**		words - a word array like that returned from MAP_WORDS (first element is size)
**		word - a word id
**	Notes:
**		The first element of the word array is the length of the array.
*/
{
	REBCNT n = 0;

	if (words == 0) return 0;

	for (n = 1; n < words[0]; n++) {
		if (words[n] == word) return n;
	}
	return 0;
}

RL_API REBUPT RL_Series(REBSER *series, REBCNT what)
/*
**	Get series information.
**
**	Returns:
**		Returns information related to a series.
**	Arguments:
**		series - any series pointer (string or block)
**		what - indicates what information to return (see RXI_SER enum)
**	Notes:
**		Invalid what arg nums will return zero.
*/
{
	switch (what) {
	case RXI_SER_DATA: return (REBUPT)SERIES_DATA(series);
	case RXI_SER_TAIL: return SERIES_TAIL(series);
	case RXI_SER_LEFT: return SERIES_AVAIL(series);
	case RXI_SER_SIZE: return SERIES_REST(series);
	case RXI_SER_WIDE: return SERIES_WIDE(series);
	}
	return 0;
}

RL_API REBU32 RL_Get_Char(REBSER *series, u32 index, u32 *next)
/*
**	Get a character from a string.
**
**	Returns:
**		The Unicode code point at index, or -1 (NOT_FOUND) when index is
**		at or past the tail, or inside a character.
**	Arguments:
**		series - string series pointer
**		index - zero based byte index of the character (UTF-8)
**		next  - receives the index of the following character (may be NULL)
**	Notes:
**		Invalid UTF-8 is returned as U+FFFD. A (temporary) wide series is
**		indexed by units.
*/
{
	const REBYTE *bp, *src;
	REBCNT len;
	REBU32 chr;

	if (index >= series->tail) return NOT_FOUND;
	if (!BYTE_SIZE(series)) {
		if (next) *next = index + 1;
		return UNI_HEAD(series)[index];
	}
	bp = BIN_SKIP(series, index);
	if ((*bp & 0xC0) == 0x80) return NOT_FOUND;   // no character starts here
	src = bp;
	len = series->tail - index;                    // bounded by the tail, not by NUL
	chr = UTF8_Decode_Codepoint(&src, &len);
	if (chr == UNI_ERROR) chr = UNI_REPLACEMENT_CHAR;
	if (next) *next = index + (u32)(src - bp);
	return chr;
}

RL_API u32 RL_Set_Char(REBSER *series, u32 index, u32 chr)
/*
**	Store a character into a string.
**
**	Returns:
**		The byte index after the stored character, or -1 (NOT_FOUND) when
**		refused: index inside a character, chr not a valid code point, a
**		protected series, or a size change of a fixed-size series.
**	Arguments:
**		series - string series pointer (UTF-8)
**		index - zero based byte index of the character to replace; at or
**			past the tail, the character is appended
**		chr   - the Unicode code point
*/
{
	REBYTE buf[4];
	REBCNT size;

	if (!BYTE_SIZE(series) || IS_PROTECT_SERIES(series)) return NOT_FOUND;
	if (chr > 0x10FFFF || (chr >= 0xD800 && chr <= 0xDFFF)) return NOT_FOUND;
	size = UTF8_Codepoint_Size(chr);

	if (index >= series->tail) {
		if (IS_FIXED_SIZE(series)) return NOT_FOUND;
		index = series->tail;
		Encode_UTF8_Char(buf, chr);
		Append_Bytes_Len(series, buf, size);       // also terminates
	}
	else {
		if ((BIN_HEAD(series)[index] & 0xC0) == 0x80) return NOT_FOUND;
		if (IS_FIXED_SIZE(series) && size != UTF8_Next_Char_Size(BIN_HEAD(series), index))
			return NOT_FOUND;
		UTF8_Replace_Codepoint(series, index, chr);
	}
	if (chr > 0x7F) UTF8_SERIES(series);
	return index + size;
}

RL_API int RL_Get_Value_Resolved(REBSER *series, u32 index, RXIARG *result)
/*
**	Get a value from a block. If value is WORD or PATH, than its value is resolved.
**
**	Returns:
**		Datatype of value or zero if index is past tail.
**		(RXT_UNSUPPORTED for a type extensions cannot receive)
**	Arguments:
**		series - block series pointer
**		index - index of the value in the block (zero based)
**		result - set to the value of the field
*/
{
	REBVAL *value;
	if (index >= series->tail) return 0;
	value = BLK_SKIP(series, index);
	switch (VAL_TYPE(value)) {
	case REB_WORD:
	case REB_GET_WORD:
		
		value = Get_Var(value);
		//printf("resolved type: %u\n", VAL_TYPE(value));
		break;
	case REB_PATH:
	case REB_GET_PATH:
		Do_Path(&value, NULL);
		value = DS_TOP; // only safe for short time!
		break;
	}
	*result = Value_To_RXI(value);
	return Reb_To_RXT[VAL_TYPE(value)];
}

RL_API int RL_Get_Value(REBSER *series, u32 index, RXIARG *result)
/*
**	Get a value from a block.
**
**	Returns:
**		Datatype of value (RXT_UNSUPPORTED for a type extensions cannot receive), or zero if index is past tail.
**	Arguments:
**		series - block series pointer
**		index - index of the value in the block (zero based)
**		result - set to the value of the field
*/
{
	REBVAL *value;
	if (index >= series->tail) return 0;
	value = BLK_SKIP(series, index);
	*result = Value_To_RXI(value);
	return Reb_To_RXT[VAL_TYPE(value)];
}

RL_API int RL_Set_Value(REBSER *series, u32 index, RXIARG val, int type)
/*
**	Set a value in a block.
**
**	Returns:
**		TRUE if index past end and value was appended to tail of block,
**		FALSE if an existing value was replaced,
**		-1 if refused: a protected series, an append to a fixed-size one,
**		a map's key or a value of a removed key (only values of existing
**		keys may be set in a map), or an invalid value.
**	Arguments:
**		series - block series pointer
**		index - index of the value in the block (zero based)
**		val  - new value for field
**		type - datatype of value
**	Notes:
**		A map's series also holds removed entries (with a none value).
*/
{
	REBVAL value = {0};

	if (IS_PROTECT_SERIES(series)) return -1;
	if (index >= series->tail && IS_FIXED_SIZE(series)) return -1;
	if (IS_MAP_SERIES(series)) {
		// Keys are hashed: only the value of an existing key may change.
		if (!(index & 1) || index >= series->tail
			|| VAL_MAP_REMOVED(BLK_SKIP(series, index - 1))) return -1;
	}
	if (!Is_Valid_RXI(&val, type)) return -1;

	DROP_SERIES_HASH(series);   // a hash! table would be stale
	RXI_To_Value(&value, val, type);
	if (index >= series->tail) {
		Append_Val(series, &value);
		return TRUE;
	}
	*BLK_SKIP(series, index) = value;
	return FALSE;
}

RL_API u32 *RL_Words_Of_Object(REBSER *obj)
/*
**	Returns information about the object.
**
**	Returns:
**		Returns an array of words used as fields of the object.
**	Arguments:
**		obj  - object pointer (e.g. from RXA_OBJECT)
**	Notes:
**		Returns a word array similar to MAP_WORDS (first element is size).
**		The array is allocated with OS_MAKE. You can OS_FREE it any time.
*/
{
	REBCNT index;
	u32 *words;
	REBVAL *syms;

	syms = FRM_WORD(obj, 1);
	words = OS_Make((obj->tail + 1) * sizeof(u32));
	for (index = 1; index < obj->tail; syms++, index++) {
		words[index] = VAL_BIND_CANON(syms);
	}
	words[0] = index;
	words[index] = 0;
	return words;
}

RL_API int RL_Get_Field(REBSER *obj, u32 word, RXIARG *result)
/*
**	Get a field value (context variable) of an object.
**
**	Returns:
**		Datatype of value (RXT_UNSUPPORTED for a type extensions cannot receive),
**		or zero if the word is not found.
**	Arguments:
**		obj  - object pointer (e.g. from RXA_OBJECT)
**		word - global word identifier (integer)
**		result - gets set to the value of the field
*/
{
	REBVAL *value;
	if (!(word = Find_Word_Index(obj, word, FALSE))) return 0;
	value = BLK_SKIP(obj, word);
	*result = Value_To_RXI(value);
	return Reb_To_RXT[VAL_TYPE(value)];
}

RL_API int RL_Set_Field(REBSER *obj, u32 word, RXIARG val, int type)
/*
**	Set a field (context variable) of an object.
**
**	Returns:
**		The type arg, or zero if word not found in object or if field is protected.
**	Arguments:
**		obj  - object pointer (e.g. from RXA_OBJECT)
**		word - global word identifier (integer)
**		val  - new value for field
**		type - datatype of value
*/
{
	if (!Is_Valid_RXI(&val, type)) return 0;
	if (!(word = Find_Word_Index(obj, word, FALSE))) return 0;
	if (VAL_PROTECTED(FRM_WORDS(obj)+word)) return 0; //	Trap1(RE_LOCKED_WORD, word);
	RXI_To_Value(FRM_VALUES(obj)+word, val, type);
	return type;
}

RL_API int RL_Callback(RXICBI *cbi)
/*
**	Evaluate a REBOL callback function, either synchronous or asynchronous.
**
**	Returns:
**		Sync callback: type of the result, or 0 with the RXE_ code in cbi->result
**		Async callback: true if queued (false: the cbi is the caller's to free)
**	Arguments:
**		cbi - callback information including special option flags,
**			object pointer (where function is located), function name
**			as global word identifier (within above object), argument list
**			passed to callback (see notes below), and result value.
**	Notes:
**		The flag value will determine the type of callback. It can be either
**		synchronous, where the code will re-enter the interpreter environment
**		and call the specified function, or asynchronous where an EVT_CALLBACK
**		event is queued, and the callback will be evaluated later when events
**		are processed within the interpreter's environment.
**		For asynchronous callbacks, the cbi and the args array must be managed
**		because the data isn't processed until the callback event is
**		handled. Therefore, these cannot be allocated locally on
**		the C stack; they should be dynamic (or global if so desired.)
**		See c:extensions-callbacks
*/
{
	REBEVT evt;

	// Synchronous callback?
	if (!GET_FLAG(cbi->flags, RXC_ASYNC)) {
		REBOL_STATE state;
		REBINT n;

		// An error must not unwind through the extension's C code: catch
		// it here and report it as RXE_FAILED (the error itself is kept in
		// system/state/last-error). HALT and QUIT still stop everything.
		PUSH_STATE(state, Saved_State);
		if (SET_JUMP(state)) {
			POP_STATE(state, Saved_State);
			Catch_Error(DS_NEXT);
			*Get_System(SYS_STATE, STATE_LAST_ERROR) = *DS_NEXT;
			SET_EXT_ERROR(&cbi->result, RXE_FAILED);
			return 0;
		}
		SET_STATE(state, Saved_State);
		n = Do_Callback(cbi->obj, cbi->word, cbi->args, &(cbi->result));
		POP_STATE(state, Saved_State);
		return n;
	}

	if (!Add_Pending_Callback(cbi)) return 0;

	CLEARS(&evt);
	evt.type = EVT_CALLBACK;
	evt.model = EVM_CALLBACK;
	evt.ser = (void*)cbi;
	SET_FLAG(cbi->flags, RXC_QUEUED);

	if (RL_Event(&evt)) return 1;
	// Queue full - not queued, so not pending either.
	Take_Pending_Callback(cbi);
	CLR_FLAG(cbi->flags, RXC_QUEUED);
	return 0;
}

RL_API REBCNT RL_Encode_UTF8(REBYTE *dst, REBINT max, void *src, REBCNT *len, REBFLG uni, REBFLG opts)
/*
**	Encode the unicode into UTF8 byte string.
**		
**	Returns:
**		Number of source chars used.
**		Updates len for dst bytes used.
**		Does not add a terminator.
**	Arguments:
**		max  - The maximum size of the result (UTF8).
**		uni  - Source string can be byte or unichar sized (uni = TRUE);
**		opts - Convert LF/CRLF
*/
{
	return Encode_UTF8(dst, max, src, len, uni, opts);
}

RL_API REBSER* RL_Encode_UTF8_String(void *src, REBCNT len, REBFLG uni, REBFLG opts)
/*
**	Encode the unicode into UTF8 byte string.
**
**	Returns:
**		Rebol series value with an UTF8 encoded data.
**	Arguments:
**		src  - series as a REBYTE or REBUNI.
**		len  - number of source bytes to convert.
**		uni  - Source string can be byte or unichar sized (uni = TRUE);
**		opts - Convert LF/CRLF
*/
{
	return Encode_UTF8_String(src, len, uni, opts);
}

RL_API REBSER* RL_Decode_UTF_String(REBYTE *src, REBCNT len, REBINT utf, REBFLG ccr, REBFLG uni)
/*
**	Decode the UTF8 encoded data into Rebol series.
**
**	Returns:
**		Rebol series with char size 1 or 2
**	Arguments:
**		src  - UTF8 encoded data
**		len  - number of source bytes to convert.
**		utf  - is 0, 8, +/-16, +/-32.
**		ccr  - Convert LF/CRLF
**		uni  - keep uni version even for plain ascii
**
**  Note:
**		uni is not used anymore! Instead there is REBCNT err,
**		which is used to report error position. But not used here,
**		because this function may be used by old extensions:/
*/
{
	return Decode_UTF_String(src, len, utf, ccr, NULL);
}

/***********************************************************************
**
*/	RL_API REBCNT RL_Register_Handle(const REBYTE *name, REBCNT size, void* free_func)
/*
**	Stores handle's specification (required data size and optional free callback.
**
**	Returns:
**		symbol id of the word (whether found or new), or NOT_FOUND when
**		the name is invalid or registered with another size or free_func.
**	Arguments:
**		name      - handle's name as a c-string (length is being detected)
**		size      - size of needed memory to handle
**		free_func - custom function to be called when handle is released
**
***********************************************************************/
{
	REBCNT sym;
	REBCNT len;
	REBCNT idx;

	// Convert C-string to Rebol word
	len = LEN_BYTES(name);
	sym = Scan_Word(name, len);
	if (!sym) return NOT_FOUND; //TODO: use different value if word is invalid?
	idx = Register_Handle(sym, size, (REB_HANDLE_FREE_FUNC)free_func);
	return (idx == NOT_FOUND) ? NOT_FOUND : sym;
}

RL_API REBHOB* RL_Make_Handle_Context(REBCNT sym)
/*
**	Allocates memory large enough to hold given handle's id
**
**	Returns:
**		A pointer to a Rebol's handle value.
**	Arguments:
**		sym - handle's word id
**
***********************************************************************/
{
	return Make_Handle_Context(sym);
}

RL_API void RL_Free_Handle_Context(REBHOB *hob)
/*
**	Frees memory of given handle's context
**
**	Returns:
**		nothing
**	Arguments:
**		hob - handle's context
**	Notes:
**		The resources are released now, but the context itself stays
**		allocated until no value refers to it. A released handle can
**		therefore never be mistaken for a handle created later.
**
***********************************************************************/
{
	Release_Hob(hob);
}


RL_API REBCNT RL_Decode_UTF8_Char(const REBYTE *str, REBCNT *len)
/*
**	Converts a single UTF8 code-point (to 32 bit).
**
**	Returns:
**		32 bit character code
**	Arguments:
**		src  - UTF8 encoded data
**		len  - number of source bytes consumed.
*/
{
	return  UTF8_Decode_Codepoint(&str, len);
}

/***********************************************************************
**
*/	RL_API REBCNT RL_Register_Handle_Spec(const REBYTE *name, REBHSP *spec, u32 spec_size)
/*
**	Stores handle's specification (required data size and optional callbacks).
**  It's an extended version of old RL_Register_Handle function.
**
**	Returns:
**		symbol id of the word (whether found or new), or NOT_FOUND when
**		the name is invalid, is registered with another spec, the spec has
**		fields this core does not know (see below), or there is no memory.
**		The same spec registered again (e.g. the extension loaded twice)
**		returns the same id.
**	Arguments:
**		name      - handle's name as a c-string (length is being detected)
**		spec      - Handle's specification:
**                  * size of needed memory to handle,
**                  * reserved flags
**                  * release function
**                  * get path accessor
**                  * set path accessor
**                  * mold function
**		spec_size - sizeof(REBHSP) as the caller sees it
**	Notes:
**		A spec from an older extension is shorter: the missing fields are
**		taken as unset. One from a newer extension is longer: it is refused
**		when any field this core does not know is set, because the extension
**		would rely on something which is silently ignored.
**
***********************************************************************/
{
	REBHSP known = {0};
	REBCNT sym;
	REBCNT len;
	REBCNT idx;
	REBCNT n;

	if (!spec) return NOT_FOUND;
	if (spec_size > sizeof(REBHSP)) {
		const REBYTE *extra = (const REBYTE *)spec + sizeof(REBHSP);
		for (n = 0; n < spec_size - sizeof(REBHSP); n++)
			if (extra[n]) return NOT_FOUND;
	}
	CLEARS(&known);
	COPY_MEM(&known, spec, MIN(spec_size, (u32)sizeof(REBHSP)));

	// Convert C-string to Rebol word
	len = LEN_BYTES(name);
	sym = Scan_Word(name, len);
	if (!sym) return NOT_FOUND; //TODO: use different value if word is invalid?
	idx = Register_Handle_Spec(sym, &known);
	return (idx == NOT_FOUND) ? NOT_FOUND : sym;
}


/***********************************************************************
**
*/	RL_API REBSER* RL_To_Local_Path(RXIARG *file, REBFLG full, REBFLG utf8)
/*
**	Convert REBOL filename to a local filename.
**
**	Returns:
**		A new series with the converted path or 0 on error.
**	Arguments:
**		file - Rebol file as an extension argument (series + index)
**		full - prepend current directory
**		utf8 - convert to UTF-8 if needed
**
***********************************************************************/
{
	REBSER *ser   = file->series;
	REBLEN  index = file->index;

	if (!ser || index > SERIES_TAIL(ser)) return 0;
	if (!BYTE_SIZE(ser)) {
	//	puts("RL_To_Local_Path expects UTF8 encode input!");
		return NULL;
	}

	ser = To_Local_Path(SERIES_SKIP(ser, index), SERIES_TAIL(ser)-index, !utf8, full);
	return ser;
}

/***********************************************************************
**
*/	RL_API REBSER* RL_To_Rebol_Path(void *src, REBCNT len, REBINT uni)
/*
**	Convert local filename to a REBOL filename.
**
**	Returns:
**		A new series with the converted path or 0 on error.
**	Arguments:
**		ser - series as a REBYTE or REBUNI.
**		len - number of source bytes consumed.
**		uni - if series is REBYTE (0) or REBUNI (1)
**
***********************************************************************/
{
	return To_REBOL_Path(src, len, uni, 0);
}

/***********************************************************************
**
*/	RL_API REBSER* RL_Struct_Spec(REBCNT id)
/*
**	Get struct specification.
**
**	Returns:
**		Returns a struct specification data.
**	Arguments:
**		id - unique struct id (counted as a hash of the specification)
*/
{
	REBVAL *struct_specs = Get_System(SYS_CATALOG, CAT_STRUCTS);
	REBVAL key;
	REBCNT n;
	SET_INTEGER(&key, id);
	n = Find_Entry(VAL_SERIES(struct_specs), &key, 0, TRUE);
	if (n == NOT_FOUND) return 0;
	return VAL_SERIES(VAL_BLK_SKIP(struct_specs, n));
}

/***********************************************************************
**
*/	RL_API REBCNT RL_Encode_UTF8_Char(REBYTE *dst, REBU32 chr)
/*
**	Converts a single char to UTF8 code-point.
**
**	Returns:
**		Returns length of char stored in dst
**	Arguments:
**		dst  - UTF8 encoded data
**		chr  - Unicode character.
*/
{
	return  Encode_UTF8_Char(dst, chr);
}

/***********************************************************************
**
*/	RL_API void* RL_Mem_Alloc(void *opaque, size_t size)
/*
**	Allocates memory either using a memory pool or standard dynamic memory allocation.
**	It keeps info about this memory and checks if memory use is not over policy.
**	Such allocated memory must be freed using `RL_Mem_Free` function!
**
**	Returns:
**		Pointer to the newly allocated memory
**	Arguments:
**		opaque  - unused
**		size    - required memory size
*/
{
	return Make_Managed_Mem(opaque, size);
}

/***********************************************************************
**
*/	RL_API void RL_Mem_Free(void* opaque, void* address)
/*
**	Frees memory allocated using the `RL_Mem_Alloc` function.
**
**	Returns:
**		nothing
**	Arguments:
**		opaque  - unused
**		address - memory address to be freed
*/
{
	Free_Managed_Mem(opaque, address);
}

/***********************************************************************
**
*/	RL_API int RL_Register_Compress_Method(const REBYTE* name, COMPRESS_FUNC encoder, DECOMPRESS_FUNC decoder)
/*
**	Register external compression functions.
**
**	Returns:
**		TRUE if succesfully registered.
**	Arguments:
**		name - null ternimanted name of the compression method
**		encoder - external compress function
*/
{
	REBCNT sym = Make_Word(name, 0);
	return Register_Compress_Method(sym, encoder, decoder);
}

static REBFLG Struct_Info(RXIARG *arg, RXISTRU *out) {
	REBSER *data;
	REBSER *spec;
	REBSTI *info;

	if (!out) return FALSE;
	CLEARS(out);
	if (!arg || !(data = arg->structure.series)) return FALSE;

	spec = RL_Struct_Spec(arg->structure.id);
	if (!spec || !spec->series) return FALSE;

	info = (REBSTI *)BLK_HEAD(spec->series);

	// A malformed or hostile RXIARG must not become an out of bounds write.
	// The data series of a struct is a byte series, but a view into a vector
	// of structs uses the vector's series, whose tail counts ELEMENTS (the
	// element size is kept as the series width) - so compare in bytes.
	if ((REBU64)arg->structure.offset + (REBU64)info->size
		> (REBU64)SERIES_TAIL(data) * SERIES_WIDE(data)) return FALSE;

	out->data   = BIN_SKIP(data, arg->structure.offset);
	out->size   = info->size;
	out->count  = info->count;
	out->id     = info->id;
	out->flags  = info->flags;
	out->fields = spec->series;
	return TRUE;
}
/***********************************************************************
**
*/	RL_API REBFLG RL_Struct_Info(RXIARG *arg, RXISTRU *out, u32 out_size)
/*
**	Resolve a struct argument into a directly usable description.
**
**	A struct value is a view into a shared data series, so its size and
**	flags live in the specification, not in the series. This performs the
**	spec lookup once and validates that the view fits into the data.
**
**	Returns:
**		TRUE when the argument describes a usable struct, else FALSE
**		(no data series, unknown spec id, or the view runs past the data).
**	Arguments:
**		arg - struct argument as received in a command frame
**		out - filled with data pointer, size, count, id, flags, field list
**		out_size - sizeof(RXISTRU) as the caller sees it; no more than
**		           that is written
**
***********************************************************************/
{
	RXISTRU info;
	REBFLG  ok;

	if (!out) return FALSE;
	ok = Struct_Info(arg, &info);   // clears info on failure too
	COPY_MEM(out, &info, MIN(out_size, (u32)sizeof(RXISTRU)));
	return ok;
}


static REBFLG Make_Struct(RXIARG *out, REBCNT id, RXISTRU *info) {
	REBSER *spec;
	REBSER *fields;
	REBSER *data;
	REBSTI *sti;

	if (!out) return FALSE;
	if (info) CLEARS(info);

	spec = RL_Struct_Spec(id);
	if (!spec || !spec->series) return FALSE;

	fields = spec->series;
	sti    = (REBSTI *)BLK_HEAD(fields);
	if (sti->size == 0) return FALSE;

	// The struct always owns its data. Make_Binary clears the memory - see
	// the note above, this is what makes a value-holding struct safe here.
	data = Make_Binary(sti->size);
	BARE_SERIES(data); // values in it are marked by Mark_Struct, not as a block
	LABEL_SERIES(data, "struct_data");
	SERIES_TAIL(data) = sti->size;
	// Remember the root field list in the (otherwise unused) series link so
	// that the GC can mark ALL values in the data, even when they are later
	// reached only from a view into a nested part. Same as MT_Struct does
	// via STRUCT_DATA_ROOT(), which needs a REBSTU we do not have here.
	data->series = fields;

	out->structure.series = data;
	out->structure.offset = 0;
	out->structure.id     = sti->id;

	if (info) {
		info->data   = BIN_HEAD(data);
		info->size   = sti->size;
		info->count  = sti->count;
		info->id     = sti->id;
		info->flags  = sti->flags;
		info->fields = fields;
	}
	return TRUE;
}
/***********************************************************************
**
*/	RL_API REBFLG RL_Make_Struct(RXIARG *out, REBCNT id, RXISTRU *info, u32 info_size)
/*
**	Create a new struct value of an already registered specification.
**
**	The specification must already exist in system/catalog/structs, where
**	Prepare_Struct interns it when Rebol code evaluates `make struct!
**	[...]` - so an extension instantiates a shape its own module declared
**	rather than defining one in C. The data series is allocated zeroed and
**	is owned by the struct.
**
**	The zeroing is required, not incidental: a zeroed `rebval!` field reads
**	as END, which get_scalar reports as none and Mark_Struct_Fields skips.
**	Uninitialized bytes there would be marked by the GC as garbage values.
**
**	Like RL_Make_String and RL_Make_Block, the result is protected from the
**	GC only as a recently allocated series. Store it into a command frame
**	argument and return it; do not hold it across a large number of other
**	allocations.
**
**	Returns:
**		TRUE when the struct was created, else FALSE (unknown spec id or
**		a zero-sized specification).
**	Arguments:
**		out  - command frame argument which receives the new struct
**		id   - spec id (hash of the specification block)
**		info - filled like RL_Struct_Info; may be NULL
**		info_size - sizeof(RXISTRU) as the caller sees it (ignored when
**		            info is NULL)
**
***********************************************************************/
{
	RXISTRU full;
	REBFLG  ok = Make_Struct(out, id, &full);  // fills full, or clears it
	if (info) COPY_MEM(info, &full, MIN(info_size, (u32)sizeof(RXISTRU)));
	return ok;
}


/***********************************************************************
**
*/	RL_API void* RL_Alloc(size_t size)
/*
**	Allocate memory that the interpreter itself may free.
**
**	Unlike RL_Mem_Alloc, this is the interpreter's plain accounted
**	allocator - the same one used internally by Make_Mem - so a buffer
**	handed back to the core (for example a codec's output, freed by
**	DO-CODEC with a known size) must come from here, not from
**	RL_Mem_Alloc, whose result carries a hidden header and may live in
**	a memory pool. Free with RL_Free and the size passed to RL_Alloc.
**
**	Returns:
**		Pointer to uninitialized memory, or 0 on failure.
**	Arguments:
**		size - number of bytes
*/
{
	return Make_Mem(size);
}

/***********************************************************************
**
*/	RL_API void RL_Free(void *mem, size_t size)
/*
**	Frees memory allocated with RL_Alloc. The size must match.
**
**	Returns:
**		nothing
**	Arguments:
**		mem  - pointer to initialized memory
**		size - number of bytes
*/
{
	Free_Mem(mem, size);
}

/***********************************************************************
**
*/	RL_API int RL_Register_Device(REBDEV *dev, u32 dev_size)
/*
**	Add a device to the device table at run time.
**
**	Returns:
**		The assigned device id (>= RDI_MAX), or a negative RDR_ code:
**		RDR_TABLE_FULL, RDR_BAD_DEVICE or RDR_BAD_REBDEV.
**	Arguments:
**		dev      - device structure, usually from DEFINE_DEV
**		dev_size - sizeof(REBDEV) as the caller sees it
**	Notes:
**		The device and its command table must stay valid for the life
**		of the process - devices cannot be unregistered, so a library
**		which registers one must not be unloaded.
**
**		Pass the id as req->device to reach the device; events are
**		posted with EVM_DEVICE and evt.req, as for built-in devices.
*/
{
	return OS_Register_Device(dev, dev_size);
}

/***********************************************************************
**
*/	RL_API REBREQ *RL_Port_State(REBSER *port, REBCNT device)
/*
**	Get the native request of a port, creating it if it does not exist.
**
**	This is the handle the event machinery recognizes: the request it
**	returns has req->port set, so an EVM_DEVICE event carrying it wakes
**	that port. An extension must not improvise one - Pending_Port reads
**	port/state as a REBREQ without checking the handle type, so a handle
**	of any other type parked there is read as a request.
**
**	Returns:
**		The port's request, or 0 if `port` is not a usable port frame.
**	Arguments:
**		port   - port frame, as received in a port! command argument
**		device - device id from RL_Register_Device
**	Notes:
**		The state holds the port's request followed by a second request
**		used internally by net ports for WRITE (see PORT_STATE_REQS in
**		c-port.c). The returned request is the first one; it has the size
**		sizeof(REBREQ), so a device needing more must keep it behind
**		req->handle, the way dev-midi.c does.
**
**		Allocating the handle can trap on out of memory, which longjmps
**		out of the extension - do not hold resources that only a return
**		would release across this call.
*/
{
	REBVAL *state;

	if (!Is_Port_Frame(port)) return 0;

	state = Use_Port_State_Handle(port, device);
	if (!state) return 0;
	return (REBREQ *)VAL_HANDLE_CONTEXT_DATA(state);
}

/***********************************************************************
**
*/	RL_API int RL_Do_Device(REBREQ *req, REBCNT command)
/*
**	Run a device command, as OS_Do_Device does for the built-in ports.
**
**	Returns:
**		=0 command succeeded
**		>0 command is pending (the request was attached for polling)
**		<0 command failed; req->error holds the code
**	Arguments:
**		req     - request, usually from RL_Port_State
**		command - RDC_ command code
**	Notes:
**		Only devices added by RL_Register_Device can be driven this way.
**		The built-in devices are reached through their own port schemes,
**		which apply the security policy (Secure_Port) before dispatching;
**		an extension must not route around that.
*/
{
	if (!req) return DR_ERROR;

	if (req->device < RDI_MAX) {
		req->error = RDE_NO_DEVICE;
		return DR_ERROR;
	}

	return OS_Do_Device(req, command);
}

RL_API REBINT RL_Form_Value(REBSER *dst, RXIARG val, REBCNT type, REBCNT limit, REBCNT flags)
/*
**	Form (or mold) a value into a UTF-8 string series.
**
**	Returns:
**		Number of bytes written, or -1 when dst is not a byte string or
**		the value is not valid.
**	Arguments:
**		dst   - target string; reset first unless RXF_APPEND is set
**		val   - the value, as RXIARG + its RXT_ type
**		limit - max bytes (0 = no limit); longer output is cut at a
**		        character boundary and ends with "..."
**		flags - RXF_MOLD: mold instead of form
**		        RXF_APPEND: append to dst instead of replacing it
**	Notes:
**		Uses the shared mold buffer, so it must not be called while
**		another mold is in progress (e.g. from a handle's mold callback).
*/
{
	REB_MOLD mo = {0};
	REBVAL value;
	REBCNT start, len;
	REBYTE *bp;

	if (!dst || !BYTE_SIZE(dst) || !Is_Valid_RXI(&val, type)) return -1;

	RXI_To_Value(&value, val, type);
	Reset_Mold(&mo);
	SET_FLAG(mo.opts, MOPT_INDENT);          // one line, no indentation
	// One byte over the limit, so that a cut can be told from an exact fit.
	mo.limit = (limit && limit < NO_LIMIT - 1) ? limit + 1 : NO_LIMIT;

	Mold_Value(&mo, &value, (flags & RXF_MOLD) != 0);

	len = SERIES_TAIL(mo.series);
	if (limit && len > limit) {
		bp  = BIN_HEAD(mo.series);
		len = limit;
		// Never cut a UTF-8 sequence: back off to its lead byte.
		while (len > 0 && (bp[len] & 0xC0) == 0x80) len--;
		SERIES_TAIL(mo.series) = len;
		Append_Bytes(mo.series, "...");
		len = SERIES_TAIL(mo.series);
	}

	start = (flags & RXF_APPEND) ? SERIES_TAIL(dst) : 0;
	SERIES_TAIL(dst) = start;
	Append_Bytes_Len(dst, BIN_HEAD(mo.series), len);   // also terminates
	if (IS_UTF8_SERIES(mo.series)) UTF8_SERIES(dst);
	return (REBINT)len;
}

/***********************************************************************
**
*/	RL_API REBFLG RL_Vector_Struct_Info(RXIARG *vec, REBCNT n, RXISTRU *out, u32 out_size)
/*
**	Describe an element of a vector of structs.
**
**	Returns:
**		TRUE when element n exists. FALSE when it does not, or when the
**		value is not a vector of structs.
**	Arguments:
**		vec      - vector argument as received in a command frame
**		n        - element, counted from the vector's index (zero based)
**		out      - filled like RL_Struct_Info: data of element n, size,
**		           count, id, flags and the field list
**		out_size - sizeof(RXISTRU) as the caller sees it
**	Notes:
**		For a vector of structs (even an empty one, or with n past its
**		tail) the spec fields are filled; data only for an existing
**		element. An element is a struct view into the vector's series:
**		series + offset (index + n) * size + id, which RL_Struct_Info
**		accepts. Vectors of structs never hold Rebol values.
*/
{
	RXISTRU info;
	REBSER *ser;
	REBSER *fields;
	REBSTI *sti;

	if (!out) return FALSE;
	CLEARS(&info);
	ser = vec ? vec->vector.series : NULL;
	if (ser
		&& VECT_IS_STRUCT(vec->vector.info & VECT_INFO_TYPE_MASK)
		&& NZ(fields = ser->series)          // NULL for numeric vectors
		&& FIELDS_INFO(fields)->size == SERIES_WIDE(ser)
	) {
		sti = FIELDS_INFO(fields);
		info.size   = sti->size;
		info.count  = sti->count;
		info.id     = sti->id;
		info.flags  = sti->flags;
		info.fields = fields;
		if ((REBU64)vec->vector.index + n < SERIES_TAIL(ser))
			info.data = SERIES_SKIP(ser, vec->vector.index + n);
	}
	COPY_MEM(out, &info, MIN(out_size, (u32)sizeof(RXISTRU)));
	return info.data != NULL;
}

/***********************************************************************
**
*/	RL_API int RL_Make_Struct_Vector(RXIARG *out, REBCNT id, REBINT cols, REBINT rows)
/*
**	Allocate a new vector of structs of an already registered specification.
**
**	Returns:
**		1 on success, 0 on failure (`out` is then left untouched): unknown
**		spec id, a spec holding Rebol values or larger than 255 bytes, cols
**		negative, rows less than 1 or too large, or no memory.
**	Arguments:
**		out:  RXIARG to receive the vector (series, index and info)
**		id:   spec id of the element (e.g. RXISTRU.id of a struct argument)
**		cols: number of elements per row (0 makes an empty vector)
**		rows: number of rows; 1 for an unshaped (plain) vector
**	Notes:
**		Elements are zero-filled. Like RL_Make_Vector, the result is GC
**		protected only as a recent allocation - return it right away.
*/
{
	REBSER *spec;
	REBVAL  vec;

	if (!out || cols < 0 || rows < 1) return 0;
	if ((REBCNT)rows > VECT_INFO_ROWS_MAX) return 0;   // must survive the shift
	spec = RL_Struct_Spec(id);
	if (!spec || !spec->series) return 0;
	// Refuses value-holding and oversized specs, and shapes like MAKE does.
	if (!Make_Vector_Struct(&vec, spec->series, cols, rows)) return 0;

	out->vector.series = VAL_SERIES(&vec);
	out->vector.index  = VAL_INDEX(&vec);
	out->vector.info   = VAL_VEC_INFO(&vec);
	return 1;
}

/***********************************************************************
**
*/	RL_API double RL_Money_To_Decimal(RXIARG *arg)
/*
**	Convert a money! argument to a decimal.
**
**	Returns:
**		The amount as a decimal (it may lose precision), 0.0 when arg is NULL.
**	Arguments:
**		arg - money! argument as received in a command frame
*/
{
	return arg ? deci_to_decimal(arg->money) : 0.0;
}


/***********************************************************************
**
*/	RL_API void RL_Decimal_To_Money(RXIARG *out, double d)
/*
**	Store a decimal into an argument as a money! value.
**
**	Returns:
**		nothing
**	Arguments:
**		out - argument to receive the value; set its type to RXT_MONEY
**		d   - the amount
*/
{
	if (out) out->money = decimal_to_deci(d);
}


/***********************************************************************
**
*/	RL_API REBFLG RL_Make_Error(RXIARG *out, const REBYTE *type, const REBYTE *id, RXIARG *args)
/*
**	Make an error of system/catalog/errors, to be raised with RXR_ERROR_VALUE.
**
**	Returns:
**		TRUE when made, FALSE for an unknown type or id, an id of another
**		category, a throw (code 0) category, or invalid arguments.
**	Arguments:
**		out  - receives the error! (set its type to RXT_ERROR)
**		type - category name, like "script" or "access"
**		id   - error id, like "invalid-arg"
**		args - up to 3 arguments in callback layout (RXI_COUNT and
**		       RXI_TYPE in element 0, values from element 1), or NULL
**	Notes:
**		The arguments are read before out is written, so out may be one
**		of the frame slots they come from.
*/
{
	REBSER *cats, *cat;
	REBVAL *val, *code;
	REBCNT type_sym, id_sym, tidx, iidx, n, count;
	REBINT dsp = DSP;
	REBSER *err;

	if (!out || !type || !id) return FALSE;
	if (!(type_sym = Scan_Word(type, LEN_BYTES(type)))) return FALSE;
	if (!(id_sym = Scan_Word(id, LEN_BYTES(id)))) return FALSE;

	cats = VAL_OBJ_FRAME(Get_System(SYS_CATALOG, CAT_ERRORS));
	if (!(val = Find_Word_Value(cats, type_sym)) || !IS_OBJECT(val)) return FALSE;
	cat = VAL_OBJ_FRAME(val);
	code = Find_Word_Value(cat, SYM_CODE);
	if (!code || !IS_INTEGER(code) || VAL_INT32(code) < 100) return FALSE; // no throws
	tidx = Find_Word_Index(cat, SYM_TYPE, FALSE);
	iidx = Find_Word_Index(cat, id_sym, FALSE);
	if (!tidx || iidx <= tidx) return FALSE;   // not an id of this category

	count = args ? RXI_COUNT(args) : 0;
	if (count > 3) return FALSE;
	for (n = 1; n <= count; n++)
		if (!Is_Valid_RXI(&args[n], RXI_TYPE(args, n))) return FALSE;

	// On the data stack, so they are safe from the GC while the error is made.
	for (n = 1; n <= count; n++) {
		DS_SKIP;
		RXI_To_Value(DS_TOP, args[n], RXI_TYPE(args, n));
	}
	// Same numbering as Find_Error_Info:
	err = Make_Error(VAL_INT32(code) + iidx - tidx - 1,
		count > 0 ? DS_VALUE(dsp + 1) : 0,
		count > 1 ? DS_VALUE(dsp + 2) : 0,
		count > 2 ? DS_VALUE(dsp + 3) : 0);
	DSP = dsp;

	out->addr = err;
	return TRUE;
}


/***********************************************************************
**
*/	RL_API REBCNT RL_Register_Checksum(const REBYTE *name, REBCSP *spec, u32 spec_size)
/*
**	Registers a digest method for CHECKSUM, its /with (HMAC), the checksum
**	port and FILE-CHECKSUM; the name is added to system/catalog/checksums.
**
**	Returns:
**		symbol id of the name, or NOT_FOUND when refused: an invalid name,
**		the name of an integer checksum (adler32, crc24, crc32, tcp, hash),
**		a built-in method without CHECKSUM_REPLACE, a name registered with
**		another spec, an invalid spec, fields this core does not know set,
**		or no memory. The same spec registered again returns the same id.
**	Arguments:
**		name      - the method's name as a c-string
**		spec      - digest_size (1..128), ctx_size, block_size (0 = no HMAC,
**		            else digest_size..128), flags and the init, update and
**		            final callbacks (all required)
**		spec_size - sizeof(REBCSP) as the caller sees it
**	Notes:
**		The state (ctx_size bytes) is allocated by the core and is 8-byte
**		aligned; a method needing more must align inside it. Unless
**		CHECKSUM_FINAL_KEEPS_STATE is set, final is called on a copy of the
**		state, so it may destroy it. A built-in replaced with CHECKSUM_REPLACE
**		stays replaced for the rest of the session.
*/
{
	REBCSP known;
	REBCNT sym;
	REBCNT n;

	if (!name || !spec) return NOT_FOUND;
	if (spec_size > sizeof(REBCSP)) {
		const REBYTE *extra = (const REBYTE *)spec + sizeof(REBCSP);
		for (n = 0; n < spec_size - sizeof(REBCSP); n++)
			if (extra[n]) return NOT_FOUND;
	}
	CLEARS(&known);
	COPY_MEM(&known, spec, MIN(spec_size, (u32)sizeof(REBCSP)));

	sym = Scan_Word(name, LEN_BYTES(name));
	if (!sym) return NOT_FOUND;
	return (Register_Checksum(sym, &known) == NOT_FOUND) ? NOT_FOUND : sym;
}


/***********************************************************************
**
*/	RL_API REBCNT RL_Register_Cipher(const REBYTE *name, REBCIS *spec, u32 spec_size)
/*
**	Registers a cipher for the crypt port; the name is added to
**	system/catalog/ciphers.
**
**	Returns:
**		symbol id of the name, or NOT_FOUND when refused: an invalid name,
**		a built-in cipher without CIPHER_REPLACE, a name registered with
**		another spec, an invalid spec, fields this core does not know set,
**		no memory, or a build without the crypt port. The same spec
**		registered again returns the same id.
**	Arguments:
**		name      - the cipher's name as a c-string
**		spec      - sizes, flags and callbacks (see REBCIS)
**		spec_size - sizeof(REBCIS) as the caller sees it
**	Notes:
**		The core checks the key and IV lengths, buffers whole blocks,
**		routes the first aad-length bytes to aad, zero-pads the last block
**		on TAKE, and appends the tag (encrypting) or holds it back from the
**		input and compares it in constant time (decrypting). Output READ
**		before TAKE is not authenticated yet.
*/
{
#ifdef INCLUDE_CRYPTOGRAPHY
	REBCIS known;
	REBCNT sym;
	REBCNT n;

	if (!name || !spec) return NOT_FOUND;
	if (spec_size > sizeof(REBCIS)) {
		const REBYTE *extra = (const REBYTE *)spec + sizeof(REBCIS);
		for (n = 0; n < spec_size - sizeof(REBCIS); n++)
			if (extra[n]) return NOT_FOUND;
	}
	CLEARS(&known);
	COPY_MEM(&known, spec, MIN(spec_size, (u32)sizeof(REBCIS)));

	sym = Scan_Word(name, LEN_BYTES(name));
	if (!sym) return NOT_FOUND;
	return (Register_Cipher(sym, &known) == NOT_FOUND) ? NOT_FOUND : sym;
#else
	return NOT_FOUND;
#endif
}


/***********************************************************************
**
*/	RL_API int RL_Random_Bytes(void *ctx, REBYTE *dest, size_t length)
/*
**	Fills dest with cryptographically secure random bytes.
**	Returns:
**		0 on success, nonzero on failure; never raises a Rebol error.
**	Arguments:
**		ctx     - unused, pass NULL (the shared CTR-DRBG is always used)
**		dest    - destination bytes
**		length  - number of bytes
**	Notes:
**		Has the signature of the mbedtls f_rng callback, so it may be
**		passed directly where mbedtls expects a random generator.
*/
{
#ifdef INCLUDE_CRYPTOGRAPHY
	return Crypt_Random(ctx, dest, length);
#else
	UNUSED(ctx);
	return OS_Random_Bytes(dest, (REBCNT)length) ? 0 : -1;
#endif
}


/***********************************************************************
**
*/	RL_API REBSER *RL_Make_Map(u32 size)
/*
**	Makes an empty map.
**	Returns:
**		A pointer to the map's series.
**	Arguments:
**		size - number of key/value pairs to reserve room for
**	Notes:
**		Fill it with RL_Map_Put. Return it with RXT_MAP and index 0, or
**		store it in a block or another map.
*/
{
	return Make_Map(size);
}


/***********************************************************************
**
*/	RL_API int RL_Map_Put(REBSER *map, RXIARG key, int key_type, RXIARG val, int val_type, u32 flags)
/*
**	Adds a key to a map with the given value, or replaces the value of
**	an existing key (like PUT).
**	Returns:
**		1 if the key was added (also a removed key put again), 0 if the
**		value of an existing key was replaced, -1 if refused: not a map,
**		a protected map, a none or unset key, or an invalid key or value.
**		Never raises an error.
**	Arguments:
**		map      - map series pointer (from RL_Make_Map, or a map argument)
**		key      - the key
**		key_type - datatype of the key
**		val      - the value
**		val_type - datatype of the value
**		flags    - RXMF_CASE to compare keys case-sensitively (like put/case)
**	Notes:
**		A word key is stored as a set-word, and a string or binary key is
**		copied (as with PUT).
*/
{
	REBVAL k = {0};
	REBVAL v = {0};
	REBOOL cased = (flags & RXMF_CASE) ? TRUE : FALSE;
	REBOOL added;

	if (!map || SERIES_FREED(map) || !IS_MAP_SERIES(map)) return -1;
	if (IS_PROTECT_SERIES(map)) return -1;
	if (key_type == RXT_NONE || key_type == RXT_UNSET) return -1;
	if (!Is_Valid_RXI(&key, key_type) || !Is_Valid_RXI(&val, val_type)) return -1;

	RXI_To_Value(&k, key, key_type);
	RXI_To_Value(&v, val, val_type);
	added = (Find_Entry(map, &k, 0, cased) == NOT_FOUND); // also a removed key
	Find_Entry(map, &k, &v, cased);
	return added ? 1 : 0;
}


/***********************************************************************
**
*/	RL_API int RL_Map_Get(REBSER *map, RXIARG key, int key_type, RXIARG *result, u32 flags)
/*
**	Gets the value of a key in a map (like SELECT).
**	Returns:
**		Datatype of the value (RXT_UNSUPPORTED for a type extensions
**		cannot receive), 0 if the key is not in the map (or was removed),
**		-1 if refused: not a map, or an invalid key. Never raises an error.
**	Arguments:
**		map      - map series pointer
**		key      - the key
**		key_type - datatype of the key
**		result   - set to the value
**		flags    - RXMF_CASE to compare keys case-sensitively (like select/case)
*/
{
	REBVAL k = {0};
	REBVAL *value;
	REBCNT n;

	if (!map || SERIES_FREED(map) || !IS_MAP_SERIES(map)) return -1;
	if (!Is_Valid_RXI(&key, key_type)) return -1;

	RXI_To_Value(&k, key, key_type);
	n = Find_Entry(map, &k, 0, (flags & RXMF_CASE) ? TRUE : FALSE);
	if (n == NOT_FOUND) return 0;
	value = BLK_SKIP(map, n);
	*result = Value_To_RXI(value);
	return Reb_To_RXT[VAL_TYPE(value)];
}

/***********************************************************************
**
*/	RL_API u32 RL_Word_Canon(u32 word)
/*
**	Returns the canonical id of a word id.
**	Returns:
**		The canonical word id, or 0 for an invalid id.
**	Arguments:
**		word - any word id (e.g. from RL_Map_Word or RL_Get_Word_Sym)
**	Notes:
**		Word ids received from Rebol (arguments, RL_Get_Value, RL_Get_Field,
**		RL_Words_Of_Object, RL_Map_Words, path accessors) are canonical.
**		RL_Map_Word returns the id of the exact spelling, which is the
**		canonical one only when that spelling was the first one seen, so
**		compare RL_Word_Canon(RL_Map_Word(...)) with received ids.
*/
{
	if (word == 0 || word >= SERIES_TAIL(PG_Word_Table.series)) return 0;
	return SYMBOL_TO_CANON(word);
}


/***********************************************************************
**
*/	RL_API u32 RL_Get_Word_Sym(REBSER *series, u32 index)
/*
**	Returns the exact-spelling id of a word in a block or map.
**	Returns:
**		The word id of the exact spelling, or 0 when there is no word
**		at the index (or the series is not a block or map).
**	Arguments:
**		series - block or map series pointer
**		index  - index of the value (zero based; in a map, keys are at
**			even indexes)
**	Notes:
**		RL_Get_Value gives the canonical id of the same word.
*/
{
	REBVAL *val;
	if (!series || SERIES_FREED(series) || SERIES_WIDE(series) != sizeof(REBVAL)) return 0;
	if (index >= SERIES_TAIL(series)) return 0;
	val = BLK_SKIP(series, index);
	return ANY_WORD(val) ? VAL_WORD_SYM(val) : 0;
}


/***********************************************************************
**
*/	RL_API u32 RL_Get_Field_Sym(REBSER *obj, u32 index)
/*
**	Returns the exact-spelling id of an object's field name.
**	Returns:
**		The word id of the exact spelling, or 0 when index is not the
**		index of a field.
**	Arguments:
**		obj   - object pointer (e.g. from RXA_OBJECT)
**		index - index of the field, as in RL_Words_Of_Object (one based)
**	Notes:
**		RL_Words_Of_Object gives the canonical ids of the same names.
*/
{
	if (!obj || SERIES_FREED(obj) || index == 0 || index >= SERIES_TAIL(obj)) return 0;
	return VAL_BIND_SYM(FRM_WORD(obj, index));
}


/***********************************************************************
**
*/	RL_API REBCNT RL_Struct_Id(u32 name)
/*
**	Returns the id of a struct specification registered by name.
**	Returns:
**		The spec id (as in RXISTRU.id, for RL_Make_Struct and
**		RL_Make_Struct_Vector), or 0 when no struct is registered under
**		the name. Never raises an error.
**	Arguments:
**		name - word id of the name used with REGISTER (any spelling,
**		       e.g. from RL_Map_Word)
**	Notes:
**		The name is matched case-insensitively, by its canonical id.
*/
{
	REBVAL *struct_specs = Get_System(SYS_CATALOG, CAT_STRUCTS);
	REBVAL  key;
	REBVAL *spec;
	REBCNT  n;

	if (name == 0 || name >= SERIES_TAIL(PG_Word_Table.series)) return 0;
	Set_Word(&key, name, NULL, 0);
	n = Find_Entry(VAL_SERIES(struct_specs), &key, 0, FALSE);
	if (n == NOT_FOUND) return 0;
	spec = VAL_BLK_SKIP(struct_specs, n);
	if (!IS_BLOCK(spec) || !VAL_SERIES(spec)->series) return 0;
	return ((REBSTI *)BLK_HEAD(VAL_SERIES(spec)->series))->id;
}

#include "reb-lib-lib.h"

/***********************************************************************
**
*/	void *Extension_Lib(void)
/*
***********************************************************************/
{
	return &Ext_Lib;
}