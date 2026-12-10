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
**  Module:  t-vector.c
**  Summary: vector datatype
**  Section: datatypes
**  Author:  Carl Sassenrath, Oldes
**  Notes:
**
***********************************************************************/

#include "sys-core.h"

static REBVAL *Make_Vector_Struct_Spec(REBSER *fields, REBVAL *bp, REBVAL *value, REBFLG with_size);

static const REBCNT normalized_vect_sym[29] = {
	SYM_INT8X,     //SYM_INT8X
	SYM_INT16X,    //SYM_INT16X
	SYM_INT32X,    //SYM_INT32X
	SYM_INT64X,    //SYM_INT64X
	SYM_UINT8X,    //SYM_UINT8X
	SYM_UINT16X,   //SYM_UINT16X
	SYM_UINT32X,   //SYM_UINT32X
	SYM_UINT64X,   //SYM_UINT64X
	SYM_FLOAT8X,   //SYM_FLOAT8X
	SYM_FLOAT16X,  //SYM_FLOAT16X
	SYM_FLOAT32X,  //SYM_FLOAT32X
	SYM_FLOAT64X,  //SYM_FLOAT64X
	SYM_INT8X,     //SYM_I8X
	SYM_INT16X,    //SYM_I16X
	SYM_INT32X,    //SYM_I32X
	SYM_INT64X,    //SYM_I64X
	SYM_UINT8X,    //SYM_U8X
	SYM_UINT16X,   //SYM_U16X
	SYM_UINT32X,   //SYM_U32X
	SYM_UINT64X,   //SYM_U64X
	SYM_FLOAT8X,   //SYM_F8X
	SYM_FLOAT16X,  //SYM_F16X
	SYM_FLOAT32X,  //SYM_F32X
	SYM_FLOAT64X,  //SYM_F64X
	SYM_UINT8X,    //SYM_BYTEX
	SYM_FLOAT16X,  //SYM_HALFX
	SYM_FLOAT32X,  //SYM_FLOATX
	SYM_FLOAT32X,  //SYM_SINGLEX
	SYM_FLOAT64X,  //SYM_DOUBLEX

};

/***********************************************************************
**
*/	REBCNT Normalize_Vector_Type_Symbol(REBCNT sym)
/*
**		Return normalized symbol from an numeric vector type alias.
**
***********************************************************************/
{
	if (sym < SYM_INT8X || sym > SYM_DOUBLEX) return sym;
	return normalized_vect_sym[sym - SYM_INT8X];
}

static REBU64 f_to_u64(float n) {
	union {
		REBU64 u;
		REBDEC d;
	} t;
	t.d = n;
	return t.u;
}


typedef void (*SetterFunc)(const void *data, REBCNT n, REBVAL *val);
typedef void (*GetterFunc)(const void *data, REBCNT n, REBVAL *val);

static void set_i8(const void *data, REBCNT n, REBVAL *val) { ((i8 *)data)[n] = (i8)VAL_INT64(val); }
static void set_i16(const void *data, REBCNT n, REBVAL *val) { ((i16 *)data)[n] = (i16)VAL_INT64(val); }
static void set_i32(const void *data, REBCNT n, REBVAL *val) { ((i32 *)data)[n] = (i32)VAL_INT64(val); }
static void set_i64(const void *data, REBCNT n, REBVAL *val) { ((i64 *)data)[n] = VAL_INT64(val); }
static void set_u8(const void *data, REBCNT n, REBVAL *val) { ((u8 *)data)[n] = (u8)VAL_UNT64(val); }
static void set_u16(const void *data, REBCNT n, REBVAL *val) { ((u16 *)data)[n] = (u16)VAL_UNT64(val); }
static void set_u32(const void *data, REBCNT n, REBVAL *val) { ((u32 *)data)[n] = (u32)VAL_UNT64(val); }
static void set_u64(const void *data, REBCNT n, REBVAL *val) { ((u64 *)data)[n] = VAL_UNT64(val); }
static void set_float(const void *data, REBCNT n, REBVAL *val) { ((float *)data)[n] = (float)VAL_DECIMAL(val); }
static void set_double(const void *data, REBCNT n, REBVAL *val) { ((double *)data)[n] = VAL_DECIMAL(val); }

static void get_i8(const void *data, REBCNT n, REBVAL *val)  { VAL_INT64(val) = ((i8 *)data)[n]; }
static void get_i16(const void *data, REBCNT n, REBVAL *val) { VAL_INT64(val) = ((i16 *)data)[n]; }
static void get_i32(const void *data, REBCNT n, REBVAL *val) { VAL_INT64(val) = ((i32 *)data)[n]; }
static void get_i64(const void *data, REBCNT n, REBVAL *val) { VAL_INT64(val) = ((i64 *)data)[n]; }
static void get_u8(const void *data, REBCNT n, REBVAL *val)  { VAL_UNT64(val) = ((u8 *)data)[n]; }
static void get_u16(const void *data, REBCNT n, REBVAL *val) { VAL_UNT64(val) = ((u16 *)data)[n]; }
static void get_u32(const void *data, REBCNT n, REBVAL *val) { VAL_UNT64(val) = ((u32 *)data)[n]; }
static void get_u64(const void *data, REBCNT n, REBVAL *val) { VAL_UNT64(val) = ((u64 *)data)[n]; }
static void get_float(const void *data, REBCNT n, REBVAL *val)  { VAL_UNT64(val) = f_to_u64(((float *)data)[n]); }
static void get_double(const void *data, REBCNT n, REBVAL *val) { VAL_UNT64(val) = ((REBU64 *)data)[n]; }

// Comparison functions for qsort
typedef int(*CompareFunc)(const void *a, const void *b);
#define COMP_FUNC_BODY(type) {             \
    type fa = *(const type *)a;   \
	type fb = *(const type *)b;   \
    return (fa > fb) - (fa < fb); \
}
// (ascending order)
static int cmp_i8(const void *a, const void *b) { COMP_FUNC_BODY(i8) }
static int cmp_i16(const void *a, const void *b) { COMP_FUNC_BODY(i16) }
static int cmp_i32(const void *a, const void *b) { COMP_FUNC_BODY(i32) }
static int cmp_i64(const void *a, const void *b) { COMP_FUNC_BODY(i64) }
static int cmp_u8(const void *a, const void *b) { COMP_FUNC_BODY(u8) }
static int cmp_u16(const void *a, const void *b) { COMP_FUNC_BODY(u16) }
static int cmp_u32(const void *a, const void *b) { COMP_FUNC_BODY(u32) }
static int cmp_u64(const void *a, const void *b) { COMP_FUNC_BODY(u64) }
static int cmp_float(const void *a, const void *b) { COMP_FUNC_BODY(float) }
static int cmp_double(const void *a, const void *b) { COMP_FUNC_BODY(double) }
// reversed...
static int cmp_i8_rev(const void *b, const void *a) { COMP_FUNC_BODY(i8) }
static int cmp_i16_rev(const void *b, const void *a) { COMP_FUNC_BODY(i16) }
static int cmp_i32_rev(const void *b, const void *a) { COMP_FUNC_BODY(i32) }
static int cmp_i64_rev(const void *b, const void *a) { COMP_FUNC_BODY(i64) }
static int cmp_u8_rev(const void *b, const void *a) { COMP_FUNC_BODY(u8) }
static int cmp_u16_rev(const void *b, const void *a) { COMP_FUNC_BODY(u16) }
static int cmp_u32_rev(const void *b, const void *a) { COMP_FUNC_BODY(u32) }
static int cmp_u64_rev(const void *b, const void *a) { COMP_FUNC_BODY(u64) }
static int cmp_float_rev(const void *b, const void *a) { COMP_FUNC_BODY(float) }
static int cmp_double_rev(const void *b, const void *a) { COMP_FUNC_BODY(double) }
#undef COMP_FUNC_BODY

// Jump table initialization
static SetterFunc setters[VTSF64+1] = {
	[VTSI08] = set_i8,
	[VTSI16] = set_i16,
	[VTSI32] = set_i32,
	[VTSI64] = set_i64,
	[VTUI08] = set_u8,
	[VTUI16] = set_u16,
	[VTUI32] = set_u32,
	[VTUI64] = set_u64,
	[VTSF32] = set_float,
	[VTSF64] = set_double
};
static GetterFunc getters[VTSF64 + 1] = {
	[VTSI08] = get_i8,
	[VTSI16] = get_i16,
	[VTSI32] = get_i32,
	[VTSI64] = get_i64,
	[VTUI08] = get_u8,
	[VTUI16] = get_u16,
	[VTUI32] = get_u32,
	[VTUI64] = get_u64,
	[VTSF32] = get_float,
	[VTSF64] = get_double
};

static CompareFunc compares[VTSF64 + 1] = {
	[VTSI08] = cmp_i8,
	[VTSI16] = cmp_i16,
	[VTSI32] = cmp_i32,
	[VTSI64] = cmp_i64,
	[VTUI08] = cmp_u8,
	[VTUI16] = cmp_u16,
	[VTUI32] = cmp_u32,
	[VTUI64] = cmp_u64,
	[VTSF32] = cmp_float,
	[VTSF64] = cmp_double
};
static CompareFunc compares_rev[VTSF64 + 1] = {
	[VTSI08] = cmp_i8_rev,
	[VTSI16] = cmp_i16_rev,
	[VTSI32] = cmp_i32_rev,
	[VTSI64] = cmp_i64_rev,
	[VTUI08] = cmp_u8_rev,
	[VTUI16] = cmp_u16_rev,
	[VTUI32] = cmp_u32_rev,
	[VTUI64] = cmp_u64_rev,
	[VTSF32] = cmp_float_rev,
	[VTSF64] = cmp_double_rev
};

FORCE_INLINE
static void get_vect(REBCNT type, REBYTE *data, REBCNT n, REBVAL *val) {
	ASSERT1(type <= VTSF64, RP_BAD_SIZE);
	getters[type](data, n, val);
}

FORCE_INLINE
static REBDEC get_vect_decimal(REBCNT type, REBYTE *data, REBCNT n) {
	ASSERT1(type <= VTSF64, RP_BAD_SIZE);
	REBVAL val;
	getters[type](data, n, &val);
	if (type >= VTSF08) return VAL_DECIMAL(&val);
	if (type <= VTSI64) return (REBDEC)VAL_INT64(&val);
	return (REBDEC)VAL_UNT64(&val);
}

FORCE_INLINE
static void set_vect(REBCNT type, REBYTE *data, REBCNT n, REBVAL *val) {
	ASSERT1(type <= VTSF64, RP_BAD_SIZE);
	setters[type](data, n, val);
}

// Applying a shape locks the buffer's length: rows is stored per-value, but
// tail is shared, so any length change would leave every shaped view stale.
FORCE_INLINE
static void Set_Vector_Shape(REBVAL *val, REBCNT rows) {
	VAL_VEC_SET_ROWS(val, rows);
	if (rows > 1) SERIES_SET_FLAG(VAL_SERIES(val), SER_SIZEP);
}

FORCE_INLINE
static REBCNT Vector_Rows_For(REBVAL *vec, REBLEN len) {
	// An empty view is one empty row -- never inherit a stored row count
	// there, or SHAPE reports 0x5 and SHAPED claims true for no elements.
	if (len == 0) return 1;
	REBCNT rows = (VAL_INDEX(vec) == 0 && len == VAL_TAIL(vec)) ? VAL_VEC_ROWS(vec) : 1;
	return rows < 1 ? 1 : rows;
}
#define Vector_Rows(v)  Vector_Rows_For((v), VAL_LEN(v))


// Query functions
typedef struct Vector_Query_Values {
	REBLEN length;
	REBDEC minimum;
	REBDEC maximum;
	REBDEC sum;
	REBDEC mean;
	REBDEC sum_of_squares;  // M2 accumulator, not yet normalized
	REBDEC variance;        // population variance, sum_of_squares / length
	REBDEC median;
} REBVQV;

static void Query_Vector_Statictics(REBVAL *vect, REBVQV *out) {
	REBLEN len = VAL_LEN(vect);
	REBCNT type = VAL_VEC_TYPE(vect);
	REBYTE *data = VAL_VEC_DATA(vect);
	REBDEC num, delta, delta2;
	REBLEN n;

	CLEARS(out);
	if (len == 0) return;
	out->length = len;

	// Seed all running stats from the first element
	num = get_vect_decimal(type, data, 0);
	out->minimum = out->maximum = out->sum = out->mean = num;

	for (n = 1; n < len; n++) {
		num = get_vect_decimal(type, data, n);
		if (num < out->minimum) out->minimum = num;
		else if (num > out->maximum) out->maximum = num;
		out->sum += num;

		// Welford's online mean/variance update (single pass, numerically stable)
		delta = num - out->mean;        // deviation from mean *before* update
		out->mean += delta / (n + 1);   // incremental mean update
		delta2 = num - out->mean;       // deviation from mean *after* update
		out->sum_of_squares += delta * delta2;  // accumulate M2 (sum of squared deviations)
	}
	out->variance = out->sum_of_squares / len;  // normalize M2 -> population variance
}

static REBDEC Query_Vector_Median(REBVAL *vec) {
	REBLEN len  = VAL_LEN(vec);
	REBCNT type = VAL_VEC_TYPE(vec);
	REBSER *sorted;
	REBDEC median;

	if (len == 0) return 0;
	// Copy only the visible range -- the other statistics use VAL_LEN too.
	sorted = Copy_Binary_Part(VAL_SERIES(vec), VAL_INDEX(vec), len);
	ASSERT1(type < VT_MAX, RP_ASSERTS);
	unstable_sort(SERIES_DATA(sorted), len, VAL_VEC_WIDE(vec), compares[type]);

	median = get_vect_decimal(type, SERIES_DATA(sorted), len/2);
	if (len%2 == 0) {
		// Even number of elements
		median = (get_vect_decimal(type, SERIES_DATA(sorted), len/2-1) + median) / 2.0;
	}
	Free_Series(sorted);
	return median;
}


// Length of the run of equal elements starting at index i (in sorted data).
static REBLEN Vector_Run_Length(CompareFunc cmp, REBYTE *data, REBCNT wide, REBLEN i, REBLEN len)
{
	REBLEN j = i + 1;
	while (j < len && cmp(data + i * wide, data + j * wide) == 0) j++;
	return j - i;
}

// Raw (bytewise) comparison of struct elements; width from DS_TOP.
static int Compare_Vector_Raw(const void *a, const void *b)
{
	return memcmp(a, b, VAL_UNT32(DS_TOP));
}

/***********************************************************************
**
*/	static void Query_Vector_Mode(REBVAL *vec, REBVAL *ret)
/*
**		Sets ret to [modes frequency], or NONE when no value repeats.
**		Numbers are in ascending order; structs are compared as raw data
**		(like CT_Vector and FIND), so their order is the byte order.
**
***********************************************************************/
{
	REBCNT  type = VAL_VEC_TYPE(vec);
	REBCNT  wide = VAL_VEC_WIDE(vec);
	REBLEN  len  = VAL_LEN(vec);
	REBOOL  is_struct = VECT_IS_STRUCT(type);
	REBSER *fields = is_struct ? VAL_VEC_STRUCT(vec) : NULL;
	REBCNT  reb_type = (type >= VTSF08) ? REB_DECIMAL : REB_INTEGER;
	REBINT  stack = DSP;
	REBSER *sorted, *outer, *inner;
	REBYTE *data;
	REBVAL *val, view;
	CompareFunc cmp;
	REBLEN  i, run, freq = 0, nmodes = 0;

	SET_NONE(ret);
	if (len < 2) return;
	if (is_struct) {
		DS_PUSH_INTEGER(wide);
		cmp = Compare_Vector_Raw;
	}
	else if (!(cmp = compares[type])) return;

	sorted = Copy_Binary_Part(VAL_SERIES(vec), VAL_INDEX(vec), len);
	BARE_SERIES(sorted);              // raw data, the GC must not scan it
	if (fields) sorted->series = fields;
	SAVE_SERIES(sorted);
	data = SERIES_DATA(sorted);
	unstable_sort(data, len, wide, cmp);

	for (i = 0; i < len; i += run) {
		run = Vector_Run_Length(cmp, data, wide, i, len);
		if (run > freq) { freq = run; nmodes = 1; }
		else if (run == freq) nmodes++;
	}

	if (freq > 1) {
		// Link everything into ret first: struct copies allocate below.
		outer = Make_Block(2);
		Set_Block(ret, outer);
		val = BLK_HEAD(outer);
		SET_INTEGER(val + 1, freq);
		SET_NONE(val);
		SET_END(val + 2);
		outer->tail = 2;
		inner = Make_Block(nmodes);
		Set_Block(val, inner);

		for (i = 0; i < len; i += run) {
			run = Vector_Run_Length(cmp, data, wide, i, len);
			if (run != freq) continue;
			val = Append_Value(inner);   // pre-sized, no expansion
			if (is_struct) {
				// A view into the sorted copy, copied out before it is freed.
				SET_TYPE(&view, REB_STRUCT);
				VAL_STRUCT_SPEC(&view)   = FIELDS_SPEC(fields);
				VAL_STRUCT_DATA(&view)   = sorted;
				VAL_STRUCT_OFFSET(&view) = i * wide;
				Copy_Struct_Value(&view, val);
			}
			else {
				VAL_SET(val, reb_type);
				get_vect(type, data, i, val);
			}
		}
	}
	UNSAVE_SERIES(sorted);
	Free_Series(sorted);
	DSP = stack;
}


