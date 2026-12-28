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
**  Module:  u-parse.c
**  Summary: parse dialect interpreter
**  Section: utility
**  Author:  Carl Sassenrath, Oldes
**  Notes:
**
***********************************************************************/

#include "sys-core.h"

// Parser flags:
enum Parse_Flags {
	PF_ALL = 1,
	PF_CASE = 2,
	PF_CASED = 4, // was set as initial option
};

#define BLOCK_COLLECT 1
typedef struct reb_parse_collect {
	REBVAL *value;
	REBVAL *ds_base; // DS_Base when value was set (the stack may be reallocated later)
	REBCNT  ds_rest; // size of the data stack at that time
	REBSER *block;
	REBCNT  mode;  // BLOCK_COLLECT, SYM_SET, SYM_INTO and SYM_AFTER
	REBINT  depth; // needed to detect error in: parse [1] [collect integer! keep (1)]
} REB_PARSE_COLLECT;

typedef struct reb_parse_collect_save {
	REB_PARSE_COLLECT parent; // the enclosing collect's state, restored at the end
	REBVAL  var;     // copy of the word of COLLECT SET/INTO/AFTER (the rules may be modified)
	REBFLG  has_var; // TRUE when var is used
	REBCNT  index;   // index of the variable's series, restored at the end
	REBINT  dsp;     // DSP restored at the end (drops a nested collect's slot), or -1
} REB_PARSE_COLLECT_SAVE;

typedef struct reb_parse {
	REBSER *series;
	REBCNT type;
	REBCNT flags;
	REBINT result;
//	REBVAL *retval;
	REB_PARSE_COLLECT *collect;
} REBPARSE;

enum parse_flags {
	PF_SET_OR_COPY, // test PF_COPY first; if false, this means PF_SET 
	PF_COPY,
	PF_NOT,
	PF_NOT2,
	PF_THEN,
	PF_AND,
	PF_REMOVE,
	PF_INSERT,
	PF_CHANGE,
	PF_RETURN,
	PF_WHILE,
	PF_ADVANCE, // used to report that although index was not changed, rule is suppose to advance
	PF_COLLECT,
	PF_KEEP,
	PF_PICK,
	PF_CAPTURE
};

#define MAX_PARSE_DEPTH 512

// Returns SYMBOL or 0 if not a command:
#define GET_CMD(n) (((n) >= SYM_OR_BAR && (n) <= SYM_END) ? (n) : 0)
#define VAL_CMD(v) GET_CMD(VAL_WORD_CANON(v))
#define HAS_CASE(p) (p->flags & AM_FIND_CASE)
#define IS_OR_BAR(v) (IS_WORD(v) && VAL_WORD_CANON(v) == SYM_OR_BAR)
#define SKIP_TO_BAR(r) while (NOT_END(r) && !IS_SAME_WORD(r, SYM_OR_BAR)) r++;
#define IS_BLOCK_INPUT(p) (p->type >= REB_BLOCK)

static REBCNT Parse_Rules_Loop(REBPARSE *parse, REBCNT index, REBSER *rser, REBCNT ridx, REBCNT depth);

void Print_Parse_Index(REBCNT type, REBVAL *rules, REBSER *series, REBCNT index)
{
	REBVAL val;
	Set_Series(type, &val, series);
	VAL_INDEX(&val) = index;
	//TODO: use console line width?
	Debug_Fmt_Limited(76, cb_cast("%r: %r"), rules, &val);
}


static void Set_Collect_Value(REB_PARSE_COLLECT *c, REBVAL *val)
{
	c->value   = val;
	c->ds_base = DS_Base;
	c->ds_rest = SERIES_REST(DS_Series);
}

static REBVAL *Collect_Value(REB_PARSE_COLLECT *c)
{
	if (c->ds_base != DS_Base) {
		// only the addresses are compared, the old memory is never read
		if (c->ds_base && c->value >= c->ds_base && c->value < c->ds_base + c->ds_rest)
			c->value = DS_Base + (c->value - c->ds_base);
		c->ds_base = DS_Base;
		c->ds_rest = SERIES_REST(DS_Series);
	}
	return c->value;
}

static REBCNT Parse_Index(REBVAL *val)
{
	// Index of the value, snapped to the char start when it is a string with
	// index inside of a multi-byte sequence (invalidated by a modification
	// made through another reference).
	if (ANY_STR(val) && VAL_INDEX(val) < VAL_TAIL(val)) return Val_Str_Index(val);
	return VAL_INDEX(val);
}

static REBVAL *Snap_Item(REBVAL *item, REBVAL *tmp)
{
	// Returns the item, or its copy (in tmp) with a valid index, when it is
	// a string with index inside of a multi-byte sequence.
	if (ANY_STR(item) && VAL_INDEX(item) < VAL_TAIL(item)) {
		REBCNT idx = Val_Str_Index(item);
		if (idx != VAL_INDEX(item)) {
			*tmp = *item;
			VAL_INDEX(tmp) = idx;
			return tmp;
		}
	}
	return item;
}


/***********************************************************************
**
*/	static REBVAL *Do_Paren(REBVAL *paren)
/*
**		Evaluate a paren found in the rules. The paren's block is a part
**		of the rules, which can be modified by the code, so it must be
**		protected from the GC while it is evaluated (#2375).
**
***********************************************************************/
{
	REBSER *ser = VAL_SERIES(paren);
	REBVAL *res;

	SAVE_SERIES(ser);
	res = Do_Block_Value_Throw(paren); // might GC
	UNSAVE_SERIES(ser);
	return res;
}


/***********************************************************************
**
*/	static REBCNT Parse_Rules(REBPARSE *parse, REBCNT index, REBSER *rser, REBCNT ridx, REBCNT depth)
/*
**		Run a rule block. The block is kept from the GC while it is used,
**		because code evaluated from the rules can drop all other references
**		to it (#2375).
**
***********************************************************************/
{
	REBCNT n;

	SAVE_SERIES(rser);
	n = Parse_Rules_Loop(parse, index, rser, ridx, depth);
	UNSAVE_SERIES(rser);
	return n;
}


/***********************************************************************
**
*/	static REBFLG Parse_Series(REBVAL *val, REBSER *rser, REBCNT ridx, REBCNT flags, REBCNT depth, REB_PARSE_COLLECT *collect)
/*
**		Returns TRUE if the rules matched and the end of the input was reached.
**		The input series may have been switched by a get-word or get-path,
**		so the tail of the series being parsed at the end is used.
**
***********************************************************************/
{
	REBPARSE parse;
	REBCNT n;

	parse.series = VAL_SERIES(val);
	parse.type = VAL_TYPE(val);
	parse.flags = flags;
	parse.result = 0;
	//parse.retval = NULL;
	parse.collect = collect;

	n = Parse_Rules(&parse, Parse_Index(val), rser, ridx, depth);
	return n != NOT_FOUND && n >= SERIES_TAIL(parse.series);
}


/***********************************************************************
**
*/	static REBCNT Set_Parse_Series(REBPARSE *parse, REBVAL *item)
/*
**		Change the series and return the new index.
**
***********************************************************************/
{
	parse->series = VAL_SERIES(item);
	parse->type = VAL_TYPE(item);
	if (IS_BINARY(item) || (parse->flags & PF_CASED)) parse->flags |= PF_CASE;
	else parse->flags &= ~PF_CASE;
	return (VAL_INDEX(item) > VAL_TAIL(item)) ? VAL_TAIL(item) : Parse_Index(item);
}


/***********************************************************************
**
*/	static REBVAL *Get_Parse_Value(REBVAL *item, REBVAL *tmp)
/*
**		Get the value of a word (when not a command) or path.
**		Returns all other values as-is.
**
**		A path is evaluated from a copy (in tmp), because the code in
**		the path may modify the rules the path is in (#2375). The copy
**		is also what is returned, when the path is a function.
**
***********************************************************************/
{
	if (IS_WORD(item)) {
		if (!VAL_CMD(item)) item = Get_Var(item);
	}
	else if (IS_PATH(item)) {
		REBSER *ser = VAL_SERIES(item);
		REBVAL *path;
		REBVAL *func;

		*tmp = *item;
		path = tmp;
		SAVE_SERIES(ser);
		func = Do_Path(&path, 0);
		UNSAVE_SERIES(ser);
		if (func) return tmp; // found a function
		item = DS_TOP;
	}
	return item;
}


