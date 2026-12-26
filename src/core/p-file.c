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
**  Module:  p-file.c
**  Summary: file port interface
**  Section: ports
**  Author:  Carl Sassenrath
**  Notes:
**
***********************************************************************/

#include "sys-core.h"

// For reference to port/state series that holds the file structure:
#define AS_FILE(s) ((REBREQ*)VAL_BIN(s))
#define READ_MAX ((REBCNT)(-1))
#define HL64(v) (v##l + (v##h << 32))
// The most bytes one read can return: the largest series Make_Series
// allocates (MAX_I32 bytes), less the terminator added by Make_Binary.
#define MAX_READ_SIZE ((REBI64)MAX_I32 - 1)


/***********************************************************************
**
*/	static void Setup_File(REBREQ *file, REBCNT args, REBVAL *path)
/*
**		Convert native action refinements to file modes.
**
***********************************************************************/
{
	REBSER *os_path;
	REBSER *ser;
	REBVAL val = {0};

	if (args & AM_OPEN_WRITE) SET_FLAG(file->modes, RFM_WRITE);
	if (args & AM_OPEN_READ) SET_FLAG(file->modes, RFM_READ);
	if (args & AM_OPEN_SEEK) SET_FLAG(file->modes, RFM_SEEK);
	if (args & AM_OPEN_LOCK) SET_FLAG(file->modes, RFM_LOCK);

	if (args & AM_OPEN_NEW) {
		SET_FLAG(file->modes, RFM_NEW);
		if (!(args & AM_OPEN_WRITE)) Trap1(RE_BAD_FILE_MODE, path);
	}

	// Convert file name to OS format, let it GC later.
	if (!(os_path = Value_To_OS_Path(path, TRUE)))
		Trap1(RE_BAD_FILE_PATH, path);

	file->file.path = (REBCHR*)(os_path->data);
	file->file.size = os_path->tail * SERIES_WIDE(os_path);

	// Convert full OS path back to Rebol format.
	// (fails on Windows with colon not used as a volume separator, like: c:\aaa\c:x)
	ser = To_REBOL_Path(BIN_HEAD(os_path), BIN_LEN(os_path), OS_WIDE, FALSE);
	if (!ser) Trap1(RE_BAD_FILE_PATH, path);
	SET_FILE(&val, ser);
	
	// And check if access is allowed.
	Secure_Port(SYM_FILE, file, &val);
}


/***********************************************************************
**
*/	static void Set_File_Date(I64 time, REBVAL *val)
/*
**		Set a value with the UTC date of a file.
**
***********************************************************************/
{
	REBOL_DAT dat;
	if (time.h == 0 && time.l == 0) {
		SET_NONE(val);
	} else {
		OS_File_Time(&time, &dat);
		Set_Date(val, &dat);
	}
}

/***********************************************************************
**
*/	static void Set_Link_Target(REBCHR *path, REBVAL *ret)
/*
**		Set a value with the target of a symbolic link, or none
**		when the file is not a link (or when it does not exist).
**
***********************************************************************/
{
	REBSER *ser = NULL;
	REBYTE *target = OS_Read_Link(path); // UTF-8 encoded
	if (target) {
		ser = To_REBOL_Path(target, UNKNOWN, 0, 0);
		OS_Free(target);
	}
	if (ser) Set_Series(REB_FILE, ret, ser);
	else SET_NONE(ret);
}