FORCE_INLINE
static void Set_Vector_Value(REBCNT type, REBYTE *data, REBCNT n, REBVAL *val) {
	REBVAL num = *val; // because may be modified!
	if (IS_DECIMAL(val)) {
		// value is decimal
		if (type <= VTUI64) {
			// but target is integer 
			VAL_INT64(&num) = (REBI64)VAL_DECIMAL(val);
		}
	}
	else if (IS_INTEGER(val) || IS_CHAR(val)) {
		if (type > VTUI64) {
			VAL_DECIMAL(&num) = (REBDEC)VAL_INT64(val);
		}
	}
	else Trap_Arg(val);
	setters[type](data, n, &num);
}


/***********************************************************************
**
*/	void Set_Vector_Row(REBSER *ser, REBVAL *blk, REBCNT type)
/*
**		Fills the vector series from a block, a vector (values converted
**		to the given type) or binary data (copied verbatim).
**		Used also by bincode's [vector <type> <vector>] write.
**
***********************************************************************/
{
	REBVAL *val;
	REBLEN n = 0;
	REBCNT len = VAL_LEN(blk);
	REBLEN max = SERIES_TAIL(ser);   // never write past what was allocated

	if (IS_BLOCK(blk)) {
		val = VAL_BLK_DATA(blk);
		for (; NOT_END(val) && n < max; val++) {
			Set_Vector_Value(type, ser->data, n++, val);
		}
	}
	else if (IS_VECTOR(blk)) {
		// Values are converted one by one, exactly like the numbers of
		// a block, so the source may be of any numeric element type.
		REBCNT  stype = VAL_VEC_TYPE(blk);
		REBYTE *src   = VAL_VEC_HEAD(blk);
		REBCNT  i     = VAL_INDEX(blk);
		REBVAL  num;
		if (len > max) len = max;
		for (; n < len; n++, i++) {
			get_vect(stype, src, i, &num);
			VAL_SET(&num, stype >= VTSF08 ? REB_DECIMAL : REB_INTEGER);
			Set_Vector_Value(type, ser->data, n, &num);
		}
	}
	else {
		// Binary data is copied verbatim -- the bytes are the vector's
		// storage in native byte order, which is what TO BINARY! produces,
		// so the two round-trip. Clamp to the allocation.
		REBCNT bytes = max * VECT_WIDE(type);
		if (len > bytes) len = bytes;
		COPY_MEM(ser->data, VAL_BIN_DATA(blk), len);
	}
}

void Find_Minimum_Of_Vector(REBVAL *vect, REBVAL *ret) {
	REBLEN len;
	REBYTE *data;
	
	len = VAL_LEN(vect);

	SET_NONE(ret);
	if (len == 0) return;

#define FIND_MIN(type, set) {             \
        type *typed_data = (type *)data;     \
        type min_value = typed_data[0];      \
        for (REBLEN i = 1; i < len; i++) {   \
            min_value = (typed_data[i] < min_value) \
			          ?  typed_data[i] : min_value; \
        }                                    \
        set(ret, min_value);         \
        return;                              \
    }

	data = VAL_VEC_DATA(vect);

	switch (VAL_VEC_TYPE(vect)) {
	case VTSI08: FIND_MIN(i8, SET_INTEGER); break;
	case VTSI16: FIND_MIN(i16, SET_INTEGER); break;
	case VTSI32: FIND_MIN(i32, SET_INTEGER); break;
	case VTSI64: FIND_MIN(i64, SET_INTEGER); break;
	case VTUI08: FIND_MIN(u8, SET_INTEGER); break;
	case VTUI16: FIND_MIN(u16, SET_INTEGER); break;
	case VTUI32: FIND_MIN(u32, SET_INTEGER); break;
	case VTUI64: FIND_MIN(u64, SET_INTEGER); break;
	case VTSF32: FIND_MIN(float, SET_DECIMAL); break;
	case VTSF64: FIND_MIN(double, SET_DECIMAL); break;
	}

#undef FIND_MIN
}

void Find_Maximum_Of_Vector(REBVAL *vect, REBVAL *ret) {
	REBLEN len;
	REBYTE *data;

	len = VAL_LEN(vect);

	SET_NONE(ret);
	if (len == 0) return;

#define FIND_MAX(type, set) {             \
        type *typed_data = (type *)data;     \
        type max_value = typed_data[0];      \
        for (REBLEN i = 1; i < len; i++) {   \
            max_value = (typed_data[i] > max_value) \
                      ?  typed_data[i] : max_value; \
        }                                    \
        set(ret, max_value);         \
        return;                              \
    }

	data = VAL_VEC_DATA(vect);

	switch (VAL_VEC_TYPE(vect)) {
	case VTSI08: FIND_MAX(i8, SET_INTEGER); break;
	case VTSI16: FIND_MAX(i16, SET_INTEGER); break;
	case VTSI32: FIND_MAX(i32, SET_INTEGER); break;
	case VTSI64: FIND_MAX(i64, SET_INTEGER); break;
	case VTUI08: FIND_MAX(u8, SET_INTEGER); break;
	case VTUI16: FIND_MAX(u16, SET_INTEGER); break;
	case VTUI32: FIND_MAX(u32, SET_INTEGER); break;
	case VTUI64: FIND_MAX(u64, SET_INTEGER); break;
	case VTSF32: FIND_MAX(float, SET_DECIMAL); break;
	case VTSF64: FIND_MAX(double, SET_DECIMAL); break;
	}

#undef FIND_MAX
}


/***********************************************************************
**
*/	static REBOOL Query_Vector_Field(REBVAL *vec, REBCNT field, REBVAL *ret, REBVQV *vqv)
/*
**		Set a value with requested vector field result 
**
***********************************************************************/
{
#define RETURN_NONE()     {SET_NONE(ret); return TRUE;}
#define RETURN_DECIMAL(v) {SET_DECIMAL(ret, v); return TRUE;}
#define RETURN_NUMBER(v)  {SET_DECIMAL(ret, v); goto return_number;}
	
	REBCNT type = VAL_VEC_TYPE(vec);

	if (VECT_IS_STRUCT(type)) {
		// A struct element is not a number - there are no statistics, sign or
		// element type word to report for it.
		switch (field) {
		case SYM_LENGTH:
		case SYM_SHAPE:
		case SYM_SHAPED:
		case SYM_MODE:
			break; // resolved below - these do not depend on the element type
		case SYM_SIZE:
			SET_INTEGER(ret, VAL_VEC_WIDE(vec) * 8); // element size in bits
			return TRUE;
		default:
			return FALSE;
		}
	}

	switch (field) {
	case SYM_ELEMENT_TYPE:
		Init_Word(ret, SYM_INT8X + Normalize_Vector_Type_Symbol(type));
		break;
	case SYM_TYPE:
		Init_Word(ret, (type >= VTSF08) ? SYM_DECIMAL_TYPE : SYM_INTEGER_TYPE);
		break;
	case SYM_SIZE:
		SET_INTEGER(ret, VAL_VEC_BITS(vec));
		break;
	case SYM_LENGTH:
		SET_INTEGER(ret, VAL_LEN(vec));
		break;
	case SYM_SHAPE:
	{
		REBLEN len = VAL_LEN(vec);
		REBCNT rows = Vector_Rows(vec);
		REBCNT cols = len / rows;
		SET_PAIR(ret, cols, rows);
		break;
	}
	case SYM_SHAPED:
		SET_LOGIC(ret, Vector_Rows(vec) > 1);
		break;
	case SYM_SIGNED:
		SET_LOGIC(ret, VAL_VEC_SIGN(vec));
		break;
	case SYM_MIN:
	case SYM_MINIMUM:
		if (VAL_LEN(vec) == 0) RETURN_NONE();
		if (vqv) RETURN_NUMBER(vqv->minimum);
		Find_Minimum_Of_Vector(vec, ret);
		break;
	case SYM_MAX:
	case SYM_MAXIMUM:
		if (VAL_LEN(vec) == 0) RETURN_NONE();
		if (vqv) RETURN_NUMBER(vqv->maximum);
		Find_Maximum_Of_Vector(vec, ret);
		break;
	case SYM_MODE:
		Query_Vector_Mode(vec, ret);
		break;
	default: {
		REBVQV out; // must outlive the `if` below - vqv may point to it
		if (!vqv) {
			Query_Vector_Statictics(vec, &out);
			vqv = &out;
		}
		if (vqv->length == 0) RETURN_NONE();
		if (field == SYM_SUM) RETURN_NUMBER(vqv->sum);
		if (field == SYM_RANGE) RETURN_NUMBER((vqv->maximum - vqv->minimum));
		if (field == SYM_MEAN || field == SYM_AVERAGE) RETURN_DECIMAL(vqv->mean);
		if (field == SYM_MEDIAN) RETURN_DECIMAL(Query_Vector_Median(vec));
		if (field == SYM_VARIANCE) RETURN_DECIMAL(vqv->variance);
		if (field == SYM_POPULATION_DEVIATION) RETURN_DECIMAL(sqrt(vqv->variance));
		if (field == SYM_SAMPLE_VARIANCE || field == SYM_SAMPLE_DEVIATION) {
			if (vqv->length <= 1) RETURN_NONE();  // undefined: needs at least 2 points
			REBDEC sample_var = vqv->sum_of_squares / (vqv->length - 1);
			RETURN_DECIMAL(field == SYM_SAMPLE_VARIANCE ? sample_var : sqrt(sample_var));
		}
		return FALSE;
	}}
	return TRUE;
return_number:
	// Return integer if vector type is integer, else keep decimal
	if (type < VTSF08) SET_INTEGER(ret, (REBI64)VAL_DECIMAL(ret));
	return TRUE;

#undef RETURN_NONE
#undef RETURN_DECIMAL
#undef RETURN_NUMBER
}


/***********************************************************************
**
*/	static REBOOL Query_Vector_Word(REBVAL *vec, REBVAL *word, REBVAL *ret, void *ctx)
/*
**		Query_Fields callback; ctx is NULL or precomputed REBVQV statistics.
**
***********************************************************************/
{
	return Query_Vector_Field(vec, VAL_WORD_CANON(word), ret, (REBVQV *)ctx);
}


/***********************************************************************
**
*/	REBSER *Make_Vector_Block(REBVAL *vect)
/*
**		Convert a vector to a block.
**
***********************************************************************/
{
	REBCNT len = VAL_LEN(vect);
	REBYTE *data = VAL_VEC_HEAD(vect);
	REBCNT type = VAL_VEC_TYPE(vect);
	REBSER *ser = Make_Block(len);
	REBVAL *val = NULL;
	REBCNT reb_type = (type >= VTSF08) ? REB_DECIMAL : REB_INTEGER;

	if (VECT_IS_STRUCT(type)) {
		// Unlike PICK, the conversion does not share the vector's data - each
		// element is copied, so that the block can be modified on its own.
		REBVAL view;
		SERIES_TAIL(ser) = len;
		// The copies allocate, so the block must survive a possible GC!
		SAVE_SERIES(ser);
		val = BLK_HEAD(ser);
		for (REBCNT n = VAL_INDEX(vect); n < VAL_TAIL(vect); n++, val++) {
			Set_Vector_Struct(&view, vect, n);
			Copy_Struct_Value(&view, val);
		}
		UNSAVE_SERIES(ser);
		return ser;
	}

	if (len > 0) {
		val = BLK_HEAD(ser);
		for (REBCNT n = VAL_INDEX(vect); n < VAL_TAIL(vect); n++, val++) {
			VAL_SET(val, reb_type);
			get_vect(type, data, n, val);
		}
		SET_END(val);
	}
	SERIES_TAIL(ser) = len;
	return ser;
}

#ifndef EXCLUDE_VECTOR_MATH
// Helper macro to generate per-type math code
#define VEC_OP_LOOP(type, op, val) \
    do { \
        type *p = (type*)data; \
        for (REBCNT j = n; j < len; ++j) p[j] op (type)(val); \
    } while (0)

