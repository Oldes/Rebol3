REBOL [
	Title:   "Test of Embedded Extension"
	Name:    xtest
	Version: 1.0.0
	Needs:   3.22.5
	Author:  @Oldes
	License: Apache-2.0
	Options: [delay]
	Exports: [xtest]
	Purpose: {
		Exercises the extension interface - argument passing of every
		datatype, callbacks, handles with path accessors, command
		context, and struct access.

		Builds either embedded into the host or as a standalone
		xtest-x64.rebx library.
	}
]

;; ---------------------------------------------------------------------------
;; C-side configuration
c-prefix:  XTEST
;c-include: []

;; Extra declarations the generated header must carry.
c-header: {
extern REBCNT Handle_XTest;

extern REBDEV Dev_XTest;
extern int    Xtest_Dev_Id;
extern REBCNT Xtest_Dev_Polls;
extern REBCNT Xtest_Dev_Emit;

typedef struct XTest_Context {
	REBCNT id;
	REBCNT flags;
} XTEST;
void Xtest_Fnv_Spec(REBCSP *spec);
void Xtest_Xor_Spec(REBCIS *spec);
}

;; ---------------------------------------------------------------------------
;; Words resolved at init time through RL_MAP_WORDS.
;;
;; The path-accessor words are collected from `handles:` below, so `arg` is
;; left empty here - list a word only if something needs it which no handle
;; field declares. The `init-words` command, the W_XTEST_ARG_* enum (with its
;; _0 sentinel) and the handler filling `Xtest_arg_words` are all generated.
words: [
	arg: []
]

;; ---------------------------------------------------------------------------
;; Handle types and their path accessors.
;;
;; Each row is: NAME, the type read from the field, the type accepted when
;; writing it (`none` for read-only), and a description. The names become the
;; `arg` word list above and the W_XTEST_ARG_* enum used by XTest_get_path
;; and XTest_set_path.
handles: [
	xtest: [
		"XTest context handle"
		;NAME   GET                SET       DESCRIPTION
		id      integer!           integer!  "User defined identifier"
		data   [binary! block!]    binary!   "The payload; a block when the handle was made /with another one"
		length  integer!           none      "Number of bytes in the payload"
	]
]

;; ---------------------------------------------------------------------------
;; Commands. Order is significant - it fixes the command indices.
commands: [
	xarg0:  ["return zero"]
	xarg1:  ["return first arg" arg]
	xarg2:  ["return second arg" arg1 arg2]
	xword0: ["return system word from internal string"]
	xword1: ["return word from string" str [string!]]
	xobj1:  ["return obj field value" obj [object! port!] field [word! lit-word!]]
	xobj2:  ["print object's field names and types" obj [object!]]
	calls:  ["test sync callback" context [object!] word [word!]]
	calla:  ["test async callback" context [object!] word [word!]]
	img0:   ["return 2x3 image"]
	cec0:   ["test command context struct" blk [block!]]
	cec1:   ["returns cec.index value or -1 if no cec"]
	hndl1:  ["creates a handle"]
	hndl2:  ["return handle's internal value as integer" hnd [handle!]]
	vec0:   ["return vector size in bytes" v [vector!]]
	vec1:   ["return vector size in bytes (from object)" o [object!]]
	blk1:   ["print type ids of all values in a block" b [block!]]
	hob1:   ["creates XTEST handle" bin [binary!] /with hnd [handle!]]
	hob2:   ["prints XTEST handle's data" hndl [handle!]]
	str0:   ["return a constructed string"]
	echo:   ["return the input value" value]
	path:   ["converts Rebol file to an OS file string" f [file!] /full "full path"]
	stru:   ["test struct passing" val [struct!] /read "inspect only, do not modify the data"]
	stru0:  ["make a new struct of the same specification" val [struct!]]
	strua:  ["sum the elements of an integer array field" val [struct!] field [word!]]
	evt0:   ["return the event's type code" e [event!]]
	evt1:   ["return the event's offset as a pair" e [event!]]
	evt2:   ["make an event of the given type code at the given offset" code [integer!] xy [pair!]]
	evt3:   ["make an event carrying the given handle" code [integer!] hnd [handle!]]
	evt4:   ["return the handle the event carries" e [event!]]
	date0:  ["return the time part of a date, or none" d [date!]]
	date1:  ["make a date from its parts" year [integer!] month [integer!] day [integer!] time [time! none!]]
	xdev:      ["return the id of the device the extension registered"]
	xdev-poll: ["return how many times that device has been polled"]
	xdev-err:  ["try to register that device again; returns the RDR_ code" size [integer!] "REBDEV size to claim, 0 = the real one"]
	xdev-open:   ["open the test device for a port" port [port!]]
	xdev-close:  ["close the test device for a port" port [port!]]
	xdev-read:   ["read from the test device" port [port!]]
	xdev-forbid: ["try to drive a built-in device; returns the result code"]
	xdev-emit:   ["arm the device to produce N read events" count [integer!]]
	xbad:        ["return the integer arg with the given raw RXT type code" code [integer!]]
	xnocmd:      ["return RXR_NO_COMMAND, as the dispatcher does for an unknown index"]
	xvec:        ["return the vector with its element type code replaced" v [vector!] code [integer!]]
	xvsi:        ["element size of a vector of structs (none if no element n); sets byte 0 of it to 42" v [vector!] n [integer!]]
	xvshape:     ["shape of a vector as the extension sees it (RXI_VECTOR_VIEW_ROWS/COLS)" v [vector!]]
	xmkvs:       ["make a vector of structs of the given struct's spec (none on failure)" proto [struct!] cols [integer!] rows [integer!]]
	xstrux:      ["return the struct with its offset (and spec id) replaced" val [struct!] offset [integer!] /as "take the spec id of another struct" other [struct!] /id num [integer!]]
	xtup:        ["return the tuple with its length byte replaced" t [tuple!] len [integer!]]
	xsym:        ["return the word with its symbol id replaced" w [word!] sym [integer! none!]]
	xhnd:        ["return the handle with its type replaced" hnd [handle!] /type sym [word!]]
	xkeep:       ["remember a handle, or return the remembered one when none" hnd [handle! none!]]
	xpost:       ["queue an event carrying the given handle; returns RL_Event's result" code [integer!] hnd [handle!]]
	xform:       ["form or mold a value through RL_Form_Value" value /mold /limit n [integer!] /append "append to the given string" into [string!]]
	xreg:        ["register a handle type with an older, same or newer spec layout" name [string!] layout [integer!] "0 older, 1 same, 2 newer unset, 3 newer set, 4 other size, 5 other callback"]
	xinfo:       ["true when RL_Struct_Info writes no more than it is given" val [struct!]]
	callx:       ["call a function sync; returns 0 or the RXE_ error code" context [object!] word [word!]]
	callav:      ["async callback with one argument of any type" context [object!] word [word!] arg]
	callst:      ["async callback with a static (not allocated) cbi" context [object!] word [word!]]
	callst?:     ["whether the static callback was finished (RXC_DONE)"]
	xget:        ["RXT code of the n-th value of a block, as RL_Get_Value reports it" blk [block!] n [integer!]]
	xdt:         ["RXT code of a datatype" t [datatype!]]
	xdtr:        ["datatype of an RXT code" code [integer!]]
	xts:         ["typeset round trip, optionally adding an RXT code" ts [typeset!] /add code [integer!]]
	xmoney:      ["money round trip, or as decimal" m [money!] /dec]
	xtomoney:    ["decimal to money" d [decimal!]]
	xerr:        ["error round trip, or its id field read by RL_Get_Field" e [error!] /id]
	xobjerr:     ["return an object labelled as an error" o [object!]]
	xsetv:       ["RL_Set_Value of an integer at an absolute index; returns its result" s [block! map! hash!] n [integer!] v [integer!]]
	xas:         ["return the series relabelled with the given RXT code" s [block! map! hash!] code [integer!]]
	xraise:      ["raise the given error (or an object labelled as one) with RXR_ERROR_VALUE" e [error! object!]]
	xerrid:      ["raise a catalog error by type and id names (none if it cannot be made)" type [string!] id [string!] /with arg]
	xrange:      ["raise out-of-range for its argument with RETURN_ERROR_ID" n [integer!]]
	xdo:         ["evaluate a block via RL_Do_Block (a raised error comes back as a value)" blk [block!] /code "return RL_Do_Block's type code instead"]
	xdostr:      ["evaluate a string with RL_Do_String" str [string!] /code "return the type code"]
	xbadargs:    ["return RXR_BAD_ARGS with a message"]
	xwide:       ["length and first unit of a string as RL_Get_String gives it" s [string!] /wide "ask for a wide string"]
	xgetc:       ["character at a byte index, with the next index (none if none starts there)" s [string!] n [integer!]]
	xsetc:       ["store a character at a byte index; returns the next index, or none if refused" s [string!] n [integer!] c [char!]]
	xcsreg:      ["register a variant of the FNV checksum spec; true when accepted" name [string!] variant [integer!] "0 same, 1 other spec, 2 bad size, 3 block < digest, 4 unknown field, 5 replace"]
	xcireg:      ["register a variant of the toy cipher spec; true when accepted" name [string!] variant [integer!] "0 same, 1 other spec, 2 bad key size, 3 key too long, 4 no finish, 5 unknown field"]
	xrand:       ["return a binary of N secure random bytes from the host" length [integer!]]
	xmap:        ["make a map from a block of key/value pairs with RL_Make_Map and RL_Map_Put" blk [block!] /case "compare keys case-sensitively"]
	xmapput:     ["put a key into a map with RL_Map_Put; returns its result code" m [map!] key val /case "compare keys case-sensitively"]
	xmapget:     ["get a key's value from a map with RL_Map_Get (none if not found)" m [map!] key /case "compare keys case-sensitively" /code "return RL_Map_Get's result code instead"]
	xword:       ["word of a string's exact spelling (RL_Map_Word)" s [string!] /canon "its canonical id instead (RL_Word_Canon)"]
	xwordsym:    ["word at a 0-based index of a block, map or object (field index), spelled as there (RL_Get_Word_Sym); none if not a word" s [block! map! object!] n [integer!] /canon "its canonical id instead (RL_Word_Canon)"]
	xfieldsym:   ["name of an object's field (1-based), spelled as there (RL_Get_Field_Sym); none past the last" o [object!] n [integer!]]
	xstructid:   ["id of a struct spec registered by name (RL_Struct_Id); 0 if none" name [word!]]
	xstructmake: ["make a struct of a registered spec id (RL_Make_Struct)" id [integer!]]
]

