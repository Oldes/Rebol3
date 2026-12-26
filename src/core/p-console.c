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
**  Module:  p-console.c
**  Summary: console port interface
**  Section: ports
**  Author:  Carl Sassenrath
**  Notes:
**
***********************************************************************/

#include "sys-core.h"


#define INP_BUF_SIZE (32*1024)

#define MAX_PENDING_KEYS 4096 // limit of keys taken at once by TAKE/ALL

#ifndef DEFAULT_WINDOW_COLS
#define DEFAULT_WINDOW_COLS 80 // used when reported console width is zero (not available)
#endif

#define IS_UTF8_CONTINUATION(c) (((c) & 0xC0) == 0x80)


/***********************************************************************
**
*/	static REBOOL Set_Console_Mode_Value(REBREQ *req, REBCNT mode, REBVAL *ret)
/*
**		Set a value with file data according specified mode
**
***********************************************************************/
{
	switch (mode) {
	case SYM_BUFFER_COLS:
		SET_INTEGER(ret, req->console.buffer_cols);
		break;
	case SYM_BUFFER_ROWS:
		SET_INTEGER(ret, req->console.buffer_rows);
		break;
	case SYM_WINDOW_COLS:
		if (req->console.window_cols == 0)
			req->console.window_cols = DEFAULT_WINDOW_COLS;
		SET_INTEGER(ret, req->console.window_cols);
		break;
	case SYM_WINDOW_ROWS:
		SET_INTEGER(ret, req->console.window_rows);
		break;
	case SYM_LENGTH:
		SET_INTEGER(ret, req->console.length);
		break;
	default:
		return FALSE;
	}
	return TRUE;
}


static REBOOL Query_Console_Field(REBVAL *port, REBVAL *word, REBVAL *ret, void *ctx)
{
	return Set_Console_Mode_Value((REBREQ *)ctx, VAL_WORD_CANON(word), ret);
}


/***********************************************************************
**
*/	REBCNT Read_Console_Key(REBVAL *out)
/*
**		Reads a single keypress from the console without echoing it.
**		Sets a char, a key word (from system/catalog/event-keys)
**		or none, and the control?, shift? and alt? states.
**		Returns the key's EVF_* flags.
**
***********************************************************************/
{
	REBKEY key = { 0 };
	SET_NONE(out);
	if (OS_Read_Key(&key)) {
		// On CTRL+C, clear the signal (it has been handled).
		if (key.uchar == 0x03) CLR_SIGNAL(SIG_ESCAPE);
		// Update the states of special keys.
		SET_LOGIC(Get_System(SYS_STATE, STATE_CONTROLQ), GET_FLAG(key.flags, EVF_CONTROL));
		SET_LOGIC(Get_System(SYS_STATE, STATE_SHIFTQ), GET_FLAG(key.flags, EVF_SHIFT));
		SET_LOGIC(Get_System(SYS_STATE, STATE_ALTQ), GET_FLAG(key.flags, EVF_ALT));
		if (key.uchar) SET_CHAR(out, key.uchar); // Return a char...
		else if (key.virtu) {
			// ... or a word.
			REBVAL* arg = Get_System(SYS_CATALOG, CAT_EVENT_KEYS);
			if (IS_BLOCK(arg) && key.virtu <= (REBINT)VAL_TAIL(arg)) {
				*out = *VAL_BLK_SKIP(arg, key.virtu - 1);
			}
		}
	}
	return key.flags;
}


/***********************************************************************
**
*/	static REBOOL Console_Keys_Pending(REBREQ *req)
/*
**		TRUE when more input is already waiting (bytes on Posix,
**		key presses in the Windows console).
**
***********************************************************************/
{
	if (OS_Do_Device(req, RDC_QUERY) < 0) return FALSE;
	return req->console.length > 0;
}


/***********************************************************************
**
*/	void Read_Console_Keys(REBVAL *out)
/*
**		Waits for a keypress and returns a block with it and all keys
**		which are already pending, so e.g. pasted text may be processed
**		at once. The block ends with a key which is not a plain char
**		(a key word, or a char with control or alt), as the control?,
**		shift? and alt? states are those of the last key only.
**
***********************************************************************/
{
	REBSER *blk = Make_Block(8);
	REBVAL *key;
	REBCNT flags;

	Set_Block(out, blk); // keeps the block safe
	do {
		key = Append_Value(blk);
		flags = Read_Console_Key(key);
		if (IS_NONE(key)) { blk->tail--; BLK_TERM(blk); break; } // nothing read
		if (!IS_CHAR(key) || GET_FLAG(flags, EVF_CONTROL) || GET_FLAG(flags, EVF_ALT)) break;
	} while (blk->tail < MAX_PENDING_KEYS && Console_Keys_Pending(Std_IO));
}

