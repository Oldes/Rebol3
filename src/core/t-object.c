/***********************************************************************
**
**  REBOL [R3] Language Interpreter and Run-time Environment
**
**  Copyright 2012 REBOL Technologies
**  Copyright 2012-2026 Rebol Open Source Developers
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
**  Module:  t-object.c
**  Summary: object datatype
**  Section: datatypes
**  Author:  Carl Sassenrath
**  Notes:
**
***********************************************************************/

#include "sys-core.h"


static REBOOL Same_Object(REBVAL *val, REBVAL *arg)
{
	if (
		VAL_TYPE(arg) == VAL_TYPE(val) &&
		//VAL_OBJ_SPEC(val) == VAL_OBJ_SPEC(arg) &&
		VAL_OBJ_FRAME(val) == VAL_OBJ_FRAME(arg)
	) return TRUE;
	return FALSE;
}


/***********************************************************************
**
*/	REBFLG Equal_Object_Loop(REBVAL *val, REBVAL *arg, REBFLG is_case, REB_CMP_LOOP *loop)
/*
**		Compare objects field by field.
**		A pair of frames already being compared (circular reference)
**		is considered equal.
**		Fields hidden in both objects are skipped; a field hidden
**		in only one of them makes the objects not equal.
**
***********************************************************************/
{
	REBSER *f1;
	REBSER *f2;
	REBSER *w1;
	REBSER *w2;
	REBINT n;
	REBFLG h1, h2;
	REB_CMP_LOOP node, *l;

	if (VAL_TYPE(arg) != VAL_TYPE(val)) return FALSE;

	f1 = VAL_OBJ_FRAME(val);
	f2 = VAL_OBJ_FRAME(arg);
	if (f1 == f2) return TRUE;
	if (f1->tail != f2->tail) return FALSE;

	w1 = FRM_WORD_SERIES(f1);
	w2 = FRM_WORD_SERIES(f2);
	if (w1->tail != w2->tail) return FALSE;

	// Circular reference: this pair of frames is already being compared
	for (l = loop; l; l = l->prev) {
		if ((l->a == f1 && l->b == f2) || (l->a == f2 && l->b == f1))
			return TRUE;
	}

	CHECK_STACK(&n);

	node.a  = f1;
	node.b  = f2;
	node.ai = node.bi = 0;
	node.prev = loop;

	// Compare each entry:
	for (n = 1; n < (REBINT)(f1->tail); n++) {
		if (w1 == w2) {
			// Shared word list (copies, objects made from the same parent):
			// words and flags are identical, compare only the values.
			if (VAL_HIDDEN(BLK_SKIP(w1, n))) continue;
		}
		else {
			h1 = VAL_HIDDEN(BLK_SKIP(w1, n)) ? TRUE : FALSE;
			h2 = VAL_HIDDEN(BLK_SKIP(w2, n)) ? TRUE : FALSE;
			if (h1 != h2) return FALSE;
			if (h1) continue; // hidden in both, skip it
			// Compare word symbols only; the word type in a word list
			// (word or set-word) depends on how the frame was created.
			if (is_case
				? VAL_BIND_SYM(BLK_SKIP(w1, n)) != VAL_BIND_SYM(BLK_SKIP(w2, n))
				: VAL_BIND_CANON(BLK_SKIP(w1, n)) != VAL_BIND_CANON(BLK_SKIP(w2, n))
			) return FALSE;
		}
		if (Cmp_Value_Loop(BLK_SKIP(f1, n), BLK_SKIP(f2, n), is_case, &node)) return FALSE;
	}

	return TRUE;
}


