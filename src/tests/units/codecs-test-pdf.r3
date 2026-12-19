Rebol [
	Title:   "Rebol codecs PDF test script"
	Author:  @Oldes
	File: 	 %codecs-test-pdf.r3
	Tabs:	 4
	Needs:   [%../quick-test-module.r3]
	type:    private
]

~~~start-file~~~ "Codecs PDF"

try [import 'pdf]
if find codecs 'pdf [
	===start-group=== "PDF codec"
	foreach file [
		%hello-1.pdf
		%hello-2.pdf
		%hello-linearized.pdf
		%pdf-maker-doc.pdf
		%flower-from-photoshop.pdf
		%flower-from-xnview.pdf
	][
		--test-- join "load/save: " file
		--assert object? try [p1: load join %files/ file]
		--assert not error?  try [save %tmp.pdf p1]
		--assert object? try [p2: load %tmp.pdf]
		--assert attempt [(keys-of p1/objects) = (keys-of p2/objects)]
		try [delete %tmp.pdf]
	]

	--test-- "Minimal PDF file"
		empty-pdf: object [
			trailer: #[
				Info: 1x0
				Root: 2x0
			]
			objects: #[
				;- Document Information Dictionary
				1x0 #[
					Producer: "Rebol"
				]
				;- Document Catalog
				2x0 #[
					Type: Catalog
					Pages: 3x0
				]
				;- Root of the document's page tree
				3x0 #[
					Type: Pages
					Kids: [5x0]
					Count: 1
				]
				;- Procedure Sets
				4x0 [
					PDF    ; Painting and graphics state
				]
				;- First page
				5x0 #[
					Type: Page
					Parent: 3x0
					MediaBox: [0 0 612 792]
					Contents: 6x0
					Resources: #[
						ProcSet: 4x0
					]
				]
				;- Empty content
				6x0 #(object! [
					data: ""
				])
			]
		]
		--assert not error? try [save %tmp-empty.pdf empty-pdf]
		--assert object?    try [p2: load %tmp-empty.pdf]
		--assert attempt [(keys-of empty-pdf/objects) = (keys-of p2/objects)]
		try [delete %tmp-empty.pdf]

	--test-- "Save Simple Text PDF"
		pdf: copy/deep/types empty-pdf any-type!
		; include text processing..
		append pdf/objects/4x0 'Text
		; include font
		put pdf/objects 7x0 #[
			Type:     Font
			Subtype:  Type1
			Name:     F1
			BaseFont: Helvetica
			Encoding: MacRomanEncoding
		]
		pdf/objects/5x0/Resources/Font: #[F1: 7x0]
		; make some content
		pdf/objects/6x0/Data: {
			BT
				/F1 12 Tf 0 0 Td (0x0) Tj % left-bottom corner
				/F1 24 Tf 100 750 Td (Hello World) Tj
			ET
		}
		--assert not error? try [save %tmp-text.pdf pdf]
		--assert object?    try [p2: load %tmp-text.pdf]
		--assert attempt [(keys-of pdf/objects) = (keys-of p2/objects)]
		try [delete %tmp-text.pdf]

	--test-- "Save Simple Draw PDF"
		pdf: copy/deep/types empty-pdf any-type!
		; make some content
		pdf/objects/6x0/Data: {
% Draw black line segment, using the default line width.
150 250 m
150 350 l
S

% Draw a thicker, dashed line segment.
4 w                 % Set line width to 4 points.
[4 6] 0 d           % Set dash pattern.
150 250 m
400 250 l
S

[] 0 d              % Reset dash pattern to solid line.
1 w                 % Reset line width to 1 unit.

% Draw a rectangle with 1-unit red border, filled with light blue.
1.0 0.0  0.0 RG     % Red for stroke color
0.5 0.75 1.0 rg     % Fill color
200 300 50 75 re
B

% Draw a curve filled with gray and with colored border.
0.5 0.1 0.2 RG
0.7 g
300 300 m
300 400 400 400 400 300 c
b
		}
		--assert not error? try [save %tmp-draw.pdf pdf]
		--assert object?    try [p2: load %tmp-draw.pdf]
		--assert attempt [(keys-of pdf/objects) = (keys-of p2/objects)]
		try [delete %tmp-draw.pdf]
	===end-group===

	;- helper: wraps a PDF body (objects only) into a minimal PDF file
	pdf-bin: func[body][
		join #{} reduce [#{255044462D312E340A} body "^/%%EOF^/"] ; %PDF-1.4^/
	]

	===start-group=== "PDF codec - identify"
	--test-- "identify"
		--assert codecs/pdf/identify to binary! "%PDF-1.4^/"
		--assert not codecs/pdf/identify to binary! "PDF-1.4"
		--assert not codecs/pdf/identify #{}
	===end-group===

	===start-group=== "PDF codec - decode values"
	--test-- "header"
		--assert object? p: decode 'pdf pdf-bin {1 0 obj^/<</A 1>>^/endobj}
		--assert p/version = "1.4"
		--assert p/file-size = 39
		--assert none? p/trailer
		--assert none? p/startxref
		--assert empty? p/references
		--assert [1x0] = keys-of p/objects
	--test-- "names"
		p: decode 'pdf pdf-bin {1 0 obj^/<</A /Name /B /N#41x /C /A#20B>>^/endobj}
		o: p/objects/1x0
		--assert 'Name = o/A
		--assert 'NAx  = o/B
		--assert (to ref! "A B") = o/C ;; not a valid word, so kept as ref!
	--test-- "numbers"
		p: decode 'pdf pdf-bin {1 0 obj^/<</A 1 /B -2 /C +3 /D 1.5 /E -.5 /F 4. /G 0.25>>^/endobj}
		o: p/objects/1x0
		--assert  1   = o/A
		--assert -2   = o/B
		--assert  3   = o/C
		--assert  1.5 = o/D
		--assert -0.5 = o/E
		--assert  4.0 = o/F
		--assert  0.25 = o/G
		--assert integer? o/A
		--assert decimal? o/F
	--test-- "booleans, null and references"
		p: decode 'pdf pdf-bin {1 0 obj^/<</A true /B false /C null /D 12 0 R /E 3  1 R>>^/endobj}
		o: p/objects/1x0
		--assert true  = o/A
		--assert false = o/B
		--assert none? o/C
		--assert 12x0  = o/D
		--assert 3x1   = o/E
	--test-- "arrays"
		p: decode 'pdf pdf-bin {1 0 obj^/<</A [] /B [1 2 3] /C [1 0 R 2 /N (s) [true]] /D [ 1  2 ]>>^/endobj}
		o: p/objects/1x0
		--assert [] = o/A
		--assert [1 2 3] = o/B
		--assert [1x0 2 N "s" [#(true)]] = o/C
		--assert [1 2] = o/D
	--test-- "dictionaries"
		p: decode 'pdf pdf-bin {1 0 obj^/<</A <<>> /B << /X 1 /Y << /Z [1] >> >> /C<</X/Y>>>>^/endobj}
		o: p/objects/1x0
		--assert map? o/A
		--assert empty? o/A
		--assert 1 = o/B/X
		--assert [1] = o/B/Y/Z
		--assert 'Y = o/C/X
	--test-- "hex strings"
		p: decode 'pdf pdf-bin {1 0 obj^/<</A <48656C6C6F> /B <48 65^/6c> /C <>>>^/endobj}
		o: p/objects/1x0
		--assert #{48656C6C6F} = o/A
		--assert #{48656C} = o/B
		--assert #{} = o/C
	--test-- "literal strings"
		p: decode 'pdf pdf-bin {1 0 obj^/<<
/A (Hello)
/B ()
/C (a\(b\)c\\d)
/D (x(nested (deep))y)
/E (\n\r\t\b\f)
/F (\101\102C)
/G (\60\61)
/H (one\
two)
>>^/endobj}
		o: p/objects/1x0
		--assert "Hello" = o/A
		--assert "" = o/B
		--assert "a(b)c\d" = o/C
		--assert "x(nested (deep))y" = o/D
		--assert "^/^M^-^H^L" = o/E
		--assert "ABC" = o/F
		--assert "01" = o/G
		--assert "onetwo" = o/H
	--test-- "dates"
		p: decode 'pdf pdf-bin {1 0 obj^/<<
/A (D:20210916123045+02'00')
/B (D:20210916123045-05'30')
/C (D:20210916123045Z)
/D (D:20210916)
/E (D:202109161230)
>>^/endobj}
		o: p/objects/1x0
		--assert o/A = 16-Sep-2021/12:30:45+2:00
		--assert o/A/zone = 2:00
		--assert o/B/zone = -5:30
		--assert o/C = 16-Sep-2021/12:30:45
		--assert o/D = 16-Sep-2021/0:00
		--assert o/E = 16-Sep-2021/12:30
	--test-- "more objects, generation"
		p: decode 'pdf pdf-bin {1 0 obj<</A 1>>endobj 2 0 obj^M[1]^Mendobj^/^/3 1 obj^/(s)^/endobj}
		--assert [1x0 2x0 3x1] = keys-of p/objects
		--assert [1] = p/objects/2x0
		--assert "s" = p/objects/3x1
	===end-group===

	===start-group=== "PDF codec - streams"
	--test-- "stream with valid Length"
		p: decode 'pdf pdf-bin {1 0 obj<<>>endobj^/2 0 obj^/<</Length 5>>stream^/Hello^/endstream^/endobj}
		o: p/objects/2x0
		--assert object? o
		--assert 5 = o/spec/Length
		--assert #{48656C6C6F} = o/data
	--test-- "stream with CRLF"
		p: decode 'pdf pdf-bin {1 0 obj<<>>endobj^/2 0 obj^/<</Length 5>>^M^/stream^M^/Hello^M^/endstream^M^/endobj}
		o: p/objects/2x0
		--assert #{48656C6C6F} = o/data
	--test-- "stream with wrong Length"
		p: decode 'pdf pdf-bin {1 0 obj<<>>endobj^/2 0 obj^/<</Length 3>>stream^/Hello^/endstream^/endobj}
		o: p/objects/2x0
		--assert #{48656C6C6F} = o/data
		--assert 3 = o/spec/Length
	--test-- "stream containing `endstream` text"
		p: decode 'pdf pdf-bin {1 0 obj<<>>endobj^/2 0 obj^/<</Length 11>>stream^/a endstream^/endstream^/endobj}
		--assert #{6120656E6473747265616D} = p/objects/2x0/data
	--test-- "object stream (ObjStm)"
		objs: "<</X 1>> [1 2] (s)"
		head: "3 0 4 9 5 15 "
		data: compress join head objs 'zlib
		p: decode 'pdf pdf-bin join #{} reduce [
			"1 0 obj^/<</A 1>>^/endobj^/"
			ajoin ["2 0 obj^/<</Type/ObjStm/N 3/First " length? head "/Filter/FlateDecode/Length " length? data ">>stream^/"]
			data
			"^/endstream^/endobj"
		]
		--assert [1x0 3x0 4x0 5x0] = keys-of p/objects
		--assert 1 = p/objects/3x0/X
		--assert [1 2] = p/objects/4x0
		--assert "s" = p/objects/5x0
	===end-group===

	===start-group=== "PDF codec - encode"
	--test-- "encode minimal"
		src: object [
			trailer: #[Root: 1x0]
			objects: #[
				1x0 #[Type: Catalog Pages: 2x0]
				2x0 #[Type: Pages Kids: [] Count: 0]
			]
		]
		--assert binary? bin: encode 'pdf src
		--assert parse bin [
			"%PDF-1.3^M%" #{E2E3CFD30D0A}
			"1 0 obj^M<</Type/Catalog/Pages 2 0 R>>^Mendobj^M"
			"2 0 obj^M<</Type/Pages/Kids[]/Count 0>>^Mendobj^M"
			"xref^M^/0 3^M^/"
			"0000000000 65535 f^M^/"
			"0000000016 00000 n^M^/"
			"0000000061 00000 n^M^/"
			"trailer^M^/<</Root 1 0 R/Size 3>>^M^/startxref^M^/107^M^/%%EOF^M^/"
		]
	--test-- "encode non-contiguous object numbers"
		src: object [
			trailer: #[Root: 1x0]
			objects: #[
				1x0 #[Type: Catalog]
				2x0 [1]
				5x0 [2]
				6x0 [3]
			]
		]
		bin: encode 'pdf src
		--assert all [
			pos: find bin "xref"
			parse pos [
				"xref^M^/0 3^M^/"
				"0000000000 65535 f^M^/"
				20 skip 20 skip
				"5 2^M^/"
				20 skip 20 skip
				"trailer" to end
			]
		]
	--test-- "encode/decode round trip of values"
		vals: #[
			A: 1 B: -2.5 C: #(true) D: #(false)
			E: 12x0 F: Name G: [1 2x0 N "s" [3]]
			H: "a(b)c\d^/^M^-"
			I: #{DEADBEEF}
			J: 16-Sep-2021/12:30:45+2:00
			K: #[X: 1]
		]
		src: object [
			trailer: #[Root: 1x0]
			objects: make map! reduce [
				1x0 #[Type: Catalog]
				2x0 copy/deep vals
			]
		]
		p: decode 'pdf encode 'pdf src
		o: p/objects/2x0
		--assert o/A = vals/A
		--assert o/B = vals/B
		--assert o/C = vals/C
		--assert o/D = vals/D
		--assert o/E = vals/E
		--assert o/F = vals/F
		--assert o/G = vals/G
		--assert o/H = vals/H
		--assert o/I = vals/I
		--assert o/J = vals/J
		--assert o/K/X = 1
	--test-- "encode/decode xref and trailer"
		src: object [
			trailer: #[Root: 1x0]
			objects: #[
				1x0 #[Type: Catalog]
				2x0 [1]
			]
		]
		bin: encode 'pdf src
		p: decode 'pdf bin
		--assert p/version = "1.3"
		--assert p/trailer/Root = 1x0
		--assert p/startxref = ((index? find bin "xref") - 1)
		--assert p/references = [
			0 65535 #"f"
			16 0 #"n"
			49 0 #"n"
		]
	--test-- "encode stream"
		src: object [
			trailer: #[Root: 1x0]
			objects: make map! reduce [
				1x0 #[Type: Catalog]
				2x0 make object! [spec: #[Length: 0] data: "Hello"]
				3x0 make object! [spec: #[Length: 0] data: append/dup copy "" "Hello " 100]
			]
		]
		bin: encode 'pdf src
		--assert did find bin "2 0 obj^M<</Length 5>>stream^M^/Hello^M^/endstream^Mendobj"
		p: decode 'pdf bin
		--assert #{48656C6C6F} = p/objects/2x0/data
		;; data longer than 300 bytes are compressed
		;; decode does not decompress regular streams
		--assert 'FlateDecode = p/objects/3x0/spec/Filter
		--assert (to binary! append/dup copy "" "Hello " 100) = decompress skip p/objects/3x0/data 2 'deflate
	--test-- "encode Info dictionary"
		src: object [
			trailer: #[Root: 1x0 Info: 2x0]
			objects: #[
				1x0 #[Type: Catalog]
				2x0 #[Producer: "Rebol" Title: "Test"]
			]
		]
		p: decode 'pdf encode 'pdf src
		o: p/objects/2x0
		--assert o/Title = "Test"
		--assert did find/match o/Producer "Rebol/"
		--assert did find/match o/Creator  "Rebol/"
		--assert date? o/CreationDate
		--assert date? o/ModDate
	--test-- "encode locates Catalog when trailer has no Root"
		src: object [
			objects: #[
				1x0 #[Type: Pages Count: 0]
				2x0 #[Type: Catalog Pages: 1x0]
			]
		]
		p: decode 'pdf encode 'pdf src
		--assert p/trailer/Root = 2x0
	--test-- "encode version"
		src: object [
			version: 1.7
			trailer: #[Root: 1x0]
			objects: #[1x0 #[Type: Catalog]]
		]
		--assert did find/match encode 'pdf src "%PDF-1.7^M"
		src/version: "2.0"
		--assert did find/match encode 'pdf src "%PDF-2.0^M"
		src/version: "x"
		--assert none? encode 'pdf src
	--test-- "encode invalid input"
		--assert none? encode 'pdf object [objects: none]
	===end-group===

	===start-group=== "PDF codec - fixes"
	--test-- "decode with not a dictionary as the first object"
		--assert object? try [decode 'pdf pdf-bin {1 0 obj^/<</Length 5>>stream^/Hello^/endstream^/endobj}]
		--assert object? try [decode 'pdf pdf-bin {1 0 obj 42 endobj}]
		--assert object? try [decode 'pdf pdf-bin {1 0 obj [1] endobj}]
	--test-- "decode linearized with a dictionary as the second object"
		--assert object? p: try [decode 'pdf pdf-bin {1 0 obj<</Linearized 1/T 0>>endobj 2 0 obj<</Type/Catalog>>endobj}]
		--assert [1x0 2x0] = keys-of p/objects
	--test-- "encode null values"
		src: object [
			trailer: #[Root: 1x0]
			objects: #[
				1x0 #[Type: Catalog]
				2x0 [1 #(none) 2]
				3x0 #(none) ;; removed object
			]
		]
		--assert binary? bin: try [encode 'pdf src]
		--assert did find bin "2 0 obj^M[1 null 2]^Mendobj"
		--assert not find bin "3 0 obj"
		p: decode 'pdf bin
		--assert [1x0 2x0] = keys-of p/objects
		--assert [1 #(none) 2] = p/objects/2x0
	--test-- "encode unsupported value type"
		src: object [
			trailer: #[Root: 1x0]
			objects: #[
				1x0 #[Type: Catalog]
				2x0 [1:00]
			]
		]
		--assert all [
			error? e: try [encode 'pdf src]
			e/id = 'invalid-type
		]
	--test-- "decode partial dates"
		p: decode 'pdf pdf-bin {1 0 obj^/<<
/A (D:2021)
/B (D:202109)
/C (D:20210916)
/D (D:2021091612)
/E (D:2021-0916)
>>^/endobj}
		o: p/objects/1x0
		--assert o/A = 1-Jan-2021/0:00
		--assert o/B = 1-Sep-2021/0:00
		--assert o/C = 16-Sep-2021/0:00
		--assert o/D = 16-Sep-2021/12:00
		--assert o/E = "D:2021-0916" ;; not a valid date, so a string
	--test-- "decode invalid dates as strings"
		p: decode 'pdf pdf-bin {1 0 obj^/<<
/A (D:20211301)
/B (D:20210932)
/C (D:2021091625)
/D (D:20210916+02'00')
>>^/endobj}
		o: p/objects/1x0
		--assert o/A = "D:20211301"
		--assert o/B = "D:20210932"
		--assert o/C = "D:2021091625"
		--assert o/D = 16-Sep-2021/0:00+2:00
	--test-- "encode does not share trailer between calls"
		src: object [
			objects: #[1x0 #[Type: Catalog]]
		]
		--assert binary? encode 'pdf src
		;; second document without a Catalog must not reuse the previous Root
		src: object [
			objects: #[1x0 #[Type: Pages Count: 0]]
		]
		--assert none? encode 'pdf src
	--test-- "encode does not share stream spec between objects"
		src: object [
			trailer: #[Root: 1x0]
			objects: make map! reduce [
				1x0 #[Type: Catalog]
				2x0 make object! [data: append/dup copy "" "Hello " 100]
			]
		]
		--assert binary? bin: encode 'pdf src
		p: decode 'pdf bin
		--assert 'FlateDecode = p/objects/2x0/spec/Filter
		src: object [
			trailer: #[Root: 1x0]
			objects: make map! reduce [
				1x0 #[Type: Catalog]
				2x0 make object! [data: "Hello"]
				3x0 make object! [data: "Hi"]
			]
		]
		--assert binary? bin: encode 'pdf src
		p: decode 'pdf bin
		--assert none? p/objects/2x0/spec/Filter
		--assert #{48656C6C6F} = p/objects/2x0/data
		--assert #{4869} = p/objects/3x0/data
	--test-- "encode does not modify source streams"
		src: object [
			trailer: #[Root: 1x0]
			objects: make map! reduce [
				1x0 #[Type: Catalog]
				2x0 make object! [spec: #[Length: 0] data: append/dup copy "" "Hello " 100]
				3x0 make object! [data: "Hello"]
			]
		]
		bin1: encode 'pdf src
		--assert src/objects/2x0/spec = #[Length: 0]
		--assert none? select src/objects/3x0 'spec
		bin2: encode 'pdf src
		--assert bin1 = bin2
		p: decode 'pdf bin2
		--assert (to binary! append/dup copy "" "Hello " 100) = decompress skip p/objects/2x0/data 2 'deflate
	--test-- "decompress-obj removes DecodeParms"
		decompress-obj: :system/modules/pdf/decompress-obj
		bin: compress "Hello" 'zlib
		obj: make object! [
			spec: make map! reduce ['Length length? bin 'Filter 'FlateDecode 'DecodeParms #[Columns: 5]]
			data: bin
		]
		decompress-obj obj
		--assert #{48656C6C6F} = obj/data
		--assert none? obj/spec/Filter
		--assert none? obj/spec/DecodeParms
		--assert 5 = obj/spec/Length
	--test-- "encode trailer Size, Prev and XRefStm"
		src: object [
			trailer: #[Root: 1x0 Size: 100 Prev: 1234 XRefStm: 5678]
			objects: #[
				1x0 #[Type: Catalog]
				2x0 [1]
				7x0 [2]
			]
		]
		p: decode 'pdf encode 'pdf src
		--assert p/trailer/Size = 8
		--assert none? p/trailer/Prev
		--assert none? p/trailer/XRefStm
		--assert p/trailer/Root = 1x0
		;; source trailer is not modified
		--assert src/trailer = #[Root: 1x0 Size: 100 Prev: 1234 XRefStm: 5678]
	--test-- "decode literal string escapes"
		p: decode 'pdf pdf-bin {1 0 obj^/<<
/A (\0\1\12)
/B (\18\0019)
/C (\x\y\ z)
/D (one\^M^/two\^Mthree)
/E (\376\377\000A\000B)
/F (\101\1012)
/G (\501)
>>^/endobj}
		o: p/objects/1x0
		--assert "^@^A^/" = o/A
		--assert "^A8^A9" = o/B
		--assert "xy z" = o/C
		--assert "onetwothree" = o/D
		--assert "AB" = o/E ;; UTF-16BE with BOM
		--assert "AA2" = o/F
		--assert "A" = o/G  ;; high-order overflow ignored
	--test-- "decode literal string with bytes not valid as UTF-8"
		p: decode 'pdf pdf-bin join #{} [
			{1 0 obj^/<</O (\341\342) /U (} #{E1E2} {)>>^/endobj}
		]
		o: p/objects/1x0
		--assert #{E1E2} = o/O
		--assert #{E1E2} = o/U
	--test-- "decode does not modify the input"
		bin: pdf-bin {1 0 obj^/<</A (a\(b\)c\\d\n\101\^/) /B (D:2021)>>^/endobj}
		src: copy bin
		decode 'pdf bin
		--assert bin = src
	--test-- "decode XRef stream (linearized)"
		;; entries: free; object 1 at offset 9; object 3 in object stream 5 at index 1
		xref: #{00 0000 FF  01 0009 00  02 0005 01}
		bin: pdf-bin join #{} reduce [
			"1 0 obj<</Linearized 1/T 0>>endobj^/"
			ajoin [
				"2 0 obj<</Type/XRef/Size 3/Index[0 3]/W[1 2 1]/Root 1 0 R/Info 4 0 R"
				"/ID[<AB><CD>]/Encrypt 9 0 R/Prev 100/Length " length? xref ">>stream^/"
			]
			xref
			"^/endstream^/endobj"
		]
		p: decode 'pdf bin
		--assert p/references = [
			0 255 #"f"
			9 0   #"n"
			5 1   #"c"
		]
		--assert p/trailer = #[Size: 3 Root: 1x0 Info: 4x0 ID: [#{AB} #{CD}] Encrypt: 9x0 Prev: 100]
		;; stream data are not modified
		--assert xref = p/objects/2x0/data
	--test-- "decode XRef stream with zero width type field"
		xref: #{0009 00  0020 00}
		bin: pdf-bin join #{} reduce [
			"1 0 obj<</Linearized 1/T 0>>endobj^/"
			ajoin ["2 0 obj<</Type/XRef/Size 3/Index[1 2]/W[0 2 1]/Root 1 0 R/Length " length? xref ">>stream^/"]
			xref
			"^/endstream^/endobj"
		]
		p: decode 'pdf bin
		--assert p/references = [
			9  0 #"n"
			32 0 #"n"
		]
	--test-- "decode XRef stream only (not linearized)"
		;; offset of object 2 = 9 bytes of the header + length of object 1
		obj1: "1 0 obj<</Type/Catalog>>endobj^/"
		xref: #{00 0000 FF  01 0009 00  01 0028 00}
		bin: pdf-bin join #{} reduce [
			obj1
			ajoin ["2 0 obj<</Type/XRef/Size 3/W[1 2 1]/Root 1 0 R/ID[<AB><CD>]/Length " length? xref ">>stream^/"]
			xref
			ajoin ["^/endstream^/endobj^/startxref^/" 9 + length? obj1]
		]
		p: decode 'pdf bin
		--assert p/startxref = 40
		--assert p/trailer = #[Size: 3 Root: 1x0 ID: [#{AB} #{CD}]]
		--assert p/references = [
			0  255 #"f"
			9  0   #"n"
			40 0   #"n"
		]
		--assert [1x0 2x0] = keys-of p/objects
	--test-- "encode names with special chars"
		src: object [
			trailer: #[Root: 1x0]
			objects: make map! reduce [
				1x0 #[Type: Catalog]
				2x0 reduce [
					to ref! "A B" to ref! "a#b" to ref! "x/y(z)" to word! "č" 'Name
				]
				3x0 make map! reduce [to ref! "A B" 1]
			]
		]
		bin: encode 'pdf src
		--assert did find bin "2 0 obj^M[/A#20B/a#23b/x#2Fy#28z#29/#C4#8D/Name]^Mendobj"
		--assert did find bin "3 0 obj^M<</A#20B 1>>^Mendobj"
		p: decode 'pdf bin
		--assert p/objects/2x0 = src/objects/2x0
		--assert 1 = select p/objects/3x0 to ref! "A B"
	--test-- "encode non-ASCII text as UTF-16BE"
		src: object [
			trailer: #[Root: 1x0]
			objects: make map! reduce [
				1x0 #[Type: Catalog]
				2x0 reduce [
					"Ahoj"
					to string! #{C48D}       ;; č
					to string! #{C4A8}       ;; Ĩ  (UTF-16BE 0128 contains `(` byte)
					to string! #{F09F9880}   ;; 😀 (surrogate pair)
					to string! #{C48D0A5C}   ;; č, LF and backslash
				]
			]
		]
		bin: encode 'pdf src
		--assert did find bin #{28 FEFF 01 5C72 29}          ;; (č), 0D byte escaped as \r
		--assert did find bin #{28 FEFF 01 5C28 29}          ;; (Ĩ) with escaped `(` byte
		--assert did find bin #{28 FEFF D83D DE00 29}        ;; (😀)
		--assert did find bin #{28 FEFF 01 5C72 00 5C6E 00 5C5C 29} ;; (č\n\\)
		p: decode 'pdf bin
		--assert p/objects/2x0 = src/objects/2x0
	--test-- "decode stream with indirect Length"
		;; Length object defined after the stream
		p: decode 'pdf pdf-bin {1 0 obj<<>>endobj^/2 0 obj<</Length 3 0 R>>stream^M^/Hello^M^/endstream^M^/endobj^/3 0 obj 5 endobj}
		--assert #{48656C6C6F} = p/objects/2x0/data
		--assert 3x0 = p/objects/2x0/spec/Length
		;; Length object defined before the stream (data containing `endstream` line)
		p: decode 'pdf pdf-bin {1 0 obj<<>>endobj^/3 0 obj 11 endobj^/2 0 obj<</Length 3 0 R>>stream^/a^/endstream^/endstream^/endobj}
		--assert #{610A656E6473747265616D} = p/objects/2x0/data
	--test-- "decode stream with wrong Length and CRLF"
		p: decode 'pdf pdf-bin {1 0 obj<<>>endobj^/2 0 obj<</Length 3>>stream^M^/Hello^M^/endstream^M^/endobj}
		--assert #{48656C6C6F} = p/objects/2x0/data
	--test-- "decompress-obj with Filter array"
		decompress-obj: :system/modules/pdf/decompress-obj
		bin: compress "Hello" 'zlib
		obj: make object! [
			spec: make map! reduce ['Length length? bin 'Filter [FlateDecode] 'DecodeParms reduce [#[Columns: 5]]]
			data: bin
		]
		decompress-obj obj
		--assert #{48656C6C6F} = obj/data
		--assert none? obj/spec/Filter
		--assert none? obj/spec/DecodeParms
		--assert 5 = obj/spec/Length
		;; more filters; only the first one is applied
		obj: make object! [
			spec: make map! reduce ['Length length? bin 'Filter [FlateDecode DCTDecode] 'DecodeParms reduce [none #[ColorTransform: 0]]]
			data: bin
		]
		decompress-obj obj
		--assert #{48656C6C6F} = obj/data
		--assert [DCTDecode] = obj/spec/Filter
		--assert [#[ColorTransform: 0]] = obj/spec/DecodeParms
		;; not a FlateDecode as the first filter
		obj: make object! [
			spec: make map! reduce ['Length length? bin 'Filter [DCTDecode FlateDecode]]
			data: bin
		]
		decompress-obj obj
		--assert bin = obj/data
		--assert [DCTDecode FlateDecode] = obj/spec/Filter
	--test-- "decode object stream with Filter array"
		objs: "<</X 1>> [1 2]"
		head: "3 0 4 9 "
		data: compress join head objs 'zlib
		p: decode 'pdf pdf-bin join #{} reduce [
			"1 0 obj^/<</A 1>>^/endobj^/"
			ajoin ["2 0 obj^/<</Type/ObjStm/N 2/First " length? head "/Filter[/FlateDecode]/Length " length? data ">>stream^/"]
			data
			"^/endstream^/endobj"
		]
		--assert [1x0 3x0 4x0] = keys-of p/objects
		--assert 1 = p/objects/3x0/X
		--assert [1 2] = p/objects/4x0
	--test-- "decompress-obj with not supported predictor"
		decompress-obj: :system/modules/pdf/decompress-obj
		bin: compress #{0102 0304} 'zlib
		obj: make object! [
			spec: make map! reduce ['Length length? bin 'Filter 'FlateDecode 'DecodeParms #[Predictor: 2 Columns: 2]]
			data: bin
		]
		decompress-obj obj
		;; TIFF predictor is not supported, so the object is not modified
		--assert bin = obj/data
		--assert 'FlateDecode = obj/spec/Filter
		--assert #[Predictor: 2 Columns: 2] = obj/spec/DecodeParms
	--test-- "decompress-obj with PNG predictors"
		either value? 'unfilter [
			;; 2 rows of 2 bytes, each with the Up filter type byte
			foreach predictor [10 11 12 13 14 15][
				bin: compress #{02 0102  02 0101} 'zlib
				obj: make object! [
					spec: make map! reduce ['Length length? bin 'Filter 'FlateDecode 'DecodeParms make map! reduce ['Predictor predictor 'Columns 2]]
					data: bin
				]
				decompress-obj obj
				--assert #{0102 0203} = obj/data
				--assert none? obj/spec/DecodeParms
				--assert 4 = obj/spec/Length
			]
			;; 2 colors, 8 bits; 1 column = 2 bytes per row and 2 bytes per pixel (Sub filter)
			bin: compress #{01 0102  01 0304} 'zlib
			obj: make object! [
				spec: make map! reduce ['Length length? bin 'Filter 'FlateDecode 'DecodeParms #[Predictor: 12 Colors: 2 Columns: 1]]
				data: bin
			]
			decompress-obj obj
			--assert #{0102 0304} = obj/data
		][	print "^-`unfilter` is not available!" ]
	--test-- "decode multiple incremental updates"
		p: decode 'pdf pdf-bin {1 0 obj<</V 1>>endobj
2 0 obj<</V 2>>endobj
trailer
<</Size 3>>
startxref
10
%%EOF
1 0 obj<</V 3>>endobj
trailer
<</Size 3>>
startxref
20
%%EOF
3 0 obj<</V 4>>endobj
1 0 obj<</V 5>>endobj
trailer
<</Size 4>>
startxref
30}
		--assert [1x0 2x0 3x0] = sort keys-of p/objects
		--assert 5 = p/objects/1x0/V   ;; redefined in the last update
		--assert 2 = p/objects/2x0/V
		--assert 4 = p/objects/3x0/V
		--assert p/trailer = #[Size: 4]
		--assert p/startxref = 30
	--test-- "decode with data after the last %%EOF"
		p: decode 'pdf join pdf-bin {1 0 obj<</V 1>>endobj} "garbage"
		--assert 1 = p/objects/1x0/V
	--test-- "decode with comments"
		p: decode 'pdf pdf-bin {% comment after header
1 0 obj % comment after obj
<< % comment in dictionary
/A 1 % comment after value
/B [1 % comment in array
2] /C (not % a comment)
>> % comment before endobj
endobj
%% comment between objects
%
2 0 obj [3]endobj
%comment at the end}
		o: p/objects/1x0
		--assert 1 = o/A
		--assert [1 2] = o/B
		--assert "not % a comment" = o/C
		--assert [3] = p/objects/2x0
	--test-- "decode with NUL and form feed as white-space"
		p: decode 'pdf pdf-bin {1 0 obj^L<</A^@1/B^L/Name^@/C[1^L2^@3]>>^@endobj^L^@2 0 obj [4]endobj}
		o: p/objects/1x0
		--assert 1 = o/A
		--assert 'Name = o/B
		--assert [1 2 3] = o/C
		--assert [4] = p/objects/2x0
	--test-- "decode hex strings"
		p: decode 'pdf pdf-bin {1 0 obj^/<</A <ABC> /B <a b^@c^Ld> /C <1>>>^/endobj}
		o: p/objects/1x0
		--assert #{ABC0} = o/A  ;; missing last digit is 0
		--assert #{ABCD} = o/B
		--assert #{10}   = o/C
	--test-- "decode invalid hex string"
		--assert none? decode 'pdf pdf-bin {1 0 obj^/<</A <ABCG>>>^/endobj}
	--test-- "decode object at exact xref offset"
		;; the xref entry of object 1 points into stream data (not reached by the sequential scan)
		;; and the byte before it is not a white-space, so it is loaded only with the exact offset
		obj1: "1 0 obj (A) endobj^/"
		obj2: "2 0 obj<</Length 19>>stream^/"
		ofs: 9 + (length? obj1) + (length? obj2) + 1
		body: ajoin [
			obj1 obj2 "X1 0 obj (B) endobj^/endstream^/endobj^/"
			"xref^/0 2^/0000000000 65535 f ^/" pad/with ofs -10 #"0" " 00000 n ^/"
			"trailer^/<</Size 2>>^/startxref^/0"
		]
		p: decode 'pdf pdf-bin body
		--assert "B" = p/objects/1x0
	--test-- "decode releases internal values"
		pdf-module: system/modules/pdf
		;; not terminated dictionary and array leave values on the internal stack
		--assert none? decode 'pdf pdf-bin {1 0 obj^/<</A [1 2}
		--assert empty? pdf-module/*stack
		--assert none? pdf-module/pdf
		p: decode 'pdf pdf-bin {1 0 obj<<>>endobj^/2 0 obj<</Length 5>>stream^/Hello^/endstream^/endobj}
		--assert #{48656C6C6F} = p/objects/2x0/data
		--assert empty? pdf-module/*stack
		--assert none? pdf-module/pdf
		--assert none? pdf-module/bytes
		--assert none? pdf-module/value
		--assert binary? encode 'pdf object [trailer: #[Root: 1x0] objects: #[1x0 #[Type: Catalog]]]
		--assert none? pdf-module/out
	--test-- "log level"
		;; default level is set on load, or the value set by user is kept
		--assert integer? select system/options/log 'pdf
	--test-- "decode without own log level"
		;; when removed, the global verbosity is used
		old: select system/options/log 'pdf
		remove/key system/options/log 'pdf
		quiet: system/options/quiet
		system/options/quiet: true ;; don't print info messages
		p: try [decode 'pdf pdf-bin {1 0 obj<</Title (Test)>>endobj^/trailer^/<</Info 1 0 R>>^/startxref^/0}]
		system/options/quiet: quiet
		if old [system/options/log/pdf: old]
		--assert object? p
		--assert "Test" = p/objects/1x0/Title
	--test-- "decode stream without end of line before endstream"
		p: decode 'pdf pdf-bin {1 0 obj<<>>endobj^/2 0 obj<</Length 5>>stream^/Helloendstream^/endobj^/3 0 obj [1]endobj^/4 0 obj<</Length 2>>stream^/Hi^/endstream^/endobj}
		--assert [1x0 2x0 3x0 4x0] = keys-of p/objects
		--assert #{48656C6C6F} = p/objects/2x0/data
		--assert [1] = p/objects/3x0
		--assert #{4869} = p/objects/4x0/data
	--test-- "decode linearized with first page and main XRef streams"
		;; the first page XRef stream has Root and Info, the main one (at offset /T) only Size
		xref1: #{01 0009 00}
		xref2: #{01 0009 00}
		obj1: "1 0 obj<</Linearized 1/T 0000>>endobj^/"
		obj2: join #{} reduce [
			ajoin ["2 0 obj<</Type/XRef/Size 10/Index[1 1]/W[1 2 1]/Root 3 0 R/Info 4 0 R/Prev 999/Length " length? xref1 ">>stream^/"]
			xref1 "^/endstream^/endobj^/"
			"3 0 obj<</Type/Catalog>>endobj^/"
			"4 0 obj<</Title (T)>>endobj^/"
		]
		obj9: join #{} reduce [
			ajoin ["9 0 obj<</Type/XRef/Size 11/Index[1 1]/W[1 2 1]/Length " length? xref2 ">>stream^/"]
			xref2 "^/endstream^/endobj"
		]
		;; offset of the main XRef stream
		ofs: 9 + (length? obj1) + (length? obj2)
		replace obj1 "/T 0000" join "/T " pad/with ofs -4 #"0"
		p: decode 'pdf pdf-bin join #{} reduce [obj1 obj2 obj9]
		--assert p/trailer/Size = 11  ;; from the main XRef stream
		--assert p/trailer/Root = 3x0 ;; kept from the first page XRef stream
		--assert p/trailer/Info = 4x0
		--assert p/trailer/Prev = 999
	--test-- "log startxref only when found"
		;; collect trace messages instead of printing them
		messages: copy []
		old-trace: :lib/log-trace
		lib/log-trace: func['id msg][append/only messages reduce [to word! id reduce msg]]
		old-level: system/options/log/pdf
		system/options/log/pdf: 4
		decode 'pdf pdf-bin {1 0 obj<</A 1>>endobj}
		decode 'pdf pdf-bin {1 0 obj<</A 1>>endobj^/startxref^/42}
		lib/log-trace: :old-trace
		system/options/log/pdf: old-level
		--assert [[PDF ["startxref offset:" 42]]] = messages
	--test-- "decode linearized with incremental update"
		;; object 2 is redefined in the update; the newer definition must stay
		p: decode 'pdf pdf-bin {1 0 obj<</Linearized 1/T 0>>endobj
%%EOF
2 0 obj (old) endobj
startxref
0
%%EOF
2 0 obj (new) endobj}
		--assert "new" = p/objects/2x0
	--test-- "decode numbers with leading zeros"
		p: decode 'pdf pdf-bin {1 0 obj<</A 007 /B -000.50 /C 0012 00 R /D [+01 2.]>>endobj}
		o: p/objects/1x0
		--assert 7 = o/A
		--assert -0.5 = o/B
		--assert 12x0 = o/C
		--assert [1 2.0] = o/D
	--test-- "decode result has references field"
		p: decode 'pdf pdf-bin {1 0 obj<</A 1>>endobj}
		--assert block? p/references
		--assert none? in p 'referencies
	===end-group===
]

~~~end-file~~~
