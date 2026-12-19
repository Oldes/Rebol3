# Rebol PDF codec

The `pdf` codec decodes the raw object structure of a PDF file (the *Carousel Object System*, COS) into Rebol values, and encodes such a structure back into a PDF file.

It is meant for examining PDF internals and for producing simple documents. It does not render pages, extract text or interpret content streams, and it does not decrypt encrypted files.

The codec is a delayed module, so it must be imported first:

```rebol
import 'pdf
```

## Quick start

```rebol
pdf: load %document.pdf          ;; or: decode 'pdf read %document.pdf
? pdf/trailer                    ;; trailer dictionary
? pdf/objects/1x0                ;; object 1, generation 0
save %copy.pdf pdf               ;; or: write %copy.pdf encode 'pdf pdf
```

## Decoded structure

`decode` returns an object:

| Field         | Type             | Content |
|---------------|------------------|---------|
| `version`     | `string!`        | Version from the header, like `"1.7"` |
| `file-size`   | `integer!`       | Size of the input in bytes |
| `trailer`     | `map!` or `none` | Trailer dictionary; from the last update section, or from the cross-reference stream |
| `objects`     | `map!`           | Indirect objects keyed by `pair!` (object number × generation), like `12x0` |
| `references`  | `block!`         | Cross-reference entries, three values each (see below) |
| `startxref`   | `integer!` or `none` | Offset from the last `startxref` |

On a parse failure, `decode` logs an error and returns `none`.

### Cross-reference entries

Entries from classic `xref` tables and from cross-reference streams use the same layout, `[field1 field2 type]`:

| Type    | Meaning                     | `field1`               | `field2` |
|---------|-----------------------------|------------------------|----------|
| `#"n"`  | object in the file          | byte offset (0-based)  | generation |
| `#"f"`  | free entry                  | next free object number | generation |
| `#"c"`  | object inside object stream | object stream number   | index in the stream |

The block contains no object numbers.

## Value mapping

| PDF                          | Rebol |
|------------------------------|-------|
| `/Name`                      | `word!`; `ref!` when the name is not a valid word. `#xx` escapes are resolved |
| `123`, `-4`, `+5`            | `integer!` |
| `1.5`, `.5`, `4.`            | `decimal!` |
| `true`, `false`              | `logic!` |
| `null`                       | `none` |
| `12 0 R`                     | `pair!` (`12x0`) |
| `[ ... ]`                    | `block!` |
| `<< ... >>`                  | `map!` |
| dictionary + `stream`        | `object!` with `spec` (the dictionary) and `data` (binary) |
| `(text)`                     | `string!`; `binary!` when the bytes are not valid UTF-8 (like encryption keys) |
| `(\376\377...)` (UTF-16BE with BOM) | `string!` |
| `<48656C6C6F>`               | `binary!` |
| `(D:20210916123045+02'00')`  | `date!`; kept as `string!` when the date is not valid |

Notes:

- Literal string escapes are resolved, including octal codes (as bytes), line continuations, and unknown escapes, where the backslash is dropped.
- Hex strings ignore white-space; a missing last digit counts as `0`.
- Comments are ignored wherever white-space is allowed. White-space includes NUL and form feed.
- `decode` does not modify its input.

### Map keys and letter case

PDF names are case-sensitive. `make map!` keeps `/W` and `/w` as separate keys, but a path lookup ignores case, so `obj/w` can return the `/W` value. Use `select/case` where it matters.

## Streams

Stream data stay compressed after `decode`, with their `Filter` in `spec`. There is one exception: object streams (`/Type /ObjStm`) and cross-reference streams (`/Type /XRef`) are decompressed internally, because their content is needed for decoding.

- Objects from object streams are put directly into `objects`. The object stream itself is not kept.
- The stream length comes from `/Length`, which may also be an indirect reference. When the length is wrong or the referenced object is not loaded yet, data are read up to the `endstream` line, and an incorrect integer length is logged as a warning.

To decompress a stream manually, the internal helper can be used:

```rebol
decompress-obj: :system/modules/pdf/decompress-obj
decompress-obj pdf/objects/5x0   ;; modifies the object in place
```