static REBOOL Equal_Object(REBVAL *val, REBVAL *arg, REBFLG is_case)
{
	return Equal_Object_Loop(val, arg, is_case, NULL);
}
static void Extend_Obj(REBSER *obj, REBVAL *key, REBVAL *value)
{
	REBCNT index;
	REBVAL *val;

	// Key must be a word only!
	if (ANY_WORD(key)) {
		// bug fix, 'self is protected only in selfish frames
		if ((VAL_WORD_CANON(key) == SYM_SELF) && !IS_SELFLESS(obj))
			Trap0(RE_SELF_PROTECTED);
		index = Find_Word_Index(obj, VAL_WORD_SYM(key), TRUE);
		if (index) {
			if (!value) return;
			val = FRM_VALUE(obj, index);
			if (GET_FLAGS(VAL_OPTS(FRM_WORD(obj, index)), OPTS_HIDE, OPTS_LOCK)) {
				// protection flags are stored on the word, not on the value
				if (VAL_PROTECTED(FRM_WORD(obj, index))) Trap1(RE_LOCKED_WORD, key);
				Trap0(RE_HIDDEN);
			}
		} else {
			Expand_Frame(obj, 1, 0); // copies the word list only if shared
			val = Append_Frame(obj, 0, VAL_WORD_SYM(key));
		}
		if (value)
			*val = *value;
		else
			SET_UNSET(val);
		return;
	}
	else {
		Trap_Arg(key);
	}
}
static void Collect_Abort(void)
/*
**		Release the binding table and BUF_WORDS after an error during
**		word collection. Unlike Collect_End, no word list is copied.
*/
{
	REBINT *binds = WORDS_HEAD(Bind_Table);
	REBVAL *words;

	BLK_TERM(BUF_WORDS);
	for (words = BLK_HEAD(BUF_WORDS); NOT_END(words); words++)
		binds[VAL_WORD_CANON(words)] = 0;
	RESET_TAIL(BUF_WORDS);  // allow reuse
}
static void Append_Obj(REBSER *obj, REBVAL *arg, REBCNT part)
{
	REBCNT i, n, len;
	REBVAL *word, *val;
	REBINT *binds; // for binding table
	REBFLG locked;

	// Can be a word:
	if (ANY_WORD(arg)) {
		Extend_Obj(obj, arg, NULL);
		return;
	}

	if (!IS_BLOCK(arg)) Trap_Arg(arg);

	// Process word/value argument block:
	arg = VAL_BLK_DATA(arg);

	// Use binding table
	binds = WORDS_HEAD(Bind_Table);
	// Handle selfless
	Collect_Start(IS_SELFLESS(obj) ? BIND_NO_SELF | BIND_ALL : BIND_ALL);
	// Setup binding table with obj words:
	Collect_Object(obj);

	part >>= 1; // part must be number of key/value pairs

	// Examine word/value argument block.
	// All checks are done here, before the object is modified,
	// so an error does not leave the object partially updated.
	for (word = arg, n = 0; n < part && NOT_END(word); word += 2, n++) {

		if (!IS_WORD(word) && !IS_SET_WORD(word)) {
			Collect_Abort();
			Trap_Arg(word);
		}

		if (NZ(i = binds[VAL_WORD_CANON(word)])) {
			// bug fix, 'self is protected only in selfish frames:
			if ((VAL_WORD_CANON(word) == SYM_SELF) && !IS_SELFLESS(obj)) {
				Collect_Abort();
				Trap0(RE_SELF_PROTECTED);
			}
			// Word already in the object (not one collected from this block),
			// check whether it may be modified:
			if (i < SERIES_TAIL(obj)
				&& GET_FLAGS(VAL_OPTS(FRM_WORD(obj, i)), OPTS_HIDE, OPTS_LOCK)
			) {
				locked = VAL_PROTECTED(FRM_WORD(obj, i));
				Collect_Abort();
				if (locked) Trap1(RE_LOCKED_WORD, word);
				Trap0(RE_HIDDEN);
			}
		} else {
			// collect the word
			binds[VAL_WORD_CANON(word)] = SERIES_TAIL(BUF_WORDS);
			EXPAND_SERIES_TAIL(BUF_WORDS, 1);
			val = BLK_LAST(BUF_WORDS);
			*val = *word;
		}
		if (IS_END(word + 1)) break; // fix bug#708
	}

	BLK_TERM(BUF_WORDS);

	// Append new words to obj (if any; a shared word list is copied first)
	len = SERIES_TAIL(obj);
	if (SERIES_TAIL(BUF_WORDS) > len) {
		Expand_Frame(obj, SERIES_TAIL(BUF_WORDS) - len, 0);
		for (word = BLK_SKIP(BUF_WORDS, len); NOT_END(word); word++)
			Append_Frame(obj, 0, VAL_WORD_SYM(word));
	}

	// Set new values to obj words (already validated above)
	for (word = arg, n = 0; n < part && NOT_END(word); word += 2, n++) {

		i = binds[VAL_WORD_CANON(word)];
		val = FRM_VALUE(obj, i);

		if (IS_END(word + 1)) SET_UNSET(val);
		else *val = word[1];

		if (IS_END(word + 1)) break; // fix bug#708
	}

	// release binding table
	Collect_End(obj);
}