/***********************************************************************
**
*/	static REBVAL *Do_Parse_Path(REBVAL *item, REBPARSE *parse, REBCNT *index, REBVAL *tmp)
/*
**		Handle a PATH, including get and set, that's found in a rule.
**
**		The path is evaluated from a copy (in tmp), because the code in
**		the path may modify the rules the path is in (#2375). The copy
**		is also what is returned, when the path is a function.
**
***********************************************************************/
{
	REBSER *ser = VAL_SERIES(item);
	REBVAL *path;
	REBVAL *res;
	REBVAL val;

	*tmp = *item;
	path = tmp;

	SAVE_SERIES(ser);
	if (IS_PATH(tmp)) {
		if (Do_Path(&path, 0)) res = tmp; // found a function
		else res = DS_TOP;
	}
	else if (IS_SET_PATH(tmp)) {
		Set_Series(parse->type, &val, parse->series);
		VAL_INDEX(&val) = *index;
		res = Do_Path(&path, &val) ? tmp : 0; // 0 for the SET case
	}
	else if (IS_GET_PATH(tmp)) {
		if (Do_Path(&path, 0)) res = tmp; // found a function
		else {
			res = DS_TOP;
			// CureCode #1263 change
			//		if (parse->type != VAL_TYPE(item) || VAL_SERIES(item) != parse->series) 
			if (!ANY_SERIES(res)) Trap1(RE_PARSE_SERIES, path);
			// caller resets the input
		}
	}
	else res = tmp;
	UNSAVE_SERIES(ser);

	return res;
}


/***********************************************************************
**
*/	static REBCNT Parse_Next_String(REBPARSE *parse, REBCNT index, REBVAL *item)
/*
**		Match the next item in the string ruleset.
**
**		If it matches, return the index just past it.
**		Otherwise return NOT_FOUND.
**
***********************************************************************/
{
	// !!! THIS CODE NEEDS CLEANUP AND REWRITE BASED ON OTHER CHANGES
	REBSER *series = parse->series;
	REBCNT flags = parse->flags | AM_FIND_MATCH | AM_FIND_TAIL;
	REBCNT ch1, ch2, size;
	REBVAL snapped;
//	int rewrite_needed;

	if (Trace_Level) {
		Trace_Value(7, item);
		Trace_String(8, STR_SKIP(series, index), series->tail - index);
	}

	if (IS_NONE(item)) return index;

	if (index >= series->tail) return NOT_FOUND;

	switch (VAL_TYPE(item)) {

	// Do we match a single character?
	case REB_CHAR:
		ch1 = VAL_CHAR(item);
		if (IS_UTF8_SERIES(series)) {
			ch2 = UTF8_Get_Codepoint(BIN_SKIP(series, index));
			size = UTF8_Codepoint_Size(VAL_CHAR(item));
		} else {
			ch2 = BIN_HEAD(series)[index];
			size = 1;
		}
		if (!HAS_CASE(parse)) {
			if (ch1 < UNICODE_CASES) ch1 = UP_CASE(ch1);
			if (ch2 < UNICODE_CASES) ch2 = UP_CASE(ch2);
		}
		index = (ch1 == ch2) ? index + size : NOT_FOUND;
		break;

	case REB_STRING:
	case REB_BINARY: 
	case REB_FILE:
	case REB_URL:
	case REB_EMAIL:
	case REB_REF:
		item = Snap_Item(item, &snapped);
		index = Find_Str_Str(series, 0, index, SERIES_TAIL(series), 1, VAL_SERIES(item), VAL_INDEX(item), VAL_LEN(item), flags);
		break;

	// Do we match to a char set?
	case REB_BITSET:
		if (IS_UTF8_SERIES(series)) {
			flags = Check_Bit(VAL_SERIES(item), UTF8_Get_Codepoint(BIN_SKIP(series, index)), !HAS_CASE(parse));
			index = flags ? index + UTF8_Next_Char_Size(BIN_HEAD(series), index) : NOT_FOUND;
		}
		else {
			flags = Check_Bit(VAL_SERIES(item), BIN_HEAD(series)[index], !HAS_CASE(parse));
			index = flags ? index + 1 : NOT_FOUND;
		}
		break;
/*
	case REB_DATATYPE:	// Currently: integer!
		if (VAL_DATATYPE(item) == REB_INTEGER) {
			REBCNT begin = index;
			while (IS_LEX_NUMBER(*str)) str++, index++;
			if (begin == index) index = NOT_FOUND;
		}
		break;
*/
	case REB_TAG:
		item = Snap_Item(item, &snapped);
		index = Find_Str_Tag(series, 0, index, SERIES_TAIL(series), 1, VAL_SERIES(item), VAL_INDEX(item), VAL_LEN(item), flags);
		break;

	default:
		Trap1(RE_PARSE_RULE, item);
	}

	return index;
}


/***********************************************************************
**
*/	static REBCNT Parse_Next_Block(REBPARSE *parse, REBCNT index, REBVAL *item)
/*
**		Used for parsing blocks to match the next item in the ruleset.
**		If it matches, return the index just past it. Otherwise, return zero.
**
***********************************************************************/
{
	// !!! THIS CODE NEEDS CLEANUP AND REWRITE BASED ON OTHER CHANGES
	REBSER *series = parse->series;
	REBVAL *blk = BLK_SKIP(series, index);

	if (Trace_Level) {
		Trace_Value(7, item);
		Trace_Value(8, blk);
	}

	switch (VAL_TYPE(item)) {

	// Look for specific datattype:
	case REB_DATATYPE:
		index++;
		if (VAL_TYPE(blk) == (REBYTE)VAL_DATATYPE(item)) break;
		goto no_result;

	// Look for a set of datatypes:
	case REB_TYPESET:
		index++;
		if (TYPE_CHECK(item, VAL_TYPE(blk))) break;
		goto no_result;

	// 'word
	case REB_LIT_WORD:
		index++;
		if (IS_WORD(blk) && !Compare_Word(blk, item, HAS_CASE(parse))) break;
		goto no_result;

	case REB_LIT_PATH:
		index++;
		if (IS_PATH(blk) && !Cmp_Block(blk, item, HAS_CASE(parse))) break;
		goto no_result;

	// Match with some other value:
	default:
		index++;
		if (Cmp_Value(blk, item, (REBOOL)HAS_CASE(parse))) goto no_result;
	}

	return index;

no_result:
	return NOT_FOUND;
}