/***********************************************************************
**
*/	void Math_Op_Vector(REBVAL *out, REBVAL *v1, REBVAL *v2, REBCNT action)
/*
**		Do basic math operation on a vector
**
***********************************************************************/
{
	REBYTE *data;
	REBCNT vtype;
	REBCNT len;

	REBVAL *left;
	REBVAL *right;

	REBI64 i = 0;
	REBDEC f = 0;
	REBCNT n = 0;

	if (IS_VECTOR(v1) && IS_NUMBER(v2)) {
		left = v1;
		right = v2;
	} else if (IS_VECTOR(v2) && IS_NUMBER(v1)) {
		left = v2;
		right = v1;
	} else {
		Trap_Action(VAL_TYPE(v1), action);
		return;
	}

	vtype = VAL_VEC_TYPE(left);
	len = VAL_LEN(left);
	if (len == 0) {
		if (!Make_Vector(out, vtype, 0, 1)) Trap0(RE_NO_MEMORY);
		return;
	}

	if (IS_INTEGER(right)) {
		i = VAL_INT64(right);
		f = (REBDEC)i;
	} else {
		f = VAL_DECIMAL(right);
		i = (REBI64)f;
	}

	REBCNT rows = Vector_Rows(left);
	SET_VECTOR(out, Copy_Binary_Part(VAL_SERIES(left), VAL_INDEX(left), len), vtype);
	Set_Vector_Shape(out, rows);

	data = VAL_VEC_HEAD(out);

	switch (action) {
	case A_ADD:
		switch (vtype) {
		case VTSI08: VEC_OP_LOOP(i8, +=, i); break;
		case VTSI16: VEC_OP_LOOP(i16, +=, i); break;
		case VTSI32: VEC_OP_LOOP(i32, +=, i); break;
		case VTSI64: VEC_OP_LOOP(i64, +=, i); break;
		case VTUI08: VEC_OP_LOOP(u8, +=, i); break;
		case VTUI16: VEC_OP_LOOP(u16, +=, i); break;
		case VTUI32: VEC_OP_LOOP(u32, +=, i); break;
		case VTUI64: VEC_OP_LOOP(u64, +=, i); break;
		case VTSF32: VEC_OP_LOOP(float, +=, f); break;
		case VTSF64: VEC_OP_LOOP(double, +=, f); break;
		}
		break;
	case A_SUBTRACT:
		switch (vtype) {
		case VTSI08: VEC_OP_LOOP(i8, -=, i); break;
		case VTSI16: VEC_OP_LOOP(i16, -=, i); break;
		case VTSI32: VEC_OP_LOOP(i32, -=, i); break;
		case VTSI64: VEC_OP_LOOP(i64, -=, i); break;
		case VTUI08: VEC_OP_LOOP(u8, -=, i); break;
		case VTUI16: VEC_OP_LOOP(u16, -=, i); break;
		case VTUI32: VEC_OP_LOOP(u32, -=, i); break;
		case VTUI64: VEC_OP_LOOP(u64, -=, i); break;
		case VTSF32: VEC_OP_LOOP(float, -=, f); break;
		case VTSF64: VEC_OP_LOOP(double, -=, f); break;
		}
		break;
	case A_MULTIPLY:
		switch (vtype) {
		case VTSI08: VEC_OP_LOOP(i8, *=, i); break;
		case VTSI16: VEC_OP_LOOP(i16, *=, i); break;
		case VTSI32: VEC_OP_LOOP(i32, *=, i); break;
		case VTSI64: VEC_OP_LOOP(i64, *=, i); break;
		case VTUI08: VEC_OP_LOOP(u8, *=, i); break;
		case VTUI16: VEC_OP_LOOP(u16, *=, i); break;
		case VTUI32: VEC_OP_LOOP(u32, *=, i); break;
		case VTUI64: VEC_OP_LOOP(u64, *=, i); break;
		case VTSF32: VEC_OP_LOOP(float, *=, f); break;
		case VTSF64: VEC_OP_LOOP(double, *=, f); break;
		}
		break;
	case A_DIVIDE:
		if (i == 0 && vtype <= VTUI64) Trap0(RE_ZERO_DIVIDE);
		switch (vtype) {
		case VTSI08: VEC_OP_LOOP(i8, /=, i); break;
		case VTSI16: VEC_OP_LOOP(i16, /=, i); break;
		case VTSI32: VEC_OP_LOOP(i32, /=, i); break;
		case VTSI64: VEC_OP_LOOP(i64, /=, i); break;
		case VTUI08: VEC_OP_LOOP(u8, /=, i); break;
		case VTUI16: VEC_OP_LOOP(u16, /=, i); break;
		case VTUI32: VEC_OP_LOOP(u32, /=, i); break;
		case VTUI64: VEC_OP_LOOP(u64, /=, i); break;
		case VTSF32: VEC_OP_LOOP(float, /=, f); break;
		case VTSF64: VEC_OP_LOOP(double, /=, f); break;
		}
		break;
	case A_AND:
		switch (vtype) {
		case VTSI08: VEC_OP_LOOP(i8, &=, i); break;
		case VTSI16: VEC_OP_LOOP(i16, &=, i); break;
		case VTSI32: VEC_OP_LOOP(i32, &=, i); break;
		case VTSI64: VEC_OP_LOOP(i64, &=, i); break;
		case VTUI08: VEC_OP_LOOP(u8, &=, i); break;
		case VTUI16: VEC_OP_LOOP(u16, &=, i); break;
		case VTUI32: VEC_OP_LOOP(u32, &=, i); break;
		case VTUI64: VEC_OP_LOOP(u64, &=, i); break;
		default: Trap_Math_Args(REB_DECIMAL, action);
		}
		break;
	case A_OR:
		switch (vtype) {
		case VTSI08: VEC_OP_LOOP(i8, |=, i); break;
		case VTSI16: VEC_OP_LOOP(i16, |=, i); break;
		case VTSI32: VEC_OP_LOOP(i32, |=, i); break;
		case VTSI64: VEC_OP_LOOP(i64, |=, i); break;
		case VTUI08: VEC_OP_LOOP(u8, |=, i); break;
		case VTUI16: VEC_OP_LOOP(u16, |=, i); break;
		case VTUI32: VEC_OP_LOOP(u32, |=, i); break;
		case VTUI64: VEC_OP_LOOP(u64, |=, i); break;
		default: Trap_Math_Args(REB_DECIMAL, action);
		}
		break;
	case A_XOR:
		switch (vtype) {
		case VTSI08: VEC_OP_LOOP(i8, ^=, i); break;
		case VTSI16: VEC_OP_LOOP(i16, ^=, i); break;
		case VTSI32: VEC_OP_LOOP(i32, ^=, i); break;
		case VTSI64: VEC_OP_LOOP(i64, ^=, i); break;
		case VTUI08: VEC_OP_LOOP(u8, ^=, i); break;
		case VTUI16: VEC_OP_LOOP(u16, ^=, i); break;
		case VTUI32: VEC_OP_LOOP(u32, ^=, i); break;
		case VTUI64: VEC_OP_LOOP(u64, ^=, i); break;
		default: Trap_Math_Args(REB_DECIMAL, action);
		}
		break;
	case A_REMAINDER:
		if (i == 0) Trap0(RE_ZERO_DIVIDE);
		switch (vtype) {
		case VTSI08: VEC_OP_LOOP(i8, %=, i); break;
		case VTSI16: VEC_OP_LOOP(i16, %=, i); break;
		case VTSI32: VEC_OP_LOOP(i32, %=, i); break;
		case VTSI64: VEC_OP_LOOP(i64, %=, i); break;
		case VTUI08: VEC_OP_LOOP(u8, %=, i); break;
		case VTUI16: VEC_OP_LOOP(u16, %=, i); break;
		case VTUI32: VEC_OP_LOOP(u32, %=, i); break;
		case VTUI64: VEC_OP_LOOP(u64, %=, i); break;
		case VTSF32: for (REBCNT j = n; j < len; ++j) ((float *)data)[j] = fmodf(((float *)data)[j], (float)f); break;
		case VTSF64: for (REBCNT j = n; j < len; ++j) ((double *)data)[j] = fmod(((double *)data)[j], f); break;
		}
		break;
	}
	return;
}
#undef VEC_OP_LOOP

// Helper macro for elementwise vector ops
#define VEC_OP_LOOP(type, op) \
    do { \
		type *o = (type*)data; \
        type *p = (type*)data1; \
        type *q = (type*)data2; \
        for (REBCNT j = n; j < len; ++j) o[j] = p[idx1 + j] op q[idx2 + j]; \
    } while (0)
#define VEC_OP_LOOP_NO_ZERO(type, op) \
    do { \
		type *o = (type*)data; \
        type *p = (type*)data1; \
        type *q = (type*)data2; \
        for (REBCNT j = n; j < len; ++j) {\
			if (q[idx2 + j] == 0) Trap0(RE_ZERO_DIVIDE);\
			o[j] = p[idx1 + j] op q[idx2 + j];} \
    } while (0)

/***********************************************************************
**
*/	void Math_Op_Vector_Vector(REBVAL *out, REBVAL *v1, REBVAL *v2, REBCNT action)
/*
**		Do basic math operation on a vector
**
***********************************************************************/
{
	REBLEN len, n = 0;
	REBLEN idx1 = VAL_INDEX(v1);
	REBLEN idx2 = VAL_INDEX(v2);
	REBLEN len1 = VAL_LEN(v1);
	REBLEN len2 = VAL_LEN(v2);
	REBINT type = VAL_VEC_TYPE(v1);
	REBYTE *data;
	REBYTE *data1 = VAL_VEC_HEAD(v1);
	REBYTE *data2 = VAL_VEC_HEAD(v2);

	REBCNT rows1 = Vector_Rows(v1);
	REBCNT rows2 = Vector_Rows(v2);
	REBOOL shaped1 = rows1 > 1;
	REBOOL shaped2 = rows2 > 1;
	REBSER *dest;

	if (type != VAL_VEC_TYPE(v2)) Trap0(RE_VECTOR_NOT_COMPATIBLE);
	if (shaped1 && shaped2) {
		if (rows1 != rows2 || len1 != len2)   // len here already encodes cols via tail/rows, but check explicitly
			Trap0(RE_VECTOR_NOT_COMPATIBLE);  // shapes differ, not just types
		len = len1;
	}
	else if (shaped1 || shaped2) {
		if (len1 != len2)
			Trap0(RE_VECTOR_NOT_COMPATIBLE);  // total counts must still match for elementwise broadcast
		len = len1;
	}
	else {
		len = MIN(len1, len2);   // plain-vector behavior
	}

	dest = Make_Series(MAX(len,1) + 1, VAL_VEC_WIDE(v1), FALSE);
	SERIES_TAIL(dest) = len;
	SET_VECTOR(out, dest, type);
	// Shape is per-value now: inherit from whichever operand carries one.
	Set_Vector_Shape(out, shaped1 ? rows1 : (shaped2 ? rows2 : 1));
	data = VAL_VEC_HEAD(out);
	n = 0;

	switch (action) {
	case A_ADD:
		switch (type) {
		case VTSI08: VEC_OP_LOOP(i8, +); break;
		case VTSI16: VEC_OP_LOOP(i16, +); break;
		case VTSI32: VEC_OP_LOOP(i32, +); break;
		case VTSI64: VEC_OP_LOOP(i64, +); break;
		case VTUI08: VEC_OP_LOOP(u8, +); break;
		case VTUI16: VEC_OP_LOOP(u16, +); break;
		case VTUI32: VEC_OP_LOOP(u32, +); break;
		case VTUI64: VEC_OP_LOOP(u64, +); break;
		case VTSF32: VEC_OP_LOOP(float, +); break;
		case VTSF64: VEC_OP_LOOP(double, +); break;
		}
		break;
	case A_SUBTRACT:
		switch (type) {
		case VTSI08: VEC_OP_LOOP(i8, -); break;
		case VTSI16: VEC_OP_LOOP(i16, -); break;
		case VTSI32: VEC_OP_LOOP(i32, -); break;
		case VTSI64: VEC_OP_LOOP(i64, -); break;
		case VTUI08: VEC_OP_LOOP(u8, -); break;
		case VTUI16: VEC_OP_LOOP(u16, -); break;
		case VTUI32: VEC_OP_LOOP(u32, -); break;
		case VTUI64: VEC_OP_LOOP(u64, -); break;
		case VTSF32: VEC_OP_LOOP(float, -); break;
		case VTSF64: VEC_OP_LOOP(double, -); break;
		}
		break;
	case A_MULTIPLY:
		switch (type) {
		case VTSI08: VEC_OP_LOOP(i8, *); break;
		case VTSI16: VEC_OP_LOOP(i16, *); break;
		case VTSI32: VEC_OP_LOOP(i32, *); break;
		case VTSI64: VEC_OP_LOOP(i64, *); break;
		case VTUI08: VEC_OP_LOOP(u8, *); break;
		case VTUI16: VEC_OP_LOOP(u16, *); break;
		case VTUI32: VEC_OP_LOOP(u32, *); break;
		case VTUI64: VEC_OP_LOOP(u64, *); break;
		case VTSF32: VEC_OP_LOOP(float, *); break;
		case VTSF64: VEC_OP_LOOP(double, *); break;
		}
		break;
	case A_DIVIDE:
		switch (type) {
		case VTSI08: VEC_OP_LOOP_NO_ZERO(i8, /); break;
		case VTSI16: VEC_OP_LOOP_NO_ZERO(i16, /); break;
		case VTSI32: VEC_OP_LOOP_NO_ZERO(i32, /); break;
		case VTSI64: VEC_OP_LOOP_NO_ZERO(i64, /); break;
		case VTUI08: VEC_OP_LOOP_NO_ZERO(u8, /); break;
		case VTUI16: VEC_OP_LOOP_NO_ZERO(u16, /); break;
		case VTUI32: VEC_OP_LOOP_NO_ZERO(u32, /); break;
		case VTUI64: VEC_OP_LOOP_NO_ZERO(u64, /); break;
		case VTSF32: VEC_OP_LOOP_NO_ZERO(float, /); break;
		case VTSF64: VEC_OP_LOOP_NO_ZERO(double, /); break;
		}
		break;
	case A_AND:
		switch (type) {
		case VTSI08: VEC_OP_LOOP(i8, &); break;
		case VTSI16: VEC_OP_LOOP(i16, &); break;
		case VTSI32: VEC_OP_LOOP(i32, &); break;
		case VTSI64: VEC_OP_LOOP(i64, &); break;
		case VTUI08: VEC_OP_LOOP(u8, &); break;
		case VTUI16: VEC_OP_LOOP(u16, &); break;
		case VTUI32: VEC_OP_LOOP(u32, &); break;
		case VTUI64: VEC_OP_LOOP(u64, &); break;
		default: Trap_Math_Args(REB_DECIMAL, action);
		}
		break;
	case A_OR:
		switch (type) {
		case VTSI08: VEC_OP_LOOP(i8, |); break;
		case VTSI16: VEC_OP_LOOP(i16, |); break;
		case VTSI32: VEC_OP_LOOP(i32, |); break;
		case VTSI64: VEC_OP_LOOP(i64, |); break;
		case VTUI08: VEC_OP_LOOP(u8, |); break;
		case VTUI16: VEC_OP_LOOP(u16, |); break;
		case VTUI32: VEC_OP_LOOP(u32, |); break;
		case VTUI64: VEC_OP_LOOP(u64, |); break;
		default: Trap_Math_Args(REB_DECIMAL, action);
		}
		break;
	case A_XOR:
		switch (type) {
		case VTSI08: VEC_OP_LOOP(i8, ^); break;
		case VTSI16: VEC_OP_LOOP(i16, ^); break;
		case VTSI32: VEC_OP_LOOP(i32, ^); break;
		case VTSI64: VEC_OP_LOOP(i64, ^); break;
		case VTUI08: VEC_OP_LOOP(u8, ^); break;
		case VTUI16: VEC_OP_LOOP(u16, ^); break;
		case VTUI32: VEC_OP_LOOP(u32, ^); break;
		case VTUI64: VEC_OP_LOOP(u64, ^); break;
		default: Trap_Math_Args(REB_DECIMAL, action);
		}
		break;
	case A_REMAINDER:
		switch (type) {
		case VTSI08: VEC_OP_LOOP_NO_ZERO(i8, %); break;
		case VTSI16: VEC_OP_LOOP_NO_ZERO(i16, %); break;
		case VTSI32: VEC_OP_LOOP_NO_ZERO(i32, %); break;
		case VTSI64: VEC_OP_LOOP_NO_ZERO(i64, %); break;
		case VTUI08: VEC_OP_LOOP_NO_ZERO(u8, %); break;
		case VTUI16: VEC_OP_LOOP_NO_ZERO(u16, %); break;
		case VTUI32: VEC_OP_LOOP_NO_ZERO(u32, %); break;
		case VTUI64: VEC_OP_LOOP_NO_ZERO(u64, %); break;
		case VTSF32: for (REBCNT j = n; j < len; ++j) ((float *)data)[j] = fmodf(((float *)data1)[idx1 + j], ((float *)data2)[idx2 + j]); break;
		case VTSF64: for (REBCNT j = n; j < len; ++j) ((double *)data)[j] = fmod(((double *)data1)[idx1 + j], ((double *)data2)[idx2+j]); break;
		}
		break;
	}
	return;
}
#undef VEC_OP_LOOP
#undef VEC_OP_LOOP_NO_ZERO
#endif



// Converts a number bound into an integer one, rounded inwards.
static REBI64 Int_Bound(REBVAL *val, REBFLG upper)
{
	REBDEC d;
	if (IS_INTEGER(val)) return VAL_INT64(val);
	d = VAL_DECIMAL(val);
	if (d <= MIN_D64) return MIN_I64;
	if (d >= MAX_D64) return MAX_I64;
	return (REBI64)(upper ? floor(d) : ceil(d));
}

#define CLAMP_LOOP(T, lo, hi) { \
	T *p = (T*)data, l = (lo), h = (hi); \
	for (; len > 0; len--, p++) { \
		if (*p < l) *p = l; else if (*p > h) *p = h; \
	} \
} break;