static REBSER *Trim_Object(REBSER *obj)
{
	REBVAL *val;
	REBINT cnt = 0;
	REBSER *nobj;
	REBVAL *nval;
	REBVAL *word;
	REBVAL *nwrd;

	word = FRM_WORDS(obj)+1;
	for (val = FRM_VALUES(obj)+1; NOT_END(val); val++, word++) {
		if (VAL_TYPE(val) > REB_NONE && !VAL_GET_OPT(word, OPTS_HIDE))
			cnt++;
	}

	nobj = Make_Frame(cnt);
	// Keep the spec (module header) and the SELF word (selfless frames):
	VAL_FRM_SPEC(FRM_VALUES(nobj)) = VAL_FRM_SPEC(FRM_VALUES(obj));
	*FRM_WORDS(nobj) = *FRM_WORDS(obj);
	nval = FRM_VALUES(nobj)+1;
	word = FRM_WORDS(obj)+1;
	nwrd = FRM_WORDS(nobj)+1;
	for (val = FRM_VALUES(obj)+1; NOT_END(val); val++, word++) {
		if (VAL_TYPE(val) > REB_NONE && !VAL_GET_OPT(word, OPTS_HIDE)) {
			*nval++ = *val;
			*nwrd++ = *word;
		}
	}
	SET_END(nval);
	SET_END(nwrd);
	SERIES_TAIL(nobj) = cnt+1;
	SERIES_TAIL(FRM_WORD_SERIES(nobj)) = cnt+1;

	return nobj;
}


/***********************************************************************
**
*/	REBINT CT_Object(REBVAL *a, REBVAL *b, REBINT mode)
/*
***********************************************************************/
{
	if (mode < 0) return -1;
	if (mode == 3) return Same_Object(a, b);
	return Equal_Object(a, b, mode > 1);
}


/***********************************************************************
**
*/	REBINT CT_Frame(REBVAL *a, REBVAL *b, REBINT mode)
/*
***********************************************************************/
{
	if (mode < 0) return -1;
	return VAL_SERIES(a) == VAL_SERIES(b);
}



/***********************************************************************
**
*/	REBFLG MT_Object(REBVAL *out, REBVAL *data, REBCNT type)
/*
***********************************************************************/
{
	if (!IS_BLOCK(data)) return FALSE;
	if (type == REB_MODULE) {
		// #(module! [[spec] [body]])
		// Both blocks are only constructed (no evaluation); the spec is
		// based on the standard header, like when a script is loaded.
		REBVAL *spec = VAL_BLK_DATA(data);
		REBSER *frame;
		if (VAL_BLK_LEN(data) != 2 || !IS_BLOCK(spec) || !IS_BLOCK(spec + 1)) return FALSE;
		frame = Construct_Object(
			VAL_OBJ_FRAME(Get_System(SYS_STANDARD, STD_HEADER)), VAL_BLK_DATA(spec), 0
		);
		// Validate the important fields of the header (like sys/make-module*):
		spec = FRM_VALUE(frame, STD_HEADER_NAME);
		if (!IS_WORD(spec) && !IS_NONE(spec)) return FALSE;
		spec = FRM_VALUE(frame, STD_HEADER_VERSION);
		if (!IS_TUPLE(spec) && !IS_NONE(spec)) return FALSE;
		spec = FRM_VALUE(frame, STD_HEADER_OPTIONS);
		if (!IS_BLOCK(spec) && !IS_NONE(spec)) return FALSE;
		spec = FRM_VALUE(frame, STD_HEADER_TYPE);
		if (IS_NONE(spec)) Init_Word(spec, Make_Word(cb_cast("module"), 6));
		else if (!IS_WORD(spec)) return FALSE;

		spec = VAL_BLK_DATA(data);
		SAVE_SERIES(frame);
		VAL_OBJ_FRAME(out) = Construct_Object(0, VAL_BLK_DATA(spec + 1), 0);
		UNSAVE_SERIES(frame);
		VAL_SET(out, REB_MODULE);
		VAL_MOD_SPEC(out) = frame;
		return TRUE;
	}
	VAL_OBJ_FRAME(out) = Construct_Object(0, VAL_BLK_DATA(data), 0);
	VAL_SET(out, type);
	if (type == REB_ERROR) {
		Make_Error_Object(out, out);
	}
	return TRUE;
}