/***********************************************************************
**
*/	static REBCNT To_Thru(REBPARSE *parse, REBCNT index, REBVAL *block, REBFLG is_thru)
/*
***********************************************************************/
{
	REBSER *series = parse->series;
	REBCNT type = parse->type;
	REBVAL *blk;
	REBVAL *item;
	REBVAL snapped;
	REBVAL ptmp;
	REBCNT cmd;
	REBCNT i;
	REBCNT len;
	REBCNT step = 1; // size of the value at the current position (bytes of the char in strings)
	REBU32 chr  = 0; // char at the current position (string input only)
	const REBOOL is_str = (type < REB_BLOCK && type != REB_BINARY);

	for (; index <= series->tail; index += step) {

		if (is_str) {
			// Decode the char only once for all alternatives.
			if (index < series->tail && IS_UTF8_SERIES(series)) {
				chr  = UTF8_Get_Codepoint(BIN_SKIP(series, index));
				step = UTF8_Next_Char_Size(BIN_HEAD(series), index);
			}
			else {
				chr  = BIN_HEAD(series)[index]; // ASCII char or the terminator at tail
				step = 1;
			}
		}

		for (blk = VAL_BLK(block); NOT_END(blk); blk++) {

			item = blk;

			// Deal with words and commands
			if (IS_WORD(item)) {
				if ((cmd = VAL_CMD(item))) {
					if (cmd == SYM_END) {
						if (index >= series->tail) {
							index = series->tail;
							goto found;
						}
						goto next;
					}
					else if (cmd == SYM_QUOTE) {
						item = ++blk; // next item is the quoted value
						if (IS_END(item)) goto bad_target;
						if (IS_PAREN(item)) {
							item = Do_Paren(item); // might GC
						}

					}
					else goto bad_target;
				}
				else {
					item = Get_Var(item);
				}
			}
			else if (IS_PATH(item)) {
				item = Get_Parse_Value(item, &ptmp);
			}

			// Try to match it:
			if (type >= REB_BLOCK) {
				if (IS_BLOCK(item) || IS_PAREN(item)) goto bad_target;
				i = Parse_Next_Block(parse, index, item);
				if (i != NOT_FOUND) {
					if (!is_thru) i--;
					index = i;
					goto found;
				}
			}
			else if (type == REB_BINARY) {
				REBYTE ch1 = *BIN_SKIP(series, index);

				// Handle special string types:
				if (IS_CHAR(item)) {
					if (VAL_CHAR(item) > 0xff) goto bad_target;
					if (ch1 == VAL_CHAR(item)) goto found1;
				}
				else if (IS_BINARY(item)) {
					if (ch1 == *VAL_BIN_DATA(item)) {
						len = VAL_LEN(item);
						if (len == 1) goto found1;
						if (0 == Compare_Bytes(BIN_SKIP(series, index), VAL_BIN_DATA(item), len, 0)) {
							if (is_thru) index += len;
							goto found;
						}
					}
				}
				else if (IS_INTEGER(item)) {
					if (VAL_INT64(item) > 0xff) goto bad_target;
					if (ch1 == VAL_INT32(item)) goto found1;
				}
				else goto bad_target;
			}
			else { // String
				REBU32 ch1 = chr;
				REBU32 ch2;

				if (!HAS_CASE(parse) && ch1 < UNICODE_CASES) ch1 = UP_CASE(ch1);

				// Handle special string types:
				if (IS_CHAR(item)) {
					ch2 = VAL_CHAR(item);
					if (!HAS_CASE(parse) && ch2 < UNICODE_CASES) ch2 = UP_CASE(ch2);
					if (ch1 == ch2) goto found1;
				}
				else if (IS_TAG(item)) {
					if (ch1 == '<') {
						item = Snap_Item(item, &snapped);
						i = Find_Str_Tag(series, 0, index, series->tail, 1, VAL_SERIES(item), VAL_INDEX(item), VAL_LEN(item),  AM_FIND_MATCH | parse->flags);
						if (i != NOT_FOUND) {
							if (is_thru) i += VAL_LEN(item) + 2;
							index = i;
							goto found;
						}
					}
				}
				// bitset
				else if (IS_BITSET(item)) {
					if (Check_Bit(VAL_SERIES(item), ch1, !HAS_CASE(parse)))
						goto found1;
				}
				else if (ANY_STR(item)) {
					item = Snap_Item(item, &snapped);
					ch2 = GET_UTF8_CHAR(VAL_SERIES(item), VAL_INDEX(item));
					if (!HAS_CASE(parse) && ch2 < UNICODE_CASES) ch2 = UP_CASE(ch2);
					if (ch1 == ch2) {
						len = VAL_LEN(item);
						if (len == 1) goto found1;
						i = Find_Str_Str(series, 0, index, SERIES_TAIL(series), 1, VAL_SERIES(item), VAL_INDEX(item), len, AM_FIND_MATCH | parse->flags);
						if (i != NOT_FOUND) {
							if (is_thru) i += len;
							index = i;
							goto found;
						}
					}
				}
				else if (IS_INTEGER(item)) {
					if (chr == (REBU32)VAL_INT32(item)) goto found1; // No casing!
				}
				else goto bad_target;
			}

next:		// Check for | (required if not end)
			blk++;
			if (IS_PAREN(blk)) blk++;
			if (IS_END(blk)) break;
			if (!IS_OR_BAR(blk)) {
				item = blk;
				goto bad_target;
			}
		}
	}
	return NOT_FOUND;

found:
	if (IS_PAREN(blk+1)) Do_Paren(blk+1);
	return index;

found1:
	if (IS_PAREN(blk+1)) Do_Paren(blk+1);
	return index + (is_thru ? step : 0);

bad_target:
	Trap1(RE_PARSE_RULE, item);
	return 0;
}


/***********************************************************************
**
*/	static REBCNT Parse_To(REBPARSE *parse, REBCNT index, REBVAL *item, REBFLG is_thru)
/*
**		Parse TO a specific:
**			1. integer - index position
**			2. END - end of input
**			3. value - according to datatype
**			4. block of values - the first one we hit
**
***********************************************************************/
{
	REBSER *series = parse->series;
	REBCNT i = 0;
	REBVAL snapped;

	// TO a specific index position.
	if (IS_INTEGER(item)) {
		i = (REBCNT)Int32(item) - (is_thru ? 0 : 1);
		if (i > series->tail) i = series->tail;
	}
	// END
	else if (IS_WORD(item) && VAL_WORD_CANON(item) == SYM_END) {
		i = series->tail;
	}
	else if (IS_BLOCK(item)) {
		i = To_Thru(parse, index, item, is_thru);
	}
	else {
		if (IS_BLOCK_INPUT(parse)) {
			REBVAL word; /// !!!Temp, but where can we put it?
			if (IS_LIT_WORD(item)) {  // patch to search for word, not lit.
				word = *item;
				VAL_SET(&word, REB_WORD);
				item = &word;
			}
			///i = Find_Value(series, index, tail-index, item, 1, (REBOOL)(PF_CASE & flags), FALSE, 1);
			i = Find_Block(series, index, series->tail, item, 1, HAS_CASE(parse)?AM_FIND_CASE:0, 1);
			if (i != NOT_FOUND && is_thru) i++;
		}
		else {// "str"
			REBCNT flags = (is_thru ? AM_FIND_TAIL : 0) | (HAS_CASE(parse) ? AM_FIND_CASE : 0);

			//O: not using ANY_BINSTR as TAG is now handled separately
			if (VAL_TYPE(item) >= REB_BINARY && VAL_TYPE(item) < REB_TAG) {
				item = Snap_Item(item, &snapped);
				i = Find_Str_Str(series, 0, index, series->tail, 1, VAL_SERIES(item), VAL_INDEX(item), VAL_LEN(item), flags);
			}
			// #"A"
			else if (IS_CHAR(item)) {
				i = Find_Str_Char(series, 0, index, series->tail, 1, VAL_CHAR(item), flags);
			}
			// bitset
			else if (IS_BITSET(item)) {
				i = Find_Str_Bitset(series, 0, index, series->tail, 1, VAL_BITSET(item), flags);
			}
			else if (IS_TAG(item)) {
				item = Snap_Item(item, &snapped);
				i = Find_Str_Tag(series, 0, index, series->tail, 1, VAL_SERIES(item), VAL_INDEX(item), VAL_LEN(item), flags);
			}
			else
				Trap1(RE_PARSE_RULE, item);
		}
	}

	return i;
}

#ifdef USE_DO_PARSE_RULE
//@@ https://github.com/Oldes/Rebol-issues/issues/2083
/***********************************************************************
**
*/	static REBCNT Do_Eval_Rule(REBPARSE *parse, REBCNT index, REBVAL **rule)
/*
**		Evaluate the input as a code block. Advance input if
**		rule succeeds. Return new index or failure.
**
**		Examples:
**			do skip
**			do end
**			do "abc"
**			do 'abc
**			do [...]
**			do variable
**			do datatype!
**			do quote 123
**			do into [...]
**
**		Problem: cannot write:  set var do datatype!
**
***********************************************************************/
{
	REBVAL value;
	REBVAL ptmp;
	REBVAL *item = *rule;
	REBCNT n;
	REBPARSE newparse;

	// First, check for end of input:
	if (index >= parse->series->tail) {
		if (IS_WORD(item) && VAL_CMD(item) == SYM_END) return index;
		else return NOT_FOUND;
	}

	// Evaluate next N input values:
	index = Do_Next(parse->series, index, FALSE);

	// Value is on top of stack (volatile!):
	value = *DS_POP;
	if (THROWN(&value)) Throw_Break(&value);

	// Get variable or command:
	if (IS_WORD(item)) {

		n = VAL_CMD(item);

		if (n == SYM_SKIP)
			return (IS_SET(&value)) ? index : NOT_FOUND;

		if (n == SYM_QUOTE) {
			item = item + 1;
			(*rule)++;
			if (IS_END(item)) Trap1(RE_PARSE_END, item-2);
			if (IS_PAREN(item)) {
				item = Do_Paren(item); // might GC
			}
		}
		else if (n == SYM_INTO) {
			item = item + 1;
			(*rule)++;
			if (IS_END(item)) Trap1(RE_PARSE_END, item-2);
			item = Get_Parse_Value(item, &ptmp); // sub-rules
			if (!IS_BLOCK(item)) Trap1(RE_PARSE_RULE, item-2);
			if (!ANY_BINSTR(&value) && !ANY_BLOCK(&value)) return NOT_FOUND;
			return Parse_Series(&value, VAL_SERIES(item), VAL_INDEX(item), parse->flags, 0, parse->collect) ? index : NOT_FOUND;
		}
		else if (n > 0)
			Trap1(RE_PARSE_RULE, item);
		else	
			item = Get_Parse_Value(item, &ptmp); // variable
	}
	else if (IS_PATH(item)) {
		item = Get_Parse_Value(item, &ptmp); // variable
	}
	else if (IS_SET_WORD(item) || IS_GET_WORD(item) || IS_SET_PATH(item) || IS_GET_PATH(item))
		Trap1(RE_PARSE_RULE, item);

	if (IS_NONE(item)) {
		return (VAL_TYPE(&value) > REB_NONE) ? NOT_FOUND : index;
	}

	// Copy the value into its own block:
	newparse.series = Make_Block(1);
	SAVE_SERIES(newparse.series);
	Append_Val(newparse.series, &value);
	newparse.type = REB_BLOCK;
	newparse.flags = parse->flags;
	newparse.result = 0;

	n = (Parse_Next_Block(&newparse, 0, item) != NOT_FOUND) ? index : NOT_FOUND;
	UNSAVE_SERIES(newparse.series);
	return n;
}
#endif // USE_DO_PARSE_RULE