// Integer bounds are first limited to the element type's range, so bounds
// wider than the type change nothing and bounds outside it saturate.
#define CLAMP_INT(T, tmin, tmax) { \
	REBI64 lo_ = MAX(MIN(lo, (REBI64)(tmax)), (REBI64)(tmin)); \
	REBI64 hi_ = MAX(MIN(hi, (REBI64)(tmax)), (REBI64)(tmin)); \
	CLAMP_LOOP(T, (T)lo_, (T)hi_) \
}
/***********************************************************************
**
*/	void Clamp_Vector(REBVAL *vec, REBVAL *vmin, REBVAL *vmax)
/*
**		Restricts the elements of a vector to a range, in place, from
**		the vector's index to its tail.
**
**		vec:  numeric vector (a vector of structs is refused)
**		vmin: lower bound, integer! or decimal!
**		vmax: upper bound, integer! or decimal!
**
**		Float vectors use the bounds as they are. For integer vectors a
**		decimal bound is rounded inwards (min up, max down), and both
**		bounds are first limited to the element type's range - so bounds
**		wider than the type change nothing and bounds outside it saturate.
**
**		Traps when the vector is protected.
**
***********************************************************************/
{
	REBCNT  vtype = VAL_VEC_TYPE(vec);
	REBCNT  len   = VAL_LEN(vec);
	REBYTE *data  = VAL_VEC_DATA(vec);
	REBI64  lo, hi;

	if (VAL_VEC_IS_STRUCT(vec)) Trap_Arg(vec);
	TRAP_PROTECT(VAL_SERIES(vec));

	switch (vtype) {
	case VTSF32: CLAMP_LOOP(float,  (float)AS_DECIMAL(vmin), (float)AS_DECIMAL(vmax))
	case VTSF64: CLAMP_LOOP(double, AS_DECIMAL(vmin), AS_DECIMAL(vmax))
	}
	if (VECT_DECI(vtype)) return;

	lo = Int_Bound(vmin, FALSE);
	hi = Int_Bound(vmax, TRUE);
	switch (vtype) {
	case VTSI08: CLAMP_INT(i8,  INT8_MIN,  INT8_MAX)
	case VTSI16: CLAMP_INT(i16, INT16_MIN, INT16_MAX)
	case VTSI32: CLAMP_INT(i32, INT32_MIN, INT32_MAX)
	case VTSI64: CLAMP_INT(i64, MIN_I64,   MAX_I64)
	case VTUI08: CLAMP_INT(u8,  0, UINT8_MAX)
	case VTUI16: CLAMP_INT(u16, 0, UINT16_MAX)
	case VTUI32: CLAMP_INT(u32, 0, UINT32_MAX)
	case VTUI64: CLAMP_INT(u64, 0, MAX_I64)   // bounds are i64 anyway
	}
}
#undef CLAMP_INT
#undef CLAMP_LOOP


// Exact comparison of a 64-bit integer against a REBDEC, with no precision loss.
// Widening the integer to REBDEC would break above 2^53, so instead we compare
// against the float's integral part and let the fraction settle ties.
// NaN policy: NaN orders LAST (greater than every number) so trichotomy holds
// and sorts terminate; two NaNs compare equal.
static REBINT cmp_i64_dec(REBI64 i, REBDEC d) {
	if (isnan(d)) return -1;                            // i < NaN
	// +/-2^63 are exactly representable as doubles, so these bounds are exact.
	if (d >=  9223372036854775808.0) return -1;         // d above int64 range -> i < d
	if (d <  -9223372036854775808.0) return  1;         // d below int64 range -> i > d
	REBDEC t  = floor(d);
	REBI64 ti = (REBI64)t;                              // safe: t is in range now
	if (i < ti) return -1;
	if (i > ti) return  1;
	return (d > t) ? -1 : 0;                            // same integral part; fraction -> i < d
}

static REBINT cmp_u64_dec(REBU64 u, REBDEC d) {
	if (isnan(d)) return -1;                            // u < NaN
	if (d >= 18446744073709551616.0) return -1;         // d above uint64 range
	if (d <  0.0) return 1;                             // any unsigned >= 0 > negative d
	REBDEC t  = floor(d);
	REBU64 tu = (REBU64)t;
	if (u < tu) return -1;
	if (u > tu) return  1;
	return (d > t) ? -1 : 0;
}

/***********************************************************************
**
*/	REBINT Compare_Vector(REBVAL *a, REBVAL *b)
/*
**		Compares two vectors by value, not by storage representation.
**
**		Ordering keys, in priority order:
**		  1. shape (row count)  -- structural; a 2x3 never equals a 3x2
**		  2. element values     -- compared numerically, ignoring element
**		                           type (int/uint/float all interoperate,
**		                           mirroring `1 = 1.0` for plain numbers)
**		  3. length
**
**		Element type identity is NOT considered here; that distinction
**		belongs to strict equality (==) in CT_Vector.
**
***********************************************************************/
{
	REBCNT l1 = VAL_LEN(a);
	REBCNT l2 = VAL_LEN(b);
	REBCNT len = MIN(l1, l2);
	REBCNT n;
	REBSER *s1 = VAL_SERIES(a);
	REBSER *s2 = VAL_SERIES(b);
	REBCNT  b1 = VAL_VEC_TYPE(a);
	REBCNT  b2 = VAL_VEC_TYPE(b);
	REBYTE *d1 = s1->data;
	REBYTE *d2 = s2->data;
	REBVAL v1, v2;
	REBINT cmp = 0;

	// --- 1. Shape is structural and takes priority over content.
	// Only `rows` needs comparing: `cols` is derived from rows+tail, so a
	// cols-only difference implies a tail difference, already caught by the
	// length fallback at the end.
	REBCNT rows1 = Vector_Rows(a);
	REBCNT rows2 = Vector_Rows(b);
	if (rows1 != rows2) return (rows1 > rows2) ? 1 : -1;

	REBOOL float1 = (b1 >= VTSF08);
	REBOOL float2 = (b2 >= VTSF08);
	REBOOL uns1   = (b1 >= VTUI08 && b1 <= VTUI64);
	REBOOL uns2   = (b2 >= VTUI08 && b2 <= VTUI64);

	// --- 2. Element-by-element numeric comparison.
	// NOTE: there is deliberately no raw-bits fast path here. Comparing
	// VAL_UNT64 to find "the first difference" disagrees with the typed
	// ordering below in two cases (-0.0 vs 0.0 compare as different bits but
	// equal values; a 64-bit signed -1 and unsigned UINT64_MAX share bits but
	// differ numerically), so detection and ordering must be one computation.
	for (n = 0; n < len; n++) {
		get_vect(b1, d1, n + VAL_INDEX(a), &v1);
		get_vect(b2, d2, n + VAL_INDEX(b), &v2);

		if (float1 && float2) {
			REBDEC f1 = VAL_DECIMAL(&v1), f2 = VAL_DECIMAL(&v2);
			if (isnan(f1) || isnan(f2))
				cmp = isnan(f1) ? (isnan(f2) ? 0 : 1) : -1;   // NaN orders last
			else
				cmp = (f1 > f2) - (f1 < f2);                  // -0.0 == 0.0 falls out naturally
		}
		else if (float1 != float2) {
			// Mixed float/int: compare numerically (no trap). Normalize so the
			// integer side drives the helper, then flip if the float was A.
			REBDEC  d  = float1 ? VAL_DECIMAL(&v1) : VAL_DECIMAL(&v2);
			REBVAL *iv = float1 ? &v2 : &v1;
			REBOOL  iu = float1 ? uns2 : uns1;
			cmp = iu ? cmp_u64_dec(VAL_UNT64(iv), d)
			         : cmp_i64_dec(VAL_INT64(iv), d);
			if (float1) cmp = -cmp;
		}
		else if (!uns1 && !uns2) {
			// Both signed: exact 64-bit signed compare (getters sign-extend,
			// so differing storage widths are already normalized here).
			REBI64 i1 = VAL_INT64(&v1), i2 = VAL_INT64(&v2);
			cmp = (i1 > i2) - (i1 < i2);
		}
		else if (uns1 && uns2) {
			REBU64 u1 = VAL_UNT64(&v1), u2 = VAL_UNT64(&v2);
			cmp = (u1 > u2) - (u1 < u2);
		}
		else {
			// Mixed signed/unsigned: sign settles it first; once both are
			// known non-negative, an unsigned compare is exact.
			REBOOL neg1 = !uns1 && VAL_INT64(&v1) < 0;
			REBOOL neg2 = !uns2 && VAL_INT64(&v2) < 0;
			if (neg1 != neg2) cmp = neg1 ? -1 : 1;
			else if (neg1) {
				REBI64 i1 = VAL_INT64(&v1), i2 = VAL_INT64(&v2);
				cmp = (i1 > i2) - (i1 < i2);
			}
			else {
				REBU64 u1 = VAL_UNT64(&v1), u2 = VAL_UNT64(&v2);
				cmp = (u1 > u2) - (u1 < u2);
			}
		}

		if (cmp != 0) return cmp;
	}

	// --- 3. Common prefix matched; shorter vector sorts first.
	return (l1 > l2) - (l1 < l2);
}


/***********************************************************************
**
*/	void Shuffle_Vector(REBVAL *vect, REBFLG secure)
/*
***********************************************************************/
{
	REBCNT n;
	REBCNT k;
	REBVAL a, b;
	REBYTE *data = VAL_VEC_HEAD(vect);
	REBCNT type = VAL_VEC_TYPE(vect);
	REBCNT idx = VAL_INDEX(vect);

	for (n = VAL_LEN(vect); n > 1;) {
		k = idx + (REBCNT)Random_Int(secure) % n;
		n--;
		get_vect(type, data, k, &a);
		get_vect(type, data, n + idx, &b);
		set_vect(type, data, k, &b);
		set_vect(type, data, n + idx, &a);
	}
}

/***********************************************************************
**
*/	static int Compare_Vector_Record(const void *v1, const void *v2)
/*
**	Compares whole records field by field (sort/skip/all). Context comes
**	from the data stack, as with the block comparators.
**
***********************************************************************/
{
	REBCNT type   = VAL_UNT32(DS_GET(DSP - 2));
	REBCNT fields = VAL_UNT32(DS_GET(DSP - 1));
	REBU64 flags  = VAL_UNT64(DS_TOP);
	REBCNT wide   = VECT_WIDE(type);
	CompareFunc cmp = GET_FLAG(flags, SORT_FLAG_REVERSE)
	                ? compares_rev[type] : compares[type];
	const REBYTE *p = (const REBYTE*)v1;
	const REBYTE *q = (const REBYTE*)v2;
	REBINT result = 0;

	for (REBCNT i = 0; i < fields && result == 0; i++, p += wide, q += wide)
		result = cmp(p, q);

	return result;
}

/***********************************************************************
**
*/	static int Compare_Vector_Val(const void *v1, const void *v2)
/*
**	sort/compare with an integer offset (1-based field within a record).
**
***********************************************************************/
{
	REBCNT type  = VAL_UNT32(DS_GET(DSP - 2));
	REBVAL *val  = DS_GET(DSP - 1);
	REBU64 flags = VAL_UNT64(DS_TOP);
	REBLEN offset = 0;

	if (IS_INTEGER(val)) offset = AS_REBLEN(VAL_INT64(val) - 1) * VECT_WIDE(type);

	return (GET_FLAG(flags, SORT_FLAG_REVERSE) ? compares_rev : compares)[type](
		(const REBYTE*)v1 + offset, (const REBYTE*)v2 + offset);
}

/***********************************************************************
**
*/	static int Compare_Vector_Multi(const void *v1, const void *v2)
/*
**	sort/compare with a block of field offsets, tried in order.
**
***********************************************************************/
{
	REBCNT type  = VAL_UNT32(DS_GET(DSP - 2));
	REBVAL *val  = DS_GET(DSP - 1);
	REBU64 flags = VAL_UNT64(DS_TOP);
	REBCNT wide  = VECT_WIDE(type);
	CompareFunc cmp = compares[type];
	REBVAL *ofs = VAL_BLK_DATA(val);
	REBINT result = 0;

	ASSERT1(IS_BLOCK(val), RP_BAD_EVALTYPE);
	while (result == 0 && IS_INTEGER(ofs)) {
		REBLEN offset = AS_REBLEN(VAL_INT64(ofs++) - 1) * wide;
		result = cmp((const REBYTE*)v1 + offset, (const REBYTE*)v2 + offset);
	}
	if (GET_FLAG(flags, SORT_FLAG_REVERSE)) result = -result;
	return result;
}

/***********************************************************************
**
*/	void Sort_Vector(REBVAL *vec, REBLEN len, REBINT skip, REBVAL *compv, REBFLG all, REBFLG rev)
/*
***********************************************************************/
{
	REBCNT  type  = VAL_VEC_TYPE(vec);
	REBCNT  wide  = VAL_VEC_WIDE(vec);
	REBYTE *data  = VAL_VEC_DATA(vec);
	REBINT  stack = DSP;
	REBU64  flags = 0;
	CompareFunc cmp;
	ASSERT1(type < VT_MAX, RP_ASSERTS);

	if (skip > 1) { len /= skip; wide *= skip; }
	if (len < 2) return;

	// Fast path: no comparator, no /all -- the element comparator doubles
	// as a record comparator, reading only the leading field.
	if (!all && !IS_INTEGER(compv) && !IS_BLOCK(compv)) {
		unstable_sort(data, len, wide, rev ? compares_rev[type] : compares[type]);
		return;
	}

	if (rev) SET_FLAG(flags, SORT_FLAG_REVERSE);
	DS_PUSH_INTEGER(type);                 // DSP-2
	if (all && skip > 1) {
		DS_PUSH_INTEGER(skip);             // DSP-1: field count
		cmp = Compare_Vector_Record;
	} else {
		DS_PUSH(compv);                    // DSP-1: offset or block of offsets
		cmp = IS_BLOCK(compv) ? Compare_Vector_Multi : Compare_Vector_Val;
	}
	DS_PUSH_INTEGER(flags);                // DSP

	unstable_sort(data, len, wide, cmp);
	DSP = stack;
}

/***********************************************************************
**
*/	void Set_Vector_Struct(REBVAL *val, REBVAL *vec, REBCNT index)
/*
**		Makes a struct view of the vector's element at the given index
**		(zero based). The view shares the vector's data series, so it
**		may be used to modify the element in place!
**
***********************************************************************/
{
	REBSER *ser    = VAL_SERIES(vec);
	REBSER *fields = VAL_VEC_STRUCT(vec);

	SET_TYPE(val, REB_STRUCT);
	VAL_STRUCT_SPEC(val)   = FIELDS_SPEC(fields);
	VAL_STRUCT_DATA(val)   = ser;
	VAL_STRUCT_OFFSET(val) = index * SERIES_WIDE(ser);
}

/***********************************************************************
**
*/	void Get_Vector_Value(REBVAL *var, REBVAL *vec, REBCNT index)
/*
***********************************************************************/
{
	REBCNT type  = VAL_VEC_TYPE(vec);
	if (VECT_IS_STRUCT(type)) {
		// The element is a view - FOREACH can modify the vector in place!
		Set_Vector_Struct(var, vec, index);
		return;
	}
	get_vect(type, VAL_VEC_HEAD(vec), index, var);
	SET_TYPE(var, (type >= VTSF08) ? REB_DECIMAL : REB_INTEGER);
}

/***********************************************************************
**
*/	REBSER* Make_Vector_Series(REBINT cols, REBCNT wide, REBINT rows)
/*
**		cols: number of values per row
**		wide: number of bytes per value
**		rows: number of rows
**
***********************************************************************/
{
	REBU64 len = (REBU64)cols * rows;
	if (len > 0x7fffffff) return NULL;
	REBSER* ser = Make_Series(AS_REBLEN(len) + 1, wide, TRUE);
	LABEL_SERIES(ser, "make vector");
	// A vector never holds Rebol values, so the GC must not scan its data.
	// That is essential for a vector of structs: when the element size is the
	// same as the size of a Rebol value, the GC would else mark random bytes!
	BARE_SERIES(ser);
	ser->tail = AS_REBLEN(len);
	return ser;
}

/***********************************************************************
**
*/	REBINT Make_Vector(REBVAL* val, REBCNT vtype, REBINT cols, REBINT rows)
/*
**		type: encoded vector type info (one of VTSI08..VTSF64)
**		size: number of values
**
***********************************************************************/
{
	REBSER* ser;
	if (!(ser = Make_Vector_Series(cols, VECT_WIDE(vtype), rows))) return FALSE;
	SET_VECTOR(val, ser, vtype);
	Set_Vector_Shape(val, rows);
	//printf("Make_Vector: wide: %u bits: %u sign: %u\n", VAL_VEC_WIDE(val), VAL_VEC_BITS(val), VAL_VEC_SIGN(val));
	return TRUE;
}