/***********************************************************************
**
*/	static REBOOL Set_File_Mode_Value(REBREQ *file, REBCNT mode, REBVAL *ret)
/*
**		Set a value with file data according specified mode 
**
***********************************************************************/
{
	u64 device = 0, inode = 0;

	switch (mode) {
	case SYM_SIZE:
		if(file->file.size == MIN_I64) {
			SET_NONE(ret);
		} else {
			SET_INTEGER(ret, file->file.size);
		}
		break;
	case SYM_TYPE:
		Init_Word(ret, GET_FLAG(file->modes, RFM_DIR) ? SYM_DIR : SYM_FILE);
		break;
	case SYM_DATE:
	case SYM_MODIFIED:
		Set_File_Date(file->file.modified_time, ret);
		break;
	case SYM_NAME:
		Set_Series(REB_FILE, ret, To_REBOL_Path((REBYTE *)file->file.path, UNKNOWN, OS_WIDE, 0));
		break;
	case SYM_ACCESSED:
		Set_File_Date(file->file.accessed_time, ret);
		break;
	case SYM_CREATED:
		Set_File_Date(file->file.created_time, ret);
		break;
	case SYM_LINK:
		Set_Link_Target(file->file.path, ret);
		break;
	case SYM_DEVICE:
	case SYM_INODE:
		if (OS_Get_File_Id(file->file.path, &device, &inode)) {
			SET_INTEGER(ret, (REBI64)(mode == SYM_INODE ? inode : device));
		} else {
			SET_NONE(ret);
		}
		break;
	default:
		return FALSE;
	}
	return TRUE;
}

/***********************************************************************
**
*/	static REBOOL Query_File_Field(REBVAL *port, REBVAL *word, REBVAL *ret, void *ctx)
/*
**		Query_Fields callback; ctx is the file request.
**
***********************************************************************/
{
	return Set_File_Mode_Value((REBREQ *)ctx, VAL_WORD_CANON(word), ret);
}

/***********************************************************************
**
*/	REBOOL Is_Link_Field(REBVAL *field)
/*
**		True when only the target of a symbolic link is queried.
**
***********************************************************************/
{
	return IS_WORD(field) && VAL_WORD_CANON(field) == SYM_LINK;
}

/***********************************************************************
**
*/	void Ret_Query_File(REBSER *port, REBREQ *file, REBVAL *ret, REBVAL *field)
/*
**		Shared by file and dir ports. For a none field, the request
**		is not used, so it does not have to be queried yet.
**
***********************************************************************/
{
	REBVAL port_value;
	REBVAL *info = In_Object(port, STD_PORT_SCHEME, STD_SCHEME_INFO, 0);
	if (!info || !IS_OBJECT(info)) Trap_Port(RE_INVALID_SPEC, port, -10);
	SET_PORT(&port_value, port);
	Query_Fields(&port_value, field, info, Query_File_Field, file, ret);
}

/***********************************************************************
**
*/	void Ret_File_Modes(REBSER *port, REBVAL *ret)
/*
**		Sets value with block of possible file mode names
**
***********************************************************************/
{
	Set_Block(ret, Get_Object_Words(In_Object(port, STD_PORT_SCHEME, STD_SCHEME_INFO, 0)));
}

/***********************************************************************
**
*/	static void Open_File_Port(REBSER *port, REBREQ *file, REBVAL *path)
/*
**		Open a file port.
**
***********************************************************************/
{
	if (IS_OPEN(file)) Trap1(RE_ALREADY_OPEN, path);

	if (OS_Do_Device(file, RDC_OPEN) < 0) {
		if (file->error == -RFE_LOCKED) Trap1(RE_LOCKED, path);
		Trap_Port(RE_CANNOT_OPEN, port, file->error);
	}

	SET_OPEN(file);
}


REBINT Mode_Syms[] = {
    SYM_OWNER_READ,
    SYM_OWNER_WRITE,
    SYM_OWNER_EXECUTE,
    SYM_GROUP_READ,
    SYM_GROUP_WRITE,
    SYM_GROUP_EXECUTE,
    SYM_WORLD_READ,
    SYM_WORLD_WRITE,
    SYM_WORLD_EXECUTE,
	0
};


/***********************************************************************
**
*/	static REBCNT Get_Mode_Id(REBVAL *word)
/*
***********************************************************************/
{
	REBCNT id = 0;
	if (IS_WORD(word)) {
		id = Find_Int(&Mode_Syms[0], VAL_WORD_CANON(word));
		if (id == NOT_FOUND) Trap_Arg(word);
	}
	return id;
}


/***********************************************************************
**
*/	static REBCNT Set_Mode_Value(REBREQ *file, REBCNT mode, REBVAL *val)
/*
***********************************************************************/
{
	return 0;
}


