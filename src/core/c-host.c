/***********************************************************************
**
**  REBOL [R3] Language Interpreter and Run-time Environment
**
**  Copyright 2026 Rebol Open Source Contributors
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
**  Module:  c-host.c
**  Summary: system/host handle - information about the running system
**  Section: core
**  Author:  Oldes
**  Notes:
**    While `system/build` describes how Rebol was built, `system/host`
**    describes where it is running. The values are resolved only when
**    requested (like: system/host/libc), so there is no cost at boot.
**
**    To add a field: handle its word in Host_Get_Path and add its name
**    into the `fields` in Init_Host.
**
***********************************************************************/

#include "sys-core.h"
#include "reb-ext.h" // RXT_* types and RXIARG used by the path callback

// uClibc defines __GLIBC__ too, but it is not the GNU one
#if defined(__GLIBC__) && !defined(__UCLIBC__)
#define HOST_GLIBC
#include <stdio.h> // snprintf
#include <gnu/libc-version.h>
#endif


/***********************************************************************
**
*/	static REBCNT Host_Libc(void)
/*
**		Returns symbol of the C library, which is really used by this
**		process: glibc_2.36 or musl (it has no API to get its version).
**		Returns zero on systems, where it is not known (or important).
**
**		NOTE: a glibc version of the running system may be higher, but
**		also lower than the one used for the build (system/build/libc)!
**
***********************************************************************/
{
#if defined(HOST_GLIBC)
	REBYTE name[32];
	snprintf(s_cast(name), sizeof(name), "glibc_%s", gnu_get_libc_version());
	return Make_Word(name, 0);
#elif defined(TO_LINUX) && !defined(__UCLIBC__) && !defined(__BIONIC__)
	return Make_Word(cb_cast("musl"), 0);
#else
	return 0;
#endif
}


/***********************************************************************
**
*/	static int Host_Get_Path(REBHOB *hob, REBCNT word, REBCNT *type, RXIARG *arg)
/*
**		There is no set_path, so all fields are read only.
**
***********************************************************************/
{
	REBCNT sym;

	switch (word) {
	case SYM_LIBC:
		sym = Host_Libc();
		if (sym) {
			*type = RXT_WORD;
			arg->int32a = sym;
		}
		else *type = RXT_NONE;
		break;
	default:
		return PE_BAD_SELECT;
	}
	return PE_USE;
}


/***********************************************************************
**
*/	void Init_Host(void)
/*
**		Registers the HOST handle type and sets the system/host value.
**
***********************************************************************/
{
	REBHSP  spec;
	REBVAL *val = Get_System(SYS_HOST, 0);

	CLEARS(&spec);
	spec.get_path = Host_Get_Path;
	spec.fields   = "libc";
	Register_Handle_Spec(SYM_HOST, &spec);

	CLEARS(val); // SET_HANDLE only adds flags
	MAKE_HANDLE(val, SYM_HOST);
}