/***********************************************************************
**
*/	REBOOL Is_Error_Port(REBSER *port)
/*
**		TRUE when a port of the console scheme writes to stderr, so when
**		opened like: open [scheme: 'console error: #(true)]
**
***********************************************************************/
{
	REBVAL *spec = OFV(port, STD_PORT_SPEC);
	REBCNT n;
	if (!IS_OBJECT(spec)) return FALSE;
	n = Find_Word_Index(VAL_OBJ_FRAME(spec), SYM_ERROR, FALSE);
	return n > 0 && IS_TRUE(FRM_VALUE(VAL_OBJ_FRAME(spec), n));
}


/***********************************************************************
**
*/	static REBCNT Console_Rest(REBSER *port)
/*
**		Number of bytes left in the port's buffer by a partial read.
**
***********************************************************************/
{
	REBVAL *data = OFV(port, STD_PORT_DATA);
	return (IS_BINARY(data) && VAL_INDEX(data) < VAL_TAIL(data)) ? VAL_LEN(data) : 0;
}


/***********************************************************************
**
*/	static int Read_Console(REBVAL *ds, REBSER *port, REBREQ *req)
/*
**		Read from the input. Without /part everything what is available
**		is returned (in the line mode without a new-line at its tail).
**
**		With /part it is maximally the given number of bytes, including
**		new-lines. The rest is kept in the port's data (from its index)
**		and used by next reads, so the input device is asked again only
**		when all these bytes are consumed.
**
***********************************************************************/
{
	REBVAL *data = OFV(port, STD_PORT_DATA);
	REBCNT refs = Find_Refines(ds, ALL_READ_REFS);
	REBINT part = 0;
	REBSER *ser;
	REBYTE *bp;
	REBCNT len, n;

	if (refs & AM_READ_PART) {
		// a number of lines is not supported
		if (refs & AM_READ_LINES) Trap0(RE_BAD_REFINES);
		part = Int32s(D_ARG(ARG_READ_LENGTH), 0);
	}

	len = Console_Rest(port);

	// If there is not a usable buffer, create it:
	if (len == 0 && (!IS_BINARY(data) || SERIES_REST(VAL_SERIES(data)) < INP_BUF_SIZE))
		Set_Binary(data, Make_Binary(INP_BUF_SIZE));

	if (len == 0 && !((refs & AM_READ_PART) && part == 0)) {
		ser = VAL_SERIES(data);
		RESET_SERIES(ser);
		VAL_INDEX(data) = 0;

		req->data   = BIN_HEAD(ser);
		req->length = SERIES_AVAIL(ser);
		req->actual = 0;

		if (OS_Do_Device(req, RDC_READ) < 0) Trap_Port(RE_READ_ERROR, port, req->error);

		// CTRL-C (or a single ESC byte from a redirected input, which is important with /part)
		if (req->actual == 1 && req->data[0] == '\x1B' && !(refs & AM_READ_PART)) return R_NONE;

		SERIES_TAIL(ser) = req->actual;
	}

	len = Console_Rest(port);
	bp  = VAL_BIN_DATA(data);
	n   = len;

	if (refs & AM_READ_PART) {
		if ((REBCNT)part < len) {
			n = (REBCNT)part;
			if (refs & AM_READ_STRING) {
				// Do not split a multi-byte char; it is left for the next read,
				// but at least one char must be returned.
				while (n > 0 && IS_UTF8_CONTINUATION(bp[n])) n--;
				if (n == 0 && part > 0)
					do n++; while (n < len && IS_UTF8_CONTINUATION(bp[n]));
			}
		}
		VAL_INDEX(data) += n;
	}
	else {
		VAL_INDEX(data) = VAL_TAIL(data);
		if (GET_FLAG(req->modes, RDM_READ_LINE) && n > 0 && bp[n - 1] == '\n') {
#ifdef TO_WINDOWS
			if (n > 1 && bp[n - 2] == '\r') n -= 2; // remove CRLF from tail
#else
			n -= 1; // remove LF from tail
#endif
		}
	}

	// Convert to string or block of strings.
	if (refs & (AM_READ_STRING | AM_READ_LINES)) {
		ser = Decode_UTF_String(bp, n, -1, TRUE, &req->error);
		if (!ser) return R_NONE;
		Set_String(ds, ser);
		if (refs & AM_READ_LINES) Set_Block(ds, Split_Lines(ds));
	} else {
		Set_Binary(ds, Copy_Bytes(bp, n));
	}
	return R_RET;
}