/***********************************************************************
**
*/	REBINT Make_Vector_Struct(REBVAL* val, REBSER* fields, REBINT cols, REBINT rows)
/*
**		fields: field list of the struct used as the element prototype
**		cols:   number of elements per row
**		rows:   number of rows (1 for a plain vector)
**
**		The data are zero filled. The struct must not hold any Rebol values -
**		the vector's data are raw bytes which the GC never marks!
**
***********************************************************************/
{
	REBSER* ser;
	REBCNT  size = FIELDS_INFO(fields)->size;

	// The element size is kept as the series width, which is 8 bits only!
	if (size == 0 || size > VECT_STRUCT_MAX_SIZE) return FALSE;
	// Raw data must never be marked as Rebol values by the GC!
	if (FIELDS_NEED_MARK(fields)) return FALSE;

	if (rows < 1) rows = 1;
	if (!(ser = Make_Vector_Series(cols, size, rows))) return FALSE;
	// Like in a struct's data series, the link holds the element's field list.
	ser->series = fields;
	SET_VECTOR(val, ser, VTSTRUCT);
	Set_Vector_Shape(val, rows);
	return TRUE;
}

static
REBCNT Get_Vector_Type_From_Symbol(REBCNT sym) {
	sym = Normalize_Vector_Type_Symbol(sym);
	return (sym < SYM_INT8X || sym > SYM_FLOAT64X)
		? UNKNOWN
		: sym - SYM_INT8X;
}

/***********************************************************************
**
*/	void Make_Vector_From_Word(REBVAL *val, REBCNT sym, REBINT size)
/*
**	Make a vector from a type name.
**
***********************************************************************/
{
	REBCNT type = Get_Vector_Type_From_Symbol(sym);
	if (type==UNKNOWN || !Make_Vector(val, type, size, 1)) {
		VAL_SERIES(val) = NULL;
	}
}

/***********************************************************************
**
*/	REBVAL *Construct_Vector(REBVAL *bp, REBVAL *value)
/*
**     Vector construction syntax. Supports only the new short variants.
**     #(type data index)
**
**     Fields:
**          type:  uint8!, uint16!, uint32!, uint64!,
**                 int8!, int16!, int32!, int64!,
*                  float32!, float64!
**    		data:  block of values or binary data
**          index: index in the created vector series
**
***********************************************************************/
{
	REBINT rows = 1;
	REBINT cols = 0;
	REBVAL *iblk = 0;
	REBLEN index = 0;

	// vector of structs: #(vector! #(struct! [x [int32!]]) 2 #{...})
	if (IS_STRUCT(bp))
		return Make_Vector_Struct_Spec(VAL_STRUCT_FIELDS(bp), bp + 1, value, FALSE);

	// Vector type:
	if (!IS_WORD(bp)) return 0;
	if (VAL_WORD_CANON(bp) == SYM_VECTOR_TYPE) {
		// allow #(vector! uint8! [1 2 3])
		bp++;
		if (IS_STRUCT(bp))
			return Make_Vector_Struct_Spec(VAL_STRUCT_FIELDS(bp), bp + 1, value, FALSE);
		if (!IS_WORD(bp)) return 0;
	}
	REBCNT vtype = Get_Vector_Type_From_Symbol(VAL_WORD_CANON(bp));
	if (vtype == UNKNOWN) {
		// a registered struct: #(vector! point2d! #{...})
		REBVAL *spec = Find_Struct_Spec(bp);
		if (spec && IS_BLOCK(spec) && VAL_SERIES(spec)->series)
			return Make_Vector_Struct_Spec(VAL_SERIES(spec)->series, bp + 1, value, FALSE);
		return 0;
	}
	//printf("vtype: wide: %u bits: %u sign: %u\n", VECT_WIDE(vtype), VECT_BITS(vtype), VECT_SIGN(vtype));

	bp++;
	// Shape:
	if (IS_PAIR(bp)) {
		cols = VAL_PAIR_X_INT(bp);
		rows = VAL_PAIR_Y_INT(bp);
		if (cols <= 0 || rows <= 0) return 0;
		bp++;
	}
	// Initial data:
	if (IS_BLOCK(bp) || IS_BINARY(bp)) {
		REBCNT len = VAL_LEN(bp);
		if (IS_BINARY(bp)) {
			len /= VECT_WIDE(vtype);
			if (len == 0 && VAL_LEN(bp) > 0)
				return 0;   // or Trap1(RE_INVALID_DATA, bp) in Make_Vector_Spec
		}
		if (len > (REBCNT)cols && cols == 0) cols = len;
		iblk = bp;
		bp++;
	}
	else if (!IS_END(bp)) return 0;
	// Index offset:
	if (IS_INTEGER(bp)) index = (Int32s(bp, 1) - 1);

	if (!Make_Vector(value, vtype, cols, rows)) return 0;
	if (iblk) Set_Vector_Row(VAL_SERIES(value), iblk, vtype);
	VAL_INDEX(value) = index;
	return value;
}

// Number of elements a block initializer describes, or -1 when its length does
// not fit the element's fields. The block may hold a block or a struct per
// element, set-words of a single element, or the values of all their fields.
static
REBINT Count_Vector_Struct_Values(REBVAL *block, REBCNT nfld)
{
	REBVAL *bv  = VAL_BLK_DATA(block);
	REBCNT  len = VAL_LEN(block);

	if (len == 0) return 0;
	if (IS_BLOCK(bv) || IS_STRUCT(bv)) return (REBINT)len;
	if (IS_SET_WORD(bv)) return 1;
	if (nfld == 0 || (len % nfld) != 0) return -1;
	return (REBINT)(len / nfld);
}

// Initializes the elements of a vector of structs from a block:
//
//     make vector! [:pt [1.0 2.0  3.0 4.0]]          ;; values of all fields
//     make vector! [:pt [[a: 1.0 b: 2.0] [a: 3.0]]]  ;; a block per element
//     make vector! [:pt reduce [s1 s2]]              ;; a struct per element
static
void Set_Vector_Struct_Values(REBVAL *vec, REBVAL *block, REBSER *fields)
{
	REBCNT  size = FIELDS_INFO(fields)->size;
	REBCNT  nfld = Struct_Fields_Count(fields);
	REBVAL *bv   = VAL_BLK_DATA(block);
	REBCNT  len  = VAL_LEN(block);
	REBCNT  tail = VAL_TAIL(vec);
	REBVAL  item; // a view of the element being initialized
	REBVAL  vals; // the values used for it
	REBVAL *it = &item;
	REBCNT  n;

	if (len == 0) return;

	// Set-words initialize just the first element, like a struct's own values.
	if (IS_SET_WORD(bv)) {
		if (tail > 0) {
			Set_Vector_Struct(it, vec, 0);
			Set_Struct_Values(it, block);
		}
		return;
	}

	for (n = 0; n < tail && len > 0; n++) {
		Set_Vector_Struct(it, vec, n);
		if (IS_STRUCT(bv)) {
			// Only a struct of the vector's own specification is accepted!
			if (VAL_STRUCT_SIZE(bv) != size
				|| !Same_Struct_Fields(fields, VAL_STRUCT_FIELDS(bv))
			)	Trap_Arg(bv);
			COPY_MEM(VAL_STRUCT_DATA_BIN(it), VAL_STRUCT_DATA_BIN(bv), size);
			bv++; len--;
		}
		else if (IS_BLOCK(bv)) {
			Set_Struct_Values(it, bv);
			bv++; len--;
		}
		else {
			// The values of all fields follow each other in the block.
			vals = *block;
			VAL_INDEX(&vals) = VAL_INDEX(block) + (n * nfld);
			Set_Struct_Values(it, &vals);
			len = (len > nfld) ? len - nfld : 0;
		}
	}
}

// Makes a vector of structs. The element prototype is already resolved, `bp`
// are the values which follow it. All of them are optional:
//
//     make vector! [:point 100]
//     make vector! [:point 3x2]             ;; a shaped vector (3 cols, 2 rows)
//     make vector! [point2d! 100]           ;; a registered struct
//     make vector! [:point [1 2  3 4]]      ;; the values of the elements
//     make vector! [:point :size :data :index]
//     #(vector! #(struct! [x [int32!] y [int32!]]) #{...} 2)
//
// Like with the other vector types, the number of elements may be used only in
// the MAKE specification - in the construction syntax it is given by the data!
static
REBVAL *Make_Vector_Struct_Spec(REBSER *fields, REBVAL *bp, REBVAL *value, REBFLG with_size)
{
	REBCNT size = FIELDS_INFO(fields)->size;
	REBINT cols = 0;
	REBINT rows = 1;
	REBLEN index = 0;
	REBVAL *data = NULL;
	REBVAL *vals = NULL;
	REBVAL *val = bp;

	if (IS_GET_WORD(val)) val = Get_Var(val);
	// Number of elements:
	if (with_size && IS_INTEGER(val)) {
		cols = Int32s(val, 0); // traps on negative
		val = ++bp;
		if (IS_GET_WORD(val)) val = Get_Var(val);
	}
	// Shape (the number of elements is given by it):
	else if (IS_PAIR(val)) {
		cols = VAL_PAIR_X_INT(val);
		rows = VAL_PAIR_Y_INT(val);
		if (cols <= 0 || rows <= 0) Trap_Range(val);
		val = ++bp;
		if (IS_GET_WORD(val)) val = Get_Var(val);
	}
	// Initial data:
	if (IS_BINARY(val)) {
		REBCNT len = size ? (VAL_LEN(val) / size) : 0;
		if (len == 0 && VAL_LEN(val) > 0) return 0;
		if (len > (REBCNT)cols && cols == 0) cols = len;
		data = val;
		val = ++bp;
		if (IS_GET_WORD(val)) val = Get_Var(val);
	}
	// Initial values:
	else if (IS_BLOCK(val)) {
		REBINT len = Count_Vector_Struct_Values(val, Struct_Fields_Count(fields));
		// The block must hold the values of whole elements!
		if (len < 0) Trap_Arg(val);
		// With a shape the number of elements is cols * rows!
		if (cols == 0) cols = len;
		else if (len > (cols * rows)) Trap_Arg(val);
		vals = val;
		val = ++bp;
		if (IS_GET_WORD(val)) val = Get_Var(val);
	}
	// Index offset:
	if (IS_INTEGER(val)) {
		index = Int32s(val, 1) - 1;
		val = ++bp;
	}
	if (NOT_END(val)) return 0;

	if (!Make_Vector_Struct(value, fields, cols, rows)) return 0;
	if (data) {
		REBCNT len = MIN(VAL_LEN(data), VAL_TAIL(value) * size);
		if (len > 0) COPY_MEM(VAL_VEC_HEAD(value), VAL_BIN_DATA(data), len);
	}
	if (vals) Set_Vector_Struct_Values(value, vals, fields);
	if (index > VAL_TAIL(value)) return 0;
	VAL_INDEX(value) = index;
	return value;
}


/***********************************************************************
**
*/	REBFLG As_Vector(REBVAL *type, REBVAL *vec)
/*
**		Coerces a vector to another element type without copying its data.
**		The element size must stay the same - it is stored as the series
**		width, which is shared by all values using the same data!
**
**		type: a struct value, a registered struct name or an element type
**		      word, like: as uint32! v
**
**		Returns FALSE when the coercion is not possible.
**
***********************************************************************/
{
	REBCNT  wide   = VAL_VEC_WIDE(vec);
	REBSER *fields = NULL;
	REBCNT  vtype  = UNKNOWN;

	if (IS_STRUCT(type)) {
		fields = VAL_STRUCT_FIELDS(type);
	}
	else if (IS_WORD(type)) {
		vtype = Get_Vector_Type_From_Symbol(VAL_WORD_CANON(type));
		if (vtype == UNKNOWN) {
			// A registered struct, like: as point2d! v
			REBVAL *spec = Find_Struct_Spec(type);
			if (!spec || !IS_BLOCK(spec) || !VAL_SERIES(spec)->series) return FALSE;
			fields = VAL_SERIES(spec)->series;
		}
	}
	else return FALSE;

	if (fields) {
		if (FIELDS_INFO(fields)->size != wide) return FALSE;
		// Raw data must never be marked as Rebol values by the GC!
		if (FIELDS_NEED_MARK(fields)) return FALSE;
		// The element specification is kept in the series, so it is shared
		// with any other value using the same data!
		VAL_SERIES(vec)->series = fields;
		vtype = VTSTRUCT;
	}
	else if (VECT_WIDE(vtype) != wide) return FALSE;

	// Only the element type changes - the shape and the position are kept.
	VAL_VEC_INFO(vec) = (VAL_VEC_INFO(vec) & ~VECT_INFO_TYPE_MASK)
	                  | (vtype & VECT_INFO_TYPE_MASK);
	return TRUE;
}


/***********************************************************************
**
*/	REBVAL *Make_Vector_Spec(REBVAL *spec, REBVAL *value)
/*
**	Make a vector from an extended block spec.
**
**     make vector! [uint8! [1 2 3]]
**     make vector! [uint8! :data]          ; data: block, binary or vector
**     make vector! [uint8! :size :data :index]
**
**     ; backwards compatibility versions:
**     make vector! [integer! 32 100]
**     make vector! [decimal! 64 100]
**     make vector! [unsigned integer! 32]
**     Fields:
**          signed:     signed, unsigned
**    		datatypes:  integer, decimal
**    		dimensions: 1 - N
**    		bitsize:    1, 8, 16, 32, 64
**    		size:       integer units
**    		init:		block of values
**
**     ; it is possible to use also data directly like:
**     make vector! [1 2 3] ; 64bit signed integers
**     make vector! [1.0 2] ; 64bit decimals
**
***********************************************************************/
{
	REBVAL *bp = VAL_BLK_DATA(spec);
	REBCNT isfloat = 0;  // 0 = int,    1 = float
	REBCNT sign = 1;     // 1 = signed, 0 = unsigned
	REBINT rows = 1;  // -> passed as Make_Vector's `dims` param (this is what persists in ser->size)
	REBINT cols = 0;  // -> passed as Make_Vector's `size` param (only used transiently to compute total length)
	REBINT bits = 64;
	//REBCNT size = 0;
	REBLEN index = 0;
	REBVAL *iblk = 0;
	REBVAL *val;
	REBCNT vtype = UNKNOWN;

	// Vector of structs, like: make vector! [:point 100] or [point2d! 100]
	val = bp;
	if (IS_GET_WORD(val)) val = Get_Var(val);
	if (IS_STRUCT(val))
		return Make_Vector_Struct_Spec(VAL_STRUCT_FIELDS(val), bp + 1, value, TRUE);
	if (IS_WORD(val) && Get_Vector_Type_From_Symbol(VAL_WORD_CANON(val)) == UNKNOWN) {
		REBVAL *spec = Find_Struct_Spec(val);
		if (spec && IS_BLOCK(spec) && VAL_SERIES(spec)->series)
			return Make_Vector_Struct_Spec(VAL_SERIES(spec)->series, bp + 1, value, TRUE);
	}

	if (IS_WORD(bp)) {
		// Using the prefered type like: make vector! [uint8! ...]
		vtype = Get_Vector_Type_From_Symbol(VAL_WORD_CANON(bp));
		if (vtype != UNKNOWN) {
			bp++;
			bits = VECT_BITS(vtype);
			goto size_spec;
		}
		// Old specification like: make vector! [unsigned integer! 8 ...]
		switch (VAL_WORD_CANON(bp)) {
		case SYM_UNSIGNED: sign = 0; bp++; break;
		case SYM_SIGNED:   sign = 1; bp++; break;
		}
	}
	else if (IS_INTEGER(bp) || IS_DECIMAL(bp)) {
		// make vector! [1 2 3]
		// make vector! [1.0 2.0 3.0]
		// using signed and 64 bits as a default
		isfloat = IS_INTEGER(bp) ? 0 : 1;
		cols = AS_INT(VAL_LEN(spec));
		iblk = spec;
		goto data_spec;
	}
	else if (IS_END(bp)) {
		// make vector! [] ;; same like: make vector! 0
		isfloat = 0;  // integer!
		bits = 32; // 32bit
		goto data_spec;
	}

	// INTEGER! or DECIMAL!
	if (IS_WORD(bp)) {
		if (VAL_WORD_CANON(bp) == (REB_INTEGER+1)) // integer! symbol
			isfloat = 0;
		else if (VAL_WORD_CANON(bp) == (REB_DECIMAL+1)) { // decimal! symbol
			isfloat = 1;
			if (!sign) return 0;
		}
		else return 0;
		bp++;
	}

	// BITS
	if (IS_INTEGER(bp)) {
		bits = Int32(bp);
		if (
			(bits == 32 || bits == 64)
			||
			(isfloat == 0 && (bits == 8 || bits == 16))
		) bp++;
		else return 0;
	} else return 0;
	vtype = VECT_MAKE_TYPE(bits==64?3:bits>>4, sign, isfloat);

size_spec:
	// For size, data and index one can use get-words
	// eg: make vector! [uint8! :size :data :index]
	// All these values are optional!
	val = bp;
	if (IS_GET_WORD(val))
		val = Get_Var(val);
	// SIZE
	if (IS_INTEGER(val)) {
		cols = Int32s(val, 0); // traps on negative
		val = ++bp;
	}
	else if (IS_PAIR(val)) {
		cols = VAL_PAIR_X_INT(val); //== cols
		rows = VAL_PAIR_Y_INT(val); //== rows
		if (cols <= 0 || rows <= 0) Trap_Range(val);
		val = ++bp;
	}
	if (IS_GET_WORD(val))
		val = Get_Var(val);
	// Initial data:
	if (IS_BLOCK(val) || IS_BINARY(val) || IS_VECTOR(val)) {
		REBCNT len = VAL_LEN(val);
		// a vector of structs holds no numbers
		if (IS_VECTOR(val) && VAL_VEC_IS_STRUCT(val)) return 0;
		if (IS_BINARY(val)) {
			len /= VECT_WIDE(vtype);
			if (len == 0 && VAL_LEN(bp) > 0)
				return 0;   // or Trap1(RE_INVALID_DATA, bp) in Make_Vector_Spec
		}
		if (len > (REBCNT)cols && cols == 0) cols = len;
		iblk = val;
		val = ++bp;
		if (IS_GET_WORD(val))
			val = Get_Var(val);
	}

	// Index offset:
	if (IS_INTEGER(val) || IS_DECIMAL(val)) {
		index = Int32s(val, 1) - 1;
		val = ++bp;
		if (IS_GET_WORD(val)) val = Get_Var(val);
	}

	if (NOT_END(val)) return 0;
data_spec:
	if (vtype == UNKNOWN) vtype = VECT_MAKE_TYPE(bits == 64 ? 3 : bits >> 4, sign, isfloat);
	if (!Make_Vector(value, vtype, cols, rows)) return 0;
	if (iblk) Set_Vector_Row(VAL_SERIES(value), iblk, vtype);
	VAL_INDEX(value) = index;

	return value;
}