;; ---------------------------------------------------------------------------
;; Module body. Previously a C string literal with escaped newlines - as a
;; block it is ordinary Rebol code that an editor can indent and check.
mezzanine: [
	a: b: c: d: e: g: h: k: m: o: x: y: t: ts: pt: vs: dst: cb-res: err: s2: s3: cx: ct: sid: none
	i: make image! 2x2
	s: make struct! [a [uint8!]]
	;; Nested struct - `n/b` is a VIEW into n's data at a non-zero offset,
	;; so its size can only come from the specification.
	n: make struct! [a [uint8!] b [struct! [c [uint32!] d [uint32!]]]]
	;; Elements of 8 bytes - a vector of them has fewer elements than bytes,
	;; which is what a struct view into it must not be confused by.
	u: make struct! [c [uint32!] d [uint32!]]
	uv: none
	;; A `rebval!` field makes t-struct flag the spec MARK|PROTECTED: the
	;; data now holds real Rebol values which the GC walks, so raw byte
	;; writes from an extension would corrupt them.
	p: make struct! [a [uint8!] v [rebval!]]
	q: none
	;; Array fields. `a` maps to a vector on the Rebol side, `w` is a block
	;; of words (no vector equivalent), `r` holds three Rebol values which
	;; the GC must mark individually.
	v: make struct! [a [int32! [4]] b [uint8!]]
	w: make struct! [n [word! [2]]]
	r: make struct! [v [rebval! [3]]]
	;; Plain data larger than `p` - a spec holding values must not be put on it.
	big: make struct! [b [uint8! [64]]]
	seen: z: dev-id: dev-polls: port: evt: none

	;; The Rebol-facing half of the port lives here, in the extension's own
	;; mezzanine - the actor calls commands, and those reach the device
	;; through RL_Port_State + RL_Do_Device.
	sys/make-scheme [
		title: "XTest device"
		name:  'xtest
		actor: object [
			open:  func [port] [xdev-open port]
			close: func [port] [xdev-close port]
			read:  func [port] [xdev-read port]
		]
	]

	;; The command frame has 15 slots; every argument, refinement and
	;; refinement argument takes one. Built here because `command` is in
	;; scope only while the module body evaluates.
	c15:  try [command [a1 a2 a3 a4 a5 a6 a7 a8 a9 a10 a11 a12 a13 a14 a15]]
	c16:  try [command [a1 a2 a3 a4 a5 a6 a7 a8 a9 a10 a11 a12 a13 a14 a15 a16]]
	c16r: try [command [a1 a2 a3 a4 a5 a6 a7 a8 a9 a10 a11 a12 a13 a14 /r a15]]

	;; --- test runner ------------------------------------------------------
	;; Every test is a block which must return TRUE - anything else (false,
	;; none, another value or an error) is a failure. A test preceded by the
	;; #skip issue is counted, but not run.
	test-count: fail-count: skip-count: 0
	failed: none

	;; (FUNC, not FUNCTION - the counters are module words, not locals)
	run-tests: func [tests [block!] /local r skip?] [
		skip?: false
		foreach blk tests [
			either issue? blk [skip?: blk = #skip][
				test-count: test-count + 1
				either skip? [
					skip-count: skip-count + 1
					print [as-purple "skip" mold/flat blk]
				][
					r: try blk
					either all [logic? :r r] [
						print [as-green "ok  " mold/flat blk]
					][
						fail-count: fail-count + 1
						append/only failed blk
						print [as-red "FAIL" mold/flat blk as-yellow "->" mold/flat/part :r 200]
					]
				]
				skip?: false
			]
		]
	]

	summary: does [
		print ajoin [lf as-yellow "-----------------------------------------------------------------------------"]
		print [
			"tests:" test-count
			as-green ajoin ["passed: " test-count - fail-count - skip-count]
			either fail-count > 0 [as-red ajoin ["failed: " fail-count]][ajoin ["failed: " fail-count]]
			as-purple ajoin ["skipped: " skip-count]
		]
		if fail-count > 0 [
			print as-red ajoin ["^/Failed tests:^/  " mold/flat failed]
		]
		print ""
		quit/return either fail-count > 0 [1][0]
	]

	xtest: does [
		test-count: fail-count: skip-count: 0
		failed: copy []
		run-tests [
			[handle? x: hob1 #{0102}]
			[all [#{0102} = x/data  2 = x/length  integer? x/id]]
			[x/id: 2  2 = x/id]
			;; The length is read-only.
			[error? try [x/length: 3]]
			[2 = hob2 x]

			;; Sometimes a handle may depend on another handle - this simulates it.
			;; (the reference must also survive a collection)
			[y: hob1/with #{00} x  x: none  recycle  all [block? y/data  2 = y/data/2/id]]
			;; Manually releasing a handle...
			[release y  none? y/data]

			;; --- QUERY of a context handle ---------------------------------
			;; The registered fields are listed after handle-info's own...
			[x: hob1 #{0102}  [type id data length] = query x none]
			[[type id data length] = words-of x]
			;; ...and read through the handle's get_path.
			[x/id: 5  5 = query x 'id]
			[[id: 5 length: 2] = query x [id length]]
			[[5 2] = query x [:id :length]]
			[o: query x object!  all [o/type = 'xtest  o/id = 5  o/data = #{0102}  o/length = 2]]
			[error? try [query x 'nope]]
			;; A released handle keeps its fields, which read as none.
			[release x  o: query x object!  all [o/type = 'xtest  none? o/id  none? o/length]]
			;; A handle type with no fields keeps the standard info.
			[[type] = query hndl1 none]
			[o: query hndl1 object!  o/type = 'xtest_plain]

			;; --- QUERY fields the handle cannot give --------------------
			;; A released context lists its fields as none in every form...
			[x: hob1 #{01}  release x  none? query x 'id]
			[b: query x [id length]  all [b = [id: #(none) length: #(none)]  none? b/2  none? b/4]]
			[[#(none) #(none)] = query x [:id :length]]
			;; ...while a word it does not list stays an error.
			[error? try [query x 'nope]]
			;; A data handle answers only for `type`.
			['xtest_plain = query hndl1 'type]
			[[type: xtest_plain] = query hndl1 [type]]
			[error? try [query hndl1 'foo]]
			[error? try [query hndl1 [type foo]]]

			[handle? h: hndl1]
			[integer? hndl2 h]
			[0 = xarg0]
			[111 = xarg1 111]
			[1.1 = xarg1 1.1]
			["test" = xarg1 {test}]
			[[1 2 3] = xarg1 [1 2 3]]
			[10-Sep-2010 = xarg1 10-Sep-2010]
			[10-Sep-2010/1:12 = xarg1 10-Sep-2010/1:12]
			[1:12 = xarg1 1:12]
			[1:12 = date0 10-Sep-2010/1:12]
			[none? date0 10-Sep-2010]
			[25-Sep-2026 = date1 2026 9 25 none]
			[25-Sep-2026/1:12 = date1 2026 9 25 1:12]
			[d: date1 2026 9 25 none  none? d/time]
			[222 = xarg2 111 222]
			[word? xword0]
			['system = xword1 {system}]
			[system/version = xobj1 system 'version]
			;; (prints the fields)
			[not error? try [xobj2 system]]

			;; Just an example context. Normally this would be your own
			;; object holding your own functions.
			;; (the callbacks get 123 as their argument)
			[-123 = calls lib 'negate]
			[(sine 123) = calls lib 'sine]
			[t: img0  all [image? t  2x3 = t/size]]
			[c: do-commands [a: xarg0 b: xarg1 333 xobj1 system 'version]  all [a = 0  b = 333  c = system/version]]
			;; Each command run by CEC0 gets the context; outside of it there is none.
			[cec0 [a: cec1 b: cec1 c: cec1]  all [integer? a  a >= 0  a < b  b < c]]
			[-1 = cec1]

			;; Shaped and plain vectors - vec0 reports the byte size,
			;; vec1 the element count taken from the packed info.
			[6 = vec0 make vector! [integer! 16 [1 2 3]]]
			[3 = vec1 object [v: make vector! [integer! 16 [1 2 3]]]]
			[4 = vec0 #(u8! [1 2 3 4])]

			;; (prints the type ids)
			[not error? try [blk1 [read %img /at 1]]]
			[string? str0]

			;; https://github.com/Oldes/Rebol-issues/issues/1809
			[image? echo i]
			[i = echo i]
			[loop 1 [i = echo i]]

			;; https://github.com/Oldes/Rebol3/issues/2765
			[map? echo make map! []]
			[m: make map! [a 1]  same? m echo m]

			;; https://github.com/Oldes/Rebol-issues/issues/2536
			[same? s echo s]

			[{foo} == path %foo]

			[struct? stru s]
			;; The returned struct must be the same value, not a copy.
			[same? s stru s]
			;; A nested view must report ITS OWN size (8), not the bytes
			;; left in the root data series, and must round-trip with its
			;; offset intact.
			[struct? stru n/b]
			[same? n/b stru n/b]
			;; Bumping the first byte of the view must land inside `b`,
			;; i.e. touch b/c and leave a alone.
			[n/a: 10 n/b/c: 0 stru n/b  [10 1] = reduce [n/a n/b/c]]
			
			;; Reading a marked/protected struct is allowed...
			[q: "held by the struct"  p/a: 1  p/v: q  struct? stru/read p]
			;; ...writing into it must be refused, not silently done.
			[error? try [stru p]]
			;; ...and the refusal must leave the data untouched.
			[1 = p/a]
			;; ...and the held value must survive a collection, which is
			;; the whole reason the flag exists.
			[recycle same? q p/v]

			;; An extension can instantiate any spec already registered in
			;; system/catalog/structs - a fresh struct, not a view into the
			;; one it was given.
			[t: stru0 s  all [struct? t  not same? t s  zero? t/a]]
			;; The data start zeroed, so a nested field is usable at once...
			[t: stru0 n  t/b/c: 42  [0 42] = reduce [t/a t/b/c]]
			;; ...and a `rebval!` field reads as none, because a zeroed slot
			;; is END ("never set") rather than a garbage value the GC would
			;; try to mark.
			[t: stru0 p  none? t/v]
			;; The new struct must survive a collection on its own.
			[t: stru0 p  recycle  t/v: q  recycle  same? q t/v]

			;; The C side must reach every element at the right stride, and
			;; `b` after the array must be left alone.
			[v/a: [1 2 3 4]  v/b: 200  [10 200] = reduce [strua v 'a  v/b]]
			;; A negative element proves the type is honoured, not just the width.
			[v/a: [1 -2 3 -4]  -2 = strua v 'a]
			;; Unknown field and non-array field are refused, not guessed at.
			[error? try [strua v 'nope]]
			[error? try [strua v 'b]]
			;; A word! array has no vector equivalent - the extension must
			;; refuse it rather than sum raw symbol ids.
			[w/n: [alpha beta]  error? try [strua w 'n]]
			;; A struct view into a vector of structs - its data series is the
			;; vector's, whose tail counts elements, not bytes.
			[uv: make vector! [:u [1 2 3 4]]  struct? stru/read uv/1]
			[same? uv/2 stru uv/2]
			;; Bumping the first byte of the second element must land there,
			;; so the view's offset is in bytes too.
			[[1 4] = reduce [uv/1/c uv/2/c]]

			;; Every element of a rebval! array must be marked, including the
			;; last one - an off-by-one in Mark_Struct_Fields would show only
			;; here.
			[q: "first"  z: "last"  r/v: reduce [q 'middle z]  3 = length? r/v]
			[recycle  all [same? q first r/v  same? z last r/v]]
			;; ...and the same through a struct the extension created.
			[t: stru0 r  t/v: reduce [q 'middle z]  recycle  same? z last t/v]

			;; --- event! as a command argument -----------------------------
			;; An event fits whole into the argument slot, so it crosses by
			;; value: no series behind it and nothing for the GC to follow.
			[e: make event! [type: 'down offset: 10x20]  integer? evt0 e]
			[(indexz? find system/catalog/event-types 'down) = evt0 e]
			;; The packed XY field must survive the crossing intact.
			[10x20 = evt1 e]
			;; ...and an event built on the C side must come back as an event!,
			;; which is what the new Reb_To_RXT / RXT_To_Reb entries decide.
			[event? evt2 (indexz? find system/catalog/event-types 'down) 30x40]
			[30x40 = evt1 evt2 (indexz? find system/catalog/event-types 'down) 30x40]
			;; An event with no offset (e.g. built from `key:`) must report none, not
			;; a stale or zeroed pair.
			[none? evt1 make event! [type: 'key key: #"a"]]
			;; An untyped argument must carry it too, not silently become unset.
			[event? echo e]
			[equal? e echo e]

			;; --- events carrying a context handle -------------------------
			;; The event names one of the extension's own handles; the handle
			;; keeps the state, so there is one meaning for the payload.
			[x: hob1 #{0102}  e: evt3 (-1 + index? find system/catalog/event-types 'click) x  event? e]
			[same? x e/source]
			;; The C side must read back the same handle it was given.
			[same? x evt4 e]
			;; A handle event belongs to no port - this must be none, not a
			;; REBREQ read out of the handle context.
			[none? e/port]
			;; The event keeps the handle alive across a collection...
			[recycle  2 = hob2 e/source]
			;; ...and the handle is still usable through its own accessors.
			[recycle  binary? e/source/data]
			;; A released handle reads as none rather than a recycled context.
			[release x  none? e/source]

			;; --- event type codes -----------------------------------------
			;; A named type round-trips as its word...
			[e: make event! [type: 'down]  'down = e/type]
			[e: make event! [type: 'named-key]  'named-key = e/type]
			;; ...a reserved slot has no name, so the code is reported plainly...
			[e: make event! [type: 50]  50 = e/type]
			;; ...and so does a type past the catalog, which is what an
			;; extension defines its own events in.
			[e: make event! [type: 200]  200 = e/type]
			;; The C side sees exactly the code that was set, named or not.
			[200 = evt0 make event! [type: 200]]
			;; Out of range is refused rather than truncated into the byte.
			[error? try [make event! [type: 300]]]

			;; A word in the code slot round-trips as that word...
			[e: make event! [type: 'menu-select code: 'quit]  'quit = e/code]
			;; ...an integer still reads as an integer...
			[e: make event! [type: 'change code: 42]  42 = e/code]
			;; ...and setting one replaces the other rather than being read as both.
			[e/code: 'reset  'reset = e/code]
			[e/code: 7       7 = e/code]
			;; A symbol in `data` is not an offset.
			[none? evt1 make event! [type: 'menu-select code: 'quit]]

			;; --- device registration -------------------------------------
			;; The extension added a device to the host device table. Any
			;; positive id means a slot was assigned; a failure would be one
			;; of the negative RDR_ codes.
			[dev-id: xdev  all [integer? dev-id  dev-id > 0]]
			;; The same device must not go in twice - it has one pending list.
			[-2 = xdev-err 0]
			;; A caller built against a different REBDEV layout is refused.
			[-3 = xdev-err 1]
			;; Neither refusal may consume a slot, so the id is unchanged.
			[dev-id = xdev]

			;; RDO_AUTO_POLL makes the host poll the device from OS_Wait even
			;; with nothing pending. This is what lets an extension pump an OS
			;; event queue during WAIT - the reason for registering at all.
			[dev-polls: xdev-poll  wait 0.1  xdev-poll > dev-polls]

			;; --- port! as a command argument ------------------------------
			;; A port's payload is its object frame (VAL_PORT == VAL_OBJ_FRAME),
			;; so it crosses as RXE_OBJECT and must come back as the same port,
			;; not a copy and not a plain object.
			[port? echo system/ports/system]
			[same? system/ports/system echo system/ports/system]
			;; ...and the frame the extension receives must be readable.
			[object? xobj1 system/ports/system 'spec]

			;; --- port scheme over the registered device -------------------
			;; A scheme defined entirely in extension mezzanine, reaching a
			;; device the extension registered itself.
			[port: open [scheme: 'xtest]  port? port]
			;; The request went through the device's own command table, so
			;; READ reports the poll count Read_XTest put in req->actual.
			[integer? read port]
			;; Closing makes the device refuse further reads, which proves
			;; RDC_OPEN/RDC_CLOSE reached it rather than being no-ops.
			[close port  error? try [read port]]
			;; A built-in device must be refused - its scheme applies the
			;; security policy, and an extension must not route around it.
			[-1 = xdev-forbid]

			;; --- port events ---------------------------------------------
			;; The device posts EVT_READ from its poll callback; WAIT must
			;; deliver it to this port's own awake, with event/port resolving
			;; back to the port the request belongs to.
			[
				evt: none
				port: open [scheme: 'xtest]
				port/awake: func [event] [
					evt: reduce [event/type same? event/port port]
					true
				]
				xdev-emit 1
				wait 0.2
				close port
				evt = reduce ['read true]
			]

			;; --- invalid return type codes --------------------------------
			;; A valid code still works - 5 is RXT_INTEGER.
			[5 = xbad 5]
			;; RXT_END, the type of a forgotten RXA_TYPE, must not leak out
			;; as an END value...
			[error? try [xbad 0]]
			;; ...nor an unused slot, nor a code past the tables.
			[e: try [xbad 9]  all [error? e  e/id = 'bad-return-type  e/arg1 = 9]]
			[error? try [xbad 200]]
			;; DO-COMMANDS returns through its own path and must refuse too.
			[error? try [do-commands [xbad 9]]]
			[error? try [do-commands [xbad 0]]]
			;; --- errors from commands run by DO-COMMANDS ------------------
			;; A command's RXR_ERROR must surface as an error carrying its
			;; message, not be swallowed into unset.
			[h: hndl1  e: try [do-commands [hob2 h]]  all [error? e  e/arg1 = "Invalid XTest handle!"]]
			;; The same command called directly must fail the same way.
			[e: try [hob2 h]  all [error? e  e/arg1 = "Invalid XTest handle!"]]
			;; --- unknown command ------------------------------------------
			;; RXR_NO_COMMAND must be an error, not a silent unset...
			[e: try [xnocmd]  all [error? e  e/id = 'bad-command]]
			;; ...also when run by DO-COMMANDS.
			[e: try [do-commands [xnocmd]]  all [error? e  e/id = 'bad-command]]

			;; --- command frame limit --------------------------------------
			;; 15 slots fit...
			[command? :c15]
			;; ...16 do not, and are refused when made, not when called...
			[all [error? :c16  c16/id = 'bad-func-def]]
			;; ...also when a refinement takes the 16th slot.
			[all [error? :c16r  c16r/id = 'bad-func-def]]

			;; --- LOAD-EXTENSION/dispatch ----------------------------------
			;; Boot only - after it, any handle would be called as a C function.
			[e: try [load-extension/dispatch #{} hndl1]  all [error? e  e/id = 'invalid-arg]]
			;; ...including a real C function of another signature.
			[error? try [load-extension/dispatch #{} system/codecs/text]]

			;; --- vectors coming back from an extension --------------------
			;; Unchanged, or reinterpreted at the same width, is fine...
			[v: make vector! [uint8! [1 2 3]]  same? v xvec v 4]
			[[1 2 3] = to block! xvec v 0]              ;; int8! view of the same bytes
			;; ...a wider element type would read past the data...
			[error? try [xvec v 3]]                      ;; int64! over 3 bytes
			;; ...float8!/float16! have no accessors at all...
			[error? try [xvec v 8]]
			[error? try [xvec v 9]]
			;; ...a numeric vector is not a vector of structs...
			[error? try [xvec v 12]]
			;; ...and codes past VTSTRUCT mean nothing.
			[error? try [xvec v 13]]
			;; A real vector of structs passes through untouched.
			[same? uv xvec uv 12]

			;; --- shape of a vector view ----------------------------------
			;; The extension sees the shape `shape` reports...
			[m: make vector! [u8! 3x2 [1 2 3 4 5 6]]  m/shape = xvshape m]
			;; ...a view not at the head is one row...
			[t: next m    t/shape = xvshape t]
			[t: skip m 3  t/shape = xvshape t]
			;; ...an empty one too...
			[t: tail m    t/shape = xvshape t]
			[0x1 = xvshape #(u8! [])]
			[6x1 = xvshape #(u8! [1 2 3 4 5 6])]
			;; ...and the rows still travel with the value, so the head of a
			;; view passed through an extension is shaped again.
			[t: head echo next m  3x2 = t/shape]

			;; --- elements of a vector of structs --------------------------
			[pt: make struct! [x [uint8!] y [uint8!]]  vs: make vector! [:pt 3]  2 = xvsi vs 1]
			;; The data pointer is the element's - counted from the index.
			[vs/2/x = 42]
			[xvsi next vs 1  vs/3/x = 42]
			[0 = vs/1/x]
			;; No element n, or not a vector of structs.
			[none? xvsi vs 3]
			[none? xvsi make vector! [uint8! 3] 0]

			;; --- structs coming back from an extension --------------------
			;; Unchanged it is the same value...
			[same? s xstrux s 0]
			;; ...a view past its data is refused...
			[error? try [xstrux s 1]]
			;; ...so is an unknown specification (it used to become none)...
			[error? try [xstrux/id s 0 12345]]
			;; ...and a spec holding Rebol values on plain data, which the GC
			;; would otherwise mark byte by byte.
			[error? try [xstrux/as big 0 p]]
			;; A value-holding struct on its own data passes through.
			[same? p xstrux p 0]

			;; --- tuples and words coming back from an extension -----------
			;; A shorter length is a legal tuple...
			[1.2.3.4 = xtup 1.2.3.4.5 4]
			;; ...a length past the 12 tuple bytes is not.
			[error? try [xtup 1.2.3 13]]
			[error? try [xtup 1.2.3 255]]
			;; An unchanged word round-trips...
			['system = xsym 'system none]
			;; ...a symbol id outside the word table is refused.
			[error? try [xsym 'system 0]]
			[error? try [xsym 'system 2000000000]]

			;; --- handles coming back from an extension --------------------
			;; Unchanged, a context handle is the same value...
			[x: hob1 #{01}  same? x xhnd x]
			;; ...but not when it claims another handle type...
			[error? try [xhnd/type x 'foo]]
			;; ...a released handle is still a valid reference...
			[release x  handle? xhnd x]
			;; ...while a hob freed by the GC must not come back. A new hob
			;; is born marked (USE_HOB), so it survives one collection - the
			;; second one frees it. (Nothing else may hold this handle, and no
			;; handle may be made between RECYCLE and the call, or its node
			;; could be reused.)
			[t: hob1 #{01}  xkeep t  t: none  recycle recycle  error? try [xkeep none]]

			;; --- events queued by an extension ----------------------------
			;; An event about a released handle has no recipient: it must be
			;; dropped, not queued with a stale context in it.
			[
				x: hob1 #{01}  release x
				k: length? system/ports/system
				xpost (-1 + index? find system/catalog/event-types 'click) x
				k = length? system/ports/system
			]

			;; --- RL_Form_Value -------------------------------------------
			["1 2" = xform [1 2]]
			["[1 2]" = xform/mold [1 2]]
			;; The flags combine: mold and append at once.
			[dst: copy "x: "  "x: [1 2]" = xform/mold/append [1 2] dst]
			;; A cut ends with dots, an exact fit does not...
			["abc..." = xform/limit "abcdef" 3]
			["abc" = xform/limit "abc" 3]
			;; ...and a cut never splits a UTF-8 sequence (ž is 2 bytes).
			["ž..." = xform/limit "žluť" 2]
			["..." = xform/limit "žluť" 1]

			;; --- structs of another layout --------------------------------
			;; A spec from an older extension (no `mold`) is accepted...
			[xreg "xt-reg-old" 0]
			[xreg "xt-reg-same" 1]
			;; ...so is a newer one, as long as nothing unknown is set...
			[xreg "xt-reg-new" 2]
			;; ...but not when the extension relies on a field we lack.
			[not xreg "xt-reg-newer" 3]
			;; RL_Struct_Info writes no more than the caller has room for.
			[xinfo s]

			;; --- handle type registration ---------------------------------
			;; The same spec again is the same registration...
			[xreg "xt-reg-same" 1]
			;; ...another spec under the same name is refused, not ignored -
			;; a different size or a different callback alike...
			[not xreg "xt-reg-same" 4]
			[not xreg "xt-reg-same" 5]
			;; ...and the refusal is a result, not an error from inside the
			;; extension.
			[not error? try [xreg "xt-reg-same" 4]]
			;; There is no limit of 64 types any more...
			[k: true  repeat j 70 [unless xreg ajoin ["xt-many-" j] 1 [k: false]]  k]
			;; ...and types registered before the table grew still work.
			[x: hob1 #{0102}  all [2 = x/length  #{0102} = x/data]]

			;; --- sync callbacks that fail ---------------------------------
			;; A working callback reports no error...
			[0 = callx lib 'negate]
			;; ...an error comes back to the extension as RXE_FAILED (4), and
			;; the command returns normally - nothing unwound its C frames...
			[t: object [f: func [x] [1 / 0]]  4 = callx t 'f]
			;; ...an escaping THROW is RXE_THROWN (5)...
			[t: object [f: func [x] [throw x]]  5 = callx t 'f]
			;; ...and a result extensions cannot receive is RXE_BAD_RESULT (6).
			[t: object [f: func [x] [:print]]  6 = callx t 'f]
			;; The interpreter is in a sane state afterwards.
			[3 = (1 + 2)]

			;; --- async callbacks and the GC -------------------------------
			;; The object holding the function is referenced only by the
			;; queued callback - it must survive a collection...
			[
				cb-res: none
				calla object [print: func [x] [cb-res: x]] 'print
				recycle recycle
				wait 0.1
				cb-res = 1234
			]
			;; ...and so must a series passed only as its argument.
			[
				cb-res: none
				callav object [f: func [s] [cb-res: s]] 'f append copy "ab" "c"
				recycle recycle
				wait 0.1
				cb-res = "abc"
			]

			;; --- errors in async callbacks --------------------------------
			;; The error reaches the code waiting for events...
			[
				callst object [f: func [x] [1 / 0]] 'f
				e: try [wait 0.1]
				all [error? e  e/id = 'zero-divide]
			]
			;; ...and the cbi was finished anyway (an allocated one is freed
			;; on the same path).
			[callst?]
			;; A callback which succeeds is finished as well.
			[callst object [f: func [x] [x]] 'f  wait 0.1  callst?]

			;; --- vectors of structs made by an extension ------------------
			[v: xmkvs pt 3 1  all [vector? v  3 = length? v  struct? v/1  0 = v/3/y]]
			;; Elements are views of the vector's data...
			[v/2/x: 5  5 = v/2/x]
			;; ...and the extension sees them like any vector of structs.
			[2 = xvsi v 0]
			;; Shaped: 2 rows of 3 elements.
			[v: xmkvs pt 3 2  6 = length? v]
			;; An empty one is fine, bad arguments are not...
			[v: xmkvs pt 0 1  all [vector? v  empty? v]]
			[none? xmkvs pt -1 1]
			[none? xmkvs pt 3 0]
			;; ...nor a spec holding Rebol values (the vector's data is raw).
			[none? xmkvs make struct! [r [rebval!]] 3 1]

			;; --- values of a type extensions cannot receive ---------------
			;; They are no longer reported as 0, which means "past tail"...
			[63 = xget reduce [:print] 0]
			[0 = xget [] 0]
			[5 = xget [1] 0]                ;; RXT_INTEGER
			;; ...so a block can be walked past them.
			[24 = xget reduce [:print "a"] 1]

			;; --- datatype! and typeset! -----------------------------------
			[5 = xdt integer!]
			[integer! = xdtr 5]
			[24 = xdt string!]
			;; A type with no RXT code arrives as RXT_UNSUPPORTED...
			[63 = xdt function!]
			;; ...which, like END or a hole, is not a datatype an extension may return.
			[error? try [xdtr 63]]
			[error? try [xdtr 0]]
			[error? try [xdtr 9]]
			;; Typesets round trip...
			[number! = xts number!]
			[(make typeset! [integer! string!]) = xts/add make typeset! [integer!] 24]
			;; ...also with types without an RXT code - as a superset.
			[ts: xts any-function!  all [find ts function! find ts native! find ts op!]]

			;; --- money! ---------------------------------------------------
			;; Passed whole - no precision lost on the way through...
			[$1.25 = xmoney $1.25]
			[$12345678901234.567 = xmoney $12345678901234.567]
			[$-0.01 = xmoney $-0.01]
			;; ...and converted to and from decimal on request.
			[1.25 = xmoney/dec $1.25]
			[$-3.5 = xtomoney -3.5]

			;; --- error! ---------------------------------------------------
			;; Round trip...
			[e: xerr try [1 / 0]  all [error? e  e/id = 'zero-divide]]
			;; ...its fields read like an object's...
			['zero-divide = xerr/id try [1 / 0]]
			;; ...and RL_Get_Value reports it as RXT_ERROR (51).
			[51 = xget reduce [try [1 / 0]] 0]
			;; A plain object is not an error.
			[e: try [xobjerr object [a: 1]]  all [error? e  e/id = 'bad-return-type]]

			;; --- map! and hash! -------------------------------------------
			;; Reported as their own types...
			[39 = xget reduce [make map! [a 1]] 0]
			[38 = xget reduce [make hash! [a 1]] 0]
			;; ...a value of an existing key may be set...
			[m: make map! [a 1 b 2]  0 = xsetv m 1 10]
			[10 = m/a]
			;; ...but not a key, an append, or a removed key's value.
			[-1 = xsetv m 0 5]
			[-1 = xsetv m 4 5]
			[remove/key m 'a  -1 = xsetv m 1 5]
			;; A hash! drops its table, so lookups see the change.
			[h: make hash! [a 1 b 2]  0 = xsetv h 2 7]
			[all [none? select h 'b  2 = select h 7]]
			;; Protected series are refused; plain blocks still append.
			[-1 = xsetv protect [1 2] 0 5]
			[b: [1 2]  all [1 = xsetv b 2 3  b = [1 2 3]]]
			;; A map stays a map, and nothing else becomes one.
			[map? xas make map! [a 1] 39]
			[error? try [xas make map! [a 1] 32]]
			[error? try [xas [a 1] 39]]
			[hash? xas [a 1] 38]

			;; --- errors raised as values ----------------------------------
			;; The extension's error comes out as it is...
			[e: try [xraise try [1 / 0]]  all [error? e  e/id = 'zero-divide]]
			;; ...also through DO-COMMANDS (its args are not evaluated - only
			;; words are resolved, so the error is made first)...
			[err: try [1 / 0]  e: try [do-commands [xraise err]]  e/id = 'zero-divide]
			;; ...while an object is not an error.
			[e: try [xraise object [a: 1]]  e/id = 'bad-return-type]
			;; A string error from a command whose first arg is an error! is
			;; still a string error (the slot type is not looked at).
			[h: hndl1  e: try [hob2 h]  e/id = 'command-fail]

			;; --- catalog errors made by an extension ----------------------
			[e: try [xerrid "math" "zero-divide"]  all [error? e  e/type = 'math  e/id = 'zero-divide]]
			[e: try [xerrid/with "script" "invalid-arg" 42]  all [e/id = 'invalid-arg  e/arg1 = 42]]
			;; The error points at the command which raised it.
			[e: try [xrange 7]  all [e/id = 'out-of-range  e/arg1 = 7  did find e/where 'xrange]]
			;; What cannot be made: unknown names, an id of another category,
			;; the category's own fields, and throws.
			[none? xerrid "script" "no-such-id"]
			[none? xerrid "nonsense" "invalid-arg"]
			[none? xerrid "math" "invalid-arg"]
			[none? xerrid "math" "type"]
			[none? xerrid "throw" "halt"]

			;; --- RL_Do_Block ----------------------------------------------
			[3 = xdo [1 + 2]]
			[5 = xdo/code [1 + 2]]                ;; RXT_INTEGER
			;; An error comes back to the extension, not past it...
			[e: xdo [1 / 0]  all [error? e  e/id = 'zero-divide]]
			[-51 = xdo/code [1 / 0]]              ;; -RXT_ERROR
			;; ...and so does an escaping throw.
			[e: xdo [throw 1]  all [error? e  e/id = 'throw]]
			;; A result extensions cannot receive is reported as such.
			[63 = xdo/code [:print]]
			;; The interpreter is in a sane state afterwards.
			[3 = (1 + 2)]

			;; --- RL_Do_String ---------------------------------------------
			[3 = xdostr "1 + 2"]
			[5 = xdostr/code "1 + 2"]               ;; RXT_INTEGER
			;; A raised error comes back to the extension...
			[e: xdostr "1 / 0"  all [error? e  e/id = 'zero-divide]]
			[-51 = xdostr/code "1 / 0"]             ;; -RXT_ERROR
			;; ...while an error which is only the result is not raised.
			[51 = xdostr/code "try [1 / 0]"]
			;; It must not take over the caller's TRY: an error raised after
			;; it is still caught here (it used to end the whole script).
			[e: try [xdostr "1 + 2"  1 / 0]  all [error? e  e/id = 'zero-divide]]
			[e: try [xdostr "1 / 0"  1 / 0]  all [error? e  e/id = 'zero-divide]]

			;; --- RXR_BAD_ARGS ---------------------------------------------
			;; Bad arguments are told apart from other failures by the id...
			[e: try [xbadargs]  all [error? e  e/id = 'invalid-arg  e/arg1 = "count must be positive"]]
			;; ...also through DO-COMMANDS...
			[e: try [do-commands [xbadargs]]  e/id = 'invalid-arg]
			;; ...while RXR_ERROR stays command-fail.
			[h: hndl1  e: try [hob2 h]  e/id = 'command-fail]

			;; --- RL_Get_String --------------------------------------------
			;; UTF-8 bytes from the series itself (ž and ť are 2 bytes each)...
			[[-6 197] = xwide "žluť"]
			;; ...or wide units: characters, ž is U+017E...
			[[4 382] = xwide/wide "žluť"]
			;; ...counted from the (byte) index...
			[[3 108] = xwide/wide next "žluť"]
			;; ...with a character past U+FFFF as a surrogate pair.
			[[3 97] = xwide/wide "a😀"]
			;; The caller's string is not touched (it used to be widened byte
			;; by byte, which broke it).
			[s2: "žluť"  xwide/wide s2  all [s2 = "žluť"  4 = length? s2]]

			;; --- RL_Get_Char and RL_Set_Char ------------------------------
			;; Whole characters at byte indexes, with the next index
			;; ("žluť" is ž 0-1, l 2, u 3, ť 4-5)...
			[[#"ž" 2] = xgetc "žluť" 0]
			[[#"l" 3] = xgetc "žluť" 2]
			[[#"ť" 6] = xgetc "žluť" 4]
			[[#"😀" 5] = xgetc "a😀" 1]
			;; ...none inside a character or at the tail.
			[none? xgetc "žluť" 1]
			[none? xgetc "žluť" 6]
			;; Replacing changes the size as needed...
			[s3: copy "žluť"  all [1 = xsetc s3 0 #"z"  s3 = "zluť"]]
			[all [3 = xsetc s3 1 #"ů"  s3 = "zůuť"]]
			;; ...appending past the tail adds the whole character...
			[all [7 = xsetc s3 100 #"!"  s3 = "zůuť!"]]
			;; ...and inside a character, or into a protected string, is refused.
			[none? xsetc s3 2 #"x"]
			[none? xsetc protect copy "abc" 0 #"x"]

			;; --- checksum methods from an extension -----------------------
			[did find system/catalog/checksums 'xt-fnv1a32]
			[#{811C9DC5} = checksum "" 'xt-fnv1a32]
			[#{E40C292C} = checksum "a" 'xt-fnv1a32]
			[#{BF9CF968} = checksum "foobar" 'xt-fnv1a32]
			;; streamed through the port; READ does not end the computation
			[p: open checksum:xt-fnv1a32  write p "foo"  read p  write p "bar"  also #{BF9CF968} = read p close p]
			;; HMAC from the same callbacks
			[#{FAF6557C} = checksum/with "foobar" 'xt-fnv1a32 "key"]
			;; the same spec again is accepted, anything else under a taken
			;; name, or an invalid spec, is refused - without an error
			[xcsreg "xt-fnv1a32" 0]
			[not xcsreg "xt-fnv1a32" 1]
			[not xcsreg "md5" 0]
			[not xcsreg "crc32" 0]
			[not xcsreg "xt-bad" 2]
			[not xcsreg "xt-bad" 3]
			[not xcsreg "xt-bad" 4]
			[not error? try [xcsreg "md5" 0]]
			;; a built-in is replaced only on purpose (xxh32 stays replaced
			;; for the rest of this session)
			[either find system/catalog/checksums 'xxh32 [
				all [xcsreg "xxh32" 5  #{E40C292C} = checksum "a" 'xxh32]
			][true]]

			;; --- ciphers from an extension (with the crypt port only) -----
			[cx: did find system/catalog/ciphers 'xt-xor  ct: #{78545E5F5F1D12695D5B555719393A33D2D20751}  true]
			;; encrypt in uneven pieces: the first 2 bytes are AAD, whole blocks
			;; go to the cipher, the last one is zero padded, the tag appended
			[any [not cx  all [
				c: open [scheme: 'crypt algorithm: 'xt-xor direction: 'encrypt key: "12345678" init-vector: #{01020304}]
				modify c 'aad-length 2
				write c #{AABB48}  write c to binary! "ello, Rebol!"
				ct = take c
			]]]
			;; without AAD only the tag differs
			[any [not cx  all [
				c: open [scheme: 'crypt algorithm: 'xt-xor direction: 'encrypt key: "12345678" init-vector: #{01020304}]
				write c to binary! "Hello, Rebol!"
				#{78545E5F5F1D12695D5B555719393A331648F276} = take c
			]]]
			;; decrypt: the tag is held back from the input and checked on TAKE
			[any [not cx  all [
				c: open [scheme: 'crypt algorithm: 'xt-xor direction: 'decrypt key: "12345678" init-vector: #{01020304}]
				modify c 'aad-length 2
				write c #{AABB}  write c copy/part ct 7  write c skip ct 7
				(append to binary! "Hello, Rebol!" #{000000}) = take c
			]]]
			;; a modified message (here its tag) fails authentication - an error
			[any [not cx  all [
				c: open [scheme: 'crypt algorithm: 'xt-xor direction: 'decrypt key: "12345678" init-vector: #{01020304}]
				modify c 'aad-length 2
				write c #{AABB}  write c head change back tail copy ct #{00}
				e: try [take c]
				all [error? e  e/id = 'crypt-auth]
			]]]
			;; wrong lengths are refused, never padded
			[any [not cx  all [
				e: try [c: open [scheme: 'crypt algorithm: 'xt-xor direction: 'encrypt key: "1234567"]  write c #{00}]
				all [e/id = 'crypt-failed  e/arg2 = 'key]
			]]]
			[any [not cx  all [
				e: try [c: open [scheme: 'crypt algorithm: 'xt-xor direction: 'encrypt key: "12345678" init-vector: #{000102030405060708}]  write c #{00}]
				all [e/id = 'crypt-failed  e/arg2 = 'init-vector]
			]]]
			;; a new message after TAKE needs a new init (IV)
			[any [not cx  all [
				c: open [scheme: 'crypt algorithm: 'xt-xor direction: 'encrypt key: "12345678"]
				write c #{00}  take c
				e: try [write c #{00}]
				all [e/id = 'crypt-failed  e/arg2 = 'init-vector]
			]]]
			;; registration rules - like checksum methods
			[any [not cx  xcireg "xt-xor" 0]]
			[any [not cx  not xcireg "xt-xor" 1]]
			[any [not cx  not xcireg "aes-128-cbc" 0]]
			[any [not cx  not xcireg "xt-bad" 2]]
			[any [not cx  not xcireg "xt-bad" 3]]
			[any [not cx  not xcireg "xt-bad" 4]]
			[any [not cx  not xcireg "xt-bad" 5]]

			;; --- secure random bytes -------------------------------------
			;; RL_Random_Bytes fills the extension's buffer from the host's
			;; CTR-DRBG, so the extension needs no RNG of its own.
			[b: xrand 32  all [binary? b  32 = length? b]]
			[(xrand 32) <> (xrand 32)]
			;; More than one CTR-DRBG request (max 1024 bytes each).
			[100000 = length? xrand 100000]
			[#{} = xrand 0]
			[e: try [xrand -1]  all [error? e  e/id = 'out-of-range]]
			;; Each of 256 values appears in 64KiB (false failure ~1e-109).
			[seen: make bitset! 256  foreach byte xrand 65536 [seen/:byte: true]  seen = make bitset! [0 - 255]]

			;; --- maps ----------------------------------------------------
			;; RL_Make_Map + RL_Map_Put build a map on the C side, with its
			;; hash table kept in step (no `make map!` round trip).
			[m: xmap [a 1 b "x"]  all [map? m  2 = length? m  m/a = 1  m/b = "x"]]
			;; Enough keys for the hash table to be made and expanded.
			[k: copy []  repeat i 100 [append k reduce [i i * 2]]  m: xmap k  all [100 = length? m  m/50 = 100  m/100 = 200]]
			;; A repeated key keeps the last value, like `make map!`.
			[m: xmap [a 1 a 2]  all [1 = length? m  m/a = 2]]
			;; Case: insensitive by default (like PUT), sensitive with /case
			;; (like PUT/CASE and `make map!`), which JSON keys need.
			[m: xmap ["a" 1 "A" 2]  all [1 = length? m  2 = select m "a"]]
			[m: xmap/case ["a" 1 "A" 2]  all [2 = length? m  1 = select/case m "a"  2 = select/case m "A"]]
			;; Maps nest: a map is a valid value of another map.
			[m: xmap reduce ['inner xmap [b 1]]  m/inner/b = 1]
			;; A string key is copied, so changing the original does not
			;; change the map's key.
			[t: "key"  m: xmap reduce [t 1]  append t "!"  1 = select m "key"]
			;; RL_Map_Put on a map from Rebol: 1 = added, 0 = replaced.
			[m: make map! [a 1]  [0 1 10 20] = reduce [xmapput m 'a 10  xmapput m 'b 20  m/a  m/b]]
			;; A removed key put again counts as added.
			[m: make map! [a 1]  remove/key m 'a  [1 3 1] = reduce [xmapput m 'a 3  m/a  length? m]]
			;; Refused: a none key, and a protected map (left unchanged).
			[m: make map! []  -1 = xmapput m none 1]
			[m: protect make map! [a 1]  all [-1 = xmapput m 'a 2  m/a = 1]]
			;; RL_Map_Get, with and without /case.
			[m: make map! [a 1 "Ab" 2]  [1 2 #(none) 2] = reduce [xmapget m 'a  xmapget m "ab"  xmapget/case m "ab"  xmapget/case m "Ab"]]
			;; Not found is 0, a none value is not; a removed key is not found.
			[m: make map! [a #(none) b 1]  remove/key m 'b  c: reduce [xmapget/code m 'a  xmapget/code m 'b  xmapget/code m 'c]  all [c/1 > 0  c/2 = 0  c/3 = 0]]

			;; --- word spelling --------------------------------------------
			;; The canonical id is the first spelling seen. Words below are
			;; made from strings only, so loading this source creates none of
			;; them first.
			;; RL_Map_Word returns the exact spelling's id; RL_Word_Canon its
			;; canonical one (the spelling made first).
			[to word! "XtCanonTest"  ["xtcanontest" "XtCanonTest"] == reduce [form xword "xtcanontest"  form xword/canon "xtcanontest"]]
			;; Word keys keep their spelling in a map built on the C side:
			;; two keys with /case, one without (like put/case and put).
			[m: xmap/case reduce [to word! "XtKey" 1 to word! "xtkey" 2]  all [2 = length? m  ["XtKey" "xtkey"] == collect [foreach k keys-of m [keep form k]]]]
			[m: xmap reduce [to word! "XtKey" 1 to word! "xtkey" 2]  all [1 = length? m  m/xtkey = 2]]
			;; Read back: RL_Get_Word_Sym gives the spelling, RL_Get_Value
			;; (here through RL_Word_Canon) the canonical id.
			[m: xmap/case reduce [to word! "xtname" 1 to word! "XtName" 2]  ["xtname" "XtName" "xtname"] == reduce [form xwordsym m 0  form xwordsym m 2  form xwordsym/canon m 2]]
			[none? xwordsym [1 2] 0]
			[none? xwordsym [a] 5]
			;; Object field names keep their spelling too.
			[to word! "xtfield"  o: make object! reduce [to set-word! "XtField" 1]  "XtField" == form xfieldsym o 1]
			;; A word stored as a field's value: RL_Get_Word_Sym takes the
			;; object frame with the field index (as in RL_Words_Of_Object).
			[to word! "xtval"  o: make object! reduce [to set-word! "a" to lit-word! "XtVal"]  ["XtVal" "xtval"] == reduce [form xwordsym o 1  form xwordsym/canon o 1]]
			[none? xwordsym o 0]

			;; --- struct spec by name ---------------------------------------
			;; The module registers a spec; the C side gets its id by name.
			[pt: make struct! [x [int32!] y [int32!]]  register xt-pt pt  sid: xstructid 'xt-pt  all [integer? sid  sid > 0]]
			;; The id makes a new struct of that spec.
			[s2: xstructmake sid  all [struct? s2  not same? s2 pt  [x y] = words-of s2  zero? s2/x]]
			;; The name matches in any case; an unknown name gives 0.
			[sid = xstructid 'XT-PT]
			[0 = xstructid 'xt-no-such-struct]
		]
		summary
	]
]
