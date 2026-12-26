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
**  Module:  s-mold.c
**  Summary: value to string conversion
**  Section: strings
**  Author:  Carl Sassenrath
**  Notes:
**
***********************************************************************/

//#define	INCLUDE_TYPE_NAMES		// include the value names table
#include "sys-core.h"
#include "sys-scan.h"
#include <float.h>

#define STOID static void

#define	MAX_QUOTED_STR	50	// max length of "string" before going to { }

//typedef REBSER *(*MOLD_FUNC)(REBVAL *, REBSER *, REBCNT);
typedef void (*MOLD_FUNC)(REBVAL *, REB_MOLD *);

//const REBYTE New_Line[4] = {LF, 0};

const REBYTE Punctuation[] = ".,-/";
enum REB_Punct {
	PUNCT_DOT = 0, // Must be 0
	PUNCT_COMMA,   // Must be 1
	PUNCT_DASH,
	PUNCT_SLASH,
	PUNCT_MAX
};

REBYTE *Char_Escapes;
#define MAX_ESC_CHAR (0x60-1) // size of escape table
#define IS_CHR_ESC(c) ((c) <= MAX_ESC_CHAR && Char_Escapes[c])

// What molding a string does with each byte. A string series holds valid
// UTF-8 (only ASCII when SER_UTF8 is not set), so a byte's class says
// enough without decoding: the classes up to MC_CONT are copied as they
// are, the others are counted by Sniff_UTF8 and escaped by Emit_Mold_Text.
enum Mold_Char_Class {
	MC_PLAIN,      // ASCII copied as it is
	MC_LEAD,       // first byte of a char from U+00C0 (copied)
	MC_CONT,       // continuation byte (copied, not a char of its own)
	MC_BRACE_IN,   // {
	MC_BRACE_OUT,  // }
	MC_QUOTE,      // "
	MC_NEWLINE,    // LF
	MC_ESC,        // ^X escape (Char_Escapes)
	MC_PAREN,      // ^(XX) escape: ^(1E) and ^(7F)
	MC_C2,         // 0xC2 lead: U+0080..U+009F are ^(XX), the rest copied
};
static REBYTE Mold_Class[256];

REBYTE *URL_Escapes;
#define MAX_URL_CHAR (0x80-1)
#define IS_URL_ESC(c)  ((c) <= MAX_URL_CHAR && (URL_Escapes[c] & ESC_URL))
#define IS_FILE_ESC(c) ((c) <= MAX_URL_CHAR && (URL_Escapes[c] & ESC_FILE))
#define IS_QFILE_ESC(c) ((c) <= MAX_URL_CHAR && (URL_Escapes[c] & ESC_QFILE))

enum {
	ESC_URL = 1,
	ESC_FILE = 2,
	ESC_EMAIL = 4,
	ESC_QFILE = 8, // must be escaped even in quoted file notation %"..."
};

/***********************************************************************
************************************************************************
**
**	SECTION: Global Mold Utilities
**
************************************************************************
***********************************************************************/

/***********************************************************************
**
*/  REBSER *Emit(REB_MOLD *mold, char *fmt, ...)
/*
***********************************************************************/
{
	va_list args;
	REBYTE ender = 0;
	REBSER *series = mold->series;

	ASSERT2(SERIES_WIDE(series) ==2, 9997);

	va_start(args, fmt);

	for (; *fmt; fmt++) {
		switch (*fmt) {
		case 'W':	// Word symbol
			Append_UTF8(series, Get_Word_Name(va_arg(args, REBVAL*)), -1);
			break;
		case 'V':	// Value
			Mold_Value(mold, va_arg(args, REBVAL*), TRUE);
			break;
		case 'S':	// String of bytes
			Append_Bytes(series, va_arg(args, const char*));
			break;
		case 'C':	// Char
			Append_Byte(series, va_arg(args, REBCNT));
			break;
		case 'E':	// Series (byte or uni)
			{
				REBSER *src = va_arg(args, REBSER*);
				Insert_String(series, SERIES_TAIL(series), src, 0, SERIES_TAIL(src), 0);
			}
			break;
		case 'I':	// Integer
			Append_Int(series, va_arg(args, REBINT));
			break;
		case 'i':
			Append_Int_Pad(series, va_arg(args, REBINT), -9);
			Trim_Tail(mold->series, '0');
			break;
		case '2':	// 2 digit int (for time)
			Append_Int_Pad(series, va_arg(args, REBINT), 2);
			break;
		case 'T':	// Type name
			Append_UTF8(series, Get_Type_Name(va_arg(args, REBVAL*)), -1);
			break;
		case 'N':	// Symbol name
			Append_UTF8(series, Get_Sym_Name(va_arg(args, REBCNT)), -1);
			break;
		case '+':	// Add #( if mold/all
			if (GET_MOPT(mold, MOPT_MOLD_ALL)) {
				Append_Bytes(series, "#(");
				ender = ')';
			}
			break;
		case 'D':	// Datatype symbol: #(type
			Append_UTF8(series, Get_Sym_Name(va_arg(args, REBCNT)), -1);
			break;
		case 'B':	// Boot string
			Append_Boot_Str(series, va_arg(args, REBINT));
			break;
		default:
			Append_Byte(series, *fmt);
		}
	}
	va_end(args);

	if (ender) Append_Byte(series, ender);

	return series;
}


/***********************************************************************
**
*/  REBSER *Prep_String(REBSER *series, REBYTE **str, REBCNT len)
/*
**		Helper function for the string related Mold functions below.
**		Creates or expands the series and provides the location to
**		copy text into.
**
***********************************************************************/
{
	REBCNT tail;

	if (!series) {
		series = Make_Binary(len);
		series->tail = len;
		*str = STR_HEAD(series);
	}
	else {
		tail = SERIES_TAIL(series);
		EXPAND_SERIES_TAIL(series, len);
		*str = STR_SKIP(series, tail);
	}
	return series;
}


/***********************************************************************
**
*/  REBYTE *Prep_Mold_Series(REB_MOLD *mold, REBCNT len)
/*
***********************************************************************/
{
	REBCNT tail = SERIES_TAIL(mold->series);

	EXPAND_SERIES_TAIL(mold->series, len);

	return STR_SKIP(mold->series, tail);
}


/***********************************************************************
************************************************************************
**
**	SECTION: Local MOLD Utilities
**
************************************************************************
***********************************************************************/

/***********************************************************************
**
*/  void Pre_Mold(REBVAL *value, REB_MOLD *mold)
/*
**		Emit the initial datatype function, depending on /ALL option
**
***********************************************************************/
{
	Emit(mold, GET_MOPT(mold, MOPT_MOLD_ALL) ? "#(T " : "make T ", value);
}


/***********************************************************************
**
*/  void End_Mold(REB_MOLD *mold)
/*
**		Finish the mold, depending on /ALL with close block.
**
***********************************************************************/
{
	if (GET_MOPT(mold, MOPT_MOLD_ALL)) Append_Byte(mold->series, ')');
}


static REBCNT Mold_Index(REBVAL *value)
{
	// 1-based index for the construction syntax (in chars for UTF-8 strings)
	REBCNT idx = VAL_INDEX(value);
	if (ANY_STR(value) && IS_UTF8_SERIES(VAL_SERIES(value))) {
		if (idx > VAL_TAIL(value)) idx = VAL_TAIL(value);
		idx = UTF8_Length(VAL_BIN_HEAD(value), idx);
	}
	return idx + 1;
}
/***********************************************************************
**
*/  void Post_Mold(REBVAL *value, REB_MOLD *mold)
/*
**		For series that has an index, add the index for mold/all.
**		Add closing block.
**
***********************************************************************/
{
	if (VAL_INDEX(value)) {
		Append_Byte(mold->series, ' ');
		Append_Int(mold->series, Mold_Index(value));
	}
	if (GET_MOPT(mold, MOPT_MOLD_ALL)) Append_Byte(mold->series, ')');
}


/***********************************************************************
**
*/  void New_Indented_Line(REB_MOLD *mold)
/*
**		Create a newline with auto-indent on next line if needed.
**
***********************************************************************/
{
	REBINT n;
	REBYTE *cp = 0;

	// Check output string has content already but no terminator:
	if (mold->series->tail) {
		cp = STR_LAST(mold->series);
		if (*cp == ' ' || *cp == '\t') *cp = '\n';
		else cp = 0;
	}

	// Add terminator:
	if (!cp) Append_Byte(mold->series, '\n');

	// Add proper indentation:
	if (!GET_MOPT(mold, MOPT_INDENT)) {
		for (n = 0; n < mold->indent; n++)
			Append_Bytes(mold->series, "    ");
	}
}