/***********************************************************************
**
*/	REBFLG MT_Vector(REBVAL *out, REBVAL *data, REBCNT type)
/*
**	NOTE: data are on stack, it is not a BLOCK value,
**        so it is not possible to use macros like VAL_TAIL
**
***********************************************************************/
{
	if (Construct_Vector(data, out)) return TRUE;
	return FALSE;
}


// Compares the raw data of two vectors with struct elements.
// Both must hold elements of the very same specification!
static
REBINT Compare_Vector_Struct(REBVAL *a, REBVAL *b)
{
	REBCNT la  = VAL_LEN(a);
	REBCNT lb  = VAL_LEN(b);
	REBCNT len = MIN(la, lb) * VAL_VEC_WIDE(a);
	REBINT num = len ? memcmp(VAL_VEC_DATA(a), VAL_VEC_DATA(b), len) : 0;

	if (num != 0) return (num > 0) ? 1 : -1;
	if (la == lb) return 0;
	return (la > lb) ? 1 : -1;
}


/***********************************************************************
**
*/	REBINT CT_Vector(REBVAL *a, REBVAL *b, REBINT mode)
/*
**		mode 3   : same?        -- identical series + index
**		mode 1,2 : strict equal -- element type must match too
**		mode 0   : equal        -- numeric comparison, type-transparent
**		mode <0  : ordering
**
***********************************************************************/
{
	REBINT num;

	if (mode == 3)
		return VAL_SERIES(a) == VAL_SERIES(b) && VAL_INDEX(a) == VAL_INDEX(b);

	// Struct elements are not numbers - such vectors are compared as raw data
	// and only when both hold elements of the very same specification.
	if (VAL_VEC_IS_STRUCT(a) || VAL_VEC_IS_STRUCT(b)) {
		if (!VAL_VEC_IS_STRUCT(a) || !VAL_VEC_IS_STRUCT(b)) return 0;
		if (VAL_VEC_STRUCT(a) != VAL_VEC_STRUCT(b)) return 0;
		num = Compare_Vector_Struct(a, b);
		if (mode >=  0) return (num == 0);
		if (mode == -1) return (num >= 0);
		return (num > 0);
	}

	// Strict equality additionally requires the same element type.
	// Loose equality deliberately ignores it, so #(i32! [1]) = #(f32! [1.0])
	// holds, mirroring `1 = 1.0` for plain numbers.
	if (mode >= 1 && VAL_VEC_TYPE(a) != VAL_VEC_TYPE(b))
		return 0;

	num = Compare_Vector(a, b);
	if (mode >=  0) return (num == 0);
	if (mode == -1) return (num >= 0);
	return (num > 0);
}


// Path access to a vector with struct elements. The picked element is a struct
// value sharing the vector's data series, so it may be modified in place:
//
//     v/2/x: 42
//     s: pick v 2   s/x: 42
static
REBINT Path_Vector_Struct(REBPVS *pvs)
{
	REBVAL *sel  = pvs->select;
	REBVAL *val  = pvs->value;
	REBSER *vect = VAL_SERIES(val);
	REBSER *fields = VAL_VEC_STRUCT(val);
	REBCNT  size = SERIES_WIDE(vect);
	REBVAL *set;
	REBINT  n;

	// The value is stored only in the last step of the path, so that `v/2/x: 1`
	// modifies the field and not the whole element! (There is no path at all
	// when the action is used directly, like in `poke v 2 s`)
	set = (pvs->path == 0 || IS_END(pvs->path + 1)) ? pvs->setval : NULL;

	// Any set-path modifies the vector's data, no matter how deep it goes,
	// so `v/2/x: 1` must be refused as well as `poke v 2 s`!
	if (pvs->setval) TRAP_PROTECT(vect);

	if (IS_PAIR(sel)) {
		// Row and column of a shaped vector, like: v/2x1
		REBCNT rows = Vector_Rows(val);
		REBCNT cols = VAL_LEN(val) / rows;
		REBINT col  = VAL_PAIR_X_INT(sel);
		REBINT row  = VAL_PAIR_Y_INT(sel);

		if (col < 1 || row < 1 || (REBCNT)col > cols || (REBCNT)row > rows)
			return set ? PE_BAD_RANGE : PE_NONE;

		n = (row - 1) * cols + col + VAL_INDEX(val);
	}
	else {
		if (!IS_INTEGER(sel) && !IS_DECIMAL(sel)) return PE_BAD_SELECT;

		n = Int32(sel);
		// allow PICK with zero index but not for POKE
		if (n == 0) return set ? PE_BAD_RANGE : PE_NONE;
		// Negative selector is relative to the vector's current position.
		if (n < 0) n++;
		n += VAL_INDEX(val);
	}
	if (n <= 0 || (REBCNT)n > vect->tail) return set ? PE_BAD_RANGE : PE_NONE;

	if (set) {
		// Only a struct of the same specification may be stored!
		if (!IS_STRUCT(set)
			|| VAL_STRUCT_SIZE(set) != size
			|| !Same_Struct_Fields(fields, VAL_STRUCT_FIELDS(set))
		) return PE_BAD_SET;
		COPY_MEM(BIN_SKIP(vect, (n - 1) * size), VAL_STRUCT_DATA_BIN(set), size);
		return PE_OK;
	}

	// The element is just a view into the vector's data!
	pvs->value = pvs->store;
	Set_Vector_Struct(pvs->value, val, n - 1);
	return PE_OK;
}


/***********************************************************************
**
*/	REBINT PD_Vector(REBPVS *pvs)
/*
***********************************************************************/
{
	REBVAL *sel = pvs->select;
	REBVAL *val = pvs->value;
	REBVAL *set = pvs->setval;
	REBVAL *vec = val;
	REBSER *vect = VAL_SERIES(val);
	REBINT vtype = VAL_VEC_TYPE(val);
	REBINT n;	
	REBYTE *vp = vect->data;

	// Elements of a vector of structs are struct views into its data! A word
	// selector (like /SHAPE) is resolved by the common code below.
	if (VECT_IS_STRUCT(vtype) && !IS_WORD(sel)) return Path_Vector_Struct(pvs);

	if (IS_INTEGER(sel) || IS_DECIMAL(sel)) {
		n = Int32(sel);
		// allow PICK with zero index but not for POKE
		if (n == 0) return (pvs->setval) ? PE_BAD_RANGE : PE_NONE;
		// Negative selector is relative to the vector's current position (VAL_INDEX),
		// not the tail: e.g. pick (skip v 2) -1 addresses the element right before
		// the current one. The ++ here aligns it with the "index = n + VAL_INDEX - 1"
		// formula used below for positive selectors, so both branches share one path.
		if (n < 0) n++;
	} else if (IS_WORD(sel)) {
		if (set == 0) {
			val = pvs->value = pvs->store;
			if(!Query_Vector_Field(vec, VAL_WORD_CANON(sel), val, NULL)) return PE_BAD_SELECT;
			return PE_OK;
		}
		else if (VAL_WORD_CANON(sel) == SYM_SHAPE && IS_PAIR(set)) {
			REBINT ncols = VAL_PAIR_X_INT(set);
			REBINT nrows = VAL_PAIR_Y_INT(set);
			// A partial view has no shape of its own -- Vector_Rows always
			// reports 1 for it, so a stored row count there would be ignored.
			if (VAL_INDEX(vec) != 0 || VAL_LEN(vec) != VAL_TAIL(vec))
				return PE_BAD_ARGUMENT;
			if (ncols <= 0 || nrows <= 0) return PE_BAD_ARGUMENT;
			if ((REBU64)ncols * (REBU64)nrows != (REBU64)VAL_TAIL(vec)) return PE_BAD_ARGUMENT;
			TRAP_PROTECT(vect);
			Set_Vector_Shape(vec, nrows);
			return PE_OK;
		}
		else
			return PE_BAD_SET;
	}
	else if (IS_PAIR(sel)) {
		REBCNT rows = Vector_Rows(vec);
		REBCNT cols = VAL_LEN(vec) / rows;
		REBINT col = VAL_PAIR_X_INT(sel);
		REBINT row = VAL_PAIR_Y_INT(sel);

		if (col < 1 || row < 1 || (REBCNT)col > cols || (REBCNT)row > rows)
			return (pvs->setval) ? PE_BAD_RANGE : PE_NONE;

		n = (row - 1) * cols + (col - 1) + VAL_INDEX(val);
		if (pvs->setval == 0) {
			get_vect(vtype, vp, n, pvs->store);
			SET_TYPE(pvs->store, (vtype >= VTSF08) ? REB_DECIMAL : REB_INTEGER);
			return PE_USE;
		}
		Set_Vector_Value(vtype, vp, n, set);
		return PE_OK;
	}
	else  return PE_BAD_SELECT;

	n += VAL_INDEX(val);

	if (pvs->setval == 0) {

		// Check range: n <= 0 means the (possibly negative) selector landed
		// at or before the head of the series -- nothing to pick there.
		if (n <= 0 || (REBCNT)n > vect->tail) return PE_NONE;

		// Get element value:
		get_vect(vtype, vp, n - 1, pvs->store);
		SET_TYPE(pvs->store, (vtype >= VTSF08) ? REB_DECIMAL : REB_INTEGER);
		return PE_USE;
	}

	//--- Set Value...
	TRAP_PROTECT(vect);

	// Same range rule as PICK above, but out-of-range is an error for POKE.
	if (n <= 0 || (REBCNT)n > vect->tail) return PE_BAD_RANGE;
	Set_Vector_Value(vtype, vp, n-1, set);
	return PE_OK;
}


static void reverse_vector(REBVAL *value, REBCNT len)
{
	REBCNT n, m;
	REBYTE *data = VAL_VEC_DATA(value);

	if (len < 2) return;

#define REV_LOOP(type) { \
		type *p = (type*)data; \
		for (n = 0, m = len - 1; n < m; n++, m--) { \
			type t = p[n]; p[n] = p[m]; p[m] = t; \
		} \
	}

	switch (VAL_VEC_WIDE(value)) {
	case 1: REV_LOOP(u8);  break;
	case 2: REV_LOOP(u16); break;
	case 4: REV_LOOP(u32); break;
	case 8: REV_LOOP(u64); break;
	}

#undef REV_LOOP
}