/***********************************************************************
**
*/	REBINT PD_Object(REBPVS *pvs)
/*
***********************************************************************/
{
	REBCNT n = 0;

	if (!VAL_OBJ_FRAME(pvs->value)) {
		return PE_NONE; // Error objects may not have a frame.
	}

	if (ANY_WORD(pvs->select)) {
		n = Find_Word_Index(VAL_OBJ_FRAME(pvs->value), VAL_WORD_SYM(pvs->select), FALSE);
	}
	if (n == 0)
		return PE_BAD_SELECT;

	// The field is modified when it is the last one in the path, or when its value
	// is modified in place (like: obj/date/year: 2000): https://github.com/Oldes/Rebol3/issues/2562
	if (pvs->setval && VAL_PROTECTED(VAL_FRM_WORD(pvs->value, n))
		&& (IS_END(pvs->path+1) || IS_PATH_SET_INPLACE(VAL_OBJ_VALUE(pvs->value, n)))
	) Trap1(RE_LOCKED_WORD, pvs->select);

	pvs->value = VAL_OBJ_VALUES(pvs->value) + n;
	return PE_SET;
	// if setval, check PROTECT mode!!!
	// VAL_FLAGS((VAL_OBJ_VALUES(value) + n)) &= ~FLAGS_CLEAN;
}


/***********************************************************************
**
*/	static REBOOL Query_Module_Field(REBVAL *value, REBVAL *field, REBVAL *ret, void *ctx)
/*
**		Returns a field of the module's header (spec).
**		A field, which this header does not have, but which is valid
**		for any module header, is none.
**
***********************************************************************/
{
	REBSER *spec = VAL_MOD_SPEC(value);
	REBCNT sym = VAL_WORD_SYM(field);
	REBCNT n;

	if (spec && NZ(n = Find_Word_Index(spec, sym, FALSE))) {
		*ret = *FRM_VALUE(spec, n);
		return TRUE;
	}
	if (
		VAL_WORD_CANON(field) == SYM_EXPORTS ||
		Find_Word_Index(VAL_OBJ_FRAME(Get_System(SYS_STANDARD, STD_HEADER)), sym, FALSE)
	) {
		SET_NONE(ret);
		return TRUE;
	}
	return FALSE;
}