/***********************************************************************
**
*/	static void Read_File_Port(REBREQ *file, REBVAL *path, REBCNT args, REBLEN len)
/*
**		Read from a file port.
**
***********************************************************************/
{
	REBSER *ser;
	REBVAL *ds = DS_RETURN;
	REBINT res;

resize:
	// Allocate read result buffer:
	ser = Make_Binary(len);
	Set_Series(REB_BINARY, ds, ser); //??? what if already set?

	// Do the read, check for errors:
	file->data = BIN_HEAD(ser);
	file->length = len;
	res = OS_Do_Device(file, RDC_READ);
	if (res == -RFE_RESIZE_SERIES) {
		// We are reading virtual file where the size was initialy reported as 0,
 		// but now we have the real size calculated, so allocate the buffer again.
		// When it is bigger than one read can return, the error stays in
		// file->error, so the caller can close the file before reporting it.
		if (file->file.size > MAX_READ_SIZE) return;
		len = AS_REBLEN(file->file.size);
		goto resize;
	}
	if (res < 0) return; // Trap_Port(RE_READ_ERROR, port, file->error);
	// Not throwing the error from here!
	// We may want to close the port before error reporting.
	// It is passed above in the file->error

	SERIES_TAIL(ser) = file->actual;
	STR_TERM(ser);

	// Convert to string or block of strings.
	// NOTE: This code may be incorrect for files read in chunks!!!
	if (args & (AM_READ_STRING | AM_READ_LINES)) {
		ser = Decode_UTF_String(BIN_HEAD(ser), file->actual, -1, TRUE, NULL);
		if (!ser) return;
		Set_String(ds, ser);
		if (args & AM_READ_LINES) Set_Block(ds, Split_Lines(ds));
	}
}


/***********************************************************************
**
*/	static void Write_File_Port(REBREQ *file, REBVAL *data, REBCNT len, REBCNT args)
/*
***********************************************************************/
{
	REBOOL lines = (args & AM_WRITE_LINES) != 0;
	REBINT n = 0;
	REBYTE buf[8]; // UTF-8 encoded char; must live until the device write below

	if (IS_BLOCK(data)) {
		// Form the values of the block
		// !! Could be made more efficient if we broke the FORM
		// into 32K chunks for writing.
		REB_MOLD mo = {0};
		Reset_Mold(&mo);
		if (lines) mo.opts = 1 << MOPT_LINES;
		Mold_Value(&mo, data, 0);
		Set_String(data, mo.series); // fall into next section
		len = SERIES_TAIL(mo.series);
	} else if (lines) {
		// if there was: WRITE/LINES "string"
		// append temporary CRLF on Windows or LF on Posix
		// @@ https://github.com/rebol/rebol-issues/issues/2102
#ifdef TO_WINDOWS
		Append_Bytes_Len(VAL_SERIES(data), cb_cast("\r\n"), 2);
		n = 2;
#else
		Append_Byte(VAL_SERIES(data), '\n');
		n = 1;
#endif
		len += n;
	}
	
	if (IS_BINARY(data) || IS_STRING(data)) {
		file->data = VAL_BIN_DATA(data);
	}
//	else if (IS_STRING(data)) {
//		// Auto convert string to UTF-8
//		// Using LF to CRLF conversion on Windows if not used /binary refinement!
//		ser = Encode_UTF8_Value(data, len, (args & AM_WRITE_BINARY) ? 0 : ENCF_OS_CRLF);
//		file->data = ser? BIN_HEAD(ser) : VAL_BIN_DATA(data); // No encoding may be needed
//		len = SERIES_TAIL(ser);
//	}
	else if (IS_CHAR(data)) {
		// Auto convert char to UTF-8
		len = Encode_UTF8_Char(buf, VAL_CHAR(data));
		file->data = buf;
	}
	else {
		// it should be already handled
		//Trap1(PE_BAD_ARGUMENT, data);
	}
	file->length = len;
	OS_Do_Device(file, RDC_WRITE); // don't report error here!
	// We may want to close the port before error reporting.
	// It is passed above in the file->error
	
	if(n > 0) {
		// remove the temporary added newline from the series
		len -= n;
		SET_STR_END(VAL_SERIES(data), len);
		VAL_SERIES(data)->tail = len;
	}
}


