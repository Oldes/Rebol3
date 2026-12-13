REBOL [
	Title:   "Universal Rebol extension code generator"
	Name:    make-extension
	Version: 0.9.1
	Author:  @Oldes
	Purpose: {
		Generates the C header and command-table sources of a Rebol
		extension from a declarative specification file, and refreshes the
		reference sections of the extension's README from the very same
		file, so the documentation cannot drift away from the commands and
		handles which are actually built.

		The specification is data only (never evaluated) - see
		`src/extensions/<name>/<name>.reb`.

		For the library build it also generates the entry points (RX_Init,
		RX_Quit, RX_Abi and RX_Call) and the `RL` table pointer, so these
		are never hand-written. An optional `c-quit:` field names an
		`int name(void)` function, which RX_Quit calls.

		Mezzanine code may be written inline in the spec's `mezzanine:`
		field, or kept in separate Rebol files listed in `reb-include:`
		and merged into the module at generation time.

		Everything above the README's "## Extension commands:" heading is
		hand written and left untouched. A README which does not exist is
		reported and skipped, not created.

		Usage:
			r3 make-extension.r3 src/foo.reb                            ;== no doc
			r3 make-extension.r3 src/foo.reb --readme                   ;== defaults to README.md
			r3 make-extension.r3 src/foo.reb --readme foo.md            ;== custom file
			r3 make-extension.r3 src/foo.reb --commands                 ;== defaults to Commands.md
			r3 make-extension.r3 src/foo.reb --commands docs/Commands.md

		NOTE: the README part used to live in a separate make-readme.r3
		script; it is merged here so that the specification is loaded once
		and a build cannot regenerate one without the other.
	}
]

;-- helpers --------------------------------------------------------------------