/***********************************************************************
************************************************************************
**
**	SECTION: Char/String Datatypes
**
************************************************************************
***********************************************************************/

typedef struct REB_Str_Flags {
	REBCNT escape;		// escaped chars
	REBCNT brace_in;	// {
	REBCNT brace_out;	// }
	REBCNT newline;		// lf
	REBCNT quote;		// "
	REBCNT paren;		// (1234)
	REBCNT malign;
	REBLEN chars;
	REBLEN invalid;
	REBFLG has_unicode;
	REBLEN bytes;
} REB_STRF;



STOID Sniff_String(REBSER* ser, REBCNT idx, REB_STRF* sf, REB_MOLD* mold)
{
	// Scan to find out what special chars the string contains.
	REBYTE* bp = STR_SKIP(ser, idx);
	REBYTE* ep = STR_TAIL(ser);
	REBCNT  c = 0;
	REBCNT  state = 0;
	REBLEN clen;
	// Account for opening delimiter
	REBCNT  limit = MOLD_HAS_LIMIT(mold) ? mold->limit - 1 : NO_LIMIT;
	if (limit == 0) return;

	sf->invalid = 0;

	while (bp < ep) {
		for (; bp < ep; ++bp) {
			if (UTF8_Decode_Step(&state, &c, *bp)) {
				if (state != UTF8_REJECT)
					continue;
			}
			break;
		}
		if (state != UTF8_ACCEPT) {
			while (bp < ep && (*bp & 0xC0) == 0x80) {
				c = *bp++;
				if (c >= 0x7f || c == 0x1e) { // non ASCII or ^ must be (00) escaped
					if (c < 0xA0 || c == 0x1e) { // do not AND with above
						sf->invalid += 4;
					}
					else {
						sf->has_unicode = 1; // replacement char will be UTF-8 encoded
						sf->invalid += UTF8_Codepoint_Size(c) - 1;
					}
				}
				else if (IS_CHR_ESC(c)) {
					sf->invalid += 1;
				}
			}
			state = UTF8_ACCEPT;
			continue;
		}
		bp++;
		clen = UTF8_Codepoint_Size(c);
		// Check limit before counting this char
		if (limit != NO_LIMIT) {
			if ((sf->chars + sf->newline + sf->escape + sf->paren) >= limit) break;
			if (clen > 1) {
				mold->limit += clen - 1;
			}
		}

		sf->chars++;
		sf->bytes += clen;

		switch (c) {
		case '{':
			sf->brace_in++;
			break;
		case '}':
			sf->brace_out++;
			if (sf->brace_out > sf->brace_in) sf->malign++;
			break;
		case '"':
			sf->quote++;
			break;
		case '\n':
			sf->newline++;
			break;
		default:
			if (c == 0x7f || c == 0x1e)
				sf->paren += 4;
			else if (c > 0x7f && c < 0xA0)
				sf->paren += 3;
			else if (IS_CHR_ESC(c))
				sf->escape++;
			else if (c > 0x7f)
				sf->has_unicode = 1;
		}
	}
	if (sf->brace_in != sf->brace_out) sf->malign++;
}

static REBYTE *Emit_Mold_Char(REBYTE *bp, REBU32 chr)
{
	if (chr >= 0x7f || chr == 0x1e) {  // non ASCII or ^ must be (00) escaped
		if (chr < 0xA0 || chr == 0x1e) { // do not AND with above
			*bp++ = '^';
			*bp++ = '(';
			bp = Form_Hex2(bp, chr);
			*bp++ = ')';
			return bp;
		}
	}
	else if (IS_CHR_ESC(chr)) {
		*bp++ = '^';
		*bp++ = Char_Escapes[chr];
		return bp;
	}

	bp += Encode_UTF8_Char(bp, chr);
	return bp;
}

STOID Mold_Char(REBSER *dst, REBU32 chr, REBOOL molded)
{
	REBCNT tail = SERIES_TAIL(dst);
	REBYTE *bp;

	if (!molded) {
		REBCNT len = UTF8_Codepoint_Size(chr);
		EXPAND_SERIES_TAIL(dst, len);
		Encode_UTF8_Char(BIN_TAIL(dst) - len, chr);
		if (len > 1) UTF8_SERIES(dst);
	}
	else {
		EXPAND_SERIES_TAIL(dst, 10); // worst case: #"^(1234)"
		bp = BIN_SKIP(dst, tail);
		*bp++ = '#';
		*bp++ = '"';
		bp = Emit_Mold_Char(bp, chr);
		*bp++ = '"';
		if (chr >= 0xA0) UTF8_SERIES(dst); // chars below are escaped
		dst->tail = AS_REBLEN(bp - STR_HEAD(dst));
	}
	STR_TERM(dst);
}

STOID Sniff_UTF8(const REBYTE *bp, const REBYTE *ep, REB_STRF *sf)
{
	// Counts what Sniff_String counts, for a whole string without a mold
	// limit. Runs of plain ASCII are only skipped over.
	const REBYTE *rs;
	REBLEN chars = 0;

	sf->bytes = (REBLEN)(ep - bp);
	while (bp < ep) {
		rs = bp;
		while (bp < ep && Mold_Class[*bp] == MC_PLAIN) bp++;
		chars += (REBLEN)(bp - rs);
		if (bp >= ep) break;

		switch (Mold_Class[*bp]) {
		case MC_CONT:
			bp++;
			continue;  // part of the char before
		case MC_LEAD:
			sf->has_unicode = 1;
			break;
		case MC_C2:
			if (bp + 1 < ep && bp[1] < 0xA0) sf->paren += 3;  // 2 bytes become ^(XX)
			else sf->has_unicode = 1;
			break;
		case MC_BRACE_IN:
			sf->brace_in++;
			break;
		case MC_BRACE_OUT:
			sf->brace_out++;
			if (sf->brace_out > sf->brace_in) sf->malign++;
			break;
		case MC_QUOTE:
			sf->quote++;
			break;
		case MC_NEWLINE:
			sf->newline++;
			break;
		case MC_ESC:
			sf->escape++;
			break;
		case MC_PAREN:
			sf->paren += 4;
			break;
		}
		chars++;
		bp++;
	}
	sf->chars = chars;
	if (sf->brace_in != sf->brace_out) sf->malign++;
}

static REBYTE *Emit_Mold_Text(REBYTE *dp, const REBYTE *bp, const REBYTE *ep, REBOOL braced, REBOOL malign)
{
	// The text of a string between its delimiters, as Emit_Mold_Char
	// would write it char by char. Runs of bytes which need no escape are
	// copied at once.
	const REBYTE *rs;
	REBYTE c;

	while (bp < ep) {
		rs = bp;
		while (bp < ep && Mold_Class[*bp] <= MC_CONT) bp++;
		if (bp > rs) {
			memcpy(dp, rs, bp - rs);
			dp += bp - rs;
			if (bp >= ep) break;
		}
		c = *bp++;
		switch (Mold_Class[c]) {
		case MC_C2:
			if (*bp < 0xA0) {  // U+0080..U+009F
				*dp++ = '^';
				*dp++ = '(';
				dp = Form_Hex2(dp, *bp++);
				*dp++ = ')';
			}
			else {
				*dp++ = c;
				*dp++ = *bp++;
			}
			break;
		case MC_BRACE_IN:
		case MC_BRACE_OUT:
			if (braced && malign) *dp++ = '^';
			*dp++ = c;
			break;
		case MC_NEWLINE:
			if (braced) *dp++ = c;
			else { *dp++ = '^'; *dp++ = '/'; }
			break;
		case MC_QUOTE:
			if (!braced) *dp++ = '^';  // a quoted string never holds one
			*dp++ = c;
			break;
		case MC_ESC:
			*dp++ = '^';
			*dp++ = Char_Escapes[c];
			break;
		case MC_PAREN:
			*dp++ = '^';
			*dp++ = '(';
			dp = Form_Hex2(dp, c);
			*dp++ = ')';
			break;
		}
	}
	return dp;
}

STOID Mold_String_Limited(REBSER *ser, REBCNT idx, REB_MOLD *mold);