/***********************************************************************
**
*/	static int Console_Actor(REBVAL *ds, REBVAL *port_value, REBCNT action)
/*
***********************************************************************/
{
	REBSER *port;
	REBREQ *req;
	REBVAL *arg;
	REBVAL *spec;

	port = Validate_Port_Value(port_value);

	arg = D_ARG(2);

	//O: known limitation: works only with default system's imput port (not for custom console ports) 
	req = Std_IO;
	req->port = port;

	switch (action) {

	case A_READ:
		// If not open, open it:
		if (!IS_OPEN(req)) {
			if (OS_Do_Device(req, RDC_OPEN)) Trap_Port(RE_CANNOT_OPEN, port, req->error);
		}

		return Read_Console(ds, port, req);

	case A_WRITE:
		// Always the console itself, not system/ports/output: writing to
		// this port is how interactive output (the REPL, prompts) gets past
		// a redirection of user output.
		Out_Prin_Value(arg, 0, FALSE, Is_Error_Port(port));
		break;

	case A_TAKE:
		// The next key press (this is what READ-KEY uses for any input port);
		// with /all a block with it and the keys already pending.
		// Other refinements are reserved for later use:
		if (D_REF(2) || D_REF(4) || D_REF(5)) Trap0(RE_BAD_REFINES);
		if (D_REF(6)) Read_Console_Keys(D_RET);
		else Read_Console_Key(D_RET);
		return R_RET;

	case A_UPDATE:
		// do nothing here, no wake-up, events should be handled by user defined port's awake function
		// ==>> SYSTEM/PORTS/INPUT/SCHEME/AWAKE
		return R_NONE;

	case A_OPEN:
		// ?? why???
		if (OS_Do_Device(req, RDC_OPEN)) Trap_Port(RE_CANNOT_OPEN, port, req->error);
		SET_OPEN(req);
		break;

	case A_CLOSE:
		SET_CLOSED(req);
		//OS_Do_Device(req, RDC_CLOSE);
		break;

	case A_OPENQ:
		if (IS_OPEN(req)) return R_TRUE;
		return R_FALSE;

	case A_MODIFY:
		if (IS_WORD(arg)) {
			switch (VAL_WORD_CANON(arg)) {
				case SYM_ECHO:  req->modify.mode = MODE_CONSOLE_ECHO; break;
				case SYM_LINE:  req->modify.mode = MODE_CONSOLE_LINE; break;
				case SYM_ERROR: req->modify.mode = MODE_CONSOLE_ERROR; break;
				default: Trap1(RE_BAD_FILE_MODE, arg);
			}
			spec = D_ARG(3);
			if (!IS_LOGIC(spec)) Trap2(RE_INVALID_VALUE_FOR, spec, arg);
			req->modify.value = VAL_LOGIC(spec);
			OS_Do_Device(req, RDC_MODIFY);
		} else Trap1(RE_BAD_FILE_MODE, arg);
		return R_ARG3;

	case A_QUERY:
		spec = Get_System(SYS_STANDARD, STD_CONSOLE_INFO);
		arg  = D_ARG(ARG_QUERY_FIELD);
		if (!IS_NONE(arg) && OS_Do_Device(req, RDC_QUERY) < 0) {
			if (req->error == 25) return R_NONE; //Inappropriate ioctl for device (not running in terminal)
			SET_INTEGER(D_ARG(2), req->error);
			Trap1(RE_PROTOCOL, D_ARG(2));
		}
		req->console.length += Console_Rest(port);
		Query_Fields(port_value, arg, spec, Query_Console_Field, req, D_RET);
		return R_RET;

	case A_FLUSH:
		OS_Do_Device(req, RDC_FLUSH);
		break;

	default:
		Trap1(RE_NO_PORT_ACTION, Get_Action_Word(action));
	}

	return R_ARG1; //= port
}


/***********************************************************************
**
*/	REBFLG Is_Console_Port(REBVAL *value)
/*
**		TRUE when the value is a port of the console scheme.
**
***********************************************************************/
{
	REBVAL *actor;
	if (!IS_PORT(value) || !Is_Port_Frame(VAL_PORT(value))) return FALSE;
	actor = OFV(VAL_PORT(value), STD_PORT_ACTOR);
	return IS_NATIVE(actor) && VAL_FUNC_CODE(actor) == (REBFUN)Console_Actor;
}


/***********************************************************************
**
*/	void Init_Console_Scheme(void)
/*
***********************************************************************/
{
	Register_Scheme(SYM_CONSOLE, 0, Console_Actor);
}