/***********************************************************************
**
*/	static void Parse_Collect_End(REB_PARSE_COLLECT *collect, REB_PARSE_COLLECT_SAVE *save, REBOOL failed)
/*
***********************************************************************/
{
	REBSER *block = collect->block; // block of the ending collect
	REBVAL *val;
	REBVAL *item;

	// Restore the position of the variable's series (SET, INTO and AFTER):
	if (save->has_var) VAL_INDEX(Get_Var(&save->var)) = save->index;

	if (save->parent.block == NULL) {
		// Top-level collect: its state stays current, so the native can return
		// the result and a following COLLECT continues inside it (Red compatible).
		collect->depth = save->parent.depth;
		return;
	}
	// Drop the nested collect's slot (and any temporaries left above it):
	if (save->dsp >= 0) DSP = save->dsp;
	*collect = save->parent;

	// A failed nested block collect, which kept nothing, leaves no trace in its parent:
	if (failed && save->dsp >= 0 && SERIES_TAIL(block) == 0) {
		val = Collect_Value(collect);
		if (save->index < SERIES_TAIL(collect->block)) {
			item = BLK_SKIP(collect->block, save->index);
			if (IS_BLOCK(item) && VAL_SERIES(item) == block) {
				Remove_Series(collect->block, save->index, 1);
				if (VAL_INDEX(val) > save->index) VAL_INDEX(val)--;
			}
		}
	}
}

/***********************************************************************
**
*/	static void Parse_Keep(REBPARSE *parse, REBSER *series, REBCNT begin, REBCNT count, REBOOL pick)
/*
***********************************************************************/
{
	REBVAL *val;
	REBVAL *cval = Collect_Value(parse->collect);
	REBINT i, e;
	REBCNT c, n;
	REBSER *block = parse->collect->block; // Parse_Collect_Block(parse);
	REBCNT index;

	if (count == 0) return;

	if (parse->collect->depth == 0)
		Trap0(RE_PARSE_NO_COLLECT);

	ASSERT2(block, RP_MISC); // should never happen

	index = VAL_INDEX(cval);
	
	if (IS_BLOCK_INPUT(parse)) {
		if (count == 1) {
			Expand_Series(block, index, 1);
			*BLK_SKIP(block, index) = *BLK_SKIP(series, begin);
		}
		else if (pick) {
			Insert_Series(block, index, SERIES_SKIP(series, begin), count);
		}
		else {
			Expand_Series(block, index, 1);
			val = BLK_SKIP(block, index);
			VAL_SERIES(val) = Copy_Block_Len(series, begin, count);
			VAL_INDEX(val) = 0;
			VAL_SET(val, parse->type);
			count = 1;
		}
		VAL_INDEX(cval) = index + count;
		return;
	}
	
	if (ANY_BINSTR(cval)) {
		// e.g.: str: "" parse "abc" [collect into str some [keep skip]] str
		Insert_String(block, index, series, begin, count, FALSE);
		VAL_INDEX(cval) = index + count;
		return;
	}

	// collecting into block...

	if (IS_UTF8_SERIES(series)) {
		if (pick) {
			// e.g.: blk: [] parse "abc" [collect into blk some [keep pick skip]] blk
			e = begin + count;
			// count codepoints first, so the target is expanded only once
			for (n = 0, i = begin; i < e; n++)
				i += UTF8_Codepoint_Size(UTF8_Get_Codepoint(BIN_SKIP(series, i)));
			Expand_Series(block, index, n);
			val = BLK_SKIP(block, index);
			for (i = begin; i < e; i += UTF8_Codepoint_Size(c), val++) {
				c = UTF8_Get_Codepoint(BIN_SKIP(series, i));
				SET_CHAR(val, c);
			}
			VAL_INDEX(cval) = index + n;
		}
		else {
			// e.g.: blk: [] parse "abc" [collect into blk some [keep skip]] blk
			Expand_Series(block, index, 1);
			val = BLK_SKIP(block, index);
			// In UTF8 series count is number of bytes and not codepoints!
			if (count == 1) {
				SET_CHAR(val, BIN_HEAD(series)[begin]);
			}
			else if (count == UTF8_Next_Char_Size(BIN_HEAD(series), begin)) {
				SET_CHAR(val, UTF8_Get_Codepoint(BIN_SKIP(series, begin)));
			}
			else {
				VAL_SERIES(val) = Copy_String(series, begin, count);
				VAL_INDEX(val) = 0;
				VAL_SET(val, parse->type);
			}
			VAL_INDEX(cval)++;
		}
	}
	else { // Binary or ASCII string
		if (pick) {
			Expand_Series(block, index, count);
			val = BLK_SKIP(block, index);
			e = begin + count;
			if (parse->type == REB_BINARY) {
				for (i = begin; i < e; i++, val++) SET_INTEGER(val, BIN_HEAD(series)[i]);
			}
			else {
				for (i = begin; i < e; i++, val++) SET_CHAR(val, BIN_HEAD(series)[i]);
			}
			VAL_INDEX(cval) = index + count;
		}
		else {
			// e.g.: blk: [] parse "abc" [collect into blk some [keep skip]] blk
			Expand_Series(block, index, 1);
			val = BLK_SKIP(block, index);
			// In UTF8 series count is number of bytes and not codepoints!
			if (count == 1) {
				VAL_SET(val, (parse->type == REB_BINARY) ? REB_INTEGER : REB_CHAR);
				VAL_CHAR(val) = BIN_HEAD(series)[begin];
			}
			else {
				VAL_SERIES(val) = Copy_String(series, begin, count);
				VAL_INDEX(val) = 0;
				VAL_SET(val, parse->type);
			}
			VAL_INDEX(cval)++;
		}
	}
}

/***********************************************************************
**
*/	static void Parse_Keep_Expression(REBPARSE *parse, REBVAL *expr)
/*
***********************************************************************/
{
	REBVAL *value;
	REBSER *block;
	REBVAL item;
	REBINT index;

	if (parse->collect->depth == 0)
		Trap0(RE_PARSE_NO_COLLECT);

	block = parse->collect->block;
	ASSERT2(block, RP_MISC); // should never happen

	item = *Do_Paren(expr); // might GC; local copy, the result is volatile
	value = Collect_Value(parse->collect);
	index = VAL_INDEX(value);
	if (ANY_BLOCK(value)) {
		Expand_Series(block, index, 1);
		*BLK_SKIP(block, index) = item;
		VAL_INDEX(value) = index + 1;
	}
	else {
		// AN_SERIES: the target is binary, so insert bytes, not formed text
		index = Modify_String(A_INSERT, VAL_SERIES(value), index, &item,
				IS_BINARY(value) ? (1<<AN_SERIES) : 0, 1, 1);
		VAL_INDEX(value) = index;
	}
}


