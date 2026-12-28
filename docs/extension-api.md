# Rebol 3 extension API: contracts and lifetimes

This document describes how a native extension talks to the interpreter: how
commands are numbered and called, how values cross the boundary, who owns
memory, and how handles, callbacks and errors behave. It complements the
generated function reference (`reb-lib-doc.txt`, produced from the comments in
`src/core/a-lib.c`), which documents each `RL_*` function on its own.

Everything here is derived from the sources and applies to the `matrix` branch
(3.22.x, extension ABI 1). Parts marked *(matrix)* are not on `master` yet.
Source references name the file and function so they survive line changes.

The worked reference for nearly every topic below is the `xtest` extension
(`src/extensions/xtest/`), which exercises argument passing, callbacks,
handles with path accessors, the command context, structs, errors and the
checks applied to values coming back from an extension. Its test suite
validates every result.

## 1. Library entry points

A DLL extension (`.rebx`) exports these symbols; `load-extension`
(`REBNATIVE(load_extension)` in `src/core/f-extension.c`) resolves them by name:

| Symbol | Required | Purpose |
|---|---|---|
| `RX_Abi` *(matrix)* | no | Returns the `RL_ABI_VERSION` the extension was built with. Missing means ABI 0. The library is refused (`extension-abi` error) unless `RL_MIN_SUPPORTED_ABI <= abi <= RL_ABI_VERSION`. Checked before anything else is called. |
| `RX_Init` | yes | `const char *RX_Init(int opts, RL_LIB *lib)`. Check compatibility, store `lib` in the global `RL`, and return the module source (UTF-8, NUL-terminated). Returning `NULL` fails the load with `extension-init`. |
| `RX_Call` | for commands | `int RX_Call(int cmd, RXIFRM *frm, void *ctx)`. Dispatches a command by index. May be absent if the module defines no commands. |
| `RX_Quit` | no | `int RX_Quit(int opts)`. Called once per library when the interpreter is disposed *(matrix)*; see below. The return value is ignored. |

### Checking the host in `RX_Init`

The function table `RL_LIB` is append-only. An extension built against newer
headers than the host would call past the end of a shorter table, so
`RX_Init` should refuse such a host. *(matrix)* The host passes the size of
its table in `opts`: when `RXI_OPT_LIB_SIZE` is set, the upper 16 bits hold
`sizeof(RL_LIB)` as the host sees it (`RXI_LIB_SIZE(opts)`); older hosts pass
0. `RL_LIB_OK(opts)` (`reb-ext-common.h`) is true only when the host's table
is at least as long as the extension's:

```c
RXIEXT const char *RX_Init(int opts, RL_LIB *lib) {
	if (!RL_LIB_OK(opts)) return 0;      // older host: refuse, don't crash
	RL = lib;
	if (!CHECK_STRUCT_ALIGN) return 0;   // built with another layout
	return init_block;
}
```

`CHECK_STRUCT_ALIGN` (from `reb-lib.h`) is evaluated at run time inside the
extension: it compares the extension's `sizeof` of the structures shared with
the host - `REBREQ`, `REBEVT`, `RXIARG` and `REBHOB` - with fixed expected
values for 32- and 64-bit targets, which catches a different compiler or
packing. It is not a version gate; `RX_Abi` and
`RL_LIB_OK` are.

The returned source is copied by the host (`Copy_Bytes`), so a static string
is fine.

### `RX_Quit` *(matrix)*

When the interpreter is disposed (`Dispose_Extensions`, called from
`Dispose_Core`), every loaded library gets `RX_Quit` once - also when it was
loaded more than once - and is then closed. This happens **after** all handles
were freed (their `free` callbacks are code in the library) and **after** the
interpreter's memory is gone. So `RX_Quit` may only release the extension's
own native resources (an engine, a library context) and must not call the
`RL_` API. Embedded extensions get no shutdown call.

### Lookup and loading

`locate-extension` (`src/mezz/sys-load.reb`) searches the modules directory
for, in order: `name-abiN-arch.rebx`, `name-abiN.rebx`, `name-arch.rebx`,
`name.rebx`, then the OS- and system-qualified names. The suffix is always
`.rebx`.

Only `RX_Abi`, `RX_Init`, `RX_Call` and `RX_Quit` are looked up. Hiding every
other symbol is recommended but not required.

Embedded extensions are registered with `RL_Extend` and loaded at boot by
`load-boot-exts` through `load-extension/dispatch`. *(matrix)* `/dispatch` is
accepted only once for each extension registered by `RL_Extend`, so it is
closed before any user code runs; any other handle would be called as a C
function.

The table of loaded extensions grows as needed *(matrix)*; there is no fixed
limit.

## 2. Command ids

The module source returned by `RX_Init` is loaded by `load-ext-module`
(`src/mezz/sys-load.reb`). Unless the source defines its own `command`
function, the loader injects:

```rebol
cmd-index: 0
command: func [args [integer! block!]] [
    make command! reduce [args self ++ cmd-index]
]
```

So:

- Ids start at **0** and are assigned in **evaluation order**: each call to
  `command` takes the next id. It is not declaration order as such. A
  `command` call inside an `if` that does not run consumes no id, and the ids
  of later commands shift.
- Every evaluated `command` counts, whether or not its word is listed in
  `Exports:`. `Exports:` only controls which words `import` puts into the
  importing context; non-exported commands remain reachable through the
  module.
- The generator `make/tools/make-extension.r3` emits commands in the order of
  the spec's `commands:` block ("Order is significant - it fixes the command
  indices").

The host only ever sees the module source. Any generator-only metadata must be
stripped before `RX_Init` returns it.

### Accepted command specs

A command spec is an ordinary function spec, so doc strings, refinements,
type blocks and quoted parameter forms are accepted. `Make_Command`
(`f-extension.c`) rejects a parameter whose typeset contains a type outside
`RXT_ALLOWED_TYPES` (`gen-exttypes.h`): `unset!`, `none!`, `handle!`,
`logic!`, `integer!`, `decimal!`, `percent!`, `money!`, `char!`, `pair!`,
`tuple!`, `time!`, `date!`, `datatype!`, `typeset!`, every word type,
`issue!`, every string type, every block and path type, `hash!`, `map!`,
`binary!`, `bitset!`, `vector!`, `image!`, `object!`, `module!`, `port!`,
`error!`, `struct!` and `event!`. (`money!`, `datatype!`, `typeset!`,
`hash!`, `map!` and `error!` *(matrix)*.)

Notably **not** allowed: `function!` and the other function types, `frame!`,
`task!`, `library!` and `utype!`. This is why callbacks are addressed by
object and word (section 9).