/***********************************************************************
**
*/	static REBI64 Set_Length(const REBVAL *ds, REBREQ *file, const REBCNT arg)
/*
**		Computes the length of data based on the argument number
**		provided for the ARG_*_PART stack value (which, when there,
**		is always followed by the size).
**
**		Note: the result is not limited - the caller checks it against
**		MAX_READ_SIZE (a file may be bigger than one read can return),
**		so that a shortcut-opened file can be closed before the error.
**		For the same reason, -1 is returned (and nothing is changed)
**		when a negative size reaches before the start of the file.
 **
***********************************************************************/
{
	REBI64 len = 0;  // maximum size
	REBI64 cnt;
//	int what_if_it_changed;

	// Compute and bound bytes remaining:
	if (file->file.size > 0) {
		len = file->file.size - file->file.index; // already read
		if (len < 0) return 0;
	}

	// Return requested length:
	if (!D_REF(arg)) return len;

	// Limit size of requested read:
	cnt = VAL_INT64(D_ARG(arg+1));
	if (cnt < 0) {
		cnt = -cnt;
		if (cnt > file->file.index) return -1;
		file->file.index -= cnt;
		len += cnt;
		SET_FLAG(file->modes, RFM_RESEEK);
	}
	// Originaly, when the requested part was larger than the reported file's size,
	// then the reported file size was used instead. But on Posix there are virtual files,
	// where the size is reported as 0. In this case we keep the user's requested length.
	// See: https://github.com/Oldes/Rebol-issues/issues/2303
	if (cnt > len && len > 0) return len;
	return cnt;
}


/***********************************************************************
**
*/	static void Set_Seek(REBREQ *file, REBVAL *arg, REBOOL limit)
/*
**		Computes the number of bytes that should be skipped.
**
**		With limit, the position is kept within the file (for reading).
**		A write may start past the end; the gap is filled with zeros.
**
***********************************************************************/
{
	REBI64 cnt;

	cnt = Int64s(arg, 0);

	if (limit && cnt > file->file.size) cnt = file->file.size;

	file->file.index = cnt;

	SET_FLAG(file->modes, RFM_RESEEK); // force a seek
}

/***********************************************************************
**
*/	static REBI64 Get_Pos_Arg(REBVAL *val)
/*
**		Like Get_Num_Arg, but not limited to 32 bits, as file positions
**		may be bigger.
**
***********************************************************************/
{
	if (IS_INTEGER(val)) return VAL_INT64(val);
	if (IS_DECIMAL(val) || IS_PERCENT(val)) {
		if (VAL_DECIMAL(val) >= (REBDEC)MAX_I64 || VAL_DECIMAL(val) <= (REBDEC)MIN_I64)
			Trap_Range(val);
		return (REBI64)VAL_DECIMAL(val);
	}
	return Get_Num_Arg(val);
}

