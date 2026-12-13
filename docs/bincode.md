# Bincode — binary data encoder/decoder

`binary` is a small dialect for reading and writing binary data: integers of any
width and byte order, floats, strings, bit fields, dates, structs and vectors.

## Context

A context is a `bincode` handle that holds one buffer and two positions in it:
one for reading and one for writing.

```rebol
bin: binary 256            ;; empty context with room for 256 bytes
bin: binary none           ;; the same, with a default size
bin: binary #{0102}        ;; reads (and writes) the given binary in place
```

Any command also accepts a `binary!` in place of a context. A temporary
context is made for it:

```rebol
binary/read #{0100} 'ui16le              ;== 1
binary/write data: #{} [ui8 1 ui8 2]     ;; data == #{0102}
```

To reset an existing context:

```rebol
binary/init bin 1024       ;; empty, with room for at least 1024 bytes
binary/init bin #{FF}      ;; filled with the given data
binary/init bin none       ;; empty, keeps the allocated space
```

Both positions are reset, along with the bit masks. When a call fails, the
context is left as it was before the call.

## Writing

```rebol
binary/write bin [ui16 6523 string "Hello"]
binary/write bin #{CAFE}               ;; raw bytes
binary/write bin [ui8 :value]          ;; get-words and get-paths are values
binary/write bin [pos: ui32 0]         ;; set-word gets the (one-based) position
binary/write bin [pos: indexz ui32 0]  ;; ...or the zero-based one
```

Raw values are written as they are, with no command needed: `binary!`,
`string!`, `file!`, `url!`, `email!` (UTF-8), `tuple!` (its bytes), `vector!`
(its data in native byte order) and `struct!` (its data).

The whole block is checked before anything is written. A value out of range
raises an error and leaves the buffer untouched.

## Reading

```rebol
binary/read bin 'ui8                   ;; one value
binary/read bin [ui16 string]          ;; block of values
binary/read bin [size: ui16 name: string]  ;; set-words get the values too
binary/read bin 4                      ;; 4 bytes as binary!
binary/read/with bin 'ub 4             ;; one value with an argument
binary/read/into bin [ui8 ui8] out     ;; insert results into a block
binary/read/into bin :proto :proto     ;; fill a struct in place
binary/read/into bin 'vector v         ;; fill a vector in place
```

A `binary!` in a read block is a match. It returns `true` and moves past the
data if the data matches, and `false` without moving if it doesn't.

## Commands

Integers without a suffix are **big endian**. Floats without a suffix are
**little endian**. Unsigned commands also accept negative values (written as
two's complement), and `char!` values are written by their code point.

| Command | Bytes | Notes |
|---|---|---|
| `ui8` `si8` | 1 | |
| `ui16` `ui16be` `ui16le` `si16` `si16be` `si16le` | 2 | |
| `ui24` `ui24be` `ui24le` `si24` `si24be` `si24le` | 3 | |
| `ui32` `ui32be` `ui32le` `si32` `si32be` `si32le` | 4 | |
| `ui64` `ui64be` `ui64le` `si64` `si64be` `si64le` | 8 | |
| `encodedu32` `encodedu64` | 1–10 | LEB128 |
| `vint` | 1–8 | EBML / Matroska variable-length integer |
| `length` | 1–5 | DER length |
| `f16` `f16le` `f16be` `float16` | 2 | half precision |
| `f32` `f32le` `f32be` `float` | 4 | |
| `f64` `f64le` `f64be` `double` | 8 | |
| `fixed8` `fixed16` | 2 / 4 | signed 8.8 / 16.16, little endian |
| `bytes` | n | raw bytes; on read `bytes n`, or the rest of the buffer when last |
| `string` | n + 1 | NUL-terminated (UTF-8) |
| `ui8bytes` `ui16bytes` `ui24bytes` `ui32bytes` | | length-prefixed bytes; `be`/`le` variants (e.g. `ui16lebytes`) |
| `string-bytes n` | n | fixed-width, NUL padded (e.g. TAR names) |
| `octal-bytes n` | n | fixed-width octal number (e.g. TAR sizes) |
| `bitset8` `bitset16` `bitset32` | 1 / 2 / 4 | `bitset!` |
| `tuple3` `tuple4` | 3 / 4 | read only; write a tuple value directly |
| `unixtime` `unixtime-le` | 4 | unsigned 32-bit timestamp, `date!` in UTC |
| `unixtime-now` `unixtime-now-le` | 4 | write only, no argument |
| `msdos-date` `msdos-time` `msdos-datetime` | 2 / 2 / 4 | as in ZIP; 2-second resolution |
| `vector type count` | | read: `vector f32! 3`, or a struct prototype as the type |
| `vector vec` / `vector type vec` | | write, optionally converting to the type |
| `vector-be` `vector-le` | | the same, with an explicit byte order |
| `random-bytes n` | n | write only |

A registered struct name (`register point3d!: make struct! [...]`) or a
struct prototype (`:proto`) reads a new struct of that layout.

### Bits

Bits are stored MSB first. Byte commands align to the next byte by
themselves.

| Command | Notes |
|---|---|
| `bit` `not-bit` | one bit, `logic!` (write also takes 0 or 1) |
| `ub n` `sb n` | unsigned / signed n-bit integer (0–64 bits) |
| `fb n` | n-bit signed 16.16 fixed point |
| `align` | move to the next byte boundary |
| `skipbits n` | read only |

```rebol
binary/read 2#{01011011} [sb 3 sb 3 ub 2]   ;== [2 -2 3]
binary/write bin [ub 4 10 ub 4 5]           ;; #{A5}
```

A partly read or written byte carries over to the next call on the same
context.

### Positions

| Command | Notes |
|---|---|
| `at n` `atz n` | absolute position, one-based / zero-based |
| `skip n` | relative; negative moves back |
| `pad n` | move to the next multiple of n (zero-filled on write) |
| `index` `indexz` | read only: current position, one-based / zero-based |
| `length?` | read only: bytes left to read |
| `crop` | read only: drop the data before the read position |

On write, `at` and `skip` may move past the tail. The gap is filled with
zeros.

## Context fields

The plain name is the read side and the `-write` name is the write side.
Both views share one buffer.

| Field | | |
|---|---|---|
| `buffer` / `buffer-write` | `binary!` at the position | settable to a position in the same buffer |
| `index` / `index-write` | one-based position | settable, head to tail + 1 |
| `mask` / `mask-write` | bit mask, 0 when not inside a byte | settable to 0 or a single bit |
| `length` / `length-write` | bytes after the position | read only |
| `type` | `'bincode` | read only |

> **Note:** `index`, `index-write`, `length` and `length-write` are available
> since Rebol 3.22.23.

```rebol
while [0 < bin/length][
	append out binary/read bin 'ui8
]
bin/index: 1                   ;; rewind reading
```

`query` returns several fields at once:

```rebol
query bin none                 ;== [type buffer buffer-write index index-write mask mask-write length length-write]
query bin [index length]       ;== [index: 1 length: 8]
query bin object!              ;; all fields as an object
```

`mold` shows the zero-based positions and the buffer length, for example
`r: 1 w: 4 len: 4`. The bit masks are added when they are not zero.