### At most 15 argument slots

A frame holds `MAX_RXI_ARGS` (15) slots. A refinement takes a slot of its own
and is followed by its arguments, so `[a /part len]` uses slots 1, 2 and 3.
*(matrix)* The limit is checked when the command is **made**:
`make command!` raises `bad-func-def` for a spec needing more slots. The
generator refuses such a spec as well.

## 3. The call frame

`RXIFRM` is an array of 16 `RXIARG` unions of 16 bytes each (`reb-ext.h`).

- Slot 0 is metadata. `RXA_COUNT(frm)` (`args[0].bytes[0]`) is the argument
  count; `RXA_TYPE(frm, n)` (`args[0].bytes[n]`) is the `RXT_*` type of slot
  `n`.
- Slots `1..count` hold the arguments, 1-based, in spec order.
- **Slot 1 is also the result slot.** On return, the host reads slot 1 and
  `RXA_TYPE(frm, 1)` for `RXR_VALUE` and `RXR_ERROR_VALUE`, and slot 1 as a
  message for `RXR_ERROR` (section 7). Overwriting argument 1 is therefore
  normal.
- `RXR_BLOCK` turns slots `1..RXA_COUNT(frm)` into a new block, each slot
  converted with its own `RXA_TYPE`. To return a block of computed values you
  set the count and types yourself.

### Return codes (`enum rxi_return`)

| Code | Value | Result of the command |
|---|---|---|
| `RXR_UNSET` | 0 | `unset!` |
| `RXR_NONE` | 1 | `none` |
| `RXR_TRUE`, `RXR_FALSE` | 2, 3 | `true` / `false` |
| `RXR_VALUE` | 4 | slot 1, typed by `RXA_TYPE(frm, 1)` |
| `RXR_BLOCK` | 5 | a block built from slots `1..count` |
| `RXR_ERROR` | 6 | raises a `command-fail` error with a message (section 7) |
| `RXR_BAD_ARGS` | 7 | raises `invalid-arg` with the message as `arg1` *(matrix)* |
| `RXR_NO_COMMAND` | 8 | raises `bad-command` *(matrix)* |
| `RXR_ERROR_VALUE` | 9 | raises the `error!` in slot 1 (section 7) *(matrix)* |

These codes behave the same for a direct call and for commands run by
`RL_Do_Commands` *(matrix)*.

`RXR_FALSE` is 3, which is true in C. Helper functions that report success
should return plain `TRUE`/`FALSE` and let the dispatcher map them.

### Type tags

`RXT_*` values (`ext-types.h`) are part of the ABI and are not consecutive:
`RXT_END` 0, `RXT_UNSET` 1, `RXT_NONE` 2, `RXT_HANDLE` 3, `RXT_LOGIC` 4,
`RXT_INTEGER` 5, `RXT_DECIMAL` 6, `RXT_PERCENT` 7, `RXT_MONEY` 8, `RXT_CHAR` 10,
`RXT_PAIR` 11, `RXT_TUPLE` 12, `RXT_TIME` 13, `RXT_DATE` 14, `RXT_WORD` 16,
`RXT_SET_WORD` 17, `RXT_GET_WORD` 18, `RXT_LIT_WORD` 19, `RXT_REFINEMENT` 20,
`RXT_ISSUE` 21, `RXT_DATATYPE` 22, `RXT_TYPESET` 23, `RXT_STRING` 24,
`RXT_FILE` 25, `RXT_EMAIL` 26, `RXT_REF` 27, `RXT_URL` 28, `RXT_TAG` 29,
`RXT_BLOCK` 32, `RXT_PAREN` 33, `RXT_PATH` 34, `RXT_SET_PATH` 35,
`RXT_GET_PATH` 36, `RXT_LIT_PATH` 37, `RXT_HASH` 38, `RXT_MAP` 39,
`RXT_BINARY` 40, `RXT_BITSET` 41, `RXT_VECTOR` 42, `RXT_IMAGE` 43,
`RXT_OBJECT` 48, `RXT_MODULE` 49, `RXT_PORT` 50, `RXT_ERROR` 51,
`RXT_STRUCT` 54, `RXT_EVENT` 55, `RXT_UNSUPPORTED` 63.

*(matrix)* `RXT_UNSUPPORTED` is reported for a value of a type extensions
cannot receive (a function, for example), so that 0 keeps its own meanings
("past tail", "no such field"). It is never accepted from an extension. RXT
codes always fit a 64-bit set.

### Which `RXIARG` field holds what

Conversion is `Value_To_RXI` / `RXI_To_Value` in `f-extension.c`. The same
mapping is used for command arguments, results, `RL_Get_Value`,
`RL_Get_Field`, `RL_Set_Value`, `RL_Set_Field` and callback arguments.