/***********************************************************************
**
*/	REBTYPE(Object)
/*
**		Handles object! and error! datatypes.
**
***********************************************************************/
{
	REBVAL *value;
	REBVAL *arg = D_ARG(2);
	REBINT n;
	REBVAL *val;
	REBSER *obj = NULL, *src_obj;
	REBCNT type = 0;

	REBVAL value_copy = *D_ARG(1); // keep local copy (stack may be moved)
	value = &value_copy;

	switch (action) {

	case A_MAKE:
		// make object! | error! | module! | task!
		if (IS_DATATYPE(value)) {

			type = VAL_DATATYPE(value); // target type

			if (IS_BLOCK(arg)) {

				// make object! [init]
				if (type == REB_OBJECT) {
					obj = Make_Object(0, VAL_BLK_DATA(arg));
					SET_OBJECT(ds, obj); // GC save
					arg = Do_Bind_Block(obj, arg); // GC-OK
					if (THROWN(arg)) {
						DS_RET_VALUE(arg);
						return R_RET;
					}
					break; // returns obj
				}

				if (type == REB_MODULE) {
					*value = *Make_Module(arg);
					type = 0;
				//	VAL_MOD_BODY(value) = VAL_SERIES(arg);
				//	VAL_SET(value, REB_MODULE); // GC protected
				//	DO_BLK(arg);
					break; // returns value
				}

				// make task! [init]
				if (type == REB_TASK) {
#ifdef INCLUDE_TASK
					// Does it include a spec?
					VAL_SET(value, REB_TASK);
					if (IS_BLOCK(VAL_BLK(arg))) {
						arg = VAL_BLK(arg);
						if (!IS_BLOCK(arg+1)) Trap_Make(REB_TASK, value);
						obj = Make_Module_Spec(arg);
						VAL_MOD_BODY(value) = VAL_SERIES(arg+1);
					} else {
						obj = Make_Module_Spec(0);
						VAL_MOD_BODY(value) = VAL_SERIES(arg);
					}
					VAL_MOD_FRAME(value) = obj;
					DS_RET_VALUE(value);
#else
					Trap0(RE_FEATURE_NA);
#endif
					return R_RET;
				}
			}

			// make error! [....]
			if (type == REB_ERROR) {
				Make_Error_Object(arg, value); // arg is block/string, returns value
				type = 0;
				break; // returns value
			}

			// Allow only object! to be made from from map! or number! spec
			if (type == REB_OBJECT) {

				// make object! 10
				if (IS_NUMBER(arg)) {
					n = Int32s(arg, 0);
					obj = Make_Frame(n);
					break; // returns obj
				}

				// make object! map!
				if (IS_MAP(arg)) {
					obj = Map_To_Object(VAL_SERIES(arg));
					break; // returns obj
				}
			}

			//if (IS_NONE(arg)) {obj = Make_Frame(0); break;} // removed by design!

			Trap_Make(type, arg);
		}

		// make parent-object ....
		if (IS_OBJECT(value)) {
			type = REB_OBJECT;
			src_obj  = VAL_OBJ_FRAME(value);

			// make parent none | []
			if (IS_NONE(arg) || (IS_BLOCK(arg) && IS_EMPTY(arg))) {
				SHARE_SERIES(FRM_WORD_SERIES(src_obj)); // the new object uses the same word list
				obj = Copy_Block_Values(src_obj, 0, SERIES_TAIL(src_obj), TS_CLONE);
				Rebind_Frame(src_obj, obj);
				break;	// returns obj
			}

			// make parent [...]
			if (IS_BLOCK(arg)) {
				obj = Make_Object(src_obj, VAL_BLK_DATA(arg));
				Rebind_Frame(src_obj, obj);
				SET_OBJECT(ds, obj);
				arg = Do_Bind_Block(obj, arg); // GC-OK
				if (THROWN(arg)) {
					DS_RET_VALUE(arg);
					return R_RET;
				}
				break; // returns obj
			}

			// make parent-object object
			if (IS_OBJECT(arg)) {
				obj = Merge_Frames(src_obj, VAL_OBJ_FRAME(arg));
				break; // returns obj
			}
		}
		else if (IS_ERROR(value)) {
			Make_Error_Object(arg, value); // arg is block/string, returns value
			type = 0;
			break; // returns value
		}
		Trap_Make(VAL_TYPE(value), value);

	case A_TO:
		// special conversions to object! | error! | module!
		if (IS_DATATYPE(value)) {
			type = VAL_DATATYPE(value);
			if (type == REB_ERROR) {
				Make_Error_Object(arg, value); // arg is block/string, returns value
				type = 0; // type already set
				break; // returns value
			}
			else if (type == REB_OBJECT) {
				if (IS_ERROR(arg)) {
					if (VAL_ERR_NUM(arg) < 100) Trap_Arg(arg);
					obj = VAL_ERR_OBJECT(arg);
					break; // returns obj
				}
			}
			else if (type == REB_MODULE) {
				if (!IS_BLOCK(arg) || IS_EMPTY(arg)) Trap_Make(REB_MODULE, arg);
				val = VAL_BLK_DATA(arg); // module spec
				if (!IS_OBJECT(val)) Trap_Arg(val);
				obj = VAL_OBJ_FRAME(val);
				val++; // module object
				if (!IS_OBJECT(val)) Trap_Arg(val);
				VAL_MOD_SPEC(val) = obj;
				*value = *val;
				VAL_SET(value, REB_MODULE);
				type = 0; // type already set
				break; // returns value
			}
		}
		else type = VAL_TYPE(value);
		Trap_Make(type, arg);

	case A_APPEND:
	case A_INSERT:
		TRAP_PROTECT(VAL_SERIES(value));
		if (IS_OBJECT(value)) {
			if (DS_REF(AN_DUP)) {
				n = Int32(DS_ARG(AN_COUNT));
				if (n <= 0) break;
			}
			// The /part length is meaningful only for a block argument
			// (a word is handled without it, other types are rejected).
			Append_Obj(
				VAL_OBJ_FRAME(value), arg,
				ANY_BLOCK(arg) ? Partial1(arg, D_ARG(AN_LENGTH)) : 0
			);
			return R_ARG1;
		}
		else
			Trap_Action(VAL_TYPE(value), action); // !!! needs better error

	case A_PUT:
		TRAP_PROTECT(VAL_SERIES(value));
		if (IS_OBJECT(value)) {
			Extend_Obj(VAL_OBJ_FRAME(value), arg, D_ARG(3));
			return R_ARG3;
		}
		else
			Trap_Action(VAL_TYPE(value), action); // !!! needs better error

	case A_LENGTHQ:
		if (IS_OBJECT(value)) {
			DS_RET_INT(SERIES_TAIL(VAL_OBJ_FRAME(value))-1);
			return R_RET;
		}
		Trap_Action(VAL_TYPE(value), action);

	case A_COPY:
		// Note: words are not copied and bindings not changed!
	{
		REBU64 types = 0;
		if (D_REF(ARG_COPY_PART)) Trap0(RE_BAD_REFINES);
		if (D_REF(ARG_COPY_DEEP)) {
			types |= CP_DEEP | (D_REF(ARG_COPY_TYPES) ? 0 : TS_DEEP_COPIED);
		}
		if (D_REF(ARG_COPY_TYPES)) {
			arg = D_ARG(ARG_COPY_KINDS);
			if (IS_DATATYPE(arg)) types |= TYPESET(VAL_DATATYPE(arg));
			else types |= VAL_TYPESET(arg);
		}
		src_obj = VAL_OBJ_FRAME(value);
		SHARE_SERIES(FRM_WORD_SERIES(src_obj)); // the copy uses the same word list
		obj = Copy_Block(src_obj, 0);
		VAL_OBJ_FRAME(value) = obj;
		if (types != 0) {
			// Register the root, so self references are redirected to the copy
			REB_COPY_LOOP root = {src_obj, obj, NULL};
			Copy_Deep_Values_Loop(obj, 1, SERIES_TAIL(obj), types, (types & CP_DEEP) ? &root : NULL);
		}
		break; // returns value
	}
	case A_SELECT:
	case A_FIND:
		n = 0;
		if (IS_WORD(arg))
			n = Find_Word_Index(VAL_OBJ_FRAME(value), VAL_WORD_SYM(arg), FALSE);

		if (n == 0) return R_NONE; // not found (or hidden)

		if (action == A_FIND) goto is_true;

		value = VAL_OBJ_VALUES(value) + n;
		break;

	case A_REFLECT:
		action = What_Reflector(arg); // zero on error
		if (action == OF_SPEC || action == OF_TITLE) {
			if (!VAL_MOD_SPEC(value)) return R_NONE;
			VAL_OBJ_FRAME(value) = VAL_MOD_SPEC(value);
			VAL_SET(value, REB_OBJECT);
			if (action == OF_TITLE) {
				n = Find_Word_Index(VAL_OBJ_FRAME(value), SYM_TITLE, FALSE);
				if(!n) return R_NONE;
				value = VAL_OBJ_VALUE(value, n);
			}
			break;
		}
		// Map reflectors to Make_Object_Block modes (1: words, 2: values, 3: both):
		switch (action) {
		case OF_WORDS:  action = 1; break;
		case OF_VALUES: action = 2; break;
		case OF_BODY:   action = 3; break;
		default:
			Trap_Reflect(VAL_TYPE(value), arg);
		}
		if (THROWN(value)) Trap0(RE_THROW_USAGE);
		Set_Block(value, Make_Object_Block(VAL_OBJ_FRAME(value), action));
		break;

	case A_TRIM:
		if (Find_Refines(ds, ALL_TRIM_REFS)) Trap0(RE_BAD_REFINES); // none allowed
		if (THROWN(value)) Trap0(RE_THROW_USAGE); // has no frame
		obj = Trim_Object(VAL_OBJ_FRAME(value));
		if (IS_MODULE(value)) {
			// keep the module type and body (spec is kept by Trim_Object)
			VAL_OBJ_FRAME(value) = obj;
			break; // returns value
		}
		// An error frame has a fixed layout (accessed as ERROR_OBJ),
		// so a trimmed error can only be an object:
		type = IS_ERROR(value) ? REB_OBJECT : VAL_TYPE(value);
		break; // returns obj

	case A_QUERY:
		if (IS_MODULE(value)) {
			// Fields of the module's header: query module 'name
			REBVAL spec;
			SET_OBJECT(&spec, VAL_MOD_SPEC(value)
				? VAL_MOD_SPEC(value)
				: VAL_OBJ_FRAME(Get_System(SYS_STANDARD, STD_HEADER)));
			Query_Fields(value, D_ARG(ARG_QUERY_FIELD), &spec, Query_Module_Field, NULL, D_RET);
			return R_RET;
		}
		Trap_Action(VAL_TYPE(value), action);

	case A_TAILQ:
		if (IS_OBJECT(value)) {
			SET_LOGIC(DS_RETURN, SERIES_TAIL(VAL_OBJ_FRAME(value)) <= 1);
			return R_RET;
		}
		Trap_Action(VAL_TYPE(value), action);

	default:
		Trap_Action(VAL_TYPE(value), action);
	}

	if (type) {
		memset(&VAL_ALL_BITS(value), 0, sizeof(VAL_ALL_BITS(value)));
		VAL_SET(value, type);
		VAL_OBJ_FRAME(value) = obj;
	}

	DS_RET_VALUE(value);
	return R_RET;

is_true:
	return R_TRUE;
}