/***********************************************************************
**
*/	static int File_Actor(REBVAL *ds, REBVAL *port_value, REBCNT action)
/*
**		Internal port handler for files.
**
***********************************************************************/
{
	REBSER *port;
	REBVAL *spec;
	REBVAL *path;
	REBREQ *file = 0;
	REBCNT args = 0;
	REBCNT len;
	REBI64 size;
	REBINT result, error;
	REBI64 n;
	REBOOL opened = FALSE;	// had to be opened (shortcut case)

	//Debug_Fmt_("FILE ACTION: %r\n", Get_Action_Word(action));

	port = Validate_Port_With_Request(port_value, RDI_FILE, &file);

	// Validate PORT fields:
	spec = OFV(port, STD_PORT_SPEC);
	path = Obj_Value(spec, STD_PORT_SPEC_HEAD_REF);
	if (!path) Trap1(RE_INVALID_SPEC, spec);
	if (IS_URL(path)) path = Obj_Value(spec, STD_PORT_SPEC_FILE_PATH);
	else if (!IS_FILE(path)) Trap1(RE_INVALID_SPEC, path);

	//-- Port Series Actions only called if opened as a port
	if (action < A_CREATE && !IS_OPEN(file)) {
		Release_Port_State(port);
		Trap1(RE_NOT_OPEN, path);
	}

	*D_RET = *D_ARG(1);

	switch (action) {

	case A_READ:
		args = Find_Refines(ds, ALL_READ_REFS);

		// Handle the READ %file shortcut case:
		if (!IS_OPEN(file)) {
			REBCNT nargs = AM_OPEN_READ;
			if (args & AM_READ_SEEK) nargs |= AM_OPEN_SEEK;
			Setup_File(file, nargs, path);
			Open_File_Port(port, file, path);
			opened = TRUE;
		}

		if (args & AM_READ_SEEK) Set_Seek(file, D_ARG(ARG_READ_INDEX), TRUE);
		size = Set_Length(ds, file, ARG_READ_PART);
		if (size < 0 || size > MAX_READ_SIZE) {
			if (opened) {
				OS_Do_Device(file, RDC_CLOSE);
				Release_Port_State(port);
			}
			if (size < 0) Trap1(RE_OUT_OF_RANGE, D_ARG(ARG_READ_PART + 1));
			Trap1(RE_SIZE_LIMIT, path);
		}
		Read_File_Port(file, path, args, (REBCNT)size);

		error = (REBINT)file->error; // store error value, before closing the file!
		if (opened) {
			OS_Do_Device(file, RDC_CLOSE);
			Release_Port_State(port);
		}
		if (error == -RFE_RESIZE_SERIES) Trap1(RE_SIZE_LIMIT, path);
		if (error) Trap_Port(RE_READ_ERROR, port, error);
		break;

	case A_APPEND:
		args = Find_Refines(ds, AM_APPEND_DUP | AM_APPEND_ONLY );
		if (args > 0) Trap0(RE_BAD_REFINES); // should be used some new port related error!
		file->file.index = file->file.size;
		SET_FLAG(file->modes, RFM_RESEEK);

	case A_WRITE:
		args = Find_Refines(ds, ALL_WRITE_REFS);
		spec = D_ARG(2); // data (binary, string, char or block)

		if (!(IS_BINARY(spec) || IS_STRING(spec) || IS_CHAR(spec) || (IS_BLOCK(spec) && (args & AM_WRITE_LINES)))) {
			//Trap1(RE_INVALID_ARG, spec);
			REB_MOLD mo = {0};
			Reset_Mold(&mo);
			Mold_Value(&mo, spec, TRUE);
			Set_String(spec, mo.series);
		}

		// Handle the READ %file shortcut case:
		if (!IS_OPEN(file)) {
			REBCNT nargs = AM_OPEN_WRITE;
			if (args & AM_WRITE_SEEK || args & AM_WRITE_APPEND) nargs |= AM_OPEN_SEEK;
			else nargs |= AM_OPEN_NEW;
			Setup_File(file, nargs, path);
			Open_File_Port(port, file, path);
			opened = TRUE;
		}
		else {
			if (!GET_FLAG(file->modes, RFM_WRITE)) Trap1(RE_READ_ONLY, path);
		}

		// Setup for /append or /seek:
		if (args & AM_WRITE_APPEND || action == A_APPEND) {
			file->file.index = -1; // append
			SET_FLAG(file->modes, RFM_RESEEK);
		}
		if (args & AM_WRITE_SEEK) Set_Seek(file, D_ARG(ARG_WRITE_INDEX), FALSE);

		len = IS_CHAR(spec) ? 0 : VAL_LEN(spec);
		// Determine length. Clip /PART to size of string if needed.
		if (args & AM_WRITE_PART) {
			REBCNT n = Int32s(D_ARG(ARG_WRITE_LENGTH), 0);
			if (n <= len) len = n;
		}

		Write_File_Port(file, spec, len, args);

		file->file.index += file->actual;

		error = (REBINT)file->error; // store error value, before closing the file!
		if (opened) {
			OS_Do_Device(file, RDC_CLOSE);
			Release_Port_State(port);
		}

		if (error) Trap_Port(RE_WRITE_ERROR, port, error);
		*D_RET = *path;
		break;

	case A_OPEN:
		args = Find_Refines(ds, ALL_OPEN_REFS);
		// Default file modes if not specified:
		if (!(args & (AM_OPEN_READ | AM_OPEN_WRITE))) args |= (AM_OPEN_READ | AM_OPEN_WRITE);
		Setup_File(file, args, path);
		Open_File_Port(port, file, path); // !!! needs to change file modes to R/O if necessary
		break;

	case A_COPY:
		if (!IS_OPEN(file)) Trap1(RE_NOT_OPEN, path); //!!!! wrong msg
		size = Set_Length(ds, file, 2);
		if (size < 0) Trap1(RE_OUT_OF_RANGE, D_ARG(3));
		if (size > MAX_READ_SIZE) Trap1(RE_SIZE_LIMIT, path);
 		Read_File_Port(file, path, args, (REBCNT)size);
		if (file->error == -RFE_RESIZE_SERIES) Trap1(RE_SIZE_LIMIT, path);
		if (file->error) Trap_Port(RE_READ_ERROR, port, file->error);
		break;

	case A_OPENQ:
		if (IS_OPEN(file)) return R_TRUE;
		return R_FALSE;

	case A_CLOSE:
		if (IS_OPEN(file)) {
			OS_Do_Device(file, RDC_CLOSE);
			Release_Port_State(port);
		}
		break;

	case A_DELETE:
		if (IS_OPEN(file)) Trap1(RE_NO_DELETE, path); // it's not allowed to delete opened file port
		Setup_File(file, 0, path);
		result = OS_Do_Device(file, RDC_DELETE);
		if (result >=  0) return R_RET;   // returns port so it can be used in chained evaluation 
		if (result == -2) return R_FALSE;
		// else...
		Trap1(RE_NO_DELETE, path);
		break;

	case A_RENAME:
		if (IS_OPEN(file)) Trap1(RE_NO_RENAME, path);
		else {
			REBSER *target;

			Setup_File(file, 0, path);

			// Convert file name to OS format:
			if (!(target = Value_To_OS_Path(D_ARG(2), TRUE)))
				Trap1(RE_BAD_FILE_PATH, D_ARG(2));
			file->data = BIN_DATA(target);
			OS_Do_Device(file, RDC_RENAME);
			Free_Series(target);
			if (file->error) Trap1(RE_NO_RENAME, path);
		}
		break;

	case A_CREATE:
		// !!! should it leave file open???
		if (!IS_OPEN(file)) {
			Setup_File(file, AM_OPEN_WRITE | AM_OPEN_NEW, path);
			if (OS_Do_Device(file, RDC_CREATE) < 0) Trap_Port(RE_CANNOT_OPEN, port, file->error);
			OS_Do_Device(file, RDC_CLOSE);
		}
		break;

	case A_QUERY:
		if (IS_NONE(D_ARG(ARG_QUERY_FIELD))) {
			Ret_Query_File(port, file, D_RET, D_ARG(ARG_QUERY_FIELD));
			return R_RET;
		}
		if (!IS_OPEN(file)) {
			if (VAL_LEN(path) == 0) return R_NONE;
			Setup_File(file, 0, path);
			// (link is available also when its target does not exist)
			if (!Is_Link_Field(D_ARG(ARG_QUERY_FIELD)) && OS_Do_Device(file, RDC_QUERY) < 0) return R_NONE;
			opened = TRUE;
		}
		Ret_Query_File(port, file, D_RET, D_ARG(ARG_QUERY_FIELD));
		if (opened) Release_Port_State(port);
		break;

	case A_MODIFY:
		Set_Mode_Value(file, Get_Mode_Id(D_ARG(2)), D_ARG(3));
		if (!IS_OPEN(file)) {
			Setup_File(file, 0, path);
			if (OS_Do_Device(file, RDC_MODIFY) < 0) return R_NONE;
		}
		return R_TRUE;

	case A_INDEXQ:
		SET_INTEGER(D_RET, file->file.index + 1);
		break;
	case A_INDEXZQ:
		SET_INTEGER(D_RET, file->file.index);
		break;

	case A_LENGTHQ:
		SET_INTEGER(D_RET, file->file.size - file->file.index); // !clip at zero
		break;

	case A_HEAD:
		file->file.index = 0;
		goto seeked;

    case A_TAIL:
		file->file.index = file->file.size;
		goto seeked;

	case A_NEXT:
		file->file.index++;
		goto seeked;

	case A_BACK:
		file->file.index--;
		goto seeked;

	case A_SKIP:
		// limited here, so the sum cannot overflow
		n = Get_Pos_Arg(D_ARG(2));
		if (n > file->file.size - file->file.index) file->file.index = file->file.size;
		else if (n < -file->file.index) file->file.index = 0;
		else file->file.index += n;
		goto seeked;

	case A_AT:
		n = Get_Pos_Arg(D_ARG(2));
		file->file.index = (n > 0) ? n - 1 : 0;
		goto seeked;
	case A_ATZ:
		file->file.index = Get_Pos_Arg(D_ARG(2));
		goto seeked;

    case A_HEADQ:
		DECIDE(file->file.index == 0);

    case A_TAILQ:
		DECIDE(file->file.index >= file->file.size);

    case A_PASTQ:
		DECIDE(file->file.index > file->file.size);

	case A_CLEAR:
		// The write policy is checked when the port is opened.
		// When the port is opened with a read-only policy, this call
		// would be silently ignored without the check below.
		if(!GET_FLAG(file->modes, RFM_WRITE)) Trap1(RE_WRITE_ERROR, path);
		SET_FLAG(file->modes, RFM_RESEEK);
		SET_FLAG(file->modes, RFM_TRUNCATE);
		file->length = 0;
		if (OS_Do_Device(file, RDC_WRITE) < 0) Trap1(RE_WRITE_ERROR, path);
		break;

	/* Not yet implemented:
		A_PICK,					// 41
		A_PATH,					// 42
		A_PATH_SET,				// 43
		A_FIND,					// 44
		A_SELECT,				// 45
		A_TAKE,					// 49
		A_INSERT,				// 50
		A_REMOVE,				// 52
		A_CHANGE,				// 53
		A_POKE,					// 54
		A_FLUSH,				// 65
	*/

	default:
		Trap1(RE_NO_PORT_ACTION, Get_Action_Word(action));
	}

	return R_RET;

seeked:
	// fit index in available range...
	if (file->file.index < 0)
		file->file.index = 0;
	else if (file->file.index > file->file.size)
		file->file.index = file->file.size;

	SET_FLAG(file->modes, RFM_RESEEK);
	return R_ARG1;

is_true:
	return R_TRUE;

is_false:
	return R_FALSE;
}


/***********************************************************************
**
*/	void Init_File_Scheme(void)
/*
**		Associate the FILE:// scheme with the above native
**		actions. This will later be used by SET-SCHEME when
**		the scheme is initialized.
**
***********************************************************************/
{
	Register_Scheme(SYM_FILE, 0, File_Actor);
}


#ifdef low_usage
//	// was in Read_File above...
//	if (args & AM_READ_LINES) {
//		REBYTE *bp = BIN_HEAD(ser);
//		REBYTE *lp;
//		REBSER *blk = Make_Block(1 + Count_Lines(bp, len));
//		REBVAL *val = Append_Value(blk);
//		Set_Binary(val, ser); // temp - keep it save from GC
//		Set_Block(ds, blk); // accounts for GC
//		while (*bp) {
//			lp = bp;
//			len = Next_Line(&bp);
//			val = Append_Value(blk);
//			Set_String(val, Decode_UTF8_Series(lp, len));
//		}
//		Remove_Series(blk, 0, 1); // remove temp binary
//	}
#endif