/***********************************************************************
**
*/	REBTYPE(Vector)
/*
***********************************************************************/
{
	REBVAL *value = D_ARG(1);
	REBVAL *arg = D_ARG(2);
	REBINT  type;          // Do_Series_Action result (may be negative)
	REBCNT  size, vtype;   // element type
	REBLEN  index;
	REBSER *vect;
	REBSER *ser;
	REBSER *blk;
	REBINT	len;

	type = Do_Series_Action(action, value, arg);
	if (type >= 0) return type;

	vect = VAL_SERIES(value); // not valid for MAKE or TO

	// Check must be in this order (to avoid checking a non-series value);
	if (action >= A_TAKE && action <= A_SORT && IS_PROTECT_SERIES(vect))
		Trap0(RE_PROTECTED);

	// A vector of structs holds no numbers, so only the generic series actions
	// resolved by Do_Series_Action above and the element access are supported
	// for it so far!
	if (!IS_DATATYPE(value) && VAL_VEC_IS_STRUCT(value)) {
		switch (action) {
		case A_PICK:
		case A_POKE:
		case A_COPY:
		case A_CLEAR:
		case A_APPEND:
		case A_INSERT:
		case A_CHANGE:
		case A_TAKE:
		case A_FIND:
		case A_SELECT:
		case A_QUERY:
			break;
		default:
			Trap_Action(VAL_TYPE(value), action);
		}
	}

	switch (action) {

	case A_PICK:
		Pick_Path(value, arg, 0);
		return R_TOS;

	case A_POKE:
		Pick_Path(value, arg, D_ARG(3));
		return R_ARG3;

#ifndef EXCLUDE_VECTOR_MATH
	case A_ADD:
	case A_SUBTRACT:
	case A_MULTIPLY:
	case A_DIVIDE:
	case A_OR:
	case A_AND:
	case A_XOR:
	case A_REMAINDER:
		if (IS_VECTOR(value) && IS_VECTOR(arg))
			Math_Op_Vector_Vector(D_RET, value, arg, action);
		else 
			Math_Op_Vector(D_RET, value, arg, action);
		return R_RET;
#endif

	case A_MAKE:
		// We only allow MAKE VECTOR! ...
		if (!IS_DATATYPE(value)) goto bad_make;

		// CASE: make vector! 100
		if (IS_INTEGER(arg) || IS_DECIMAL(arg)) {
			size = Int32s(arg, 0);
			Make_Vector(value, VTSI32, size, 1);
			break;
		}
		// fall thru

	case A_TO:
		// CASE: to vector! img ;== a shaped vector of the image's pixels
		if (IS_IMAGE(arg)) {
			REBSER *img  = VAL_SERIES(arg);
			REBCNT  cols = IMG_WIDE(img);
			REBCNT  rows = IMG_HIGH(img);
			REBYTE *src, *dst;
			REBCNT  n;

			if (!Make_Vector(value, VTUI32, cols, rows)) Trap0(RE_NO_MEMORY);
			// The internal pixel order depends on the host system, so the
			// pixels are normalized - the vector always holds the components
			// in the RGBA order, like the RGBA binary conversion does.
			src = QUAD_HEAD(img);
			dst = VAL_VEC_HEAD(value);
			for (n = VAL_TAIL(value); n > 0; n--, src += 4, dst += 4) {
				*(REBCNT*)dst = TO_RGBA_COLOR(src[C_R], src[C_G], src[C_B], src[C_A]);
			}
			break;
		}
		// CASE: make vector! #{01FF} ;== #(uint8! [1 255]) 
		if (IS_BINARY(arg)) {
			len = VAL_LEN(arg);
			Make_Vector(value, VTUI08, len, 1);
			if (len > 0 && VAL_TAIL(value) == len) {
				COPY_MEM(VAL_VEC_HEAD(value), VAL_BIN_DATA(arg), len);
			}
			break;
		}
		// CASE: make vector! [...]
		if (IS_BLOCK(arg) && Make_Vector_Spec(arg, value)) break;
		goto bad_make;

	case A_COPY:
	{
		REBCNT vtype = VAL_VEC_TYPE(value);
		REBCNT rows;
		// The element specification of a vector of structs (NULL otherwise):
		REBSER *fields = VECT_IS_STRUCT(vtype) ? VAL_VEC_STRUCT(value) : NULL;

		len = Partial(value, 0, D_ARG(ARG_COPY_RANGE), 0); // can modify value index

		if (len <= 0) {
			// Copy_Binary_Part is not safe with a zero length.
			if (fields) {
				if (!Make_Vector_Struct(value, fields, 0, 1)) Trap0(RE_NO_MEMORY);
			}
			else if (!Make_Vector(value, vtype, 0, 1)) Trap0(RE_NO_MEMORY);
			break;
		}

		// Shape survives only when the copy covers the whole series. Read it
		// after Partial (which can move the index) and before SET_VECTOR
		// (which overwrites the value's packed type/rows field).
		rows = Vector_Rows_For(value, len);

		// Copy_Binary_Part keeps the series width, which is the element size!
		ser = Copy_Binary_Part(vect, VAL_INDEX(value), len);
		BARE_SERIES(ser); // the GC must not scan the data - see Make_Vector_Series
		SET_VECTOR(value, ser, vtype);
		// Like in Make_Vector_Struct, the link holds the element's field list.
		if (fields) ser->series = fields;
		Set_Vector_Shape(value, rows);
	}	break;

	case A_REVERSE:
		len = Partial(value, 0, D_ARG(3), 0);
		if (len > 0) reverse_vector(value, len);
		break;

	case A_SORT:
	{
		REBVAL *compv = D_ARG(6);
		REBINT  skip  = 1;

		len = Partial(value, 0, D_ARG(8), 0);

		// Validation mirrors Sort_Block, including its ordering: a series of
		// 0 or 1 elements short-circuits before any argument is checked.
		if (len > 1) {
			if (D_REF(3)) {                       // /skip
				skip = Int32(D_ARG(4));
				if (skip <= 0 || len % skip != 0 || skip > len)
					Trap_Range(D_ARG(4));
			}
			if (D_REF(5)) {                       // /compare
				if (ANY_FUNC(compv))
					Trap0(RE_FEATURE_NA);         // function comparators not supported yet
				if (IS_INTEGER(compv)) {
					if (D_REF(9)) Trap0(RE_BAD_REFINES);   // /all + offset is contradictory
					if (!D_REF(3) || VAL_INT64(compv) < 1 || VAL_INT64(compv) > skip)
						Trap1(RE_INVALID_ARG, compv);
				}
				else if (IS_BLOCK(compv)) {
					REBVAL *tmp = VAL_BLK_DATA(compv);
					while (NOT_END(tmp)) {
						if (!IS_INTEGER(tmp) || VAL_INT64(tmp) < 1 || VAL_INT64(tmp) > skip)
							Trap1(RE_INVALID_ARG, tmp);
						tmp++;
					}
				}
				else Trap1(RE_INVALID_ARG, compv);
			}
		}
		Sort_Vector(value, len, skip, compv, D_REF(9), D_REF(10));
	}	break;
			
	case A_RANDOM:
		if (D_REF(2) || D_REF(4)) Trap0(RE_BAD_REFINES); // /seed /only
		Shuffle_Vector(value, D_REF(3));
		return R_ARG1;

	case A_REFLECT:
		if (SYM_SPEC == VAL_WORD_CANON(D_ARG(2))) {
			blk = Make_Block(2);
			Query_Vector_Field(value, SYM_ELEMENT_TYPE, Append_Value(blk), NULL);
			// A shaped vector emits its pair! shape in the size slot, so the
			// spec still round-trips through MAKE; otherwise the plain length.
			Query_Vector_Field(value,
				(VAL_VEC_ROWS(value) > 1) ? SYM_SHAPE : SYM_LENGTH,
				Append_Value(blk), NULL);
			Set_Series(REB_BLOCK, value, blk);
			break;
		}
		Query_Fields(value, D_ARG(2), Get_System(SYS_STANDARD, STD_VECTOR_INFO), Query_Vector_Word, NULL, D_RET);
		return R_RET;

	case A_QUERY: {
		REBVAL *field = D_ARG(ARG_QUERY_FIELD);
		REBVQV  results;
		REBVQV *ctx = NULL;
		// When more than one field is requested, compute the statistics once
		// and share them. Struct vectors have no statistics.
		if (!(IS_WORD(field) || IS_NONE(field)) && !VECT_IS_STRUCT(VAL_VEC_TYPE(value))) {
			Query_Vector_Statictics(value, &results);
			ctx = &results;
		}
		Query_Fields(value, field, Get_System(SYS_STANDARD, STD_VECTOR_INFO), Query_Vector_Word, ctx, D_RET);
		return R_RET;
	}
	
	case A_FIND:
	case A_SELECT:
	{
		REBCNT args = Find_Refines(ds, ALL_FIND_REFS);
		REBCNT found;
		REBINT skip = 1;

		index = VAL_INDEX(value);
		len = VAL_TAIL(value);
		if (args & AM_FIND_PART) len = index + Partial(value, 0, D_ARG(ARG_FIND_RANGE), 0);
		if (args & AM_FIND_SKIP) {
			skip = Int32(D_ARG(ARG_FIND_SIZE));
			if (skip == 0) return R_NONE;
		}

		found = Find_Vector(value, arg, index, (REBCNT)len, args, skip);
		if (found == NOT_FOUND) return R_NONE;

		if (action == A_FIND) {
			if (args & AM_FIND_TAIL) found++;
			VAL_INDEX(value) = found;
			break;
		}
		// SELECT returns the element which follows the found one
		if (++found >= VAL_TAIL(value)) return R_NONE;
		Get_Vector_Value(D_RET, value, found);
		return R_RET;
	}

	//-- Modification:
	case A_APPEND:
	case A_INSERT:
		if (IS_FIXED_SIZE_VALUE(value)) Trap0(RE_FIXED_SIZED_SERIES);
		// fall thru
	case A_CHANGE:
		// Length of target (may modify index): (arg can be anything)
		len = Partial1((action == A_CHANGE) ? value : arg, DS_ARG(AN_LENGTH));
		index = VAL_INDEX(value);
		REBFLG args = 0;
		if (DS_REF(AN_PART)) SET_FLAG(args, AN_PART);
		index = Modify_Vector(action, value, index, arg, args, len, DS_REF(AN_DUP) ? Int32(DS_ARG(AN_COUNT)) : 1);
		VAL_INDEX(value) = index;
		break;

	case A_TAKE:
	{
		if (IS_FIXED_SIZE_VALUE(value)) Trap0(RE_FIXED_SIZED_SERIES);
		vtype = VAL_VEC_TYPE(value);
		REBOOL do_part = D_REF(ARG_TAKE_PART);
		REBCNT tail = SERIES_TAIL(vect);
		REBCNT start;

		// Partial1 can move the value's index (negative /part walks backwards),
		// so read the index only after it has run
		len = do_part ? Partial1(value, D_ARG(ARG_TAKE_RANGE)) : 1;
		if (len < 0) len = 0;
		index = VAL_INDEX(value);
		if (index > tail) index = tail;


		if (D_REF(ARG_TAKE_LAST)) {
			if ((REBCNT)len > tail) len = tail;
			start = tail - len;
		}
		else {
			if (index + (REBCNT)len > tail) len = tail - index;
			start = index;
		}

		if (len == 0) {
			if (do_part) {
				if (VECT_IS_STRUCT(vtype)) {
					if (!Make_Vector_Struct(D_RET, VAL_VEC_STRUCT(value), 0, 1))
						Trap0(RE_NO_MEMORY);
				}
				else if (!Make_Vector(D_RET, vtype, 0, 1))
					Trap0(RE_NO_MEMORY);
			}
			else SET_NONE(D_RET);
			return R_RET;
		}
		if (do_part) {
			// Copy_Binary_Part keeps the series width, which is the element size!
			REBSER *fields = VECT_IS_STRUCT(vtype) ? VAL_VEC_STRUCT(value) : NULL;
			ser = Copy_Binary_Part(vect, start, len);
			BARE_SERIES(ser); // the GC must not scan the data - see Make_Vector_Series
			SET_VECTOR(D_RET, ser, vtype);
			// Like in Make_Vector_Struct, the link holds the element's field list.
			if (fields) ser->series = fields;
			VAL_VEC_SET_ROWS(D_RET, 1);
		}
		else if (VECT_IS_STRUCT(vtype)) {
			// The element is removed below, so it must be copied out of the
			// vector's data - a view would be left pointing to other data!
			REBVAL view;
			Set_Vector_Struct(&view, value, start);
			Copy_Struct_Value(&view, D_RET);
		}
		else {
			get_vect(vtype, vect->data, start, D_RET);
			SET_TYPE(D_RET, (vtype >= VTSF08) ? REB_DECIMAL : REB_INTEGER);
		}
		Remove_Series(vect, start, len);
		if (VAL_INDEX(value) > SERIES_TAIL(vect)) VAL_INDEX(value) = SERIES_TAIL(vect);
		return R_RET;
	}

	case A_CLEAR:
	{
		if (IS_FIXED_SIZE_VALUE(value)) Trap0(RE_FIXED_SIZED_SERIES);
		index = VAL_INDEX(value);
		if (index < VAL_TAIL(value)) {
			// VAL_VEC_DATA scales the index by the value's element width;
			// the byte count has to be scaled the same way.
			CLEAR(VAL_VEC_DATA(value), (VAL_TAIL(value) - index) * VAL_VEC_WIDE(value));
			VAL_TAIL(value) = index;
		}
	}
		break;

	default:
		Trap_Action(VAL_TYPE(value), action);
	}

	*D_RET = *value;
	return R_RET;

bad_make:
	Trap_Make(REB_VECTOR, arg);
}


// Is the element at the given index equal to the target? A struct is compared
// as raw data (`pat`), a number with the decoded element.
static
REBFLG Match_Vector_Element(REBCNT vtype, REBYTE *data, REBCNT size, REBCNT index, REBYTE *pat, REBVAL *target)
{
	REBVAL tmp;

	if (pat) return (0 == memcmp(data + (index * size), pat, size));

	get_vect(vtype, data, index, &tmp);
	SET_TYPE(&tmp, (vtype >= VTSF08) ? REB_DECIMAL : REB_INTEGER);
	return (0 == Cmp_Value(&tmp, target, FALSE));
}

/***********************************************************************
**
*/	REBCNT Find_Vector(REBVAL *vec, REBVAL *target, REBCNT index, REBCNT tail, REBCNT flags, REBINT skip)
/*
**		Searches a vector for an element equal to the target and returns
**		its index, or NOT_FOUND. A struct element is compared as raw data
**		and so only a struct of the vector's own specification can match,
**		while a number is compared with the decoded element, so that an
**		integer may be found in a vector of decimals and the other way.
**		A target which cannot match at all is not an error - it is simply
**		not found.
**
**		/LAST searches the range from its end, while /REVERSE searches
**		backwards from the current position, towards the head.
**
***********************************************************************/
{
	REBCNT  vtype = VAL_VEC_TYPE(vec);
	REBCNT  size  = VAL_VEC_WIDE(vec);
	REBYTE *data  = VAL_VEC_HEAD(vec);
	REBYTE *pat   = NULL;
	REBINT  n, lo;

	if (tail > VAL_TAIL(vec)) tail = VAL_TAIL(vec);
	if (index > VAL_TAIL(vec)) return NOT_FOUND;
	if (skip <= 0) skip = 1;

	if (VECT_IS_STRUCT(vtype)) {
		// Only a struct of the vector's own specification can be found!
		if (!IS_STRUCT(target)
			|| VAL_STRUCT_SIZE(target) != size
			|| !Same_Struct_Fields(VAL_VEC_STRUCT(vec), VAL_STRUCT_FIELDS(target))
		)	return NOT_FOUND;
		pat = VAL_STRUCT_DATA_BIN(target);
	}
	else if (!IS_INTEGER(target) && !IS_DECIMAL(target) && !IS_PERCENT(target))
		return NOT_FOUND;

	// The search is anchored at the current position:
	if (flags & AM_FIND_MATCH) {
		if (index >= tail) return NOT_FOUND;
		return Match_Vector_Element(vtype, data, size, index, pat, target)
			? index : NOT_FOUND;
	}

	if (flags & (AM_FIND_LAST | AM_FIND_REVERSE)) {
		if (flags & AM_FIND_REVERSE) {
			// backwards from the current position, towards the head
			lo = 0;
			n  = (REBINT)index - 1;
		}
		else {
			// the same range as a plain FIND, but the last match is returned
			lo = (REBINT)index;
			n  = (REBINT)tail - 1;
		}
		if (n >= (REBINT)VAL_TAIL(vec)) n = (REBINT)VAL_TAIL(vec) - 1;
		for (; n >= lo; n -= skip) {
			if (Match_Vector_Element(vtype, data, size, (REBCNT)n, pat, target))
				return (REBCNT)n;
		}
		return NOT_FOUND;
	}

	for (n = (REBINT)index; n < (REBINT)tail; n += skip) {
		if (Match_Vector_Element(vtype, data, size, (REBCNT)n, pat, target))
			return (REBCNT)n;
	}
	return NOT_FOUND;
}

// Copies the data of a struct into the buffer at the given element index.
// Only a struct of the vector's own element specification is accepted!
static
void Set_Vector_Struct_Value(REBVAL *vec, REBSER *buf, REBCNT index, REBVAL *val)
{
	REBCNT size = VAL_VEC_WIDE(vec);

	if (!IS_STRUCT(val)
		|| VAL_STRUCT_SIZE(val) != size
		|| !Same_Struct_Fields(VAL_VEC_STRUCT(vec), VAL_STRUCT_FIELDS(val))
	)	Trap_Arg(val);

	COPY_MEM(BIN_SKIP(buf, index * size), VAL_STRUCT_DATA_BIN(val), size);
}