| Types | Field | Accessor |
|---|---|---|
| integer, decimal, percent, pair, time | the 64 bits as stored (`int64`, `dec64`, `pair`) | `RXA_INT64`, `RXA_DEC64`, `RXA_PAIR`, `RXA_TIME` |
| money *(matrix)* | `money` (a `deci`, see `sys-deci.h`) | `RXA_MONEY`; `RL_Money_To_Decimal`, `RL_Decimal_To_Money` |
| logic, char | `int32a` | `RXA_LOGIC`, `RXA_CHAR` |
| every word type, issue | canonical word id in `int32a` | `RXA_WORD` |
| datatype *(matrix)* | its **RXT code** in `int32a` (`RXT_UNSUPPORTED` for a type without one) | `RXA_DATATYPE` |
| typeset *(matrix)* | a set of RXT codes in `uint64`: bit *n* = code *n* | `RXA_TYPESET`, `RXI_TYPESET_HAS(bits, rxt)` |
| date | `datetime.date` + `datetime.time` | `RXA_DATE`, `RXA_DATE_TIME` |
| string, file, email, ref, url, tag, block, paren, paths, hash, map, binary, bitset | `series` + zero-based `index` | `RXA_SERIES`, `RXA_INDEX` |
| object, module, port | the context frame series in `addr`; `index` is meaningless (zero) | `RXA_OBJECT` |
| error *(matrix)* | the error's object frame in `addr` | `RXA_ERROR`; read fields with `RL_Get_Field` |
| handle | `handle.ptr`/`handle.hob`, `handle.type` (the handle's word id), `handle.flags` | `RXA_HANDLE*` |
| tuple | `tuple_len` + `tuple_bytes` | `RXA_TUPLE*` |
| image | `image`, `width`, `height`, `image_index` | `RXA_IMAGE*` |
| vector | `vector.series`, `index`, `info` | `RXA_VECTOR_*`, `RXI_VECTOR_*` |
| struct | `structure.series`, `offset`, `id` | `RXA_STRUCT_*`, `RXA_STRUCT_INFO` |
| event | the whole `REBEVT` | `RXA_EVENT*` |
| unset, none | nothing | |

Word ids received from Rebol are always the **canonical** id: word
arguments, `RL_Get_Value`, `RL_Get_Field`, `RL_Words_Of_Object`,
`RL_Map_Words` and path accessors all give it. The canonical id is the id of
the **first spelling seen** of a word, not necessarily its lowercase form.
`RL_Map_Word` is different: it returns the id of the exact spelling given,
which is the canonical one only when that spelling was seen first. So:

- To compare with a received word, map the name with `RL_Map_Words`, or
  convert the `RL_Map_Word` result with `RL_Word_Canon` *(matrix)*. A plain
  `RL_Map_Word("width")` fails to match when the user's code created `Width`
  first.
- To keep the spelling of words going into Rebol (map keys or block words
  decoded from data), give them the `RL_Map_Word` id: values going into
  Rebol keep the id they are given.
- To get the spelling of words already in Rebol data, use
  `RL_Get_Word_Sym(series, index)` *(matrix)* for a word in a block or map
  (map keys too) and `RL_Get_Field_Sym(obj, index)` *(matrix)* for an
  object's field name. Both return 0 when there is no word at the index.
  `RL_Word_String` gives the text of either kind of id.

Datatypes and typesets use RXT codes, never the interpreter's internal type
numbers, which change between builds. Types without an RXT code all share the
`RXT_UNSUPPORTED` bit of a typeset, which converts back to all of them: a
typeset holding function types comes back as a superset.

`handle.index` is reserved and always 0 (`RXA_HANDLE_INDEX` was removed
*(matrix)*).

### Values coming back from an extension *(matrix)*

Every value an extension hands to the host - a command result, a value
stored with `RL_Set_Value` / `RL_Set_Field`, formed with `RL_Form_Value`, or
passed to a callback - is checked before it becomes a Rebol value. A command
result that fails raises `bad-return-type` (its argument is the type code);
the other functions report failure through their result. The checks:

- The type code must name a Rebol type: not `RXT_END` (the value of a
  forgotten `RXA_TYPE`), not an unused code and not `RXT_UNSUPPORTED`.
- Vector: the element type must match the series - numeric types by width,
  struct elements by the field list of a vector of structs. `float8!` and
  `float16!` element types are refused.
- Struct: the spec must be known, the view must fit its data, and a spec
  holding Rebol values is accepted only on its own data.
- Context handle: the hob must still be allocated and of the declared type.
  Only the flags which belong to a value are kept.
- Tuple: length at most 12. Word: a valid symbol id.
- Datatype: an RXT code of a real type.
- Error: the frame must hold the standard error fields with an integer code.
  An error of the throw category (e.g. "no catch for throw") always stays
  disarmed - it never acts as a THROW, HALT or QUIT.
- Map: a map's series stays a map and nothing else becomes one.

These catch honest mistakes at the boundary, where they happen. They do not
make a malicious extension safe - it is native code in the same process.

## 4. Series

### Indexes and lengths

- `RXA_INDEX` is **zero-based**.
- Strings are stored as **UTF-8** bytes. For a byte-wide string, `RXA_INDEX`
  and `RL_Series(s, RXI_SER_TAIL)` are **byte** offsets, not character
  counts. `length?` and `index?` in Rebol count characters, so they differ for
  non-ASCII text.
- `RL_Series(series, what)` returns `RXI_SER_DATA` (pointer to the first
  unit), `RXI_SER_TAIL` (used units), `RXI_SER_SIZE` (capacity),
  `RXI_SER_WIDE` (bytes per unit) and `RXI_SER_LEFT` (free units past the
  tail). The data at `index` is `data + index * wide`; there are `tail - index`
  units from there.

### Reading strings

`RL_Get_UTF8_String(series, index, &ptr)` returns the byte length from
`index` to the tail:

- For a byte-wide (UTF-8) string, `ptr` points **into the series** - a
  borrowed view.
- For a wide (unicode) series, the host encodes a **new** series and `ptr`
  points into it. That series is not referenced by anything and lives only
  until the next garbage collection (see "When the GC can run" below).

`RL_Get_String(series, index, &ptr, needs_wide)` returns a negative length
(`-bytes`) for UTF-8 data and a positive one for wide data:

- Without `needs_wide`, `ptr` points into the series - the same borrowed
  view as above.
- *(matrix)* With `needs_wide`, `ptr` points into a **temporary UTF-16 copy**
  (native byte order, NUL-terminated, characters past U+FFFF as surrogate
  pairs) and the length counts 16-bit units. Like the converted copy above,
  it lives only until the next garbage collection. The caller's series is
  never changed.

Neither function copies for the UTF-8 case, and neither NUL-terminates a view
that does not end at the tail. Use the returned length.

### Single characters *(matrix)*

Both functions take a **byte** index, like everything else in the API.

- `RL_Get_Char(series, index, &next)` returns the code point of the
  character starting at `index` and stores the index of the following
  character in `next` (which may be `NULL`), so a string can be walked
  character by character. It returns -1 at or past the tail, and for an
  index inside a character. Invalid UTF-8 reads as U+FFFD.
- `RL_Set_Char(series, index, chr)` replaces the character at `index`
  (growing or shrinking the string as the encodings differ), or appends it
  when `index` is at or past the tail. It returns the index after the stored
  character, or -1 when refused: an index inside a character, an invalid code
  point (above U+10FFFF or a surrogate), a protected series, or a size change
  of a fixed-size series.

### Forming values

`RL_Form_Value(dst, value, type, limit, flags)` forms (or molds) a value into
a byte string. *(matrix)* `RXF_MOLD` and `RXF_APPEND` are masks and may be
combined. `limit` is in **bytes** (0 = none); a longer result is cut on a
character boundary and ends with `...`. It returns the number of bytes
written, or -1 for a non-byte `dst` or an invalid value. It uses the shared
mold buffer, so it must not be called from a handle's `mold` callback.

### When the GC can run

Collection is not triggered by allocation itself. An allocation that exhausts
the ballast only raises `SIG_RECYCLE`, and the collector runs the next time
the evaluator checks signals (`c-do.c`). So during a command:

- If the command evaluates **no Rebol code**, the GC cannot run, and every
  series it allocated survives until `RX_Call` returns.
- If the command evaluates Rebol code - `RL_Do_String`, `RL_Do_Binary`,
  `RL_Do_Block`, `RL_Do_Commands`, a synchronous `RL_Callback`, or
  `RL_Get_Value_Resolved` on a path - the GC may run inside that call.
  Argument series stay alive (they are on the data stack). Series the command
  allocated survive only if they are referenced from Rebol data, are among the
  5 most recently created series (`MAX_SAFE_SERIES` nursery), or are
  protected with `RL_Protect_GC(series, 1)`. Unprotect with
  `RL_Protect_GC(series, 0)`; a protected series is never freed. (A block
  given to `RL_Do_Block` is protected for the duration of that call.)

The GC does not move series, but **expanding** a series can move its data. A
data pointer obtained earlier is invalid after `RL_Expand_Series`,
`RL_Set_Char` past the tail, `RL_Set_Value` past the tail, or any Rebol code
that could modify the series.

### Keeping series after the call returns

A `REBSER *`, a view pointer or a raw data pointer must not be kept after
`RX_Call` returns unless something the GC marks still references the series.
The supported way is a context handle's `hob->series` field, which the GC
marks for as long as the handle is alive (`m-gc.c`), or `RL_Protect_GC`.

### Returning strings and binaries

`RL_Make_String(size, unicode)` with `unicode = FALSE` allocates a byte series
with capacity `size` and tail 0; it is the allocator for both `string!`
(UTF-8 bytes) and `binary!`. There is no separate binary allocator. With
`unicode = TRUE` it allocates a wide series. The usual sequence:

```c
REBSER *s = RL_MAKE_STRING(len, FALSE);   // capacity len, tail 0
RL_EXPAND_SERIES(s, 0, len);              // tail = len (no reallocation: capacity suffices)
memcpy((void*)RL_SERIES(s, RXI_SER_DATA), bytes, len);
RXA_SERIES(frm, 1) = s;
RXA_INDEX(frm, 1)  = 0;
RXA_TYPE(frm, 1)   = RXT_BINARY;          // or RXT_STRING for UTF-8 text
return RXR_VALUE;
```

In-tree code sets the tail directly with `SERIES_TAIL(s)` (see
`APPEND_STRING` in `reb-ext-common.h` *(matrix)*).

### Blocks, hashes and maps

- `RL_Make_Block(size)` allocates an empty block with room for `size` values.
- `RL_Set_Value(block, index, value, type)` writes at `index`, or appends when
  `index` is at or past the tail. It returns `TRUE` when it appended, `FALSE`
  when it replaced a value, and *(matrix)* `-1` when it refused: a protected
  series, an append to a fixed-size series, an invalid value, or - in a
  map - anything but the value of an existing key. It drops the hash table of
  a `hash!` it writes into. It is the supported append primitive.
- `RL_Get_Value(block, index, &arg)` returns the `RXT_*` type, or 0 past the
  tail (`RXT_UNSUPPORTED` for a value extensions cannot receive). Values use
  the field mapping in section 3.
- A map's series holds key/value pairs: keys at even, values at odd indexes.
  It also holds **removed** entries (their value is `none`). Keys are hashed,
  so `RL_Set_Value` may only change values of existing keys; see
  "Constructing a map" below for adding keys.
- To return a block of values you built, prefer `RXR_VALUE` with
  `RXA_TYPE(frm, 1) = RXT_BLOCK`. `RXR_BLOCK` builds the block from the frame
  slots instead, so it is limited to 15 values.

### Constructing a map *(matrix)*

A map's series carries a hash table, and the host trusts that its key/value
pairs match it, so a map cannot be made from a block: returning a block
series with `RXT_MAP` is refused with `bad-return-type`, and `RL_Set_Value`
may only change the value of a key which is already there. Maps are made and
filled with their own functions instead:

- `RL_Make_Map(size)` makes an empty map with room for `size` key/value
  pairs.
- `RL_Map_Put(map, key, key_type, val, val_type, flags)` adds a key with its
  value, or replaces the value of an existing key, like `put`. It returns 1
  when the key was added (also a removed key put again), 0 when a value was
  replaced, and -1 when it refused: not a map, a protected map, a `none` or
  unset key, or an invalid key or value. A word key is stored as a set-word,
  and a string or binary key is copied, as with `put`.
- `RL_Map_Get(map, key, key_type, &result, flags)` gets the value of a key,
  like `select`. It returns the value's `RXT_*` type, 0 when the key is not
  in the map (or was removed), and -1 when it refused: not a map, or an
  invalid key.

Neither function raises an error. Keys are compared case-insensitively, as by
`put` and `select`; with `RXMF_CASE` in `flags` they are compared
case-sensitively, as by `put/case`, `select/case` and `make map!`. A decoder
of a format with case-sensitive keys (JSON) should pass `RXMF_CASE`, or keys
differing only in case would overwrite each other.

A new map is an ordinary series: return it with `RXT_MAP` and index 0, or
store it in a block (`RL_Set_Value`) or in another map (`RL_Map_Put`), so
nested data can be built in one pass. While the command runs no Rebol code,
maps it made cannot be collected (see "When the GC can run").

```c
REBSER *map = RL_MAKE_MAP(2);
RXIARG  key, val;

key.int32a = RL_MAP_WORD((REBYTE*)"width");
val.int64  = 640;
RL_MAP_PUT(map, key, RXT_WORD, val, RXT_INTEGER, RXMF_CASE);
key.int32a = RL_MAP_WORD((REBYTE*)"height");
val.int64  = 480;
RL_MAP_PUT(map, key, RXT_WORD, val, RXT_INTEGER, RXMF_CASE);

RXA_SERIES(frm, 1) = map;
RXA_INDEX(frm, 1)  = 0;
RXA_TYPE(frm, 1)   = RXT_MAP;
return RXR_VALUE;
```

A word key made with `RL_Map_Word` keeps its spelling, so with `RXMF_CASE`
`Name:` and `name:` stay two keys and mold as given. `RL_Get_Value` still
reads a map's series pair by pair (keys at even indexes, values at odd
ones), including removed entries, but gives a word key's canonical id; use
`RL_Get_Word_Sym` for its spelling (an encoder writing the keys back out
needs it). `RL_Map_Get` is the way to look up one key.