STOID Mold_String_Series(REBVAL *value, REB_MOLD *mold)
{
	REBSER *ser = VAL_SERIES(value);
	REBCNT idx = VAL_INDEX(value);
	REB_STRF sf = {0};
	const REBYTE *bp;
	const REBYTE *ep;
	REBYTE *dp;
	REBLEN dlen;
	REBOOL braced;

	// Empty string:
	if (idx >= VAL_TAIL(value)) {
		Append_Bytes(mold->series, "\"\"");  //Trap0(RE_PAST_END);
		return;
	}

	if (MOLD_HAS_LIMIT(mold)) {
		if (!MOLD_OVER_LIMIT(mold)) Mold_String_Limited(ser, idx, mold);
		return;
	}

	bp = STR_SKIP(ser, idx);
	ep = STR_TAIL(ser);
	Sniff_UTF8(bp, ep, &sf);
	if (sf.has_unicode)
		UTF8_SERIES(mold->series); // Mark mold result as UTF8.

	// A short one is emitted as "string", otherwise as {string}:
	braced = !(sf.chars <= MAX_QUOTED_STR && sf.quote == 0 && sf.newline < 3);
	if (braced) {
		if (!sf.malign) sf.brace_in = sf.brace_out = 0;
		dlen = sf.bytes + sf.brace_in + sf.brace_out + sf.escape + sf.paren + 2;
	}
	else {
		dlen = sf.bytes + sf.newline + sf.escape + sf.paren + 2;
	}
	dp = Prep_Mold_Series(mold, dlen);
	*dp++ = braced ? '{' : '"';
	dp = Emit_Mold_Text(dp, bp, ep, braced, sf.malign != 0);
	*dp++ = braced ? '}' : '"';
	*dp = 0;
}

STOID Mold_String_Limited(REBSER *ser, REBCNT idx, REB_MOLD *mold)
{
	// Molding with a limit (mold/part) counts chars and cuts the output,
	// so it decodes the string char by char.
	REB_STRF sf = {0};
	const REBYTE *bp;
	const REBYTE *ep;
	REBYTE *dp;
	REBU32 c;
	REBLEN dlen;
	REBYTE *dend;

	Sniff_String(ser, idx, &sf, mold);
	if (sf.has_unicode)
		UTF8_SERIES(mold->series); // Mark mold result as UTF8.

	bp = STR_SKIP(ser, idx);
	ep = bp + sf.bytes;
	REBLEN bytes = sf.bytes;

	// If it is a short quoted string, emit it as "string":
	if (sf.chars <= MAX_QUOTED_STR && sf.quote == 0 && sf.newline < 3) {

		dlen = bytes + sf.newline + sf.escape + sf.paren + 2 + sf.invalid;
		dp = Prep_Mold_Series(mold, dlen);
		dend = dp + dlen;

		*dp++ = '"';
		while (bp < ep && dp < dend) {
			c = UTF8_Decode_Codepoint(&bp, &bytes);
			if (c == UNI_ERROR) c = UNI_REPLACEMENT_CHAR;
			dp = Emit_Mold_Char(dp, c);
		}
		if (bp >= ep) {
			// only close if we emitted everything within limit
			*dp++ = '"';
		}
		*dp = 0;
		return;
	}

	// It is a braced string, emit it as {string}:
	if (!sf.malign) sf.brace_in = sf.brace_out = 0;

	dlen = bytes + sf.brace_in + sf.brace_out + sf.escape + sf.paren + 2 + sf.invalid;
	dp = Prep_Mold_Series(mold, dlen);
	dend = dp + dlen;

	*dp++ = '{';

	while (bp < ep && dp < dend) {
		c = UTF8_Decode_Codepoint(&bp, &bytes);
		switch (c) {
		case '{':
		case '}':
			if (sf.malign) {
				*dp++ = '^';
				*dp++ = c;
				break;
			}
			// fall through
		case '\n':
		case '"':
			*dp++ = c;
			break;
		case UNI_ERROR:
			c = UNI_REPLACEMENT_CHAR;
			// fall thru
		default:
			dp = Emit_Mold_Char(dp, c);
		}
	}
	if (bp >= ep) {
		// only close if we emitted everything within limit
		*dp++ = '}';
	}
	*dp = 0;
}

STOID Mold_All_String(REBVAL *value, REB_MOLD *mold)
{
	// The string that is molded for /all option:
	REBVAL val;

	//// ???? move to above Mold_String_Series function????

	Pre_Mold(value, mold); // #(file! part
	val = *value;
	VAL_INDEX(&val) = 0;
	if (IS_BINARY(value)) Mold_Binary(&val, mold);
	else {
		VAL_SET(&val, REB_STRING);
		Mold_String_Series(&val, mold);
	}
	Post_Mold(value, mold);
}

// Same as Mold_All_String, but forcing contruction syntax like #(file! ...)
STOID Mold_All_Constr_String(REBVAL *value, REB_MOLD *mold)
{
	// The string that is molded for /all option:
	REBVAL val;
	// prep...
	Emit(mold, "#(T ", value); // #(file! part
	// string...
	val = *value;
	VAL_INDEX(&val) = 0;
	VAL_SET(&val, REB_STRING);
	Mold_String_Series(&val, mold);
	// post...
	if (VAL_INDEX(value)) {
		Append_Byte(mold->series, ' ');
		Append_Int(mold->series, Mold_Index(value));
	}
	Append_Byte(mold->series, ')');
}

#ifdef not_used
STOID Mold_Issue(REBVAL *value, REB_MOLD *mold)
{
	REBUNI *dp;
	REBCNT n;
	REBUNI c;
	REBSER *ser = VAL_SERIES(value);

	dp = Prep_Uni_Series(mold, VAL_LEN(value)+1); // '#' extra

	*dp++ = '#';

	for (n = VAL_INDEX(value); n < VAL_TAIL(value); n++) {
		c = GET_ANY_CHAR(ser, n);
		if (IS_LEX_DELIMIT(c)) c = '?';
		*dp++ = c;
	}

	*dp = 0;
}
#endif

/* Used also for emails at this moment! */
STOID Mold_Url(REBVAL *value, REB_MOLD *mold)
{
	REBCNT n;
	REBYTE c;
	REBCNT len = VAL_LEN(value);
	REBCNT idx = VAL_INDEX(value);
	REBYTE *bp = VAL_BIN_HEAD(value);
	REBYTE required = (VAL_TYPE(value) == REB_EMAIL ? '@' : ':');
	REBCNT found = 0;

	// check if construction syntax is needed...
	// 1. empty content
	if (len == 0) {
mold_constr:
		Mold_All_Constr_String(value, mold);
		return;
	}
	// 2. contains a delimiter or invalid required chars
	for (n = idx; n < VAL_TAIL(value); n++) {
		c = bp[n];
		if (IS_LEX_DELIMIT(c)) {
			// allow / inside urls...
			if (c == '/' && required == ':') continue;
			goto mold_constr;
		}
		if (c == required) {
			if (found) {
				if (
					required == '@' || // invalid email.. (only one @ allowed)
					n == idx+1         // invalid word.. (starts with ::)
				) goto mold_constr;
				continue; // only first position is stored!
			}
			if (n == idx) goto mold_constr; // at head
			found = n;
		}
	}
	// 3. required char (@ or :) found on head or tail!
	if (!found || found == n-1) goto mold_constr;
	// else output as it is...
	Insert_String(mold->series, AT_TAIL, VAL_SERIES(value), VAL_INDEX(value), VAL_LEN(value), 0);
}

STOID Mold_File(REBVAL *value, REB_MOLD *mold)
{
	REBYTE *dp;
	REBINT c;
	REBCNT len = VAL_LEN(value);
	const REBYTE *bp;
	REBCNT bytes = len;
	REBCNT esc = 0;   // chars escaped in %file notation
	REBCNT qesc = 0;  // chars escaped in %"file" notation
	REBOOL quote;

	// Count chars which must be hex encoded in each notation:
	bp = VAL_DATA(value);
	while (bytes > 0) {
		c = UTF8_Decode_Codepoint(&bp, &bytes);
		if (IS_FILE_ESC(c))  esc++;
		if (IS_QFILE_ESC(c)) qesc++;
	}

	// Use %"..." when some chars may stay literal only inside quotes (space, ()[]{}<>),
	// or when the file is just a colon (%: is a set-word).
	// (ESC_QFILE chars are a subset of ESC_FILE chars)
	quote = (esc > qesc) || (len == 1 && VAL_DATA(value)[0] == ':');

	len += 1 + (quote ? 2 + 2 * qesc : 2 * esc); // % (+ quotes) + hex escapes

	dp = Prep_Mold_Series(mold, len);
	*dp++ = '%';
	if (quote) *dp++ = '"';

	// reset input
	bp = VAL_DATA(value);
	bytes = VAL_LEN(value);
	while (bytes > 0) {
		c = UTF8_Decode_Codepoint(&bp, &bytes);
		if (quote ? IS_QFILE_ESC(c) : IS_FILE_ESC(c)) dp = Form_Hex_Esc(dp, c);  // c => %xx
		else dp += Encode_UTF8_Char(dp, c);
	}
	if (quote) *dp++ = '"';
	*dp = 0; // tail already set from Prep.
}

