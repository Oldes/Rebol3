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
**  Module:  c-handle.c
**  Summary: handle's related functions
**  Section: core
**  Author:  Oldes
**  Notes:
**    Initially handles were just user transparent pointer holders.
**    But it seems to be more useful to have it as a more advanced type,
**    with possibility to register a function for releasing resources
**    from GC when handle value is no more needed.
**
***********************************************************************/

#include "sys-core.h"

#define HANDLE_TYPES_CHUNK 64

static REBCNT Handle_Types_Size = 0;  // entries allocated in PG_Handles


/***********************************************************************
**
x*/	static REBFLG Reserve_Handle_Type(REBCNT idx)
/*
**		TRUE when PG_Handles has room for entry idx (it grows if needed).
**		Reports failure instead of trapping: extensions register their
**		handle types from their init command.
**		Entries are always reached by index, never through a kept pointer,
**		so the table may move.
**
***********************************************************************/
{
	REBHSP *table;
	REBCNT  size;

	if (idx < Handle_Types_Size) return TRUE;
	size  = Handle_Types_Size * 2;
	table = (REBHSP*)Make_Clear_Mem(size, sizeof(REBHSP));
	if (!table) return FALSE;
	COPY_MEM(table, PG_Handles, Handle_Types_Size * sizeof(REBHSP));
	Free_Mem(PG_Handles, Handle_Types_Size * sizeof(REBHSP));
	PG_Handles = table;
	Handle_Types_Size = size;
	return TRUE;
}


/***********************************************************************
**
*/	REBCNT Register_Handle(REBCNT sym, REBCNT size, REB_HANDLE_FREE_FUNC free_func)
/*
**      Stores handle's specification (required data size and optional free callback.
**		Returns table index for the word (whether found or new).
**      Returns NOT_FOUND if handle with give ID is already registered.
**
***********************************************************************/
{
	REBCNT idx;
	REBVAL *handles = Get_System(SYS_CATALOG, CAT_HANDLES);

	if (!sym) return NOT_FOUND;

	//printf("Register_Handle: %s with size %u\n", SYMBOL_TO_NAME(sym),  size);

	idx = Find_Handle_Index(sym);
	if (idx != NOT_FOUND) {
		// Only the same registration again (see Register_Handle_Spec).
		if (PG_Handles[idx].size != size || PG_Handles[idx].free != free_func)
			return NOT_FOUND;
		return idx;
	}
	idx = VAL_TAIL(handles);
	if (!Reserve_Handle_Type(idx)) return NOT_FOUND;

	REBVAL *val = Append_Value(VAL_SERIES(handles));
	Set_Word(val, sym, 0, 0);

	PG_Handles[idx].size = size;
	PG_Handles[idx].free = free_func;
	
	return idx;
}

/***********************************************************************
**
*/	REBCNT Register_Handle_Spec(REBCNT sym, REBHSP *spec)
/*
**		Stores handle's specification (data size and optional callbacks).
**		Returns the table index for the word (whether found or new), or
**		NOT_FOUND when the name is registered with another spec, or there
**		is no memory.
**
***********************************************************************/
{
	REBCNT idx;
	REBVAL *handles = Get_System(SYS_CATALOG, CAT_HANDLES);
	REBHSP *old;

	if (!sym) return NOT_FOUND;

	idx = Find_Handle_Index(sym);
	if (idx != NOT_FOUND) {
		// The same extension registering again (loaded twice, its init run
		// again) gives the very same spec. Anything else is another handle
		// type of the same name: refused, so neither one is silently broken.
		old = &PG_Handles[idx];
		if (old->size     != spec->size     || old->flags    != spec->flags
		 || old->free     != spec->free     || old->mold     != spec->mold
		 || old->get_path != spec->get_path || old->set_path != spec->set_path
		 || old->fields   != spec->fields
		) return NOT_FOUND;
		return idx;
	}
	idx = VAL_TAIL(handles);
	if (!Reserve_Handle_Type(idx)) return NOT_FOUND;

	REBVAL *val = Append_Value(VAL_SERIES(handles));
	Set_Word(val, sym, 0, 0);

	PG_Handles[idx].size     = spec->size;
	PG_Handles[idx].flags    = spec->flags;
	PG_Handles[idx].free     = spec->free;
	PG_Handles[idx].mold     = spec->mold;
	PG_Handles[idx].get_path = spec->get_path;
	PG_Handles[idx].set_path = spec->set_path;
	PG_Handles[idx].fields   = spec->fields;

	return idx;
}

/***********************************************************************
**
*/	REBHOB* Make_Handle_Context(REBCNT sym)
/*
**		Allocates memory large enough to hold given handle's id
**      storing reference to it using HOB's memory pool.
**
***********************************************************************/
{
	REBHSP spec;
	REBCNT size;
	REBHOB *hob;
	REBCNT idx = Find_Handle_Index(sym);
	if (idx == NOT_FOUND) return NULL;
	
	spec = PG_Handles[idx];
	size = spec.size;

	//printf("Requested HOB for %s (%u) of size %u\n", SYMBOL_TO_NAME(sym), sym, size);
	hob = (REBHOB*)Make_Node(HOB_POOL);
	hob->index  = idx;
	hob->sym    = sym;
	// The node comes from the pool uncleared, so it may still point to the
	// series of a previously freed handle, which GC would keep marking.
	hob->series = NULL;
	if (size > sizeof(void*)) {
		hob->data = Make_Managed_CMem(1, size);
		if (!hob->data) {
			Free_Node(HOB_POOL, (REBNOD*)hob);  // not yet a live hob
			Trap0(RE_NO_MEMORY);
		}
		hob->flags = HANDLE_CONTEXT;
	}
	else {
		// Fits the slot - no allocation. Zeroed like an allocated block.
		hob->data = NULL;
		hob->flags = HANDLE_CONTEXT | HANDLE_CONTEXT_INLINE;
	}
	USE_HOB(hob);
	return hob;
}

/***********************************************************************
**
*/	REBCNT Find_Handle_Index(REBCNT sym)
/*
**		Finds handle's word in system/catalog/handles and returns it's index
**      Returns NOT_FOUND if handle is not found.
**
***********************************************************************/
{
	REBCNT idx = 0;
	REBVAL *handle = VAL_BLK(Get_System(SYS_CATALOG, CAT_HANDLES));

	while(IS_WORD(handle)){
		if(VAL_WORD_SYM(handle) == sym) return idx;
		idx++; handle++;
	}
	return NOT_FOUND;
}

/***********************************************************************
**
*/	void Init_Handles(void)
/*
**		Creates handles table
**
***********************************************************************/
{
	REBVAL *handles;
	
	REBSER *handle_names = Make_Block(HANDLE_TYPES_CHUNK);
	handles = Get_System(SYS_CATALOG, CAT_HANDLES);
	Set_Block(handles, handle_names);
	PG_Handles = (REBHSP*)Make_Clear_Mem(HANDLE_TYPES_CHUNK, sizeof(REBHSP));
	Handle_Types_Size = HANDLE_TYPES_CHUNK;

#ifdef INCLUDE_MBEDTLS
	//Init_MbedTLS(); // not yet public!
#endif
#ifdef INCLUDE_CRYPTOGRAPHY
	Init_Crypt(); // old crypt code handles
#endif
}


/***********************************************************************
**
*/	void Dispose_Handles(void)
/*
**		Free handles table
**
***********************************************************************/
{
	Free_Mem(PG_Handles, sizeof(REBHSP) * Handle_Types_Size);
	PG_Handles = NULL;
	Handle_Types_Size = 0;
}