What it does:

- It handles only `FlateDecode` as the first filter. `Filter` and `DecodeParms` may be single values or arrays.
- PNG predictors (10–15) are supported through `unfilter`, using `/Columns`, `/Colors` and `/BitsPerComponent`.
- After success, the used filter and its parameters are removed, and `Length` is updated.
- Objects with other filters or other predictors (like TIFF, 2) are not modified.

## File structure support

The decoder handles:

- classic cross-reference tables and trailers;
- cross-reference streams, in both linearized and non-linearized files;
- linearized files;
- any number of incremental updates. Later definitions replace earlier ones, and the last trailer wins.

Objects are also found by scanning the whole file, so damaged cross-reference data rarely prevent loading.

## Encoding

`encode` (or `save`) accepts an object with these fields:

- `objects` (required): a `map!` of `pair!` keys to values, using the same mapping as decoding. A key with a `none` value marks a removed object, which is skipped.
- `trailer` (optional): a `map!`. Without `Root`, the first object with `Type: Catalog` is used. When no Catalog is found, `encode` logs an error and returns `none`.
- `version` (optional): a string or decimal like `"1.7"` or `1.7`. The default is `1.3`.

The output is a non-linearized file with:

- a header and a binary comment line;
- the objects in map order;
- a classic `xref` table, split into subsections for non-contiguous object numbers;
- a trailer with `Size` set to the highest object number + 1. `Prev` and `XRefStm` are removed, because their offsets would not be valid.

### Value details

- **Names** are escaped as `#xx` where needed: white-space, delimiters, `#` and non-ASCII bytes.
- **ASCII strings** are written as literal strings with escapes.
- **Strings with non-ASCII characters** are written as UTF-16BE with BOM.
- **`binary!`** values are written as hex strings.
- **`date!`** values are written in PDF date format.
- **`none`** inside arrays is written as `null`.
- **Unsupported types** (like `time!`) raise an `invalid-type` error.

### Streams

A stream is an `object!` with `data` (`string!` or `binary!`) and an optional `spec` map. Data longer than 300 bytes without a `Filter` are compressed with `FlateDecode`. `Length` is always computed.

`encode` does not modify the source object. The source trailer and stream specs are left untouched, so the same object can be encoded repeatedly with identical results.

### Info dictionary

When the trailer has `Info`, the Info dictionary is updated in place:

- `CreationDate` is added when missing.
- `ModDate` is set to `now`.
- `Creator` and `Producer` are set to the Rebol version string when they are missing or equal to `"Rebol"`.

### Helper

To drop the XMP metadata stream before saving:

```rebol
system/modules/pdf/remove-metadata pdf
save %no-meta.pdf pdf
```

## Minimal document

```rebol
pdf: object [
    trailer: #[Info: 1x0 Root: 2x0]
    objects: #[
        1x0 #[Producer: "Rebol"]
        2x0 #[Type: Catalog Pages: 3x0]
        3x0 #[Type: Pages Kids: [5x0] Count: 1]
        4x0 [PDF Text]
        5x0 #[
            Type: Page
            Parent: 3x0
            MediaBox: [0 0 612 792]
            Contents: 6x0
            Resources: #[ProcSet: 4x0 Font: #[F1: 7x0]]
        ]
        6x0 #(object! [data: "BT /F1 24 Tf 100 700 Td (Hello World) Tj ET"])
        7x0 #[Type: Font Subtype: Type1 BaseFont: Helvetica]
    ]
]
save %hello.pdf pdf
```

## Logging

The codec logs under the `pdf` id. On load it sets `system/options/log/pdf: 1`, unless the user has already set a level. At level 1 and above, `decode` logs the document's Author, Title, dates, Producer and Creator from the Info dictionary.

## Limitations

- **Encryption** is only detected and logged. Encrypted strings and streams are returned as they are.
- **Filters** other than `FlateDecode` are not decoded.
- **Free entries** in cross-reference data do not remove objects from `objects`.
- **Output** is never linearized and never uses object streams or cross-reference streams.
- **Object numbers** are stored as `pair!`, so very large object numbers (above 2^24) may lose precision.