STOID Mold_Tag(REBVAL *value, REB_MOLD *mold)
{
	Append_Byte(mold->series, '<');
	Insert_String(mold->series, AT_TAIL, VAL_SERIES(value), VAL_INDEX(value), VAL_LEN(value), 0);
	Append_Byte(mold->series, '>');

}

STOID Mold_Handle(REBVAL *value, REB_MOLD *mold)
{
	const REBYTE *name = VAL_HANDLE_NAME(value);
	if (name != NULL) {
		Append_Bytes(mold->series, "#(handle! ");
		Append_Bytes(mold->series, cs_cast(name));
		if (IS_CONTEXT_HANDLE(value)) {
			if (!IS_USED_HOB(VAL_HANDLE_CTX(value)))
				Append_Bytes(mold->series, " unset!");
			else {
				REBCNT idx = VAL_HANDLE_CTX(value)->index;
				REBHSP spec = PG_Handles[idx];
				REBINT len;
				if (spec.mold) {
					len = spec.mold(VAL_HANDLE_CTX(value), BUF_PRINT);
					if (len > 0) {
						Append_Byte(mold->series, ' ');
						Append_Bytes_Len(mold->series, STR_HEAD(BUF_PRINT), len);
					}
				}
			}
		}
		Append_Byte(mold->series, ')');
	}
	else {
		Emit(mold, "+T", value);
	}
}

/***********************************************************************
**
*/	void Mold_Binary(REBVAL *value, REB_MOLD *mold)
/*
***********************************************************************/
{
	REBCNT len = VAL_LEN(value);
	REBSER *out;
	REBOOL indented = !GET_MOPT(mold, MOPT_INDENT);

	CHECK_MOLD_LIMIT(mold, len);

	switch (Get_System_Int(SYS_OPTIONS, OPTIONS_BINARY_BASE, 16)) {
	default:
	case 16:
		out = Encode_Base16(value, 0, len, indented && len > 32);
		break;
	case 64:
		Append_Bytes(mold->series, "64");
		out = Encode_Base64(value, 0, len, indented && len > 64, FALSE);
		break;
	case 2:
		Append_Byte(mold->series, '2');
		out = Encode_Base2(value, 0, len, indented && len > 8);
		break;
	}

	Emit(mold, "#{E}", out);
}

STOID Mold_Ref(REBVAL *value, REB_MOLD *mold)
{
	if (GET_MOPT(mold, MOPT_MOLD_ALL)) goto mold_ref_all;

	// Scan to find out what special chars the string contains?
	REBYTE *bp = VAL_BIN(value);
	REBUNI *up = (REBUNI*)bp;
	REBUNI c;
	REBCNT n;

	for (n = VAL_INDEX(value); n < VAL_TAIL(value); n++) {
		c = (BYTE_SIZE(VAL_SERIES(value))) ? (REBUNI)(bp[n]) : up[n];
		if (c == '@') goto mold_ref_all;
		if (IS_LEX_WORD(c) || IS_LEX_NUMBER(c)) continue;
		if (c < 21 || IS_LEX_ANY_SPACE(c) || IS_LEX_DELIMIT(c)) goto mold_ref_all;
	}

	Append_Byte(mold->series, '@');
	Insert_String(mold->series, AT_TAIL, VAL_SERIES(value), VAL_INDEX(value), VAL_LEN(value), 0);
	return;
mold_ref_all:
	Mold_All_Constr_String(value, mold);
}


/***********************************************************************
************************************************************************
**
**	SECTION: Block Series Datatypes
**
************************************************************************
***********************************************************************/

STOID Mold_Block_Series(REB_MOLD *mold, REBSER *series, REBCNT index, REBYTE *sep)
{
	REBSER *out = mold->series;
	REBOOL line_flag = FALSE; // newline was part of block
	REBOOL had_lines = FALSE;
	REBVAL *value = BLK_SKIP(series, index);
	REBOOL indented = !GET_MOPT(mold, MOPT_INDENT);

	if (!sep) sep = b_cast("[]");

	if (SERIES_TAIL(series) <= index) { // empty
		Append_Bytes(out, cs_cast(sep));
		return;
	}

	// Recursion check: (variation of: Find_Same_Block(MOLD_LOOP, value))
	for (value = BLK_HEAD(MOLD_LOOP); NOT_END(value); value++) {
		if (VAL_SERIES(value) == series) {
			Emit(mold, "C...C", sep[0], sep[1]);
			return;
		}
	}
	value = Append_Value(MOLD_LOOP);
	Set_Block(value, series);

	if (sep[1]) {
		Append_Byte(out, sep[0]); // Opening bracket.
	}

	// I'm not using the original IS_END macro because the series may be sliced (and thus not null-terminated).
	// SERIES_TAIL value is validated above.
	REBLEN len = SERIES_TAIL(series) - index;

	value = BLK_SKIP(series, index);
	while (len-- > 0) {
		// check if we can end sooner with molding..
		if (MOLD_HAS_LIMIT(mold) && MOLD_OVER_LIMIT(mold)) return;
		if (VAL_GET_LINE(value)) {
			if (indented && (sep[1] || line_flag)) {
				if(!had_lines && !line_flag) {
					had_lines = TRUE;
					mold->indent++;
				}
				New_Indented_Line(mold);
			}
			
		}
		line_flag = TRUE;
		Mold_Value(mold, value, TRUE);
		value++;
		if (len > 0)
			Append_Byte(out, (sep[0] == '/') ? '/' : ' ');
	}

	if (sep[1]) {
		if (indented && (VAL_GET_LINE(value) || had_lines)) {
			if (had_lines) mold->indent--;
			New_Indented_Line(mold);
		}
		Append_Byte(out, sep[1]);
	}

	Remove_Last(MOLD_LOOP);
}

STOID Mold_Block(REBVAL *value, REB_MOLD *mold, REBFLG molded)
{
	REBYTE *sep = NULL;
	REBOOL all = GET_MOPT(mold, MOPT_MOLD_ALL);
	REBSER *series = mold->series;

	if (SERIES_WIDE(VAL_SERIES(value)) == 0)
		Crash(RP_BAD_WIDTH, sizeof(REBVAL), 0, VAL_TYPE(value));

	// Reset index if it is over series tail: (a: [1 2]  b: tail a  clear a  mold b)
	if (VAL_INDEX(value) > VAL_TAIL(value))
		VAL_INDEX(value) = VAL_TAIL(value);

	// Optimize when no index needed:
	if (VAL_INDEX(value) == 0)
		all = FALSE;
	// Force construction syntax in special path cases:
	if (ANY_PATH(value)) {
		if (!GET_MOPT(mold, MOPT_MOLD_ALL) && VAL_TAIL(value) == VAL_INDEX(value)) return;
		if (VAL_TAIL(value) <= 1 || !IS_WORD(VAL_BLK_DATA(value)))
			all = TRUE;
		//else {
		//	REBVAL* val;
		//	for (val = VAL_BLK_DATA(value); NOT_END(val); val++) {
		//		if (!(ANY_WORD(val))
		//	}
		//}
		//	
		//all = TRUE;
	}


	if (all) {
		REBOOL was_all = GET_MOPT(mold, MOPT_MOLD_ALL);
		SET_FLAG(mold->opts, MOPT_MOLD_ALL);
		Pre_Mold(value, mold); // #(block! part
		Mold_Block_Series(mold, VAL_SERIES(value), 0, 0);
		Post_Mold(value, mold);
		// Construction syntax may be forced only for this value (special path cases),
		// so don't let it leak to the values which follow.
		if (!was_all) CLR_FLAG(mold->opts, MOPT_MOLD_ALL);
	}
	else
	{
		switch(VAL_TYPE(value)) {

		case REB_MAP:
			Pre_Mold(value, mold);
			sep = 0;

		case REB_BLOCK:
			if (GET_MOPT(mold, MOPT_ONLY)) {
				CLR_FLAG(mold->opts, MOPT_ONLY); // only top level
				sep = b_cast("\000\000");
			}
			else sep = 0;
			break;

		case REB_PAREN:
			sep = b_cast("()");
			break;

		case REB_GET_PATH:
			if (molded) series = Append_Byte(series, ':');
			sep = b_cast("/");
			break;

		case REB_LIT_PATH:
			if (molded) series = Append_Byte(series, '\'');
			/* fall through */
		case REB_PATH:
		case REB_SET_PATH:
			sep = b_cast("/");
			break;
		}

		if (VAL_TAIL(value)==0)
			Append_Bytes(mold->series, sep ? cs_cast(sep) : "[]");
		else 
			Mold_Block_Series(mold, VAL_SERIES(value), VAL_INDEX(value), sep);

		if (VAL_TYPE(value) == REB_SET_PATH)
			if (molded) Append_Byte(series, ':');
	}
}