### Evaluating a block *(matrix)*

`RL_Do_Block(block, 0, &result)` evaluates a block from its head and returns
the type of its result. An error raised by the evaluation - or a throw
escaping the block, which becomes a "no catch for throw" error - does not
unwind through the extension: `RL_Do_Block` returns `-RXT_ERROR` with the
error in `result`, which the extension may inspect or raise with
`RXR_ERROR_VALUE`. It returns 0 when `block` is not a block. HALT and QUIT
still stop the evaluation as usual.

## 5. Objects

- `object!`, `module!` and `port!` arguments arrive as the context frame series
  in `RXA_OBJECT(frm, n)` (the `addr` field). `RXA_TYPE` is `RXT_OBJECT` (48),
  `RXT_MODULE` (49) or `RXT_PORT` (50). `RXA_INDEX` has no meaning for them.
- `RL_Get_Field(obj, word, &arg)` takes any word id of the field's name -
  from `RL_Map_Word`, from a word argument, or from `RL_Words_Of_Object`; it
  matches by the canonical id, so the spelling does not matter. It returns
  the field's `RXT_*` type (`RXT_UNSUPPORTED` for a
  value extensions cannot receive), or **0** (`RXT_END`) when the object has
  no such field. It reads the stored value: no getter or other Rebol code
  runs. It also reads the fields of an `error!` (`RXA_ERROR`).