// Code evaluated from the rules may modify the rule series (its data are then
// moved, shrunk or even freed - #2375), so the current rule position is kept as
// an offset, and `rules` is derived from the series again after each evaluation.
// The position is clamped to the tail, so a shortened rule just ends.
//   RULES_SAVE(n)   - remember the position, where n is the distance from `rules`
//                     to the rule which should be processed after the evaluation
//   RULES_RESYNC()  - restore `rules` from the remembered position
//   PREV_RULE()     - the rule before the current one (for error messages)
#define RULES_SAVE(n)  (ro = (REBCNT)(rules - BLK_HEAD(rser)) + (n))
#define RULES_RESYNC() (rules = BLK_SKIP(rser, MIN(ro, SERIES_TAIL(rser))))
#define PREV_RULE()    (rules > BLK_HEAD(rser) ? rules - 1 : rules)

// Value of the current rule, which is a word or a path (the rule is not consumed):
#define PEEK_RULE_VALUE(v) do { \
	if (IS_PATH(rules)) { RULES_SAVE(0); (v) = Get_Parse_Value(rules, &ptmp); RULES_RESYNC(); } \
	else (v) = Get_Parse_Value(rules, &ptmp); \
} while (0)

// Value of the current rule, which is consumed (never moves past the end):
#define NEXT_RULE_VALUE(v) do { \
	if (IS_PATH(rules)) { RULES_SAVE(1); (v) = Get_Parse_Value(rules, &ptmp); RULES_RESYNC(); } \
	else { (v) = Get_Parse_Value(rules, &ptmp); if (NOT_END(rules)) rules++; } \
} while (0)

// Is the char in the bitset? (valid only inside of Skip_Charset)
#define HAS_BIT(c) (((REBCNT)(c) >> 3) < size && (bits[(REBCNT)(c) >> 3] & (1 << (7 - ((c) & 7)))) != 0)

/***********************************************************************
**
*/	static REBCNT Skip_Charset(REBPARSE *parse, REBCNT index, REBVAL *item, REBINT max, REBINT *count)
/*
**		Skip chars which are in the bitset, but not more than MAX of them.
**		Returns index after the last one and sets COUNT to their number.
**		It gives the same result as repeated use of Parse_Next_String.
**
***********************************************************************/
{
	REBSER *series = parse->series;
	REBSER *bset = VAL_SERIES(item);
	const REBYTE *bits = BIN_HEAD(bset);
	const REBCNT size = SERIES_TAIL(bset);
	const REBYTE *bp = BIN_HEAD(series);
	const REBCNT tail = SERIES_TAIL(series);
	const REBOOL utf8 = IS_UTF8_SERIES(series) != 0;
	const REBOOL uncased = !HAS_CASE(parse);
	const REBOOL negated = BITS_NOT(bset) != 0;
	REBOOL found;
	REBU32 c;
	REBINT n = 0;

	for (; n < max && index < tail; n++) {
		c = bp[index];
		if (utf8 && c >= 0x80) {
			// Not an ASCII char.
			c = UTF8_Get_Codepoint(bp + index);
			if (!Check_Bit(bset, c, uncased)) break;
			index += UTF8_Next_Char_Size(bp, index);
			continue;
		}
		// Inlined Check_Bit:
		if (uncased) {
			// (using | instead of || because it is faster without the branch)
			found = HAS_BIT(LO_CASE(c)) | HAS_BIT(UP_CASE(c));
		}
		else found = HAS_BIT(c);
		if (found == negated) break;
		index++;
	}
	*count = n;
	return index;
}
#undef HAS_BIT