STOID Mold_Hash(REBVAL *value, REB_MOLD *mold)
{
	// Always uses the construction syntax: #(hash! [...])
	// With /all the whole series is molded followed by the index (if not at head),
	// else only values from the current position.
	REBOOL all = GET_MOPT(mold, MOPT_MOLD_ALL);

	// Reset index if it is over series tail
	if (VAL_INDEX(value) > VAL_TAIL(value))
		VAL_INDEX(value) = VAL_TAIL(value);

	Emit(mold, "#(T ", value);
	Mold_Block_Series(mold, VAL_SERIES(value), all ? 0 : VAL_INDEX(value), 0);
	if (all && VAL_INDEX(value)) {
		Append_Byte(mold->series, ' ');
		Append_Int(mold->series, Mold_Index(value));
	}
	Append_Byte(mold->series, ')');
}

STOID Mold_Simple_Block(REB_MOLD *mold, REBVAL *block, REBCNT len)
{
	// Simple molder for error locations. Series must be valid.
	// Max length in chars must be provided.
	REBCNT start = SERIES_TAIL(mold->series);

	while (NOT_END(block)) {
		if ((SERIES_TAIL(mold->series) - start) > len) break;
		Mold_Value(mold, block, TRUE);
		block++;
		if (NOT_END(block)) Append_Byte(mold->series, ' ');
	}

	// If it's too large, truncate it:
	if ((SERIES_TAIL(mold->series) - start) > len) {
		SERIES_TAIL(mold->series) = start + len;
		Append_Bytes(mold->series, "...");
	}
}

STOID Form_Block_Series(REBSER *blk, REBCNT index, REB_MOLD *mold, REBSER *frame)
{
	// Form a series (part_mold means mold non-string values):
	REBINT n;
	REBINT len = SERIES_TAIL(blk) - index;
	REBVAL *val;
	REBVAL *wval;

	if (len < 0) len = 0;

	for (n = 0; n < len;) {
		val = BLK_SKIP(blk, index+n);
		wval = 0;
		if (frame && (IS_WORD(val) || IS_GET_WORD(val))) {
			wval = Find_Word_Value(frame, VAL_WORD_SYM(val));
			if (wval) val = wval;
		}
		Mold_Value(mold, val, wval != 0);
		n++;
		if (GET_MOPT(mold, MOPT_LINES)) {
			Append_Byte(mold->series, LF);
		}
		else {
			// Add a space if needed:
			if (n < len 
				&& (!mold->series->tail || *STR_LAST(mold->series) != LF)
				&& !GET_MOPT(mold, MOPT_TIGHT)
			)
				Append_Byte(mold->series, ' ');
		}
	}
}


/***********************************************************************
************************************************************************
**
**	SECTION: Special Datatypes
**
************************************************************************
***********************************************************************/

#ifdef removed
STOID Mold_Logic(REB_MOLD *mold, REBVAL *value)
{
	REBYTE buf[20];
	Pre_Mold(value, mold);

	INT_TO_STR(VAL_LOGIC(value), buf);
	Append_Bytes(mold->series, buf);
	Append_Byte(mold->series, ' ');

	old_Block_Series(mold, BLK_HEAD(VAL_LOGIC_WORDS(value)), 0);

	End_Mold(mold);
}
#endif

STOID Mold_Typeset(REBVAL *value, REB_MOLD *mold, REBFLG molded)
{
	REBINT n;

	if (molded) {
		Pre_Mold(value, mold);	// #(typeset! or make typeset!
		Append_Byte(mold->series, '[');
	}

	// Convert bits to types (we can make this more efficient !!)
	for (n = 0; n < REB_MAX; n++) {
		if (TYPE_CHECK(value, n)) {
			Emit(mold, "N ", n + 1);
		}
	}
	Trim_Tail(mold->series, ' ');

	if (molded) {
		//Form_Typeset(value, mold & ~(1<<MOPT_MOLD_ALL));
		Append_Byte(mold->series, ']');
		End_Mold(mold);
	}
}

STOID Mold_Function(REBVAL *value, REB_MOLD *mold)
{
	Pre_Mold(value, mold);

	Append_Byte(mold->series, '[');

	Mold_Block_Series(mold, VAL_FUNC_SPEC(value), 0, 0); //// & ~(1<<MOPT_MOLD_ALL)); // Never literalize it (/all).

	if (IS_FUNCTION(value) || IS_CLOSURE(value)	|| (IS_OP(value) && VAL_GET_EXT(value) == REB_FUNCTION))
		Mold_Block_Series(mold, VAL_FUNC_BODY(value), 0, 0);

	Append_Byte(mold->series, ']');
	End_Mold(mold);
}

STOID Mold_Map(REBVAL *value, REB_MOLD *mold, REBFLG molded)
{
	REBSER *mapser = VAL_SERIES(value);
	REBVAL *val;
	REBOOL all = GET_MOPT(mold, MOPT_MOLD_ALL);
	REBOOL indented = !GET_MOPT(mold, MOPT_INDENT);
	REBCNT count = 0;

	// Prevent endless mold loop:
	if (Find_Same_Block(MOLD_LOOP, value) > 0) {
		// Value containing itself cannot be expressed in the construction syntax
		if (all) Trap1(RE_RECURSIVE_VALUE, Get_Type(VAL_TYPE(value)));
		Append_Bytes(mold->series, "#[...]");
		return;
	}
	Append_Val(MOLD_LOOP, value);

	if (molded) {
		if (all) {
			Emit(mold, "#(T [", value);
		} else {
			Append_Bytes(mold->series, "#[");
		}
	}

	// Mold all not removed entries
	mold->indent++;
	for (val = BLK_HEAD(mapser); NOT_END(val) && NOT_END(val+1); val += 2) {
		if (!VAL_MAP_REMOVED(val)) {
			count++;
			if (molded) {
				if(indented) 
					New_Indented_Line(mold);
				else if (val > BLK_HEAD(mapser))
					Append_Byte(mold->series, ' ');
			}
			else if (count > 1) {
				Append_Byte(mold->series, '\n');
			}
			Emit(mold, "V V", val, val+1);
		}
	}
	mold->indent--;

	if (molded) {
		if(indented && count>0) New_Indented_Line(mold);
		Append_Byte(mold->series, ']');
	}

	End_Mold(mold);
	Remove_Last(MOLD_LOOP);
}

STOID Form_Object(REBVAL *value, REB_MOLD *mold)
{
	REBSER *wser = VAL_OBJ_WORDS(value);
	REBVAL *words = BLK_HEAD(wser);
	REBVAL *vals  = VAL_OBJ_VALUES(value); // first value is context
	REBCNT n;

	// Prevent endless mold loop:
	if (Find_Same_Block(MOLD_LOOP, value) > 0) {
		Append_Bytes(mold->series, "...]");
		return;
	}
	Append_Val(MOLD_LOOP, value);

	// Mold all words and their values:
	for (n = 1; n < SERIES_TAIL(wser); n++) {
		if (!VAL_GET_OPT(words+n, OPTS_HIDE))
			Emit(mold, "N: V\n", VAL_WORD_SYM(words+n), vals+n);
	}
	Remove_Last(mold->series);
	Remove_Last(MOLD_LOOP);
}