- `RL_Set_Field(obj, word, value, type)` returns `type`, or 0 when the field
  does not exist, is protected, or the value is invalid. It cannot add fields.
- `RL_Words_Of_Object(obj)` returns a **copy**: a `malloc`ed array whose
  element 0 is the count plus one, followed by the canonical ids and a 0
  terminator. It does not change when the object does. The caller frees it
  with `free()`. The same applies to `RL_Map_Words` and to the string
  returned by `RL_Word_String`.
- `RL_Get_Field_Sym(obj, index)` *(matrix)* gives a field name's id as
  spelled in the object, with the same index as `RL_Words_Of_Object`.
  `RL_Get_Word_Sym(obj, index)` gives the spelling of a word stored as that
  field's value.
- There is no object allocator in the API. To return a new object, evaluate
  source with `RL_Do_String` or `RL_Do_Block` and return its result, or fill
  an object the caller passed in.

## 6. Handles

### Registering a handle type

```c
REBHSP spec;
CLEARS(&spec);
spec.size     = sizeof(MY_CONTEXT);          // bytes of data per handle
spec.flags    = HANDLE_REQUIRES_HOB_ON_FREE; // or 0
spec.free     = My_free;      // int (*)(void *)
spec.get_path = My_get_path;  // int (*)(REBHOB *, REBCNT word, REBCNT *type, RXIARG *arg)
spec.set_path = My_set_path;  // same signature
spec.mold     = My_mold;      // int (*)(REBHOB *, REBSER *)
My_Handle = RL_REGISTER_HANDLE_SPEC(cb_cast("my-handle"), &spec, sizeof(spec));
```

- `REBHSP` is `{ size, flags, free, get_path, set_path, mold }`, in that order
  (`sys-value.h`). Any callback may be `NULL`.
- *(matrix)* The third argument is `sizeof(REBHSP)` as the extension sees it.
  A shorter spec (from an older extension) is zero-filled - unknown callbacks
  are unset. A longer one (from a newer extension) is refused when it sets
  any field this host does not know.
- The fields are **copied** into the host table (`Register_Handle_Spec` in
  `c-handle.c`), so a stack-allocated spec is fine.
- The return value is the handle name's **word id** (not a table index), or
  `NOT_FOUND` for an invalid name, a refused spec or no memory. It never
  raises an error. Pass this id to `RL_Make_Handle_Context` and compare it
  with `RXA_HANDLE_TYPE` to type-check arguments.
- One extension may register several handle types. There is no limit on
  their number *(matrix)*.
- **Names are global** across the whole interpreter. *(matrix)* A name may be
  registered again only with exactly the same spec - size, flags and all
  callbacks - which is what the same extension does when it is loaded twice
  or its init runs again; the same id is returned. Any other spec under a
  registered name is refused with `NOT_FOUND`, so neither extension is
  silently broken. Use names unlikely to collide, such as a prefix with your
  extension's name. `system/catalog/handles` lists what is registered.

### The context's data *(matrix)*

`RL_Make_Handle_Context(sym)` allocates a `REBHOB` with `spec.size` zeroed
bytes of data:

- Data **up to the size of a pointer** is stored in the hob's data slot
  itself - nothing is allocated (`HANDLE_CONTEXT_INLINE`). This is where an
  extension keeps a foreign pointer: register `sizeof(void*)` and store the
  pointer in `hob->handle`.
- Larger data is allocated, and freed with the handle.

Reach the data with `HOB_DATA(hob)`, which works for both. `hob->data` is the
raw slot: for an inline context it is the data itself, not a pointer to it.

`hob->series` is an optional series the GC will mark while the handle lives;
use it to keep related Rebol data alive.

### Returning a handle

To return it (`RETURN_HANDLE` in `reb-ext-common.h` *(matrix)*):

```c
RXA_HANDLE(frm, 1)       = hob;
RXA_HANDLE_TYPE(frm, 1)  = hob->sym;
RXA_HANDLE_FLAGS(frm, 1) = hob->flags;   // includes HANDLE_CONTEXT
RXA_TYPE(frm, 1)         = RXT_HANDLE;
return RXR_VALUE;
```

`HANDLE_CONTEXT` must be in the flags, or the value is treated as a plain
pointer handle: it gets no callbacks and no GC tracking. Only the flags which
belong to a value are stored *(matrix)*, and a context handle must still be
allocated and of its type (section 3). When a handle comes in as an
argument, check `RXA_TYPE(frm, n) == RXT_HANDLE && RXA_HANDLE_TYPE(frm, n) ==
My_Handle` (`FRM_IS_HANDLE` *(matrix)*), then use
`RXA_HANDLE_CONTEXT(frm, n)` for the `REBHOB *`.

### Callbacks

| Callback | Called | Receives |
|---|---|---|
| `free` | when the GC collects an unreferenced handle, or on `RL_Free_Handle_Context` (`Free_Hob` in `m-pools.c`) | By default the data pointer: the allocated block, or for an inline context the stored value itself (typically the foreign pointer); it is not called while that value is `NULL`. With `HANDLE_REQUIRES_HOB_ON_FREE` in `spec.flags`, the `REBHOB *` itself; if the callback then marks the hob (`MARK_HOB`), the handle is kept alive instead of being freed. `HANDLE_REQUIRES_HOB_ON_FREE` affects only `free`. After `free`, allocated data is zeroed and released by the host. |
| `mold` | when the handle is molded or formed (`Mold_Handle` in `s-mold.c`) | the hob and a shared scratch string. Write your text from the **start** of that string (reset its tail to 0) and return the number of bytes written. The host appends that many bytes after `#(handle! name `. Return 0 to add nothing. No NUL terminator is needed. |
| `get_path` | on `handle/word` (`PD_Handle` in `t-handle.c`) | the canonical id of `word`; fill `*type` and `*arg` (same field mapping as section 3) and return `PE_USE`. Anything else is reported as a bad selector. |
| `set_path` | on `handle/word: value` | the canonical id of `word`, and the new value in `*type`/`*arg`. Return `PE_OK` to accept, `PE_BAD_SET_TYPE` for a wrong type, `PE_BAD_SET` for a field that cannot be set. |