/***********************************************************************
**
*/	static REBCNT Parse_Rules_Loop(REBPARSE *parse, REBCNT index, REBSER *rser, REBCNT ridx, REBCNT depth)
/*
***********************************************************************/
{
	REBSER *series = parse->series;
	REBVAL *rules = BLK_SKIP(rser, MIN(ridx, SERIES_TAIL(rser))); // current rule
	REBCNT ro = 0;		// position of the rule, saved around code evaluation
	REBVAL *item;		// current rule item
	REBVAL *word;		// active word to be set
	REBVAL word_val;	// copy of the word (the rules may be modified)
	REBVAL hold_val;	// copy of the matched rule item (the rules may be modified)
	REBVAL ptmp;		// copy of an evaluated path
	REBSER *hold_ser;	// block of the matched rule item, kept from the GC
	REBCNT start;		// recovery restart point
	REBCNT i;			// temp index point
	REBCNT begin;		// point at beginning of match
	REBINT count;		// iterated pattern counter
	REBINT mincount;	// min pattern count
	REBINT maxcount;	// max pattern count
	REBVAL *item_hold;
	REBVAL *val;		// spare
	REBCNT rulen;
	REBSER *ser;
	REBFLG flags;
	REBCNT cmd, wrd;
	REB_PARSE_COLLECT *collect = parse->collect;
	REB_PARSE_COLLECT_SAVE coll_save; // state of a pending COLLECT in the current rule
	//REBVAL *rule_head = rules;

	CHECK_STACK(&flags);
	//if (depth > MAX_PARSE_DEPTH) Trap_Word(RE_LIMIT_HIT, SYM_PARSE, 0);
	flags = 0;
	word = 0;
	mincount = maxcount = 1;
	start = begin = index;

	// For each rule in the rule block:
	while (NOT_END(rules)) {

		//Print_Parse_Index(parse->type, rules, series, index);

		if (--Eval_Count <= 0 || Eval_Signals) Do_Signals();

		//--------------------------------------------------------------------
		// Pre-Rule Processing Section
		//
		// For non-iterated rules, including setup for iterated rules.
		// The input index is not advanced here, but may be changed by
		// a GET-WORD variable.
		//--------------------------------------------------------------------

		// Code evaluated from the rules may change the width of some previous char
		// and leave the position inside of a multi-byte sequence. Move it forward
		// to the next char, so the rule cannot match the same input again.
		if (IS_UTF8_SERIES(series) && ANY_STR_TYPE(parse->type)
			&& index < series->tail && (BIN_HEAD(series)[index] & 0xC0) == 0x80) {
			i = index;
			do i++; while (i < series->tail && (BIN_HEAD(series)[i] & 0xC0) == 0x80);
			if (begin == index) begin = i;
			index = i;
		}
		item = rules++;

		// If word, set-word, or get-word, process it:
		if (VAL_TYPE(item) >= REB_WORD && VAL_TYPE(item) <= REB_GET_WORD) {

			// Is it a command word?
			if ((cmd = VAL_CMD(item))) {

				if (!IS_WORD(item)) Trap1(RE_PARSE_COMMAND, item); // SET or GET not allowed

				if (cmd <= SYM_BREAK) { // optimization

					switch (cmd) {

					case SYM_OR_BAR:
						return index;	// reached it successfully

					// Note: mincount = maxcount = 1 on entry
					case SYM_WHILE:
						SET_FLAG(flags, PF_WHILE);
					case SYM_ANY:
						mincount = 0;
					case SYM_SOME:
						maxcount = MAX_I32;
						continue;

					case SYM_OPT:
						mincount = 0;
						continue;

					case SYM_COPY:
						SET_FLAG(flags, PF_COPY);
					case SYM_SET:
						SET_FLAG(flags, PF_SET_OR_COPY);
					set_command:
						item = rules++;
						if (!(IS_WORD(item) || IS_SET_WORD(item))) Trap1(RE_PARSE_VARIABLE, item);
						if (VAL_CMD(item)) Trap1(RE_PARSE_COMMAND, item);
						word_val = *item; // a copy, the rules may be modified before it is used
						word = &word_val;
						continue;
					case SYM_CAPTURE:
						SET_FLAG(flags, PF_CAPTURE);
						goto set_command;

					case SYM_NOT:
						SET_FLAG(flags, PF_NOT);
						flags ^= (1<<PF_NOT2);
						continue;
	
					case SYM_AND:
					case SYM_AHEAD:
						SET_FLAG(flags, PF_AND);
						continue;

					case SYM_THEN:
						SET_FLAG(flags, PF_THEN);
						continue;

					case SYM_REMOVE:
						SET_FLAG(flags, PF_REMOVE);
						if (IS_WORD(rules)) {
							// optionally using stored index as a counter
							// https://github.com/Oldes/Rebol-issues/issues/2541
							item = Get_Var(rules);
							if (VAL_SERIES(item) == parse->series) {
								rules++;
								i = Parse_Index(item);
								if (i < index) {
									begin = i;
									count = index - i;
								}
								else {
									begin = index;
									count = i - index;
								}
								goto do_remove;
							}
						}
						continue;
					
					case SYM_INSERT:
						SET_FLAG(flags, PF_INSERT);
						goto post;
					
					case SYM_CHANGE:
						SET_FLAG(flags, PF_CHANGE);
						continue;

					case SYM_COLLECT:
						if (IS_END(rules))
							Trap1(RE_PARSE_END, rules - 1);
						// only one COLLECT per rule (its state is held in coll_save)
						if (GET_FLAG(flags, PF_COLLECT)) Trap1(RE_PARSE_RULE, rules - 1);
						SET_FLAG(flags, PF_COLLECT);
						Collect_Value(collect); // rebase the parent's value, if the stack moved
						coll_save.parent = *collect;
						coll_save.has_var = FALSE;
						coll_save.index = 0;
						coll_save.dsp = -1;
						wrd = IS_WORD(rules) ? VAL_SYM_CANON(rules) : 0;
						if (wrd == SYM_SET) {
							// COLLECT INTO A NEW VAR
							rules++;
							if (!(IS_WORD(rules) || IS_SET_WORD(rules)))
								Trap1(RE_PARSE_VARIABLE, rules);
							collect->block = Make_Block(2);
							Set_Var_Series(rules, REB_BLOCK, collect->block, 0);
							Set_Collect_Value(collect, Get_Var(rules));
							collect->mode = SYM_SET;
							coll_save.var = *rules;
							coll_save.has_var = TRUE;
							rules++;
						}
						else if (wrd == SYM_INTO || wrd == SYM_AFTER) {
							// COLLECT INTO EXISTING VAR
							rules++;
							if (!(IS_WORD(rules) || IS_GET_WORD(rules)))
								Trap1(RE_PARSE_VARIABLE, rules);
							val = Get_Var(rules);
							if (!(
								ANY_BLOCK(val) ||
								(ANY_STR(val) && ANY_STR_TYPE(parse->type)) ||
								(IS_BINARY(val) && parse->type == REB_BINARY)
								)
							) {
								Trap0(RE_PARSE_INTO_TYPE);
							}
							Set_Collect_Value(collect, val);
							collect->block = VAL_SERIES(val);
							collect->mode = wrd;
							coll_save.var = *rules;
							coll_save.has_var = TRUE;
							coll_save.index = VAL_INDEX(val);
							if (wrd == SYM_AFTER)
								VAL_INDEX(val) = VAL_TAIL(val);
							rules++;
						}
						else {
							// BLOCK COLLECT: the block's value (and position) lives in a stack slot
							if (collect->block == NULL) {
								// --- FIRST collect: the slot holds the result
								// (GC safe; it stays on the stack until the native returns)
								DS_PUSH_NONE;
								Set_Series(REB_BLOCK, DS_TOP, Make_Block(2));
							}
							else {
								// --- NESTED collect: insert a new block at the parent's position
								val = Collect_Value(collect);
								if (!ANY_BLOCK(val)) Trap0(RE_PARSE_INTO_TYPE);
								i = VAL_INDEX(val);
								ser = Make_Block(2);
								Expand_Series(collect->block, i, 1);
								Set_Series(REB_BLOCK, BLK_SKIP(collect->block, i), ser);
								VAL_INDEX(val) = i + 1;
								coll_save.index = i; // position of the nested block in its parent
								coll_save.dsp = DSP; // the slot is dropped at the end
								DS_PUSH_NONE;
								Set_Series(REB_BLOCK, DS_TOP, ser);
							}
							Set_Collect_Value(collect, DS_TOP);
							collect->block = VAL_SERIES(DS_TOP);
							collect->mode = BLOCK_COLLECT;
						}
						collect->depth++;
						continue;

					case SYM_KEEP:
						if (IS_END(rules)) {
							Trap1(RE_PARSE_END, rules - 1);
						}
						if (IS_WORD(rules) && VAL_SYM_CANON(rules) == SYM_PICK) {
							SET_FLAG(flags, PF_PICK);
							rules++;
							if (IS_END(rules))
								Trap1(RE_PARSE_END, rules - 2);
						}
						if (IS_PAREN(rules)) {
							RULES_SAVE(1); // continue after the paren
							Parse_Keep_Expression(parse, rules);
							RULES_RESYNC();
							continue;
						}
						SET_FLAG(flags, PF_KEEP);

						continue;

					case SYM_RETURN:
						if (IS_PAREN(rules)) {
							item = Do_Paren(rules); // might GC
							Throw_Return_Value(item);
						}
						SET_FLAG(flags, PF_RETURN);
						continue;

					case SYM_ACCEPT:
					case SYM_BREAK:
						parse->result = 1;
						return index;

					case SYM_REJECT:
						parse->result = 0;
						return NOT_FOUND;

					case SYM_FAIL:
						index = NOT_FOUND;
						goto post;

					case SYM_IF:
						item = rules++;
						if (IS_END(item)) goto bad_end;
						if (!IS_PAREN(item)) Trap1(RE_PARSE_RULE, item);
						RULES_SAVE(0);
						item = Do_Paren(item); // might GC
						RULES_RESYNC();
						if (IS_TRUE(item)) continue;
						else {
							index = NOT_FOUND;
							goto post;
						}

					case SYM_LIMIT:
						Trap0(RE_NOT_DONE);
						//val = Get_Parse_Value(rules++);
					//	if (IS_INTEGER(val)) limit = index + Int32(val);
					//	else if (ANY_SERIES(val)) limit = VAL_INDEX(val);
					//	else goto
						//goto bad_rule;
					//	goto post;

					case SYM_QQ:
						Print_Parse_Index(parse->type, rules, series, index);
						continue;

					case SYM_CASE:
						parse->flags |= AM_FIND_CASE;
						continue;
					case SYM_NO_CASE:
						parse->flags &= ~AM_FIND_CASE;
						continue;
					}
				}
				// Any other cmd must be a match command, so proceed...

			} else { // It's not a PARSE command, get or set it:
			
				// word: - set a variable to the series at current index
				if (IS_SET_WORD(item)) {
					Set_Var_Series(item, parse->type, series, index);
					continue;
				}

				// :word - change the index for the series to a new position
				if (IS_GET_WORD(item)) {
					item = Get_Var(item);
					// CureCode #1263 change
					//if (parse->type != VAL_TYPE(item) || VAL_SERIES(item) != series)
					//	Trap1(RE_PARSE_SERIES, rules-1);
					if (!ANY_SERIES(item)) Trap1(RE_PARSE_SERIES, PREV_RULE());
reset_input:
					index = Set_Parse_Series(parse, item);
					series = parse->series;				

					if (GET_FLAG(flags, PF_CHANGE)) {
						if (begin > index) {
							REBLEN tmp = index;
							index = begin;
							begin = tmp;
						}
						count = index - begin;
						goto do_modify;
					}
					
					// don't allow code like: [copy x :pos integer!]
					if (flags != 0) Trap1(RE_PARSE_RULE, PREV_RULE());
					// #2269 - reset the position if we are not in the middle of any rule
					begin = index;

					// A get-word always counts as progress, so that rules modifying the input
					// and then jumping back (#2452) can continue, e.g.:
					//     any [s: 1 skip e: (e: remove/part s e) :e | skip]
					// The consequence is, that a repeated rule containing only a get-word
					// (e.g. `some [:p]`) never ends; avoiding it is the user's responsibility,
					// the same as with WHILE.
					SET_FLAG(parse->flags, PF_ADVANCE);
					continue;
				}

				// word - some other variable
				if (IS_WORD(item)) {
					item = Get_Var(item);
					if (VAL_SERIES(item) == parse->series) goto reset_input;
				}

				// item can still be 'word or /word
			}
		}
		else if (ANY_PATH(item)) {
			RULES_SAVE(0); // code in the path may modify the rules
			item = Do_Parse_Path(item, parse, &index, &ptmp); // index can be modified
			RULES_RESYNC();
			if (index > series->tail) index = series->tail;
			if (item == 0) continue; // for SET case
			if (IS_GET_PATH(&ptmp) && item != &ptmp) goto reset_input;
		}

		if (IS_PAREN(item)) {
			RULES_SAVE(0);
			Do_Paren(item); // might GC
			RULES_RESYNC();
			if (index > series->tail) index = series->tail;
			continue;
		}

		// Counter? 123
		if (IS_INTEGER(item)) {	// Specify count or range count
			SET_FLAG(flags, PF_WHILE);
			mincount = maxcount = Int32s(item, 0);
			NEXT_RULE_VALUE(item);
			if (IS_END(item)) Trap1(RE_PARSE_END, PREV_RULE());
			if (IS_INTEGER(item)) {
				maxcount = Int32s(item, 0);
				NEXT_RULE_VALUE(item);
				if (IS_END(item)) Trap1(RE_PARSE_END, PREV_RULE());
			}
			// A paren is not a matching rule (Red compatible):
			// evaluated once (unless max count is 0), fails unless min count is 0
			if (IS_PAREN(item)) {
				if (maxcount > 0) {
					RULES_SAVE(0);
					Do_Paren(item); // might GC
					RULES_RESYNC();
					if (index > series->tail) index = series->tail; // may affect tail
				}
				if (mincount > 0) index = NOT_FOUND;
				goto post;
			}
		}
		// else fall through on other values and words

		//--------------------------------------------------------------------
		// Iterated Rule Matching Section:
		//
		// Repeats the same rule N times or until the rule fails.
		// The index is advanced and stored in a temp variable i until
		// the entire rule has been satisfied.
		//--------------------------------------------------------------------

		if (VAL_TYPE(item) <= REB_UNSET || VAL_TYPE(item) >= REB_NATIVE) goto bad_rule;
		// The rule item is used repeatedly, but the code evaluated from the rules may
		// modify (or drop) the rules, so it is used from a copy and its block is kept
		// from the GC while the item is being matched:
		hold_val = *item;
		item_hold = &hold_val;	// a command or literal match value
		hold_ser = IS_BLOCK(item_hold) ? VAL_SERIES(item_hold) : NULL;
		if (hold_ser) { SAVE_SERIES(hold_ser); }
		begin = index;		// input at beginning of match section
		rulen = 0;			// rules consumed (do not use rule++ below)
		i = index;

		//note: rules var already advanced

		// Repeated charset (like: some digit) is resolved in one step.
		if (IS_BITSET(item_hold) && maxcount > 1 && !IS_BLOCK_INPUT(parse) && !Trace_Level) {
			index = Skip_Charset(parse, index, item_hold, maxcount, &count);
			if (count < mincount && count < maxcount) index = NOT_FOUND; // was not enough
		}
		else for (count = 0; count < maxcount;) {

			item = item_hold;

			if (IS_WORD(item)) {

				switch (cmd = VAL_WORD_CANON(item)) {

				case SYM_SKIP:
					//O: this could be optimized to skip all values in one step!
					if (index < series->tail) {
						if (IS_UTF8_SERIES(series)) {
							i = index + UTF8_Next_Char_Size(BIN_DATA(series), index);
						}
						else i = index + 1;
					}
					else i = NOT_FOUND;
					break;

				case SYM_END:
					i = (index < series->tail) ? NOT_FOUND : series->tail;
					break;

				case SYM_TO:
				case SYM_THRU:
					if (IS_END(rules)) goto bad_end;
					PEEK_RULE_VALUE(item);
					rulen = 1;
					RULES_SAVE(0);
					i = Parse_To(parse, index, item, cmd == SYM_THRU);
					RULES_RESYNC();
					break;
					
				case SYM_QUOTE:
					if (IS_END(rules)) goto bad_end;
					rulen = 1;
					if (IS_PAREN(rules)) {
						RULES_SAVE(0);
						item = Do_Paren(rules); // might GC
						RULES_RESYNC();
					}
					else item = rules;
					i = (0 == Cmp_Value(BLK_SKIP(series, index), item, parse->flags & AM_FIND_CASE)) ? index+1 : NOT_FOUND;
					break;

				case SYM_INTO:
					if (IS_END(rules)) goto bad_end;
					rulen = 1;
					PEEK_RULE_VALUE(item); // sub-rules
					if (!IS_BLOCK(item)) goto bad_rule;
					val = BLK_SKIP(series, index);
					RULES_SAVE(0);
					i = (
						(ANY_BINSTR(val) || ANY_BLOCK(val))
						&& Parse_Series(val, VAL_SERIES(item), VAL_INDEX(item), parse->flags, depth+1, collect)
					) ? index+1 : NOT_FOUND;
					RULES_RESYNC();
					break;
#ifdef USE_DO_PARSE_RULE
				case SYM_DO:
					if (!IS_BLOCK_INPUT(parse)) goto bad_rule;
					i = Do_Eval_Rule(parse, index, &rules);
					rulen = 1;
					break;
#endif
				default:
					goto bad_rule;
				}
			}
			else if (IS_BLOCK(item)) {
				RULES_SAVE(0);
				i = Parse_Rules(parse, index, VAL_SERIES(item), VAL_INDEX(item), depth+1);
				RULES_RESYNC();
				series = parse->series; // input may have been switched in the sub-rule
				if (parse->result) {
					index = (parse->result > 0) ? i : NOT_FOUND;
					parse->result = 0;
					break;
				}
			}
			// Parse according to datatype:
			else {
				if (IS_BLOCK_INPUT(parse))
					i = Parse_Next_Block(parse, index, item);
				else
					i = Parse_Next_String(parse, index, item);
			}

			// Necessary for special cases like: some [to end]
			// i: indicates new index or failure of the match, but
			// that does not mean failure of the rule, because optional
			// matches can still succeed, if if the last match failed.
			if (i != NOT_FOUND) {
				count++; // may overflow to negative
				if (count < 0) count = MAX_I32; // the forever case

				// If input did not advance:
				if (i == index) {
					// check if there was processed some _modifying_ rule, which should advance
					// even if index was not changed (https://github.com/Oldes/Rebol-issues/issues/2452)
					if (GET_FLAG(parse->flags, PF_ADVANCE)) {
						// clear the state in case, that there are other rules to be processed
						// keep it in case that we were at the last one
						if(count < maxcount) CLR_FLAG(parse->flags, PF_ADVANCE);
					}
					else if (!GET_FLAG(flags, PF_WHILE)) {
						if (count < mincount) index = NOT_FOUND; // was not enough
						break;
					}
				}
			}
			//if (i >= series->tail) {     // OLD check: no more input
			else {
				if (count < mincount) {
					index = NOT_FOUND; // was not enough
				// Uncomment bellow code, to have result:
				// [? []] = parse ["a"][collect some [keep ('?) collect keep integer!]]
				//	if (GET_FLAG(flags, PF_KEEP))
				//		Parse_Collect_Block(parse);
				} 
				else if (i != NOT_FOUND) index = i;
				// else keep index as is.
				break;
			}
			index = i;

			// A BREAK word stopped us:
			//if (parse->result) {parse->result = 0; break;}
		}

		if (hold_ser) { UNSAVE_SERIES(hold_ser); }

		// (the rules may have been shortened by the code evaluated from them)
		if (NOT_END(rules)) rules += rulen;

		//if (index > series->tail && index != NOT_FOUND) index = series->tail;
		if (index > series->tail) index = NOT_FOUND;

		//--------------------------------------------------------------------
		// Post Match Processing:
		//--------------------------------------------------------------------
post:
		// Process special flags:
		if (flags) {
			// NOT before all others:
			if (GET_FLAG(flags, PF_NOT)) {
				if (GET_FLAG(flags, PF_NOT2) && index != NOT_FOUND) index = NOT_FOUND;
				else index = begin;
			}
			if (index == NOT_FOUND) { // Failure actions:
				// not decided: if (word) Set_Var_Basic(word, REB_NONE);
				if (GET_FLAG(flags, PF_THEN)) {
					SKIP_TO_BAR(rules);
					if (!IS_END(rules)) rules++;
				}
				if (GET_FLAG(flags, PF_COLLECT)) {
					Parse_Collect_End(collect, &coll_save, TRUE);   // in the failure actions
				}
			}
			else {  // Success actions:
				count = (begin > index) ? 0 : index - begin; // how much we advanced the input
				ser = NULL;
				if (GET_FLAG(flags, PF_COPY)) {
					ser = (IS_BLOCK_INPUT(parse))
						? Copy_Block_Len(series, begin, count)
						: Copy_String(series, begin, count); // condenses
					Set_Var_Series(word, parse->type, ser, 0);
				}
				else if (GET_FLAG(flags, PF_SET_OR_COPY)) {
					if (IS_BLOCK_INPUT(parse)) {
						item = Get_Var_Safe(word);
						if (count == 0) SET_NONE(item);
						else *item = *BLK_SKIP(series, begin);
					}
					else {
						item = Get_Var_Safe(word);
						if (count == 0) SET_NONE(item);
						else {
							i = GET_UTF8_CHAR(series, begin);
							if (parse->type == REB_BINARY) {
								SET_INTEGER(item, i);
							} else {
								SET_CHAR(item, i);
							}
						}
					}
				}
				else if (GET_FLAG(flags, PF_CAPTURE)) {
					ser = Make_Slice(series, begin, count, SERIES_WIDE(series));
					Set_Var_Series(word, parse->type, ser, 0);
				}
				if (GET_FLAG(flags, PF_KEEP)) {
					if (ser && GET_FLAG(flags, PF_COPY)) {
						val = Append_Value(collect->block);
						if (IS_BLOCK_INPUT(parse)) {
							Set_Block(val, ser);
						}
						else if (parse->type == REB_BINARY) {
							Set_Binary(val, ser);
						}
						else {
							VAL_SET(val, parse->type);
							VAL_SERIES(val) = ser;
							VAL_INDEX(val) = 0;
							VAL_SERIES_SIDE(val) = 0;
						}
					}
					else {
						Parse_Keep(parse, series, begin, count, GET_FLAG(flags, PF_PICK));
					}
				}
				if (GET_FLAG(flags, PF_COLLECT)) {
					Parse_Collect_End(collect, &coll_save, FALSE);  // in the success actions
				}
				if (GET_FLAG(flags, PF_RETURN)) {
					ser = (IS_BLOCK_INPUT(parse))
						? Copy_Block_Len(series, begin, count)
						: Copy_String(series, begin, count); // condenses
					Throw_Return_Series(parse->type, ser);
				}
				if (GET_FLAG(flags, PF_REMOVE)) {
do_remove:
					if (count) {
						if (IS_PROTECT_SERIES(series)) Trap0(RE_PROTECTED);
						Remove_Series(series, begin, count);
						// Nothing removed is not an advance (it would loop forever):
						SET_FLAG(parse->flags, PF_ADVANCE);
					}
					index = begin;
				}
				if (flags & (1<<PF_INSERT | 1<<PF_CHANGE)) {
do_modify:
					count = GET_FLAG(flags, PF_INSERT) ? 0 : count;
					cmd = GET_FLAG(flags, PF_INSERT) ? 0 : (1<<AN_PART);
					item = rules++;
					if (IS_END(item)) goto bad_end;
					// Check for ONLY flag:
					if (IS_WORD(item) && NZ(VAL_CMD(item))) {
						if (VAL_CMD(item) != SYM_ONLY) goto bad_rule;
						cmd |= (1<<AN_ONLY);
						item = rules++;
					}
					// CHECK FOR QUOTE!!
					if (!IS_END(item)) {
						RULES_SAVE(0); // code in the value may modify the rules
						if (IS_PAREN(item)) {
							item = Do_Paren(item); // might GC
						} else {
							item = Get_Parse_Value(item, &ptmp); // new value
						}
						RULES_RESYNC();
					}
					if (IS_UNSET(item)) Trap1(RE_NO_VALUE, PREV_RULE());
					if (IS_END(item)) goto bad_end;
					if (IS_PROTECT_SERIES(series)) Trap0(RE_PROTECTED);
					if (IS_BLOCK_INPUT(parse)) {
						index = Modify_Block(GET_FLAG(flags, PF_CHANGE) ? A_CHANGE : A_INSERT,
								series, begin, item, cmd, count, 1);
						if (IS_LIT_WORD(item)) SET_TYPE(BLK_SKIP(series, index-1), REB_WORD);
					}
					else {
						REBVAL snapped;
						if (parse->type == REB_BINARY) cmd |= (1<<AN_SERIES); // special flag
						index = Modify_String(GET_FLAG(flags, PF_CHANGE) ? A_CHANGE : A_INSERT,
								series, begin, Snap_Item(item, &snapped), cmd, count, 1);
					}
					SET_FLAG(parse->flags, PF_ADVANCE);
				}
				if (GET_FLAG(flags, PF_AND)) index = begin;
			}

			flags = 0;
			word = 0;
		}

		// Goto alternate rule and reset input:
		if (index == NOT_FOUND) {
			SKIP_TO_BAR(rules);
			if (IS_END(rules)) break;
			rules++;
			index = begin = start;
		}

		begin = index;
		mincount = maxcount = 1;

	}
	
	if (--Eval_Count <= 0 || Eval_Signals) Do_Signals();

	return index;

bad_rule:
	Trap1(RE_PARSE_RULE, PREV_RULE());
bad_end:
	Trap1(RE_PARSE_END, PREV_RULE());
	return 0;
}