to-c-name: func [
	"Converts a Rebol word into a C identifier"
	word [any-word! string!]
][
	word: form word
	foreach [f t] [
		#"-" #"_"
		#"." #"_"
		#"?" #"q"
		#"!" #"x"
		#"~" ""
		#"*" "_p"
		#"+" "_add"
		#"|" "or_bar"
	][replace/all word f t]
	;; guard against a mangle that produced something unusable
	if any [empty? word  find charset [#"0" - #"9"] word/1][
		cause-error 'user 'message reduce [ajoin ["Invalid C name from: " word]]
	]
	word
]

field: func [
	"Safely reads an optional field of an object"
	spec [block! object!] word [word!]
][
	select spec word
]

to-c-string: func [
	"Converts Rebol source into a continued C string literal"
	code [string!]
	/local out
][
	out: copy ""
	foreach line split code lf [
		;; order matters - backslash first!
		replace/all line #"\" "\\"
		replace/all line #"^"" {\"}
		append out ajoin [{\^/^-"} line {\n"}]
	]
	out
]

raw-block: function [
	"Returns the source text of a top level `name: [...]` field, comments included"
	source [string!]
	name   [string!]
][
	unless all [
		start: find/tail source ajoin [LF name]
		start: find start #"["
	][	return none ]
	pos: next start
	depth: 1
	while [all [depth > 0  not tail? pos]][
		switch pos/1 [
			#"["  [++ depth]
			#"]"  [-- depth]
			#";"  [pos: any [find pos LF  tail pos]]
			#"^"" [pos: any [find next pos #"^""  tail pos]]
		]
		pos: next pos
	]
	trim/auto copy/part next start (index? pos) - (index? next start) - 1
]

handle-words: function [
	"Collects path-accessor words from handle specifications"
	handles [block!]
][
	out: copy []
	foreach [name spec] handles [
		unless block? spec [continue]
		unless parse spec [
			opt string!                       ;; handle's own description
			any [
				set w word!                   ;; field name
				skip skip                     ;; GET and SET types
				opt string!                   ;; field description
				(unless find out w [append out w])
			]
		][
			cause-error 'user 'message reduce [
				ajoin ["Invalid handle specification: " name]
			]
		]
	]
	out
]

handle-field-defs: function [
	"Emits a #define with the field names of every handle, for REBHSP.fields"
	handles [block!]
	prefix  [string!] "The extension's C prefix in capitals"
][
	out: copy ""
	foreach [name spec] handles [
		unless block? spec [continue]
		names: copy []
		parse spec [
			opt string!
			any [set w word! skip skip opt string! (append names w)]
		]
		;; NULL when there are none, so QUERY keeps the standard handle info
		append out ajoin [
			"^/#define " prefix "_" uppercase to-c-name name "_FIELDS "
			either empty? names ["NULL"][ajoin [{"} form names {"}]]
		]
	]
	out
]

;-- command reference ----------------------------------------------------------

commands-doc: function [
	"Formats the `commands:` block as markdown"
	commands [block!]
][
	out: copy ""
	hdr: copy ""
	arg: copy ""
	cmd: desc: a: t: s: r: none

	parse commands [
		any [
			set cmd set-word! into [
				(
					clear hdr clear arg r: none
					append hdr ajoin [LF LF "#### `" to word! cmd "`"]
				)
				set desc opt string!
				any [
					set a word!
					set t opt block!
					set s opt string!
					(
						;; only the arguments before the first refinement
						;; belong to the command's signature
						unless r [append hdr ajoin [" `:" a "`"]]
						append arg ajoin [LF "* `" a "`"]
						if t [append arg ajoin [" `" mold t "`"]]
						if s [append arg ajoin [" " s]]
					)
					|
					set r refinement!
					set s opt string!
					(
						append arg ajoin [LF "* `/" r "`"]
						if s [append arg ajoin [" " s]]
					)
				]
				(
					append out hdr
					append out LF
					append out any [desc ""]
					append out arg
				)
			]
		]
	]
	out
]

;-- handle reference -----------------------------------------------------------

handles-doc: function [
	"Formats the `handles:` block as markdown"
	handles [block!]
][
	out: copy ""
	foreach [name spec] handles [
		append out ajoin [
			LF LF "#### __" uppercase form to word! name "__ - " spec/1 LF
			LF "```rebol"
			LF ";Refinement       Gets                Sets                          Description"
		]
		foreach [key gets sets desc] next spec [
			append out ajoin [
				LF
				#"/" pad key 17
				pad mold gets 20
				pad mold sets 30
				#"^"" desc #"^""
			]
		]
		append out "^/```"
	]
	out
]

;-- README ---------------------------------------------------------------------

build-doc: function [
	"Returns the generated reference from an already loaded specification"
	spec   [object!] "The specification, as constructed by build-extension"
	source [string!] "Raw text of the specification file"
][
	doc: ajoin [
		"^/## Extension commands:^/"
		commands-doc any [field spec 'commands []]
	]

	;; Only extensions which declare handles get the accessor reference - an
	;; empty section under that heading says nothing.
	if all [handles: field spec 'handles  not empty? handles][
		append doc ajoin [
			LF LF
			LF "## Used handles and its getters / setters"
			handles-doc handles
		]
	]

	;; The mezzanine is taken as raw text, not as data, so that the comments
	;; explaining the values survive into the documentation.
	if mezz: raw-block source "mezzanine:" [
		append doc ajoin [
			LF LF
			LF "## Other extension values:"
			LF "```rebol"
			LF trim/tail mezz
			LF "```"
		]
	]
	append doc LF
]

build-readme: function [
	"Rewrites the generated part of a README from an already loaded specification"
	readme [file!]   "README to update"
	spec   [object!] "The specification, as constructed by build-extension"
	source [string!] "Raw text of the specification file"
][
	text: read/string readme
	if found: find text "^/## Extension commands:^/" [ clear found ]
	append text build-doc spec source
	write readme text

	print ["README updated:" mold readme]
	readme
]

build-commands: function [
	"Writes the generated reference into a standalone file, replacing it whole"
	target [file!]   "File to write (created when missing)"
	spec   [object!] "The specification, as constructed by build-extension"
	source [string!] "Raw text of the specification file"
][
	write target ajoin [
		"<!-- auto-generated by make-extension.r3, do not modify! -->^/"
		build-doc spec source
	]
	print ["Commands written:" mold target]
	target
]

;-- main -----------------------------------------------------------------------

build-extension: function [
	"Generates extension C sources from a specification file"
	file [file!] "Extension specification"
	/into
	 dir  [file!] "Output directory (default: the spec's own directory)"
	/readme       "Updates the generated part of a README"
	 rme  [file! none!] "Target (default: %README.md above the spec)"
	/commands-md  "Writes the reference into a standalone file"
	 md   [file! none!] "Target (default: %Commands.md above the spec)"
][
	;; the raw text is kept as well - the README generator reads the
	;; `mezzanine:` block from it, comments and layout included
	source: read/string file
	src:  load/header file
	hdr:  take src
	spec: construct src
	;?? spec

	unless dir [dir: first split-path file]

	;-- names ------------------------------------------------------------------
	;; Every global emitted here is prefixed, because embedded extensions all
	;; link into a single binary - an unprefixed `Command[]` or `W_ARG_ID`
	;; collides with the next embedded extension.
	;;
	;; NOTE: Rebol words are case-insensitive, so these three cannot differ
	;; only by case - the case lives in the string values, not the names.
	ext-name: form hdr/name                          ;; matrix
	ext-id:   to-c-name ext-name                     ;; matrix
	ext-caps: uppercase copy ext-id                  ;; MATRIX
	ext-cap1: uppercase/part copy ext-id 1           ;; Matrix

	fn-prefix:    any [field spec 'c-function-prefix  ajoin ["cmd_" ext-id "_"]]
	typedef-name: ajoin [ext-cap1 "_CommandPointer"]
	table-name:   ajoin [ext-cap1 "_Command"]
	call-name:    ajoin [ext-cap1 "_RX_Call"]
	init-macro:   ajoin [ext-caps "_EXT_INIT_CODE"]
	;; Every extension must define this - it is where handle types are
	;; registered and any other one-time setup happens. Called from the
	;; generated `_init` command, so it runs when the module body evaluates
	;; (deferred under `Options: [delay]`), not from the entry points.
	init-def:     ajoin ["int " ext-cap1 "_Init(void); // returns TRUE / FALSE"]

	;; Entry point of the embedded build. Generated, not hand-written: the
	;; body is the same for every extension, and deriving the name here is
	;; what lets the build collect it without a per-extension declaration.
	os-init-name: ajoin ["OS_Init_Ext_" ext-cap1]

	;; Optional cleanup, called from the generated RX_Quit of the library
	;; build (an embedded extension is never quit). `c-quit:` names a
	;; function `int name(void)`; RX_Quit returns its result.
	quit-name: field spec 'c-quit
	if all [quit-name  not any-word? quit-name][
		cause-error 'user 'message reduce [
			ajoin ["c-quit expects a function name, not: " mold quit-name]
		]
	]
	quit-def:  either quit-name [ajoin ["int " to-c-name quit-name "(void);"]][""]
	quit-body: either quit-name [ajoin ["return " to-c-name quit-name "();"]]["return 0;"]
	init-block-name: ajoin [ext-id "_init_block"]
	;; Double underscore, so the terminator cannot collide with a command
	;; named `max` (CMD_<EXT>_MAX); only `_max` or `-max` could reach it,
	;; and the duplicate check below catches that.
	cmd-max:      ajoin ["CMD_" ext-caps "__MAX"]
	header-file:  ajoin [%gen- ext-name %.h]
	table-file:   ajoin [%gen- ext-name %.c]

	needs: any [field hdr 'needs  0.0.0]

	;-- module header of the generated extension --------------------------------
	;; `Type:` and `Date:` are injected here, not carried by the spec.
	reb-code: ajoin [
		{REBOL [Title: }  mold hdr/title
		{ Name: }         ext-name
		{ Type: module}
		{ Version: }      any [field hdr 'version 0.0.1]
		reduce if/only needs > 0.0.0 [{ Needs:} needs]
		reduce if/only v: field hdr 'author  [{ Author:} mold v]
		{ Date: }         now/utc
		reduce if/only v: field hdr 'license [{ License:} mold v]
		reduce if/only v: field hdr 'url     [{ Url:}     v]
		reduce if/only v: field hdr 'options [{ Options:} mold v]
		{ Exports: }      mold any [field hdr 'exports []]
		#"]"
	]

	;-- word lists --------------------------------------------------------------
	;; `words:` declares lists resolved at init time through RL_MAP_WORDS.
	;; The leading _0 sentinel is required: RL_Find_Word returns 0 for
	;; not-found and 1-based indices otherwise.
	words:         field spec 'words

	;; Path-accessor words are collected from `handles:` automatically -
	;; every field of every handle needs one. Anything listed manually in
	;; `words/arg` is kept and comes first, so a spec can still add words
	;; which no handle field declares.
	if handles: field spec 'handles [
		unless words [words: copy []]
		unless find words 'arg [
			repend words ['arg copy []]
		]
		words/arg: unique append words/arg handle-words handles
	]
	;; Field names of each handle, for its REBHSP.fields: QUERY lists them.
	handle-fields: either handles [handle-field-defs handles ext-caps][""]
	word-enums:    copy ""
	word-globals:  copy ""
	word-externs:  copy ""
	init-fn:       copy ""
	commands:      copy spec/commands

	;; The `_init` command is injected, never hand-written, and always first
	;; so command indices stay stable. It is emitted even when there are no
	;; word lists, because every extension must supply <Prefix>_Init().
	if find commands to set-word! '_init [
		cause-error 'user 'message [
			"`_init` is reserved by the extension generator"
		]
	]
	args: copy []
	if words [
		foreach [wname wlist] words [
			repend args [to word! wname copy [block!]]
		]
	]
	insert commands reduce [to set-word! '_init args]

	n: 0
	body: copy ""
	if words [
		foreach [wname wlist] words [
			n: n + 1
			w-id:   to-c-name wname                          ;; arg
			w-caps: uppercase copy w-id                      ;; ARG
			w-var:  ajoin [ext-cap1 "_" w-id "_words"]       ;; Matrix_arg_words

			append word-enums ajoin ["^/enum " ext-id "_" w-id "_words {^/^-W_" ext-caps "_" w-caps "_0"]
			foreach word wlist [
				append word-enums ajoin [",^/^-W_" ext-caps "_" w-caps "_" uppercase to-c-name word]
			]
			append word-enums "^/};^/"

			append word-globals ajoin ["u32* " w-var " = NULL;^/"]
			append word-externs ajoin ["extern u32* " w-var ";^/"]
			append body ajoin ["^-" w-var " = RL_MAP_WORDS(RXA_SERIES(frm, " n "));^/"]
		]
	]

	;; <Prefix>_Init() returns plain TRUE/FALSE - NOT an RXR_* code, since
	;; RXR_FALSE is 3 and would read as true in C. A failed init raises an
	;; error: the mezzanine does not look at the result of `_init`, so a
	;; FALSE would load a module whose commands cannot work.
	init-fn: ajoin [
		"^/int " fn-prefix "_init(RXIFRM *frm, void *ctx) {^/"
		body
		{^-if (!} ext-cap1 {_Init()) RETURN_ERROR("} ext-name { extension failed to initialize!");^/}
		"^-return RXR_TRUE;^/}^/"
	]

	;-- commands ---------------------------------------------------------------
	enu-commands: copy ""
	cmd-declares: copy ""
	cmd-dispatch: copy ""

	foreach [cmd cmd-spec] commands [
		;; Every argument, refinement and refinement argument takes one of
		;; the MAX_RXI_ARGS (15) slots of the command frame.
		slots: 0
		foreach v cmd-spec [if any-word? v [slots: slots + 1]]
		if slots > 15 [
			cause-error 'user 'message ajoin [
				"Command `" cmd "` needs " slots " argument slots; at most 15 fit the frame"
			]
		]
		append reb-code ajoin [lf cmd ": command "]
		new-line/all cmd-spec false
		append/only reb-code mold cmd-spec

		cmd: to-c-name cmd
		append enu-commands ajoin ["^/^-CMD_" ext-caps "_" uppercase copy cmd #","]
		append cmd-declares ajoin ["^/int " fn-prefix cmd "(RXIFRM *frm, void *ctx);"]
		append cmd-dispatch ajoin ["^-" fn-prefix cmd ",^/"]
	]
	;; terminator - lets RX_Call bounds-check from any translation unit
	;; (sizeof() cannot: `Command[]` is an incomplete type where it's extern)
	append enu-commands ajoin ["^/^-" cmd-max]

	;-- mezzanine --------------------------------------------------------------
	append reb-code ajoin [lf "_init"]
	if words [
		foreach [wname wlist] words [
			append reb-code ajoin [sp mold/flat wlist]
		]
	]
	append reb-code "^/protect/hide '_init"
	;; External Rebol sources merged into the module's mezzanine section.
	;; Each file is loaded rather than pasted, so a syntax error breaks the
	;; build instead of the extension at runtime, and its own header - if it
	;; has one - is dropped, because the module already has one of its own.
	;; Note that loading does not preserve comments or the original layout.
	if incl: field spec 'reb-include [
		spec-dir: first split-path clean-path file
		;; accepts a single file as well as a block of them
		foreach inc compose [(incl)] [
			unless file? inc [
				cause-error 'user 'message ajoin [
					"reb-include expects a file, not: " mold inc
				]
			]
			;; relative to the spec, unless it resolves on its own
			inc-file: either exists? inc [inc][join spec-dir inc]
			unless exists? inc-file [
				cause-error 'user 'message ajoin [
					"Missing reb-include file: " mold inc
				]
			]
			inc-code: load/header inc-file
			if object? first inc-code [take inc-code]
			append reb-code ajoin [
				lf ";-- merged from " second split-path inc-file lf
				mold/only inc-code
			]
		]
	]
	;; the inline field is emitted last, so it can build on the files above
	if mezz: field spec 'mezzanine [
		append reb-code ajoin [lf mold/only mezz]
	]

	init-code: to-c-string reb-code

	;-- includes / extra C declarations -----------------------------------------
	includes: copy ""
	foreach inc any [field spec 'c-include []] [
		append includes ajoin [{#include "} inc {"^/}]
	]
	c-header: ajoin [any [field spec 'c-header ""] word-externs]

	min-ver: needs/1
	min-rev: needs/2
	min-upd: needs/3

	logo: any [field spec 'logo  ajoin [
		"// Project: Rebol/" ext-cap1 " extension^/"
		"// SPDX-License-Identifier: " any [field hdr 'license "MIT"] "^/"
		"// ===========================================================================^/"
		"// NOTE: auto-generated file, do not modify!"
	]]

	;-- templates ---------------------------------------------------------------
	header-template: {$logo
#ifdef REB_EXT
#include "rebol-extension.h"
$includes
#define MIN_REBOL_VER $min-ver
#define MIN_REBOL_REV $min-rev
#define MIN_REBOL_UPD $min-upd
#define VERSION(a, b, c) (a << 16) + (b << 8) + c
#define MIN_REBOL_VERSION VERSION(MIN_REBOL_VER, MIN_REBOL_REV, MIN_REBOL_UPD)
#else
#include "reb-host.h"
#include "host-lib.h"
#include "sys-value.h"
#include "reb-struct.h"
#include "reb-ext-common.h"
#endif

$init-def
$quit-def
#ifndef REB_EXT
RL_API void $os-init-name(void);
#endif
$c-header
enum ext_commands {$enu-commands
};
$cmd-declares
$word-enums
$handle-fields
typedef int (*$typedef-name)(RXIFRM *frm, void *ctx);
extern $typedef-name $table-name[];
int $call-name(int cmd, RXIFRM *frm, void *ctx);

#define $init-macro $init-code
}

	table-template: {$logo
#include "$header-file"

// Module header, command specs and mezzanine code. Not const: RL_Extend()
// takes a REBYTE*.
static char *$init-block-name = $init-macro;

$word-globals
$typedef-name $table-name[] = {
$cmd-dispatch};
$init-fn
int $call-name(int cmd, RXIFRM *frm, void *ctx) {
	if (cmd < 0 || cmd >= $cmd-max) return RXR_NO_COMMAND;
	return $table-name[cmd](frm, ctx);
}

#ifndef REB_EXT
/***********************************************************************
**
*/	RL_API void $os-init-name(void)
/*
**	Registers the embedded extension with the boot-exts list.
**
**	Nothing else happens here - $ext-cap1_Init() does the real setup when
**	the module body evaluates, so that `Options: [delay]` can postpone it
**	until the module is first imported.
**
***********************************************************************/
{
	RL = RL_Extend(b_cast($init-block-name), (RXICAL)&$call-name);
}

#else
/***********************************************************************
**
**	Entry points of the library build, resolved by name.
**
***********************************************************************/

// Storage of the host's function table. Embedded builds use the host's
// own (host-lib.c), declared extern by reb-lib.h.
RL_LIB *RL;

RXIEXT const char *RX_Init(int opts, RL_LIB *lib) {
	// The one reason to refuse: a host whose function table is shorter
	// than the one this extension was built with. The required Rebol
	// version is checked by `Needs:` of the module header, before any
	// command runs, and the struct layout when the extension is compiled.
	if (!RL_LIB_OK(opts)) return NULL;
	RL = lib;
	return $init-block-name;
}

RXIEXT int RX_Quit(int opts) {
	(void)opts;
	$quit-body
}

// Reports the RL_API ABI this was built against, so `load-extension`
// can refuse an incompatible host. An absent symbol means ABI 0.
RXIEXT int RX_Abi(void) {
	return RL_ABI_VERSION;
}

RXIEXT int RX_Call(int cmd, RXIFRM *frm, void *ctx) {
	return $call-name(cmd, frm, ctx);
}
#endif
}


	;-- output ------------------------------------------------------------------
	vars: object compose [
		logo:          (logo)
		includes:      (includes)
		min-ver:       (min-ver)
		min-rev:       (min-rev)
		min-upd:       (min-upd)
		c-header:      (c-header)
		enu-commands:  (enu-commands)
		cmd-declares:  (cmd-declares)
		cmd-dispatch:  (cmd-dispatch)
		cmd-max:       (cmd-max)
		word-enums:    (word-enums)
		word-globals:  (word-globals)
		init-fn:       (init-fn)
		init-def:      (init-def)
		quit-def:      (quit-def)
		quit-body:     (quit-body)
		os-init-name:  (os-init-name)
		init-block-name: (init-block-name)
		ext-cap1:      (ext-cap1)
		typedef-name:  (typedef-name)
		table-name:    (table-name)
		call-name:     (call-name)
		header-file:   (header-file)
		init-macro:    (init-macro)
		init-code:     (init-code)
		handle-fields: (handle-fields)
	]
	write rejoin [dir header-file] reword header-template vars
	write rejoin [dir table-file]  reword table-template  vars

	;-- documentation -----------------------------------------------------------
	;; The same specification which produced the sources above also carries
	;; the command and handle reference, so both can be refreshed in one go.
	case [
		commands-md [
			unless md [
				md: clean-path rejoin [first split-path clean-path file %../Commands.md]
			]
			rme: build-commands md spec source
		]
		readme [
			unless rme [
				rme: clean-path rejoin [first split-path clean-path file %../README.md]
			]
			either exists? rme [
				build-readme rme spec source
			][
				print ["README not found, skipping:" mold rme]
				rme: none
			]
		]
	]

	reduce [header-file table-file rme]
]

;-- command line ---------------------------------------------------------------

args: any [system/script/args []]
src:  none

;; the optional file following a switch (anything not being another switch)
file-after: func [pos [block!]][
	all [pos: pos/2  not find/match pos "--"  to-real-file pos]
]

if all [
	src: first args
	src: attempt [to-real-file src]
][
	case [
		pos: any [find args '--commands find args "--commands"]
			[build-extension/commands-md src file-after pos]
		pos: any [find args '--readme   find args "--readme"  ]
			[build-extension/readme      src file-after pos]
		true
			[build-extension src]
	]
]