- Path callbacks see one selector at a time. A longer path continues on the
  value `get_path` returned.
- `handle/type` is answered by the host for every handle, even when
  `get_path` does not know the word.
- The path callbacks may use `RL_*` word functions such as `RL_Find_Word` and
  `RL_Map_Word`. `free` runs during garbage collection and must not allocate
  Rebol series or evaluate Rebol code.

### Path result codes (`enum Path_Eval_Result`)

| Code | Meaning to the host |
|---|---|
| `PE_OK` | set accepted |
| `PE_SET` | (internal) value was stored by the evaluator |
| `PE_USE` | get: use the value placed in `*type`/`*arg` |
| `PE_NONE` | result is `none` |
| `PE_BAD_SELECT` | unknown selector |
| `PE_BAD_SET` | the field cannot be set |
| `PE_BAD_RANGE` | selector out of range |
| `PE_BAD_SET_TYPE` | wrong type for this field |
| `PE_BAD_ARGUMENT` | invalid argument |

### Events carrying a handle

An event with the `EVM_HANDLE` model carries one of the extension's context
handles; the event keeps the handle alive. *(matrix)* `RL_Event` and
`RL_Update_Event` drop such an event when its handle is no longer in use
(and report it as handled), and an event returned by a command loses the
payload of a stale handle.

## 7. Errors

### A message

To fail a command with a message, put a pointer to a NUL-terminated C string
in `RXA_SERIES(frm, 1)` and return `RXR_ERROR` (`RETURN_ERROR` in
`reb-ext-common.h` *(matrix)*):

```c
RXA_SERIES(frm, 1) = (REBSER*)"cannot open device";
return RXR_ERROR;
```

The host copies the bytes into a new string and raises `command-fail` with it
(`Do_Command` in `f-extension.c`), so a static string is safe. A `NULL`
message raises the error with `none`. The error is catchable with `try`.
The type of slot 1 is not looked at.

`RXR_BAD_ARGS` takes the message the same way, but raises `script/invalid-arg`
*(matrix)*, so code can tell bad arguments from other failures by the error's
id.

### An error value *(matrix)*

`RXR_ERROR_VALUE` raises the `error!` in slot 1 as it is (its id,
arguments, `where`...); `RXA_TYPE(frm, 1)` must be `RXT_ERROR`, otherwise
`bad-return-type` is raised. The error can be one the extension received
(as an argument, from a callback, from `RL_Do_Block`) or one it made:

`RL_Make_Error(&out, "type", "id", args)` makes an error of
`system/catalog/errors` by its category and id names. `args` holds up to 3
arguments in callback layout (`RXI_COUNT` and `RXI_TYPE` in element 0, values
from element 1), or is `NULL`. It returns `FALSE` for an unknown name, an id
of another category, and the throw category (break, throw, halt, quit...),
which commands must not make. The error is made inside the command's call,
so its `where` names the command. `RETURN_ERROR_ID` does all of it with a
frame slot as `arg1` (0 for none); for an unknown name it falls back to
`command-fail` with the id text:

```c
if (n > max) RETURN_ERROR_ID("script", "out-of-range", 1);
```

## 8. Command context and `RL_Do_Commands`

`RL_Do_Commands(block, flags, ctx)` evaluates a block made only of command
calls, optionally with `set-word:` targets. Arguments must be literal values
or words, whose values are taken; there is no general evaluation, so
`[cmd try [...]]` passes the `try` native itself. It runs **synchronously**
and returns nothing. Errors are raised exactly as for a direct call
*(matrix)*.

If `ctx` is not `NULL`, the host stores the block in `ctx->block` and, before
each command, its 0-based position in `ctx->index`. The same pointer is
passed as the third argument of `RX_Call`. `ctx->envr` is yours. The context
only needs to live for the duration of the `RL_Do_Commands` call. For ordinary
command calls, `ctx` is `NULL`.

## 9. Callbacks into Rebol

A callback names a function by an **object and a word**; a function value
cannot be passed to a command at all (section 2). The canonical command shape
is `command [ctx [object!] fn [word!]]`, read as
`RXA_OBJECT(frm, 1)` and `RXA_WORD(frm, 2)`.

```c
typedef struct rxi_callback_info {
    u32     flags;   // RXC_* bits (see below)
    REBSER *obj;     // object holding the function
    u32     word;    // word id of the function
    RXIARG *args;    // args[0] = count + types, args[1..] = values
    RXIARG  result;  // result value (sync) or error info
} RXICBI;
```

Arguments use the frame convention: `RXI_COUNT(args)` and
`RXI_TYPE(args, n)` live in `args[0]`, and values go in `args[1..n]`. If the
function takes fewer arguments the extra ones are ignored; missing ones are
filled with `none`. Each argument is type-checked against the function spec.

### Flags are bit numbers

`RXC_NONE` 0, `RXC_ASYNC` 1, `RXC_QUEUED` 2, `RXC_DONE` 3, `RXC_ALLOC` 4 are
**bit indexes**. The host tests them with `GET_FLAG`, i.e. `1 << n`. Set them
with `SET_FLAG(cbi->flags, RXC_ASYNC)` or `cbi->flags |= 1u << RXC_ASYNC`.
Writing `cbi->flags = RXC_ASYNC | RXC_ALLOC` sets the wrong bits, so the call
silently runs **synchronously**.

| Bit | Set by | Meaning |
|---|---|---|
| `RXC_ASYNC` | extension | queue the call instead of running it now |
| `RXC_QUEUED` | host | the event was queued |
| `RXC_DONE` | host | the queued call ran (only when `RXC_ALLOC` is not set) |
| `RXC_ALLOC` | extension | the host frees `cbi` and `cbi->args` after the call |

### Synchronous

Without `RXC_ASYNC`, `RL_Callback` calls the function immediately and returns
the result's `RXT_*` type, with the value in `cbi->result`. `cbi` and `args`
may live on the C stack. On failure it returns 0 and `GET_EXT_ERROR(&result)`
holds:

| Code | Value | Meaning |
|---|---|---|
| `RXE_NO_WORD` | 1 | no such word in the object |
| `RXE_NOT_FUNC` | 2 | the word is not a function |
| `RXE_BAD_ARGS` | 3 | an argument does not match; `result.int32b` is its number |
| `RXE_FAILED` *(matrix)* | 4 | the function raised an error (kept in `system/state/last-error`) |
| `RXE_THROWN` *(matrix)* | 5 | a THROW, BREAK, RETURN... escaped the function |
| `RXE_BAD_RESULT` *(matrix)* | 6 | the result is of a type extensions cannot receive |

The callback runs Rebol code, so the GC may run (section 4). *(matrix)* An
error raised by the function no longer unwinds through the extension's C
frames. HALT and QUIT still do: do not hold locks or unreleased resources
across a synchronous callback. Callbacks may be nested and may call other
commands.

### Asynchronous

With `RXC_ASYNC`, `RL_Callback` queues an `EVT_CALLBACK` event and returns
nonzero if it was queued. It returns 0 when it was not (the event queue is
full); the `cbi` then remains the caller's to free. The function runs later,
when Rebol processes events: during `wait`. `cbi` and `args` are read after
`RX_Call` returns, so they must not live on the stack:

- **Fire and forget:** set `RXC_ASYNC` and `RXC_ALLOC`, and allocate both
  `cbi` and `args` with `malloc`/`calloc`. The host releases them with
  `free()` (`REBNATIVE(do_callback)`). They must come from the same C runtime
  as the host.
- **Pollable:** set only `RXC_ASYNC`. After the call runs, the host sets
  `RXC_DONE` and leaves `cbi->result` filled; you free the memory.

*(matrix)* While a callback is queued, the host keeps its object and the
series among its arguments alive. A callback runs at most once, also when a
copy of its event is passed to `do-callback` again. An error inside an
asynchronous callback is raised in the code that processed the event; the
`cbi` is freed (or marked `RXC_DONE`) on that path too.

## 10. Memory returned by the API

| Function | Memory | Release |
|---|---|---|
| `RL_Map_Words`, `RL_Words_Of_Object`, `RL_Word_String` | `malloc` | `free()` |
| `RL_Alloc(size)` | interpreter's accounted allocator | `RL_Free(ptr, size)` with the same size |
| `RL_Mem_Alloc` | pooled, hidden header | `RL_Mem_Free` |
| `RL_Make_*` series, handle contexts | garbage collected | nothing (see sections 4 and 6) |
| async `RXICBI` with `RXC_ALLOC` | `malloc` by the extension | `free()` by the host |