#undef RULES_SAVE
#undef RULES_RESYNC
#undef PREV_RULE
#undef PEEK_RULE_VALUE
#undef NEXT_RULE_VALUE

/***********************************************************************
**
*/	REBNATIVE(parse)
/*
***********************************************************************/
{
	REBVAL *val = D_ARG(1);
	REBVAL *arg = D_ARG(2);
	REBCNT opts = 0;
	REBFLG ok;

	if (D_REF(3)) opts |= PF_CASE;
	if (IS_BINARY(val)) opts |= PF_CASE;

// There was originally also /all
//	if (D_REF(3)) opts |= PF_ALL;
//	if (D_REF(4)) opts |= PF_CASE;
//	if (IS_BINARY(val)) opts |= PF_ALL | PF_CASE;


	REBOL_STATE state;
	REB_PARSE_COLLECT collect;
	// Let user RETURN and THROW out of the PARSE. All other errors should relay.
	PUSH_STATE(state, Saved_State);
	if (SET_JUMP(state)) {
		POP_STATE(state, Saved_State);
		Catch_Error(arg = DS_RETURN); // Stores error value here
		if (VAL_ERR_NUM(arg) == RE_BREAK) {
			if (!VAL_ERR_VALUE(arg)) return R_NONE;
			*DS_RETURN = *VAL_ERR_VALUE(arg);
			return R_RET;
		}
		if (VAL_ERR_NUM(arg) == RE_RETURN && VAL_ERR_SYM(arg) == SYM_RETURN) {
			*DS_RETURN = *VAL_ERR_VALUE(arg);
			return R_RET;
		}
		// How to handle RETURN, BREAK, etc. ???? does not work !!!!
		if (THROWN(DS_RETURN)) return R_RET; //Throw_Break(DS_RETURN);
		Throw_Error(VAL_ERR_OBJECT(DS_RETURN));
	}
	SET_STATE(state, Saved_State);
	CLEARS(&collect);

	ok = Parse_Series(val, VAL_SERIES(arg), VAL_INDEX(arg), (opts & PF_CASE) ? AM_FIND_CASE : 0, 0, &collect);
	if (collect.mode == BLOCK_COLLECT) {
		*DS_RETURN = *Collect_Value(&collect);
		VAL_INDEX(DS_RETURN) = 0; // `collect keep (...)` never reaches Parse_Collect_End
	}
	else {
		SET_LOGIC(DS_RETURN, ok);
	}
	POP_STATE(state, Saved_State);

	return R_RET;
}



#ifdef save_unused
/***********************************************************************
**
*/	static REBFLG Get_Index_Var(REBVAL *item, REBSER *series, REBINT *index)
/*
**		Get the series index from a word or path or integer.
**
**		Returns: TRUE if value was a series. FALSE if integer.
**
***********************************************************************/
{
	REBVAL *hold = item;

	if (IS_END(item)) Trap1(RE_PARSE_END, item);

	if (IS_WORD(item)) {
		if (!VAL_CMD(item)) item = Get_Var(item);
	}
	else if (IS_PATH(item)) {
		REBVAL *path = item;
		Do_Path(&path, 0); //!!! function!
		item = DS_TOP;
	}
	else if (!IS_INTEGER(item))
		Trap1(RE_PARSE_VARIABLE, hold); 

	if (IS_INTEGER(item)) {
		*index = Int32(item);
		return FALSE;
	}

	if (!ANY_SERIES(item) || VAL_SERIES(item) != series)
		Trap1(RE_PARSE_SERIES, hold);

	*index = VAL_INDEX(item);
	return TRUE;
}
#endif