STOID Mold_Object_Block(REBVAL *value, REB_MOLD *mold, REBOOL no_none)
{
	// Mold words and values of the object as a block: [word: value ...]
	// Hidden words are not included; none values are skipped when requested.
	REBSER *wser;
	REBVAL *words;
	REBVAL *vals; // first value is context
	REBCNT n;
	REBOOL indented = !GET_MOPT(mold, MOPT_INDENT);
	REBOOL first = TRUE;

	ASSERT(VAL_OBJ_FRAME(value), RP_NO_OBJECT_FRAME);

	wser = VAL_OBJ_WORDS(value);
//	if (wser < 1000)
//		Dump_Block_Raw(VAL_OBJ_FRAME(value), 0, 1);
	words = BLK_HEAD(wser);

	vals  = VAL_OBJ_VALUES(value); // first value is context

	Append_Byte(mold->series, '[');

	// Prevent infinite looping:
	if (Find_Same_Block(MOLD_LOOP, value) > 0) {
		// Value containing itself cannot be expressed in the construction syntax
		if (GET_MOPT(mold, MOPT_MOLD_ALL)) Trap1(RE_RECURSIVE_VALUE, Get_Type(VAL_TYPE(value)));
		Append_Bytes(mold->series, "...]");
		return;
	}
	Append_Val(MOLD_LOOP, value);

	mold->indent++;
	for (n = 1; n < SERIES_TAIL(wser); n++) {
		if (
			!VAL_GET_OPT(words+n, OPTS_HIDE) &&
			((VAL_TYPE(vals+n) > REB_NONE) || !(no_none || GET_MOPT(mold, MOPT_NO_NONE)))
		){
			if(indented)
				New_Indented_Line(mold);
			else if (!first)
				Append_Byte(mold->series, ' ');
			first = FALSE;

			Append_UTF8(mold->series, Get_Sym_Name(VAL_WORD_SYM(words+n)), -1);
			//Print("Slot: %s", Get_Sym_Name(VAL_WORD_SYM(words+n)));
			Append_Bytes(mold->series, ": ");
			if (IS_WORD(vals+n) && !GET_MOPT(mold, MOPT_MOLD_ALL)) Append_Byte(mold->series, '\'');
			Mold_Value(mold, vals+n, TRUE);
			if (MOLD_HAS_LIMIT(mold) && MOLD_OVER_LIMIT(mold)) {
				// early escape
				Remove_Last(MOLD_LOOP);
				return;
			}
		}
	}
	mold->indent--;
	if (indented) New_Indented_Line(mold);
	Append_Byte(mold->series, ']');
	Remove_Last(MOLD_LOOP);
}

STOID Mold_Object(REBVAL *value, REB_MOLD *mold)
{
	Pre_Mold(value, mold);
	Mold_Object_Block(value, mold, FALSE);
	if (MOLD_HAS_LIMIT(mold) && MOLD_OVER_LIMIT(mold)) return;
	End_Mold(mold);
}

STOID Mold_Module(REBVAL *value, REB_MOLD *mold)
{
	// Module is molded as its spec (header) and body (words and values):
	//     make module! [[title: "..." ...] [word: value ...]]
	// Only used (not none) fields of the spec are included.
	REBVAL spec;
	REBOOL indented = !GET_MOPT(mold, MOPT_INDENT);

	Pre_Mold(value, mold);
	Append_Byte(mold->series, '[');
	mold->indent++;

	if (indented) New_Indented_Line(mold);
	if (VAL_MOD_SPEC(value)) {
		SET_OBJECT(&spec, VAL_MOD_SPEC(value));
		Mold_Object_Block(&spec, mold, TRUE);
	}
	else Append_Bytes(mold->series, "[]");
	if (MOLD_HAS_LIMIT(mold) && MOLD_OVER_LIMIT(mold)) return;

	if (indented) New_Indented_Line(mold);
	else Append_Byte(mold->series, ' ');
	Mold_Object_Block(value, mold, FALSE);
	if (MOLD_HAS_LIMIT(mold) && MOLD_OVER_LIMIT(mold)) return;

	mold->indent--;
	if (indented) New_Indented_Line(mold);
	Append_Byte(mold->series, ']');
	End_Mold(mold);
}

STOID Mold_Error(REBVAL *value, REB_MOLD *mold, REBFLG molded)
{
	ERROR_OBJ *err;
	REBVAL *msg;  // Error message block

	// Protect against recursion. !!!!

	if (VAL_ERR_NUM(value) < RE_THROW_MAX) {
		Disarm_Throw_Error(value);
	}

	if (molded) {
		Mold_Object(value, mold);
		return;
	}

	err = VAL_ERR_VALUES(value);

	// Form: ** <type> Error:
	Emit(mold, "\n** WB", &err->type, RS_ERRS+0);

	// Append: error message ARG1, ARG2, etc.
	msg = Find_Error_Info(err, 0);
	if (msg) {
		if (!IS_BLOCK(msg)) Mold_Value(mold, msg, 0);
		else {
			//start = DSP + 1;
			//Reduce_In_Frame(VAL_ERR_OBJECT(value), VAL_BLK_DATA(msg));
			//SERIES_TAIL(DS_Series) = DSP + 1;
			//Form_Block_Series(DS_Series, start, mold, 0);
			Form_Block_Series(VAL_SERIES(msg), 0, mold, VAL_ERR_OBJECT(value));
		}
	} else
		Append_Boot_Str(mold->series, RS_ERRS+1);

	Append_Byte(mold->series, '\n');

	// Form: ** Where: function
	value = &err->where;
	if (VAL_TYPE(value) > REB_NONE) {
		Append_Boot_Str(mold->series, RS_ERRS+2);
		Mold_Value(mold, value, 0);
		Append_Byte(mold->series, '\n');
	}

	// Form: ** Near: location
	value = &err->nearest;
	if (VAL_TYPE(value) > REB_NONE) {
		Append_Boot_Str(mold->series, RS_ERRS+3);
		if (IS_STRING(value)) // special case: source file line number
			Append_String(mold->series, VAL_SERIES(value), 0, VAL_TAIL(value));
		else if (IS_BLOCK(value))
			Mold_Simple_Block(mold, VAL_BLK_DATA(value), 60);
		Append_Byte(mold->series, '\n');
	}
}


/***********************************************************************
************************************************************************
**
**	SECTION: Global Mold Functions
**
************************************************************************
***********************************************************************/

