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
**  Module:  p-checksum.c
**  Summary: Checksum port interface
**  Section: ports
**  Author:  Oldes
**  Notes:
**
***********************************************************************/

#if !defined(REBOL_OPTIONS_FILE)
#include "opt-config.h"
#else
#include REBOL_OPTIONS_FILE
#endif

#include "sys-core.h"
#include "sys-checksum.h"
#include "reb-net.h"


/***********************************************************************
**
*/	static void Checksum_Open(REBSER *port, REBCSM *method)
/*
**		Starts a new computation, reusing the state binary if it fits.
**
***********************************************************************/
{
	REBVAL *ctx  = BLK_SKIP(port, STD_PORT_EXTRA);
	REBCNT  size = method->spec.ctx_size;

	if (!IS_BINARY(ctx) || SERIES_REST(VAL_SERIES(ctx)) < size) {
		SET_BINARY(ctx, Make_Binary(size));
		PROTECT_SERIES(VAL_SERIES(ctx));
	}
	else {
		CLEAR(VAL_BIN(ctx), size);
	}
	VAL_TAIL(ctx) = size;
	method->spec.init(VAL_BIN(ctx));
}

/***********************************************************************
**
*/	static int Checksum_Actor(REBVAL *ds, REBVAL *port_value, REBCNT action)
/*
**		Works for every method in the checksum registry (see n-strings.c).
**
***********************************************************************/
{
	REBSER *port;
	REBVAL *spec;
	REBVAL *word;
	REBCSM *method;
	REBREQ *req;
	REBVAL *arg;
	REBCNT  args = 0;
	REBVAL *data;
	REBVAL *ctx;
	REBLEN  ctx_size, blk_size;

	port = Validate_Port_With_Request(port_value, RDI_CHECKSUM, &req);

	spec = BLK_SKIP(port, STD_PORT_SPEC);
	if (!IS_OBJECT(spec)) Trap1(RE_INVALID_SPEC, spec);
	word = Obj_Value(spec, STD_PORT_SPEC_CHECKSUM_METHOD);
	if (!word || !IS_WORD(word)) {
		Trap1(RE_INVALID_SPEC, spec);
	}
	// Only used during this call: the registry may grow (and move) when
	// an extension registers a method.
	method = Find_Checksum(VAL_WORD_CANON(word));
	if (!method) Trap1(RE_INVALID_SPEC, word);

	data = BLK_SKIP(port, STD_PORT_DATA); //will hold result
	ctx  = BLK_SKIP(port, STD_PORT_EXTRA);
	ctx_size = method->spec.ctx_size;
	blk_size = method->spec.digest_size;

	*D_RET = *port_value;

	switch (action) {
	case A_WRITE:
		if (!IS_OPEN(req)) {
			Checksum_Open(port, method);
			SET_OPEN(req);
		}
		// The state must be the method's: one replaced while the port was
		// open would read past it. Reopening the port starts afresh.
		if (!IS_BINARY(ctx) || VAL_TAIL(ctx) != ctx_size) Trap1(RE_INVALID_SPEC, word);

		args = Find_Refines(ds, ALL_WRITE_REFS);
		arg = D_ARG(2);
		if (!ANY_BINSTR(arg)) Trap_Arg(arg);
		REBI64  pos = (REBI64)VAL_INDEX(arg);
		if (args & AM_WRITE_SEEK) {
			pos += Int64(D_ARG(ARG_WRITE_INDEX));
			if(pos < 0) pos = 0;
			else if (pos > VAL_TAIL(arg)) pos = VAL_TAIL(arg);
		}
		REBI64 part = (REBI64)VAL_TAIL(arg) - pos;
		if (args & AM_WRITE_PART) {	
			REBI64 cnt = Int64(D_ARG(ARG_WRITE_LENGTH));
			if(cnt < 0) {
				cnt = -cnt;
				pos -= cnt;
				if (pos < 0) {
					cnt += pos;
					pos = 0;
				}
				part = cnt;
			} else if (cnt < part) part = cnt;
		}
		if(part <= 0) return R_RET;
		method->spec.update(VAL_BIN(ctx), VAL_BIN_SKIP(arg, pos), (REBCNT)part);
		break;

	case A_READ:
	case A_UPDATE:
		if (!IS_OPEN(req)) return R_NONE;
		// The state must be the method's: one replaced while the port was
		// open would read past it. Reopening the port starts afresh.
		if (!IS_BINARY(ctx) || VAL_TAIL(ctx) != ctx_size) Trap1(RE_INVALID_SPEC, word);
		
		if (!IS_BINARY(data)) {
			SET_BINARY(data, Make_Binary(blk_size));
			VAL_TAIL(data) = blk_size;
		}
		else {
			if (blk_size > SERIES_REST(VAL_SERIES(data)) - VAL_INDEX(data)) {
				Expand_Series(VAL_SERIES(data), AT_TAIL, blk_size - VAL_TAIL(data));
			}
			if (VAL_TAIL(data) < VAL_INDEX(data) + blk_size) {
				VAL_TAIL(data) = VAL_INDEX(data) + blk_size;
			}
		}

		if (method->spec.flags & CHECKSUM_FINAL_KEEPS_STATE) {
			// The digest does not modify the state (the xxHash family, whose
			// state must not be moved either - its alignment is per address).
			method->spec.final(VAL_BIN(ctx), VAL_BIN_DATA(data));
		}
		else {
			// The digest destroys the state, so it is computed on a copy:
			// READ must not end the computation.
			void *tmp = Make_CMem(ctx_size);
			if (!tmp) Trap0(RE_NO_MEMORY);
			COPY_MEM(tmp, VAL_BIN(ctx), ctx_size);
			method->spec.final(tmp, VAL_BIN_DATA(data));
			CLEAR(tmp, ctx_size);
			Free_Mem(tmp, ctx_size);
		}
		if(action == A_READ) *D_RET = *data;
		break;

	case A_OPEN:
		Checksum_Open(port, method);
		SET_OPEN(req);
		break;

	case A_CLOSE:
		if (IS_OPEN(req)) {
			if (IS_BINARY(ctx)) {
				CLEAR(VAL_BIN(ctx), VAL_TAIL(ctx));
				VAL_TAIL(ctx) = 0;
			}
			SET_NONE(data);
			Release_Port_State(port);
		}
		break;

	case A_OPENQ:
		if (IS_OPEN(req)) return R_TRUE;
		return R_FALSE;

	default:
		Trap1(RE_NO_PORT_ACTION, Get_Action_Word(action));
	}
	return R_RET;
}


/***********************************************************************
**
*/	void Init_Checksum_Scheme(void)
/*
***********************************************************************/
{
	Register_Scheme(SYM_CHECKSUM, 0, Checksum_Actor);
}

/* DEFINE_DEV would normally be in os/dev-checksum.c but I'm not using it so it is here */
DEFINE_DEV(Dev_Checksum, "Checksum", 1, NULL, RDC_MAX, 0);