/***********************************************************************
**
*/	REBINT PD_Frame(REBPVS *pvs)
/*
**		pvs->value points to the first value in frame (SELF).
**
***********************************************************************/
{
	REBCNT sym;
	REBCNT s;
	REBVAL *word;
	REBVAL *val;

	if (IS_WORD(pvs->select)) {
		sym = VAL_WORD_SYM(pvs->select);
		s = SYMBOL_TO_CANON(sym);
		word = BLK_SKIP(VAL_FRM_WORDS(pvs->value), 1);
		for (val = pvs->value + 1; NOT_END(val); val++, word++) {
			if (sym == VAL_BIND_SYM(word) || s == VAL_BIND_CANON(word)) {
				if (VAL_GET_OPT(word, OPTS_HIDE)) break;
				if (VAL_PROTECTED(word)) Trap1(RE_LOCKED_WORD, word);
				pvs->value = val;
				return PE_SET;
			}
		}
	}
	return PE_BAD_SELECT;
}


/***********************************************************************
**
*/	REBTYPE(Frame)
/*
***********************************************************************/
{
	switch (action) {
	case A_MAKE:
	case A_TO:
		Trap_Make(REB_FRAME, D_ARG(2));
	}

	return R_ARG1;
}


#ifdef later
/***********************************************************************
**
**	Get_Obj_Mods -- return a block of modified words from an object
**
***********************************************************************/
REBVAL *Get_Obj_Mods(REBFRM *frame, REBVAL **inter_block)
{
	REBVAL *obj  = D_ARG(1);
	REBVAL *words, *val;
	REBFRM *frm  = VAL_OBJ_FRAME(obj);
	REBSER *ser  = Make_Block(2);
	REBOOL clear = D_REF(2);
	//DISABLE_GC;

	val   = BLK_HEAD(frm->values);
	words = BLK_HEAD(frm->words);
	for (; NOT_END(val); val++, words++)
		if (!(VAL_FLAGS(val) & FLAGS_CLEAN)) {
			Append_Val(ser, words);
			if (clear) VAL_FLAGS(val) |= FLAGS_CLEAN;
		}
	if (!STR_LEN(ser)) {
		ENABLE_GC;
		goto is_none;
	}

	Bind_Block(frm, BLK_HEAD(ser), FALSE);
	VAL_SERIES(Temp_Blk_Value) = ser;
	//ENABLE_GC;
	return Temp_Blk_Value;
}
#endif