/***********************************************************************
**
*/  void Mold_Value(REB_MOLD *mold, REBVAL *value, REBFLG molded)
/*
**		Mold or form any value to string series tail.
**
***********************************************************************/
{
	REBYTE buf[60];
	REBINT len;
	REBSER *ser = mold->series;
	REBVAL snapped;

	CHECK_STACK(&len);

	ASSERT2(SERIES_WIDE(mold->series) == sizeof(REBUNI), RP_BAD_SIZE);
	ASSERT2(ser, RP_NO_BUFFER);

	// Index may be inside of a multi-byte sequence (invalidated by a modification
	// made through another reference), use a value with a valid index instead.
	if (ANY_STR(value) && VAL_INDEX(value) < VAL_TAIL(value)) {
		REBCNT idx = Val_Str_Index(value);
		if (idx != VAL_INDEX(value)) {
			snapped = *value;
			VAL_INDEX(&snapped) = idx;
			value = &snapped;
		}
	}

	// Special handling of string series: {
	if (ANY_STR(value) && !IS_TAG(value)) { // tag! has different rules!

		// Forming a string:
		if (!molded) {
			//@@ `form` does not perform implicit dehexing like Rebol 2!
			//@@ https://github.com/Oldes/Rebol-issues/issues/2710
			//if (IS_URL(value)) {
			//	REBSER* tmp = Dehex_String(VAL_BIN_DATA(value), VAL_LEN(value), '%', FALSE);
			//	Append_Bytes(ser, SERIES_DATA(tmp));
			//}
			//else {
				Insert_String(ser, NO_LIMIT, VAL_SERIES(value), VAL_INDEX(value), VAL_LEN(value), 0);
			//}
			return;
		}

		// Special format for ALL string series when not at head:
		if (GET_MOPT(mold, MOPT_MOLD_ALL)
			&& (VAL_INDEX(value) != 0 || (VAL_TYPE(value) >= REB_EMAIL && VAL_TAIL(value) == 0))) {
				Mold_All_String(value, mold);
				return;
		}
	}

	switch (VAL_TYPE(value)) {
	case REB_NONE:
		Append_Bytes(ser, molded ? "_" : "none");
		break;

	case REB_LOGIC:
		Append_Bytes(ser, VAL_LOGIC(value) ? (molded?"#(true)":"true") : (molded?"#(false)":"false"));
		break;

	case REB_INTEGER:
		len = Emit_Integer(buf, VAL_INT64(value));
		goto append;

	case REB_DECIMAL:
	case REB_PERCENT:
		len = Emit_Decimal(buf, VAL_DECIMAL(value), IS_PERCENT(value)?DEC_MOLD_PERCENT:0,
			Punctuation[GET_MOPT(mold, MOPT_COMMA_PT) ? PUNCT_COMMA : PUNCT_DOT], mold->digits);
		goto append;

	case REB_MONEY:
		len = Emit_Money(value, buf, mold->opts);
		goto append;

	case REB_CHAR:
		Mold_Char(ser, VAL_CHAR(value), (REBOOL)molded);
		break;

	case REB_PAIR:
		// Both coordinates fit the buffer, so they are appended at once.
		len = Emit_Float32(buf, VAL_PAIR_X(value), DEC_MOLD_MINIMAL, Punctuation[PUNCT_DOT], mold->digits/2);
		buf[len++] = 'x';
		len += Emit_Float32(buf + len, VAL_PAIR_Y(value), DEC_MOLD_MINIMAL, Punctuation[PUNCT_DOT], mold->digits/2);
		Append_Bytes_Len(ser, buf, len);
		break;

	case REB_TUPLE:
		len = Emit_Tuple(value, buf);
		goto append;

	case REB_TIME:
		//len = Emit_Time(value, buf, Punctuation[GET_MOPT(mold, MOPT_COMMA_PT) ? PUNCT_COMMA : PUNCT_DOT]);
		Emit_Time(mold, value, FALSE);
		break;

	case REB_DATE:
		Emit_Date(mold, value);
		break;

	case REB_STRING:
		// FORM happens in top section.
		Mold_String_Series(value, mold);
		break;

	case REB_BINARY:
		if (molded) {
			if (GET_MOPT(mold, MOPT_MOLD_ALL) && VAL_INDEX(value) != 0) {
				Mold_All_String(value, mold);
				return;
			}
			Mold_Binary(value, mold);
		}
		else {
			Emit(mold, "E",  Encode_Base16(value, 0, NO_LIMIT, FALSE));
		}
		break;

	case REB_FILE:
		if (VAL_LEN(value) == 0) {
			Append_Bytes(ser, "%\"\"");
			break;
		}
		Mold_File(value, mold);
		break;

	case REB_EMAIL:
	case REB_URL: {
		REBYTE c0 = VAL_DATA(value)[0];
		if ((GET_MOPT(mold, MOPT_MOLD_ALL) && VAL_INDEX(value) != 0)
			|| VAL_TAIL(value) == 0
			|| NOT_FOUND == Find_Str_Char(VAL_SERIES(value), 0, 0,
				VAL_TAIL(value), 1, VAL_TYPE(value) == REB_EMAIL ? '@' : ':', 0)
			|| c0 == '%'
			|| (VAL_TYPE(value) == REB_EMAIL
				&& (c0 == '#' || c0 == '\'' || c0 == ':' || c0 == '<')))
		{
			Mold_All_Constr_String(value, mold);
			return;
		}
		Mold_Url(value, mold);
		break;
	}

	case REB_TAG:
		if (GET_MOPT(mold, MOPT_MOLD_ALL)
			&& (VAL_INDEX(value) != 0 || VAL_TAIL(value) == 0)) {
			Mold_All_String(value, mold);
		}
		else Mold_Tag(value, mold);
		break;

//		Mold_Issue(value, mold);
//		break;

	case REB_BITSET:
		// uses always construction syntax
		Emit(mold, "#(T ", value);
		Mold_Bitset(value, mold);
		Append_Byte(mold->series, ')');
		break;

	case REB_IMAGE:
		Pre_Mold(value, mold);
		if (!GET_MOPT(mold, MOPT_MOLD_ALL)) {
			Append_Byte(ser, '[');
			Mold_Image_Data(value, mold);
			Append_Byte(ser, ']');
			End_Mold(mold);
		}
		else {
			REBVAL val = *value;
			VAL_INDEX(&val) = 0; // mold all of it
			Mold_Image_Data(&val, mold);
			Post_Mold(value, mold);
		}
		break;

	case REB_BLOCK:
	case REB_PAREN:
		if (molded)
			Mold_Block(value, mold, molded);
		else
			Form_Block_Series(VAL_SERIES(value), VAL_INDEX(value), mold, 0);
		break;

	case REB_PATH:
	case REB_SET_PATH:
	case REB_GET_PATH:
	case REB_LIT_PATH:
		Mold_Block(value, mold, molded);
		break;

	case REB_VECTOR:
		Mold_Vector(value, mold, molded);
		break;

	case REB_DATATYPE:
		if (molded) {
			Emit(mold, "#(D)", VAL_DATATYPE(value) + 1);
		}
		else {
			Append_UTF8(ser, Get_Sym_Name(VAL_DATATYPE(value) + 1), -1);
		}
		break;

	case REB_TYPESET:
		Mold_Typeset(value, mold, molded);
		break;

	case REB_WORD:
		// This is a high frequency function, so it is optimized.
		Append_UTF8(ser, Get_Sym_Name(VAL_WORD_SYM(value)), -1);
		break;

	case REB_SET_WORD:
		if(molded)
			Emit(mold, "W:", value);
		else
			Append_UTF8(ser, Get_Sym_Name(VAL_WORD_SYM(value)), -1);
		break;

	case REB_GET_WORD:
		if(molded)
			Emit(mold, ":W", value);
		else
			Append_UTF8(ser, Get_Sym_Name(VAL_WORD_SYM(value)), -1);
		break;

	case REB_LIT_WORD:
		if(molded)
			Emit(mold, "\'W", value);
		else
			Append_UTF8(ser, Get_Sym_Name(VAL_WORD_SYM(value)), -1);
		break;

	case REB_REF:
		// FORM happens in top section.
		Mold_Ref(value, mold);
		break;

	case REB_REFINEMENT:
		if(molded)
			Emit(mold, "/W", value);
		else
			Append_UTF8(ser, Get_Sym_Name(VAL_WORD_SYM(value)), -1);
		break;

	case REB_ISSUE:
		if(molded)
			Emit(mold, "#W", value);
		else
			Append_UTF8(ser, Get_Sym_Name(VAL_WORD_SYM(value)), -1);
		break;

	case REB_CLOSURE:
	case REB_FUNCTION:
	case REB_NATIVE:
	case REB_ACTION:
	case REB_COMMAND:
	case REB_OP:
		Mold_Function(value, mold);
		break;

	case REB_MODULE:
		if (!molded) Form_Object(value, mold);
		else Mold_Module(value, mold);
		break;

	case REB_OBJECT:
	case REB_PORT:
		if (!molded) Form_Object(value, mold);
		else Mold_Object(value, mold);
		break;

	case REB_TASK:
		Mold_Object(value, mold); //// | (1<<MOPT_NO_NONE));
		break;

	case REB_ERROR:
		Mold_Error(value, mold, molded);
		break;

	case REB_MAP:
		Mold_Map(value, mold, molded);
		break;

	case REB_HASH:
		if (molded)
			Mold_Hash(value, mold);
		else
			Form_Block_Series(VAL_SERIES(value), VAL_INDEX(value), mold, 0);
		break;
	
	case REB_EVENT:
		Mold_Event(value, mold);
		break;

	case REB_STRUCT:
	{
		REBVAL blk;
		
		Emit(mold, "#(T ", value);
		if (GET_MOPT(mold, MOPT_MOLD_ALL)) {
			Set_Block(&blk, VAL_STRUCT_SPEC(value));
			Emit(mold, "V", &blk);
		}
		else if (VAL_STRUCT_NAME(value)) {
			Append_UTF8(ser, Get_Sym_Name(VAL_STRUCT_NAME(value)), -1);
		}
		else {
			Form_Integer(buf, VAL_STRUCT_ID(value));
			Append_UTF8(ser, buf, -1);
		}
		Get_Struct_Reflect(&blk, &VAL_STRUCT(value), SYM_BODY);
		Emit(mold, " V)", &blk);
		Free_Series(VAL_SERIES(&blk));
		break;
	}

	case REB_HANDLE:
		Mold_Handle(value, mold);
		break;

	case REB_REBCODE:
	case REB_FRAME:
	case REB_LIBRARY:
	case REB_UTYPE:
		// Value has no printable form, so just print its name.
		if (!molded) Emit(mold, "?T?", value);
		else Emit(mold, "+T", value);
		break;

	case REB_UNSET:
		if(molded) Append_Bytes(ser,"#(unset)");
		break;
	case REB_END:
		if(molded) Append_Bytes(ser,"#(end)");
		break;
	default:
		Crash(RP_DATATYPE+5, VAL_TYPE(value));
	}
	return;

append:
	Append_Bytes_Len(ser, buf, len);

}