/***********************************************************************
**
*/	REBCNT Modify_Vector(REBCNT action, REBVAL *vec, REBCNT index, REBVAL *src_val, REBCNT flags, REBINT dst_len, REBINT dups)
/*
**		action: INSERT, APPEND, CHANGE
**
**		vect:	    target
**		index:      position (in values)
**		src_val:	source
**		flags:		AN_PART
**		dst_len:	length to remove (in bytes)
**		dups:		dup count
**
**		return: new dst_idx
**
***********************************************************************/
{
	REBSER *src_ser = 0;
	REBCNT src_idx = 0;
	REBCNT src_len = 0;
	REBSER *vect = VAL_SERIES(vec);
	REBCNT vtype = VAL_VEC_TYPE(vec);
	REBCNT tail = SERIES_TAIL(vect);
	REBCNT bpv  = VAL_VEC_WIDE(vec); // bytes per value
	REBINT size;  // total to insert/append/change (includes dups)
	REBVAL *val = NULL;

	if (dups < 0) return (action == A_APPEND) ? 0 : index;
	if (action == A_APPEND || index > tail) index = tail;

	// Use SCAN buffer as a temporary buffer.
	src_ser = BUF_SCAN;
	if (IS_VECTOR(src_val)) {
		REBLEN index = MIN(VAL_TAIL(src_val), VAL_INDEX(src_val));
		REBLEN part = VAL_TAIL(src_val) - index;
		// Structs have no numeric representation, so they may be copied only
		// between vectors with the very same element specification!
		if ((VECT_IS_STRUCT(vtype) || VAL_VEC_IS_STRUCT(src_val))
			&& (vtype != VAL_VEC_TYPE(src_val)
				|| VAL_VEC_STRUCT(vec) != VAL_VEC_STRUCT(src_val))
		)	Trap_Arg(src_val);
		if (action != A_CHANGE && GET_FLAG(flags, AN_PART) && dst_len < AS_INT(part))
			part = dst_len;
		if (vtype == VAL_VEC_TYPE(src_val)) {
			// same vector types -- copy straight from the source series.
			// src_idx is a BYTE offset here (BIN_SKIP below), so scale it.
			src_ser = VAL_SERIES(src_val);
			src_idx = index * bpv;
			src_len = part;
		}
		else {
			// Make sure that the temp buffer is large enough.
			RESIZE_SERIES(src_ser, part * bpv);
			// Encode values from the source vector to the temp buffer.
			for (REBVAL tmp; src_len < part; index++) {
				Get_Vector_Value(&tmp, src_val, index);
				Set_Vector_Value(vtype, src_ser->data, src_len++, &tmp);
			}
		}
	}
	else if (IS_BINARY(src_val)) {
		src_ser = VAL_SERIES(src_val);
		src_idx = VAL_INDEX(src_val);
		src_len = (VAL_TAIL(src_val) - src_idx);
		if (action != A_CHANGE && GET_FLAG(flags, AN_PART) && dst_len < AS_INT(src_len))
			src_len = dst_len;
		src_len /= bpv;
		if (src_len == 0) Trap1(RE_INVALID_DATA, src_val);
	}
	else if (IS_BLOCK(src_val)) {
		REBLEN index = MIN(VAL_TAIL(src_val), VAL_INDEX(src_val));
		REBLEN part = VAL_TAIL(src_val) - index;
		// For INSERT or APPEND with /PART use the dst_len not src_len:
		if (action != A_CHANGE && GET_FLAG(flags, AN_PART))
			part = dst_len;
		// Make sure that the temp buffer is large enough.
		RESIZE_SERIES(src_ser, part * bpv);
		// Encode values from the block vector to the temp buffer.
		for (val = VAL_BLK_DATA(src_val); src_len < part; val++) {
			if (VECT_IS_STRUCT(vtype))
				Set_Vector_Struct_Value(vec, src_ser, src_len++, val);
			else
				Set_Vector_Value(vtype, src_ser->data, src_len++, val);
		}
	}
	else if (VECT_IS_STRUCT(vtype)) {
		// Encode single struct into the temp buffer.
		RESIZE_SERIES(src_ser, bpv);
		Set_Vector_Struct_Value(vec, src_ser, src_len++, src_val);
	}
	else {
		// Encode single value into the temp buffer.
		Set_Vector_Value(vtype, src_ser->data, src_len++, src_val);
	}

	// Total to insert:
	size = dups * src_len;

	if (action != A_CHANGE) {
		// Always expand vect for INSERT and APPEND actions:
		if (IS_FIXED_SIZE(vect)) Trap0(RE_FIXED_SIZED_SERIES);
		Expand_Series(vect, index, size);
	}
	else {
		// CHANGE action...
		if (size > dst_len) {
			if (IS_FIXED_SIZE(vect)) Trap0(RE_FIXED_SIZED_SERIES);
			Expand_Series(vect, index, size - dst_len);
		}
		else if (size < dst_len &&GET_FLAG(flags, AN_PART)) {
			if (IS_FIXED_SIZE(vect)) Trap0(RE_FIXED_SIZED_SERIES);
			Remove_Series(vect, index, dst_len - size);
		}
	}

	// For dup count:
	for (; dups > 0; dups--) {
		// Don't use Insert_String as we may be inserting to a binary!
		// Destination is already expanded above.
		COPY_MEM(BIN_SKIP(vect, index * bpv), BIN_SKIP(src_ser, src_idx), src_len * bpv);
		index += src_len;
	}

	return (action == A_APPEND) ? 0 : index;
}

// A vector with struct elements has no readable value representation, so it is
// molded using the raw data:
//
//     #(vector! #(struct! [x [int32!] y [int32!]]) #{...})
//     #(vector! #(struct! point2d!) #{...})
static
void Mold_Vector_Struct(REBVAL *value, REB_MOLD *mold, REBFLG molded)
{
	REBSER *fields = VAL_VEC_STRUCT(value);
	REBOOL  all    = GET_MOPT(mold, MOPT_MOLD_ALL);
	REBCNT  len    = all ? VAL_TAIL(value) : VAL_LEN(value);
	REBYTE *data   = all ? VAL_VEC_HEAD(value) : VAL_VEC_DATA(value);
	REBCNT  size   = len * VAL_VEC_WIDE(value);
	REBCNT  rows   = VAL_VEC_ROWS(value);
	REBCNT  cols   = (rows > 1) ? VAL_VEC_COLS(value) : 0;
	// The shape is emitted only for a whole vector, like with the other types
	REBOOL  shaped = (rows > 1) && (VAL_INDEX(value) == 0) && (len == VAL_TAIL(value));
	REBSER *bin;
	REBVAL  tmp;

	if (molded) {
		Emit(mold, "S", "#(vector! #(struct! ");
		if (!all && FIELDS_INFO(fields)->name) {
			// The specification is registered under a name. Like with a struct
			// value, the name is used only when not molding with /ALL, which
			// must be readable without the registration.
			Emit(mold, "N", FIELDS_INFO(fields)->name);
		}
		else if (FIELDS_SPEC(fields)) {
			Set_Block(&tmp, FIELDS_SPEC(fields));
			Emit(mold, "V", &tmp);
		}
		else {
			// Should not happen - the specification is kept with the fields!
			Append_Int(mold->series, FIELDS_INFO(fields)->id);
 		}
		Emit(mold, "S", ") ");
		if (shaped) Emit(mold, "IxI ", cols, rows);
	}

	// The number of elements is given by the data, like with the other types!
	if (shaped) {
		// Each row of the data is put on its own line - the line breaks are
		// just a whitespace inside the binary!
		REBCNT row = cols * VAL_VEC_WIDE(value); // bytes per row
		REBCNT n;
		Append_Bytes(mold->series, "#{");
		for (n = 0; n < rows; n++) {
			// Also the first row starts on a new line, so that all of them
			// are aligned at the same column.
			Append_Byte(mold->series, LF);
			bin = Make_Binary(row);
			COPY_MEM(BIN_HEAD(bin), data + (n * row), row);
			SERIES_TAIL(bin) = row;
			Set_Binary(&tmp, bin);
			Emit(mold, "E", Encode_Base16(&tmp, 0, row, FALSE));
			Free_Series(bin);
		}
		Append_Byte(mold->series, '}');
	}
	else {
		bin = Make_Binary(size);
		if (size > 0) COPY_MEM(BIN_HEAD(bin), data, size);
		SERIES_TAIL(bin) = size;
		Set_Binary(&tmp, bin);
		Emit(mold, "V", &tmp);
		Free_Series(bin);
	}

	if (molded) {
		if (all && VAL_INDEX(value)) {
 			Append_Byte(mold->series, ' ');
 			Append_Int(mold->series, VAL_INDEX(value) + 1);
 		}
		Append_Byte(mold->series, ')');
 	}
}


/***********************************************************************
**
*/	void Mold_Vector(REBVAL *value, REB_MOLD *mold, REBFLG molded)
/*
***********************************************************************/
{
	REBSER *vect = VAL_SERIES(value);
	REBYTE *data = vect->data;
	REBCNT vtype = VAL_VEC_TYPE(value);
	REBCNT rows  = VAL_VEC_ROWS(value);
	REBCNT cols  = (rows > 1) ? VAL_VEC_COLS(value) : 0;
	REBOOL shaped;    // emit the NxM annotation in the header
	REBOOL gridded;   // break a line after every `cols` elements
	REBCNT len;
	REBCNT n;
	REBCNT c;
	REBVAL v;
	REBYTE buf[32];
	REBYTE l;
	REBOOL indented = !GET_MOPT(mold, MOPT_INDENT);

	if (VECT_IS_STRUCT(vtype)) {
		Mold_Vector_Struct(value, mold, molded);
		return;
	}

	if (GET_MOPT(mold, MOPT_MOLD_ALL)) {
		len = VAL_TAIL(value);
		n = 0;
	} else {
		len = VAL_LEN(value);
		n = VAL_INDEX(value);
	}
	shaped = (rows > 1) && (n == 0);
	gridded = shaped && indented;
	if (molded) {
		Emit(mold, "#(S ", Get_Sym_Name(SYM_INT8X + vtype));
		if (shaped) {
			Emit(mold, "IxI ", cols, rows);
		}
		Append_Byte(mold->series, '[');
		if (indented && !shaped && len > 10) {
			mold->indent++;
			New_Indented_Line(mold);
		}
		CHECK_MOLD_LIMIT(mold, len);
	}

	if (gridded) {
		mold->indent++;
		New_Indented_Line(mold);
	}
	c = 0;
	for (; n < vect->tail; n++) {
		if (MOLD_HAS_LIMIT(mold) && MOLD_OVER_LIMIT(mold)) return;
		get_vect(vtype, data, n, &v);
		if (vtype < VTSF08) {
			l = Emit_Integer(buf, VAL_INT64(&v));
		} else if (vtype == VTSF32) {
			// As float32, so the shortest digits are of the float32 value.
			l = Emit_Float32(buf, ((float *)data)[n], 0, '.', mold->digits);
		} else {
			l = Emit_Decimal(buf, VAL_DECIMAL(&v), 0, '.', mold->digits);
		}
		Append_Bytes_Len(mold->series, buf, l);
		if (gridded) {
			if ((n + 1) % cols == 0 && (n + 1 < vect->tail)) {
				New_Indented_Line(mold);
				continue;
			}
		}
		else if (indented && (++c > 9) && (n + 1 < vect->tail)) {
			New_Indented_Line(mold);
			c = 0;
			continue;
		}
		Append_Byte(mold->series, ' ');
	}
	if (gridded) {
		mold->indent--;
		New_Indented_Line(mold);
		len = 0;
	}

	if (len) mold->series->tail--; // remove final space

	if (molded) {
		if (indented && len > 10) {
			mold->indent--;
			New_Indented_Line(mold);
		}
		Append_Byte(mold->series, ']');
		if (GET_MOPT(mold, MOPT_MOLD_ALL) && VAL_INDEX(value)) {
			Append_Byte(mold->series, ' ');
			Append_Int(mold->series, VAL_INDEX(value) + 1);
		}
		Append_Byte(mold->series, ')');
	}
}

/***********************************************************************
**
*/	static void Set_Vector_Decimal(REBCNT type, REBYTE *data, REBCNT n, REBDEC d)
/*
**		Stores a decimal as an element: integer types get it rounded to
**		the nearest and saturated to their range.
**
***********************************************************************/
{
	switch (type) {
	case VTSF32: ((float *)data)[n] = (float)d; return;
	case VTSF64: ((double*)data)[n] = d; return;
	}
	d = floor(d + 0.5);
	switch (type) {
	case VTSI08: ((i8 *)data)[n] = (i8) Clip_Dec(d, INT8_MIN,  INT8_MAX);   break;
	case VTSI16: ((i16*)data)[n] = (i16)Clip_Dec(d, INT16_MIN, INT16_MAX);  break;
	case VTSI32: ((i32*)data)[n] = (i32)Clip_Dec(d, INT32_MIN, INT32_MAX);  break;
	case VTSI64: ((i64*)data)[n] = d <= MIN_D64 ? MIN_I64 : d >= MAX_D64 ? MAX_I64 : (i64)d; break;
	case VTUI08: ((u8 *)data)[n] = (u8) Clip_Dec(d, 0, UINT8_MAX);  break;
	case VTUI16: ((u16*)data)[n] = (u16)Clip_Dec(d, 0, UINT16_MAX); break;
	case VTUI32: ((u32*)data)[n] = (u32)Clip_Dec(d, 0, UINT32_MAX); break;
	case VTUI64: ((u64*)data)[n] = d <= 0 ? 0 : d >= 18446744073709551615.0 ? MAX_U64 : (u64)d; break;
	}
}


/***********************************************************************
**
*/	REBNATIVE(interpolate)
/*
**		Linear interpolation of values given at ascending positions, like
**		NumPy's `interp`, for any numeric vectors. Before the first position
**		and past the last one the end values are used.
**
**		The result has the values' element type (the target's with /into);
**		integer types get the nearest integer, saturated to their range.
**
//	interpolate: native [
//		"Samples values given at ascending positions, linearly between them"
//		positions [vector!] "Ascending positions of the values"
//		values    [vector!] "The values at them; with /stride, `width` for each position"
//		at        [integer! vector!] {How many samples, evenly spaced from the first position to the last - or the positions to sample at}
//		/stride   "Values for each position (default 1) - 3 for RGB colors"
//		 width    [integer!]
//		/into     "Write into an existing vector (from its index) instead of a new one"
//		 target   [vector!]
//	]
***********************************************************************/
{
	REBVAL *val_pos = D_ARG(1);
	REBVAL *val_val = D_ARG(2);
	REBVAL *val_at  = D_ARG(3);
	REBOOL  ref_into = D_REF(6);
	REBVAL *val_target = D_ARG(7);

	REBCNT ptype = VAL_VEC_TYPE(val_pos);
	REBCNT vtype = VAL_VEC_TYPE(val_val);
	REBCNT np    = VAL_LEN(val_pos);
	REBCNT width = 1;
	REBCNT count, otype, i, k, c, lo, hi, mid;
	REBYTE *pdata, *vdata, *adata = NULL, *odata;
	REBDEC first, last, x, x0, x1, t, v0, v1;

	if (VAL_VEC_IS_STRUCT(val_pos)) Trap_Arg(val_pos);
	if (VAL_VEC_IS_STRUCT(val_val)) Trap_Arg(val_val);
	if (D_REF(4)) {
		if (VAL_INT64(D_ARG(5)) < 1) Trap_Range(D_ARG(5));
		width = VAL_INT32(D_ARG(5));
	}
	if (np == 0 || VAL_LEN(val_val) != np * width) Trap_Arg(val_val);

	if (IS_INTEGER(val_at)) {
		if (VAL_INT64(val_at) < 0) Trap_Range(val_at);
		count = VAL_INT32(val_at);
	} else {
		if (VAL_VEC_IS_STRUCT(val_at)) Trap_Arg(val_at);
		count = VAL_LEN(val_at);
	}

	if (ref_into) {
		if (VAL_VEC_IS_STRUCT(val_target)) Trap_Arg(val_target);
		TRAP_PROTECT(VAL_SERIES(val_target));
		if (VAL_LEN(val_target) < count * width) Trap_Range(val_target);
		otype = VAL_VEC_TYPE(val_target);
		*D_RET = *val_target;
	} else {
		otype = vtype;
		if (!Make_Vector(D_RET, otype, count * width, 1)) Trap0(RE_NO_MEMORY);
	}

	// Data pointers are taken only now, after the allocation.
	pdata = VAL_VEC_DATA(val_pos);
	vdata = VAL_VEC_DATA(val_val);
	odata = VAL_VEC_DATA(D_RET);
	if (IS_VECTOR(val_at)) adata = VAL_VEC_DATA(val_at);

	first = last = get_vect_decimal(ptype, pdata, 0);
	for (i = 1; i < np; i++) {
		x = get_vect_decimal(ptype, pdata, i);
		if (x < last) Trap_Arg(val_pos);  // not ascending
		last = x;
	}

	for (k = 0; k < count; k++) {
		if (adata)
			x = get_vect_decimal(VAL_VEC_TYPE(val_at), adata, k);
		else
			x = (count > 1) ? first + (last - first) * k / (count - 1) : first;

		// The segment [lo, lo + 1] holding x - or an end.
		if (x <= first) { lo = 0; t = 0; }
		else if (x >= last) { lo = np - 1; t = 0; }
		else {
			lo = 0; hi = np - 1;
			while (hi - lo > 1) {
				mid = (lo + hi) / 2;
				if (get_vect_decimal(ptype, pdata, mid) <= x) lo = mid; else hi = mid;
			}
			x0 = get_vect_decimal(ptype, pdata, lo);
			x1 = get_vect_decimal(ptype, pdata, lo + 1);
			t  = (x1 > x0) ? (x - x0) / (x1 - x0) : 0;
		}
		for (c = 0; c < width; c++) {
			v0 = get_vect_decimal(vtype, vdata, lo * width + c);
			v1 = (t > 0) ? get_vect_decimal(vtype, vdata, (lo + 1) * width + c) : v0;
			Set_Vector_Decimal(otype, odata, k * width + c, v0 + t * (v1 - v0));
		}
	}
	return R_RET;
}