Memory the host gives back to the core with a known size (for example a
codec's output) must come from `RL_Alloc`.

## 11. Structs and vectors of structs *(matrix)*

- `RL_Struct_Info(&arg, &info, sizeof(info))` resolves a struct argument into
  an `RXISTRU`: data pointer, size, field count, spec id, flags and field
  list. `RXA_STRUCT_INFO(frm, n, &info)` passes the size for you. The host
  never writes more than the given size.
- `RL_Make_Struct(&out, id, &info, sizeof(info))` instantiates a spec already
  registered in `system/catalog/structs`; the data are zeroed. `info` may be
  `NULL`.
- `RL_Struct_Id(name)` returns the id of a spec the module registered with
  `register name spec`, or 0 when no spec is registered under that name. The
  name is any word id (e.g. from `RL_Map_Word`) and is matched by its
  canonical id, so the spelling does not matter. With it the C side needs no
  prototype struct: the module registers its specs, and the C side asks for
  each id by name once (e.g. in its init) and keeps it for `RL_Make_Struct`
  and `RL_Make_Struct_Vector`. It never raises an error.
- `RXI_STRUCT_WRITABLE(&info)` is false for data holding Rebol values or
  protected data; reading is always allowed.
- `RL_Vector_Struct_Info(&vec, n, &info, sizeof(info))` describes element `n`
  of a vector of structs (counted from the vector's index). The spec fields
  are filled for any vector of structs; `data` only for an existing element.
  An element is a struct view: `series`, offset `(index + n) * size`, and the
  spec id. `RXI_VECTOR_IS_STRUCT(info)` tells a vector of structs from a
  numeric one; `RXI_VECTOR_BITS`, `_SIGNED` and `_FLOAT` describe numeric
  elements only.
- `RL_Make_Struct_Vector(&out, id, cols, rows)` makes a zero-filled vector of
  structs of a registered spec. The spec must hold no Rebol values and be at
  most 255 bytes.

## 12. Checksum methods *(matrix)*

An extension can add a digest method. It then works everywhere a built-in
one does: `checksum data 'name`, `checksum/with` (HMAC, computed by the core
from the same callbacks), the checksum port (`open checksum:name`, `write`,
`read`) and `file-checksum`, and its name is listed in
`system/catalog/checksums`.

```c
static void My_Init  (void *ctx);
static void My_Update(void *ctx, REBYTE *data, REBCNT len);
static void My_Final (void *ctx, REBYTE *digest);

REBCSP spec;
CLEARS(&spec);
spec.digest_size = 32;               // result size in bytes, 1..128
spec.ctx_size    = sizeof(MY_STATE); // allocated by the core, 8-byte aligned
spec.block_size  = 64;               // HMAC block size; 0 = no HMAC
spec.flags       = 0;                // CHECKSUM_FINAL_KEEPS_STATE, CHECKSUM_REPLACE
spec.init   = My_Init;
spec.update = My_Update;
spec.final  = My_Final;
if (RL_REGISTER_CHECKSUM(cb_cast("my-hash"), &spec, sizeof(spec)) == NOT_FOUND)
	return FALSE;   // e.g. from the extension's <Prefix>_Init
```

- All three callbacks are required. The core allocates the state; a method
  needing stronger alignment than 8 bytes allocates more and aligns inside it.
- `final` is called on a **copy** of the state, so it may destroy it - `read`
  on a port does not end the computation. A method whose `final` leaves the
  state intact sets `CHECKSUM_FINAL_KEEPS_STATE`, and no copy is made (needed
  when the state must not move, like the xxHash family).
- `block_size` must hold a digest (`digest_size..128`), as HMAC hashes a long
  key down to `digest_size` and pads it to the block. With 0, `/with` is
  refused for the method.
- Registration follows the rules of handle types: the third argument is
  `sizeof(REBCSP)` as the extension sees it, the same spec registered again
  returns the same id, any other spec under a registered name is refused with
  `NOT_FOUND`, and nothing raises an error.
- The names of the integer checksums (`adler32`, `crc24`, `crc32`, `tcp`) and
  `hash` cannot be registered. A **built-in** name is refused, unless
  `CHECKSUM_REPLACE` is set - for example to provide a hardware-accelerated
  SHA-256. The replacement then serves everything that uses that name,
  including the core's own uses (such as RSA signatures), for the rest of the
  session. An open checksum port of a replaced method raises an error and must
  be reopened.

## 13. Ciphers *(matrix)*

An extension can add a cipher - block, stream or AEAD - for the crypt port.
It runs through the same code as the built-in ciphers, follows the same
rules, and is listed in `system/catalog/ciphers`:

```rebol
port: open [scheme: 'crypt algorithm: 'my-cipher direction: 'encrypt key: key init-vector: iv]
modify port 'aad-length 16      ; AEAD: the first 16 bytes written are AAD
write port aad-and-plaintext
ciphertext-and-tag: take port
```

```c
REBCIS spec;
CLEARS(&spec);
spec.ctx_size   = sizeof(MY_STATE); // allocated (zeroed) and freed by the core
spec.key_size   = 32;               // exact key length (at most 32; 64 with XTS builds)
spec.iv_min     = 12;               // accepted IV/nonce lengths (0..16)
spec.iv_max     = 12;
spec.block_size = 0;                // 0 = stream; else whole blocks only (at most 16)
spec.tag_size   = 16;               // AEAD tag length (at most 16); 0 = not AEAD
spec.init   = My_Init;    // (ctx, key, iv, iv_len, encrypt)
spec.aad    = My_Aad;     // (ctx, data, len)            - required for AEAD
spec.update = My_Update;  // (ctx, in, len, out)         - out gets len bytes
spec.finish = My_Finish;  // (ctx, tag, tag_len)         - required for AEAD
spec.free   = My_Free;    // (ctx)                       - optional
spec.lengths = NULL;      // (ctx, aad_len, data_len, tag_len) - optional, see below
if (RL_REGISTER_CIPHER(cb_cast("my-cipher"), &spec, sizeof(spec)) == NOT_FOUND)
	...; // refused - or a build without the crypt port
```

All callbacks return 0 on success. A refused parameter which the spec
cannot express (an IV of 12 or 16 bytes but not 13, a minimal tag length, a
message too long for the IV) is reported with `CIPHER_ERR_KEY`,
`CIPHER_ERR_IV`, `CIPHER_ERR_TAG_LENGTH` or `CIPHER_ERR_AAD_LENGTH`, so the
error names that field; any other nonzero result names `algorithm`.

The extension only transforms data; the
core does the rest, the same way for every registered cipher:

- **Parameters.** The key and IV must have exactly the accepted lengths -
  they are refused, never padded or cut. `tag-length` defaults to
  `tag_size` and may be set shorter; an explicit `tag-length 0` means no tag
  (no authentication, `finish` is not called). A non-AEAD cipher refuses a
  non-zero `tag-length` and any `aad-length`. Changing the key, IV,
  direction, `tag-length` or `aad-length` starts a new message.
- **Data.** The first `aad-length` bytes written go to `aad`. `update` gets
  whole blocks only (any length for a stream cipher); the rest is buffered.
  On `take` the last partial block is zero-padded, as with the built-in
  block ciphers - padding schemes are the caller's job.
- **Encrypting.** `take` calls `finish` and appends the tag to the output.
- **Decrypting.** The input is the ciphertext followed by the tag. The core
  holds back the last `tag-length` bytes, and on `take` compares them with
  the tag from `finish` in constant time. A mismatch raises `crypt-auth`
  and the output is wiped. Output returned by `read` before `take` is **not
  authenticated yet** - do not use it before `take` succeeded.
- **Messages.** After `take` the message is finished: writing again raises
  `crypt-failed` naming `init-vector`, as a new message needs a new IV (set
  it with `modify`, or reopen the port). A cipher without an IV (`iv_max`
  0, like ECB) simply starts the next message.
- **Whole messages.** A cipher which must know all lengths before the
  first byte (like CCM) sets `lengths`. The core then collects the whole
  message and, on `take`, calls `lengths`, `aad` (once, if there is AAD),
  `update` (once, if there is data) and `finish`. Nothing can be `read`
  before `take`.
- **Errors.** Wrong parameters, or a callback returning nonzero, raise
  `crypt-failed` with the cipher's name and the field at fault (`key`,
  `init-vector`, `tag-length`, `aad-length`, or `algorithm`).
- **Registration** follows the rules of checksum methods: `sizeof(REBCIS)`
  as the third argument, the same spec again returns the same id, another
  spec under a registered name is refused, nothing raises an error. A name in
  `system/catalog/ciphers` (a built-in cipher of this build) is refused unless
  `CIPHER_REPLACE` is set; a cipher compiled out of the build is not listed,
  so an extension may provide it. Registering returns `NOT_FOUND` in builds
  without the crypt port.
- `free` runs when the port is closed or collected, possibly during garbage
  collection: it must not call into Rebol.

The built-in ciphers (depending on the build) and their accepted lengths
in bytes:

| Cipher                                   | Key        | IV          | Tag        |
|------------------------------------------|------------|-------------|------------|
| `aes-*-ecb`, `camellia-*-ecb`, `aria-*-ecb` | 16, 24, 32 | -        | -          |
| `aes-*-cbc`, `camellia-*-cbc`, `aria-*-cbc` | 16, 24, 32 | 16       | -          |
| `aes-*-gcm`, `camellia-*-gcm`, `aria-*-gcm` | 16, 24, 32 | 1-16     | 4-16 (16)  |
| `aes-*-ccm`, `camellia-*-ccm`, `aria-*-ccm` | 16, 24, 32 | 7-13     | 4-16 even (16), 0 = CCM* |
| `des-ecb` / `des-cbc`                    | 8          | - / 8       | -          |
| `des3-ecb` / `des3-cbc`                  | 24         | - / 8       | -          |
| `chacha20`                               | 32         | 12, or 16 with the counter | - |
| `chacha20-poly1305`                      | 32         | 12          | 1-16 (16)  |

The same values are reported for any cipher, an extension's too, by
`query`: `query crypt:aes-128-gcm 'key-size`, or `query port [iv-min
iv-max]` (fields: `algorithm key-size iv-min iv-max block-size
tag-size`). The key size is also in the name (`-128-`, `-192-`, `-256-`). A 16 byte
ChaCha20 IV is the 12 byte nonce followed by the initial block counter
(big endian). CCM's IV length limits the message: 13 bytes allow
65535 bytes of data, 12 bytes 16MB, 11 or fewer any length. Block ciphers zero-pad the last block on `take`.

## 14. Limitations

These are deliberate, but extension authors should know about them.

- **Typesets with types that have no RXT code come back as a superset**
  (section 3).
- **`RL_Reset` does nothing.** It used to reset the data stack, which was
  fatal when called from an extension; it is kept only for the function
  table.