/***********************************************************************
**
*/  REBSER *Form_Value(REBVAL *value, REBCNT opts, REBFLG copy)
/*
**		Form a value based on the mold opts provided.
**
***********************************************************************/
{
	REB_MOLD mo = {0};

	mo.opts = opts;
	Reset_Mold(&mo);
	Mold_Value(&mo, value, 0);
	return copy ? Copy_String(mo.series, 0, -1) : mo.series;
}


/***********************************************************************
**
*/  REBSER *Copy_Mold_Value(REBVAL *value, REBCNT opts)
/*
**		Form a value based on the mold opts provided.
**
***********************************************************************/
{
	REB_MOLD mo = {0};

	mo.opts = opts;
	Reset_Mold(&mo);
	Mold_Value(&mo, value, TRUE);
	return Copy_String(mo.series, 0, -1);
}


/***********************************************************************
**
*/	REBSER *Form_Reduce(REBSER *block, REBCNT index, REBVAL *delimiter, REBOOL all)
/*
**		Reduce a block and then form each value into a string. Return the
**		string or NULL if an unwind triggered while reducing.
**
***********************************************************************/
{
	REBINT start = DSP + 1;
	REBINT n;
	REB_MOLD mo = {0};
	if (delimiter) {
		while (index < BLK_LEN(block)) {
			index = Do_Next(block, index, 0);
			if (VAL_TYPE(DS_TOP) <= REB_NONE && !all) {
				DS_DROP;
				continue;
			}
			if (THROWN(DS_TOP)) {
				*DS_VALUE(start) = *DS_TOP;
				DSP = start;
				return NULL;
			}
			DS_PUSH(delimiter);
		}
		if (DSP >= start) DS_DROP;
	}
	else {
		while (index < BLK_LEN(block)) {
			index = Do_Next(block, index, 0);
			if (VAL_TYPE(DS_TOP) <= REB_NONE && !all) DS_DROP;
			else if (THROWN(DS_TOP)) {
				*DS_VALUE(start) = *DS_TOP;
				DSP = start;
				return NULL;
			}
		}
	}

	Reset_Mold(&mo);

	for (n = start; n <= DSP; n++)
		Mold_Value(&mo, &DS_Base[n], 0);

	DSP = start;

	return Copy_String(mo.series, 0, -1);
}


/***********************************************************************
**
*/  REBSER *Form_Tight_Block(REBVAL *blk)
/*
***********************************************************************/
{
	REB_MOLD mo = {0};
	REBVAL *val;

	Reset_Mold(&mo);
	for (val = VAL_BLK_DATA(blk); NOT_END(val); val++)
		Mold_Value(&mo, val, 0);
	return Copy_String(mo.series, 0, -1);
}


/***********************************************************************
**
*/  void Reset_Mold(REB_MOLD *mold)
/*
***********************************************************************/
{
	REBSER *buf = BUF_MOLD;
	REBINT len;

	if (!buf) Crash(RP_NO_BUFFER);

	if (SERIES_REST(buf) > MAX_COMMON)
		Shrink_Series(buf, MIN_COMMON);

	BLK_RESET(MOLD_LOOP);
	RESET_SERIES(buf);
	mold->series = buf;

	// This is not needed every time, but w/o a functional way to set the option,
	// it must be done like this and each time.
	if (GET_MOPT(mold, MOPT_MOLD_ALL)) len = MAX_DIGITS;
	else {
		len = Get_System_Int(SYS_OPTIONS, OPTIONS_DECIMAL_DIGITS, MAX_DIGITS);
		if (len > MAX_DIGITS) len = MAX_DIGITS;
		else if (len < 0) len = 0;
	}
	mold->digits = len;
	mold->limit = NO_LIMIT;
}


/***********************************************************************
**
*/	REBSER *Mold_Print_Value(REBVAL *value, REBCNT limit, REBFLG mold, REBOOL flat)
/*
**		Basis function for print.  Can do a form or a mold based
**		on the mold flag setting.  Can limit string output to a
**		specified size to prevent long console garbage output.
**
***********************************************************************/
{
	REB_MOLD mo = {0};

	Reset_Mold(&mo);
	if(flat) SET_FLAG(mo.opts, MOPT_INDENT);
	mo.limit = limit;

	Mold_Value(&mo, value, mold);

	if (limit != 0 && STR_LEN(mo.series) > limit) {
		SERIES_TAIL(mo.series) = limit;
		Append_Bytes(mo.series, "..."); // adds a null at the tail
	}

	return mo.series;
}


/***********************************************************************
**
*/  void Init_Mold(REBCNT size)
/*
***********************************************************************/
{
	REBYTE *cp;
	REBYTE c;
	REBYTE *dc;
	REBCNT n;

	Set_Root_Series(TASK_MOLD_LOOP, Make_Block(size/10), cb_cast("mold loop"));
	Set_Root_Series(TASK_BUF_MOLD, Make_Binary(size), cb_cast("mold buffer"));

	// Create quoted char escape table:
	Char_Escapes = cp = Make_CMem(MAX_ESC_CHAR+1); // cleared
	for (c = '@'; c <= '_'; c++) *cp++ = c;
	Char_Escapes[TAB] = '-';
	Char_Escapes[LF]  = '/';
	Char_Escapes['"'] = '"';
	Char_Escapes['^'] = '^';

	for (n = 0; n < 0x80; n++) Mold_Class[n] = IS_CHR_ESC(n) ? MC_ESC : MC_PLAIN;
	for (n = 0x80; n < 0xC0; n++) Mold_Class[n] = MC_CONT;
	for (n = 0xC0; n < 0x100; n++) Mold_Class[n] = MC_LEAD;
	Mold_Class['{']  = MC_BRACE_IN;
	Mold_Class['}']  = MC_BRACE_OUT;
	Mold_Class['"']  = MC_QUOTE;
	Mold_Class[LF]   = MC_NEWLINE;
	Mold_Class[0x1E] = MC_PAREN;  // would be ^^, which reads as an escaped caret
	Mold_Class[0x7F] = MC_PAREN;
	Mold_Class[0xC2] = MC_C2;
	
	URL_Escapes = cp = Make_CMem(MAX_URL_CHAR+1); // cleared
	// escape all chars from #"^(00)" to #"^(20)"
	for (c = 0; c <= ' '; c++) cp[c] = ESC_URL | ESC_FILE;
	// and also all chars which are a lexer delimiters + 3 common extra chars
	dc = b_cast(";\"()[]{}<>\x5C\x5E\x7F");
	for (c = (REBYTE)LEN_BYTES(dc); c > 0; c--) URL_Escapes[*dc++] = ESC_URL | ESC_FILE;
	// % is not being escaped in URLs (it is expected that user already used it for escaping the input)
	URL_Escapes['%'] |= ESC_FILE;
	// RFC3986 allows unescaped only: ALPHA, DIGIT and "-._~:/?#[]@!$&'()*+,;="
	// so include also folowing chars for url escaping...
	URL_Escapes['\x60'] |= ESC_URL;
	URL_Escapes['\x7C'] |= ESC_URL;

	// colon is not escaped in files (the lexer accepts it), file ":" is molded as %":"
	//URL_Escapes['\x3A'] |= ESC_FILE;

	// chars which must be escaped also in quoted file notation %"..."
	// (control chars, quote, and chars with special meaning inside quoted file)
	for (c = 0; c < ' '; c++) cp[c] |= ESC_QFILE;
	dc = b_cast("\"%;\x5C\x5E\x7F");
	for (c = (REBYTE)LEN_BYTES(dc); c > 0; c--) URL_Escapes[*dc++] |= ESC_QFILE;
}


/***********************************************************************
**
*/  void Dispose_Mold(void)
/*
***********************************************************************/
{
	// TASK_MOLD_LOOP and TASK_BUF_MOLD are released in Dispose_Core
	Free_Mem(Char_Escapes, MAX_ESC_CHAR + 1);
	Free_Mem( URL_Escapes, MAX_URL_CHAR + 1);
	Char_Escapes = NULL;
	URL_Escapes = NULL;
}