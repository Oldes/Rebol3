REBOL [
	title:  "Codec: PDF"
	name:    pdf
	type:    module
	options: [delay]
	version: 0.2.0
	file:    https://raw.githubusercontent.com/Oldes/Rebol3/master/src/mezz/codec-pdf.reb
	author: @Oldes
	history: [
		16-Sep-2021 @Oldes {Initial version - raw PDF data de/encode}
		18-Dec-2026 @Oldes {Fixes from AI assisted code review (Claude Opus 5.5)}
	]
	notes: {
		The codec is so far able to decode PDF's Carousel Object Structure into Rebol structure.
		https://web.archive.org/web/20121205012515/http://jimpravetz.com/blog/2012/12/in-defense-of-cos/
		http://what-when-how.com/itext-5/understanding-the-carousel-object-system-itext-5/

		It's not yet much useful for document creation, but more for examination deep PDF file structures.

		The loading is not optimal. It tries to load all objects even these not referenced in cross-reference table.
		It can be changed in the future, but so far, purpose of the code is to learn some PDF implementation details.
		It is not designed for real life processing of large PDF documents.

		Useful link for manual tests: https://www.pdf-online.com/osa/validate.aspx
	}
]

; default verbosity, if not set by user
unless system/options/log/pdf [system/options/log/pdf: 1]

;- locals:
pdf: out: value: stream: obj-id: ref-id: c: n: n1: n2: o: g: t: x: s: e:
bytes: end: len: year: month: day: hour: minute: second: z: none

sec-pad: #{28BF4E5E4E758A4164004E56FFFA01082E2E00B6D0683E802F0CA9FE6453697A}

;- Rules
rl_newline: [CRLF | LF | CR]
ch_number:        #(bitset! #{000000000000FFC0})                      ;charset "0123456789"
ch_octal:         #(bitset! #{000000000000FF})                        ;charset "01234567"
ch_delimiter:     #(bitset! #{0000000004C1000A0000001400000014})      ;charset "()<>[]{}/%"
ch_str-valid:     #(bitset! not #{00EC000000C0000000000008})          ;complement charset "^/^M^-^H^L()\"
ch_sp:            #(bitset! #{0040000080})                            ;charset " ^-"
ch_newline:       #(bitset! #{0024})                                  ;charset CRLF
ch_spnl:          #(bitset! #{806C000080})                            ;charset "^@ ^-^/^L^M"
ch_hex:           #(bitset! #{000000000000FFC07E0000007E})            ;charset [#"0" - #"9" #"a" - #"f" #"A" - #"F"]
ch_str:           #(bitset! not #{0000000000C0000000000008})          ;complement charset "\()"
ch_str-esc:       #(bitset! #{0000000000C0000000000008220228})        ;charset "nrtbf()\"
ch_not-hash:      #(bitset! not #{0000000010})                        ;complement charset "#"
ch_not-newline:   #(bitset! not #{0024})                              ;complement ch_newline
ch_not-delimiter: #(bitset! not #{0000000004C1000A0000001400000014})  ;complement ch_delimiter
ch_name:          #(bitset! not #{806C000084C1000A0000001400000014})  ;complement union ch_delimiter ch_spnl

rl_comment: [#"%" not "%EOF" any ch_not-newline [rl_newline | end]]
rl_ws:      [any [some ch_spnl | rl_comment]] ; white-space or comments
rl_boolean: ["true" (value: true) | "false" (value: false)]
rl_null:    ["null" (value: none) ]
rl_number:  [
	copy value [
		opt [#"-" | #"+"]
		[ some ch_number opt [#"." any ch_number]
		| #"." some ch_number ]
	] (value: load value)
]
rl_name:    [#"/" copy value any ch_name         (
	value: to ref! dehex/escape value #"#"
	try [value: to word! value]
)]
rl_hex-str: [
	#"<" (value: make binary! 32)
	any [copy c some ch_hex (append value c) | some ch_spnl] ; white-space is ignored
	#">"
	(
		; missing last digit is assumed to be 0
		if odd? length? value [append value #"0"]
		value: debase value 16
	)
]

rl_str: [
	some ch_str
	| #"(" while rl_str #")" ;@@ using `while` instead of `any` because `remove` would fail!
	| remove [#"\" rl_newline] ; line continuation
	| change [#"\" copy c 1 ch_str-esc] (
		select [
			#"n" #"^/"
			#"r" #"^M"
			#"t" #"^-"
			#"b" #"^H"
			#"f" #"^L"
			#"(" #"("
			#")" #")"
			#"\" #"\"
		] to char! c
	)
	| change [#"\" copy c 1 3 ch_octal] (
		; octal code is a byte value (high-order overflow is ignored)
		n: 0
		foreach d c [n: (n << 3) + d - 48]
		append make binary! 1 n and 255
	)
	| remove #"\" ; unknown escape, the backslash is ignored
]
rl_date: [
	"(D:"
		copy year 4 ch_number
		;; defaults must be binary like the copied values, so `rejoin` result is binary
		(month: day: to binary! "01" hour: minute: second: to binary! "00")
		opt [copy month  2 ch_number]
		opt [copy day    2 ch_number]
		opt [copy hour   2 ch_number]
		opt [copy minute 2 ch_number]
		opt [copy second 2 ch_number]
		;; invalid date fails, so the value is decoded as a string
		if (
			date? value: try [
				to date! to string! rejoin [
					day #"-" month #"-" year #"/"
					hour #":" minute #":" second
				]
			]
		)
		opt [
			#"Z"
			|
			(hour: minute: 0)
			copy z [#"+" | #"-"]
			copy hour   2 ch_number
			#"'"
			copy minute 2 ch_number
			#"'"
			(value/zone: to time! to string! rejoin [z hour #":" minute])
		]
	#")"
]
rl_str-raw: [
	; matches a string content without modifying the input
	some ch_str
	| #"(" any rl_str-raw #")"
	| #"\" skip
]
rl_string:  [
	#"("
	copy value any rl_str-raw
	#")"
	; resolve escapes in the copy, so the source data are not modified
	(parse value [while rl_str]) ;@@ using `while` instead of `any` by purpose mentioned in `rl_str`
	; text which is not valid UTF-8 (like encryption keys) is kept as binary
	(value: any [attempt [to string! value] value])
]
rl_ref-id: [
	copy n1 some ch_number some ch_sp
	copy n2 some ch_number
	(ref-id: as-pair n1: load n1 n2: load n2) ; ?? ref-id)
]
rl_reference: [
	rl_ref-id some ch_sp #"R" (value: ref-id)
]

*stack: copy []

rl_value: [
	  rl_name ;(try/with [value: to word! value][insert value #"/"])
	| rl_reference ;must be before number!
	| rl_number
	| rl_boolean
	| rl_date
	| rl_string
	| rl_hex-str
	| rl_dict
	| rl_array
	| rl_null
]

rl_dict: [
	"<<"
	(append/only *stack copy [])
	rl_ws
	any [
		rl_name (append last *stack value)
		rl_ws rl_value rl_ws
		(append/only last *stack value)
	]
	">>"
	(
		value: make map! take/last *stack
		len: value/Length
		; indirect length is none, when the referenced object is not loaded yet
		if pair? len [len: select pdf/objects len]
		;? value
		;? len
	)
	opt [
		rl_ws
		"stream"
		rl_newline
		[
			if (integer? len)
			copy bytes len skip ;t: (probe to-string copy/part t 15)
			opt rl_newline ; end of line before endstream is optional
			"endstream"
			|
			copy bytes to "^/endstream" 10 skip (
				; remove CR of the CRLF end of line
				if 0#0D = last bytes [take/last bytes]
				if integer? len [
					log-warn 'PDF ["Length of the object" obj-id "stream is incorrect!" len "<>" length? bytes]
				]
			)
		]
		rl_newline
		(
			stream: make object! [
				spec: value
				data: bytes
			]
			value: stream
			;? stream
		)
		rl_ws
	]
]
rl_array: [
	#"["
	(append/only *stack copy [])
	rl_ws
	any [
		rl_value rl_ws
		(append/only last *stack value)
	]
	#"]"
	(value: take/last *stack)
]

rl_obj: [
	rl_ref-id (obj-id: ref-id );? obj-id)
	some ch_sp
	"obj"
	rl_ws
		rl_value
	rl_ws
	"endobj"
	rl_ws
]

rl_xref: [
	"xref"
	rl_newline
	some [
		rl_ref-id
		rl_newline
		(log-trace 'PDF ["XREF" ref-id])
		n2 [
			copy o 10 ch_number #" "
			copy g  5 ch_number #" "
			copy t [#"n" | #"f"] any #" "
			rl_newline
			(
				o: load o
				g: load g
				t: to char! t
				repend pdf/referencies [o g t]
			)
		]
	]
]

rl_trailer: [
	"trailer"
	rl_newline
	rl_value
	rl_ws
	( pdf/trailer: value )
]

rl_startxref: [
	opt rl_trailer
	"startxref"
	rl_newline
	copy value some ch_number
	rl_newline
	(pdf/startxref: value: load value)
]

rl_import-object: [
	rl_ws
	rl_obj
	(
		;print ["=> obj " obj-id "==> " mold value]
		either all [
			object? value
			value/spec/Type = 'ObjStm
		][
			import-objstm value
		][
			put pdf/objects obj-id value ;@@ do warning when id is redefined?
		]
	)
]

rl_pdf: [
	"%PDF-" copy value [some ch_number #"." some ch_number] any ch_sp rl_newline
	(pdf/version: to string! value)
	rl_ws
	rl_pdf_body
	rl_ws
	"%%EOF"
	rl_ws
	; incremental updates
	any [rl_pdf_body "%%EOF" rl_ws]
	to end
]
rl_pdf_body: [
	rl_ws
	any rl_import-object
	rl_ws
	any rl_xref
	rl_ws
	opt rl_startxref (
		log-trace 'PDF ["startxref offset:" value]
	)
	rl_ws
]


decompress-obj: func[obj [object!] /local spec filter parms predictor colors bpc columns data][
	spec: obj/spec
	filter: spec/Filter
	parms:  spec/DecodeParms
	; Filter and DecodeParms may be arrays (with an entry for each filter)
	if block? filter [
		filter: first filter
		parms: either block? parms [first parms][parms]
	]
	if filter <> 'FlateDecode [exit]
	predictor: 1
	if map? parms [
		predictor: any [parms/Predictor 1]
		colors:    any [parms/Colors 1]
		bpc:       any [parms/BitsPerComponent 8]
		columns:   any [parms/Columns 1]
	]
	; only PNG predictors are supported, with other the data are kept untouched
	unless any [predictor = 1  all [predictor >= 10 predictor <= 15]][exit]
	try [
		data: decompress skip obj/data 2 'deflate
		if predictor >= 10 [
			; PNG predictors have the filter type stored in the first byte of each row
			data: unfilter/skip data
				(colors * bpc * columns + 7) >> 3  ; bytes per row
				max 1 (colors * bpc) >> 3          ; bytes per pixel
		]
		obj/data: data
		; remove the used filter and its parameters (not valid without the filter)
		either all [block? spec/Filter 1 < length? spec/Filter][
			spec/Filter: copy next spec/Filter
			spec/DecodeParms: if block? spec/DecodeParms [copy next spec/DecodeParms]
		][
			spec/Filter: spec/DecodeParms: none
		]
		spec/Length: length? obj/data
	]
]

import-objstm: function[obj [object!]][
	decompress-obj obj
	try/with [
		offsets: load to-string copy/part obj/data obj/spec/First
		;probe to-string obj/data
		obj-id: 0x0
		foreach [id ofs] offsets [
			;print [id ofs]
			obj-id/1: id
			if parse skip obj/data (ofs + obj/spec/First) [rl_value to end][
				;?? value
				put pdf/objects obj-id value
			]
		]
	][
		log-error 'PDF "Failed to unpack ObjStm"
		log-error 'PDF system/state/last-error
	]
]

form-ref: func[ref][
	ajoin [to integer! ref/1 #" " to integer! ref/2]
]
emit-block: func[val [block!]][
	out: insert out #"["
	forall val [ emit-val val/1 ] 
	out: insert out #"]"
]
emit-string: func[val [any-string!]][
	unless ascii? val [
		;; text with non-ASCII chars is stored as UTF-16BE with BOM
		val: join #{FEFF} iconv/to to binary! val 'UTF-8 'UTF-16BE
	]
	out: insert out #"("
	parse val [
		any [
			  s: some ch_str-valid e: (out: insert/part out s e)
			| 1 skip s: ( 
				out: insert out select [
					#"^/" "\n"
					#"^M" "\r"
					#"^-" "\t"
					#"^H" "\b"
					#"^L" "\f"
					#"("  "\("
					#")"  "\)"
					#"\"  "\\"
				] to char! s/-1
			)
		]
	]
	out: insert out #")"
]
emit-binary: func[val [binary!]][
	out: insert out ajoin [#"<" val #">"]
]
emit-name: func[name][
	out: insert out #"/"
	foreach byte to binary! form name [
		out: either any [
			byte < 0#21                ; white-space and control chars
			byte > 0#7E                ; non ASCII chars (UTF-8 bytes)
			byte = 0#23                ; number sign (#)
			pick ch_delimiter byte
		][
			insert insert out #"#" enbase byte 16
		][	insert out byte ]
	]
]
emit-indent: does [
	unless find " [" to char! out/-1 [out: insert out #" "]
]
emit-val: func[val][
	switch/default type?/word :val [
		ref!
		word!    [ emit-name val ]
		pair!    [
			emit-indent
			out: insert insert out form-ref val " R"
		]
		decimal!
		integer!
		logic!   [
			emit-indent
			out: insert out form val
		]
		block!   [ emit-block val ]
		map!     [ emit-obj val ]
		object!  [ emit-stream val ]
		string!
		email!   [ emit-string val ]
		binary!  [ emit-binary val ]
		date!    [ emit-string form-pdf-date val ]
		none!    [
			emit-indent
			out: insert out "null"
		]
	][
		cause-error 'script 'invalid-type type? :val
	]
]
emit-obj: func[obj][
	out: insert out "<<"
	foreach [key val] obj [
		unless none? val [
			emit-name key
			emit-val val
		]
	]
	out: insert out ">>"
]

get-xref-count: function[xrefs n][
	xref: xrefs
	while [2 <= length? xref][
		i: xref/1/1
		either (i - n) <= 1 [
			n: i
			xref: skip xref 2
		][  break ]
	]
	to integer! n
]

emit-stream: func[obj [object!] /local data spec][
	; work on a copy of the spec, so the source object is not modified
	spec: either map? spec: select obj 'spec [copy spec][make map! [Length: 0]]
	data: any [select obj 'data #{}]
	unless binary? data [
		; make sure that data are in binary, so the length is correct!
		data: to binary! data
	]
	unless any [           ; don't use compression 
		spec/Filter        ; if there is already some filter
		300 > length? data ; if data are small enough
	][
		spec/Filter: 'FlateDecode
		data: compress data 'zlib
	]
	spec/Length: length? data
	emit-obj spec
	out: insert insert insert out "stream^M^/" data "^M^/endstream"
]

rebol-version-str: rejoin ["Rebol/" system/product " Version " system/version]


remove-metadata: function [pdf [object!]][
	if all [
		objs: pdf/objects
		root: select objs pdf/trailer/Root
		meta: select objs id: root/Metadata
	][
		put objs id none
		root/Metadata: none
	]
]

form-pdf-date: function[d [date!]][
	z: any [d/zone 0:0]
	format/pad ["D:" -4 -2 -2 -2 -2 -2 1 -2 #"'" -2 #"'"] reduce [
		d/year d/month d/day d/hour d/minute d/second
		either z < 0:0 [#"-"][#"+"] z/hour z/minute
	] #"0"
]

build-pdf-tree: function[
	{Builds PDF-tree from a loaded PDF object}
	pdf [object!]
][
	unless all [
		map? trailer: select pdf 'trailer
		map? objects: select pdf 'objects
	][ return none ]
	;@@TODO...
]


decode-xref: func[value /local a b c inp index f1 f2 f3 type trailer][
	if all [
		object? value
		value/spec/Type = 'XRef
	][
		decompress-obj value

		index: any [
			value/spec/Index
			reduce [0 value/spec/Size]
		]
		
		set [a b c] value/spec/W
		inp: copy value/data ; copy, because `take` would modify the stream data
		foreach [id sz] index [
			loop sz [
				; when the first field width is 0, the type is 1
				f1: either a = 0 [1][to integer! take/part inp a]
				f2: to integer! take/part inp b
				f3: to integer! take/part inp c
				; using the same layout as entries from the cross-reference table:
				;   type 0: next free object number, generation, #"f"
				;   type 1: offset, generation, #"n"
				;   type 2: object stream number, index in the stream, #"c"
				if type: pick [#"f" #"n" #"c"] f1 + 1 [
					repend pdf/referencies [f2 f3 type]
				]
			]
		]

		; the stream dictionary is also the trailer (without stream specific keys)
		trailer: copy value/spec
		foreach key [Type W Index Length Filter DecodeParms][
			remove/key trailer key
		]
		; keep keys from a previously read trailer (linearized files have the first page one)
		if map? pdf/trailer [
			foreach [key val] pdf/trailer [
				unless select/case trailer key [put trailer key val]
			]
		]
		pdf/trailer: trailer
	]
]

register-codec [
	name:  'pdf
	type:  'application
	title: "Portable Document Format"
	suffixes: [%.pdf]

	decode: func [
		{Extract content of the PDF file}
		data  [binary! file! url!]
		/local tmp info keys obj1 obj2 enc md5 key
	][
		unless binary? data [ data: read data ]
		pdf: make object! [
			version:     none
			file-size:   length? data
			trailer:     none
			objects:     copy #[]
			referencies: copy  []
			startxref:   none
		]

		clear *stack ; may contain values from a previous failed parse
		unless parse data rl_pdf [
			log-error 'PDF "Failed to parse PDF!"
			clear *stack
			pdf: value: stream: bytes: none
			return none
		]
		value: stream: bytes: obj-id: ref-id: none ; release internal values
		new-line/all/skip pdf/referencies true 3 ; prettifies the block
		;? pdf halt
		keys: keys-of pdf/objects
		if all [
			;none? pdf/trailer
			map? obj1: pdf/objects/(keys/1)
			obj1/Linearized
		][
			;? obj1
			;clear pdf/objects
			if all [
				keys/2
				object? obj2: pdf/objects/(keys/2)
				obj2/spec/Type = 'XRef
			][
				decode-xref obj2
			]

			;probe to-string copy/part skip data obj1/T 20

			parse skip data obj1/T [
				rl_ws
				rl_obj 
				(
					;log-trace 'PDF  ["=> obj " obj-id "==> " mold value]
					;?? value
					decode-xref value
					;?? pdf/trailer
					
				)
			]

			parse find/tail data to-binary "%%EOF" [
				rl_ws
				any rl_import-object
			]
		]
		if all [
			none? pdf/trailer
			integer? pdf/startxref
		][
			; PDF 1.5+ may use only a cross-reference stream (without trailer dictionary)
			parse skip data pdf/startxref [
				rl_ws
				rl_obj
				(decode-xref value)
			]
		]
		if not empty? pdf/referencies [
			foreach [ofs id type] pdf/referencies [
				if type = #"n" [
					parse (skip data ofs) rl_import-object ; offsets are 0-based
				]
			]
		]

		if all [
			pdf/trailer
			enc: pdf/trailer/Encrypt
			enc: pdf/objects/:enc
		][
			log-info 'PDF ["Encrypted using: ^[[m" enc/Filter "v:" enc/V "r:" enc/R]
			;@@ TODO...
			;? enc
			;if all [enc/Filter = 'Standard enc/V = 1][
			;	md5: open checksum:md5
			;	
			;	key: binary/write 64 [
			;		BYTES :sec-pad BYTES :enc/O ui32be :enc/P
			;	]
			;	? key
			;	binary/write key probe first pdf/trailer/ID
			;	? key
			;	md5: checksum key/buffer 'md5 
			;	? md5
			;	key: rc4/key copy/part md5 5
			;	? key
			;	probe rc4/stream key enc/U
			;]
		]
		if all [
			pdf/trailer
			map? info: try [pdf/objects/(pdf/trailer/info)]
		][
			if info/Author       [log-info 'PDF ["Author:  ^[[m" info/Author]]
			if info/Title        [log-info 'PDF ["Title:   ^[[m" info/Title]]
			if info/CreationDate [log-info 'PDF ["Created: ^[[m" info/CreationDate]]
			if info/ModDate      [log-info 'PDF ["Modified:^[[m" info/ModDate]]
			if info/Producer     [log-info 'PDF ["Producer:^[[m" info/Producer]]
			if info/Creator      [log-info 'PDF ["Creator: ^[[m" info/Creator]]
		]
		also pdf pdf: value: stream: bytes: none ; return result and release internal values
	]
	encode: func [
		pdf [object!]
		/local xref xref-pos i n last-obj-id version trailer objects info root
	][
		;@@ TODO!
		;-- This is just very simple encoder with not linearized output!
		;-- It does no input validity checks so user is responsible to provide
		;-- well formated pdf input object.

		;- validate minimal requirements...
		objects: select pdf 'objects
		unless any [map? objects block? objects][
			log-error 'PDF "Missing valid objects list!"
			return none
		]
		trailer: select pdf 'trailer
		unless trailer [
			put pdf 'trailer trailer: copy #[Info: #(none) Root: #(none)]
		]
		unless root: trailer/Root [
			log-trace 'PDF "Trying to locate `Catalog` in PDF objects."
			foreach [ref obj] pdf/objects [
				if all [map? obj obj/Type = 'Catalog][
					trailer/Root: ref
					break
				]
			]
		]
		unless root: trailer/Root [
			log-error 'PDF "Missing required `Catalog` object!"
			return none
		]
		if info: pick pdf/objects trailer/Info [
			unless info/CreationDate [info/CreationDate: now]
			if any [not info/Creator  info/Creator  = "Rebol"] [ info/Creator:  rebol-version-str ]
			if any [not info/Producer info/Producer = "Rebol"] [ info/Producer: rebol-version-str ]
			
			
			info/ModDate: now
		]

		unless version: select pdf 'version [ version: @1.3	]
		if decimal?  version [version: form version]
		unless parse version [some ch_number #"." some ch_number end][
			log-error 'PDF ["Invalid PDF version:" mold version]
			return none
		]

		;- File header..                                              
		out: make binary! any [select pdf 'file-size 60000]
		out: insert out ajoin ["%PDF-" version "^M%"]
		out: insert out #{E2E3CFD30D0A} ;= %âãÏÓ
		xref: copy []


		;- File body                                                  
		foreach [ref obj] pdf/objects [
			if none? obj [continue] ; removed object (like in `remove-metadata`)
			append xref reduce [ref -1 + index? out] 
			out: insert insert out form-ref ref " obj^M"
			emit-val obj

			out: insert out "^Mendobj^M"
		]

		;- Cross-Reference Table                                      
		xref-pos: out
		sort/skip xref 2
		i: 0
		n: get-xref-count xref i
		out: insert out ajoin [
			"xref^M^/0 " 1 + n "^M^/0000000000 65535 f^M^/"
		]
		for i 0 n - 1 1 [
			last-obj-id: to integer! xref/1/1
			out: insert out format/pad [-10 #" " -5 " n^M^/"] reduce [xref/2 to integer! xref/1/2] #"0"
			xref: skip xref 2
		]
		while [not tail? xref][
			i: to integer! xref/1/1
			n: get-xref-count xref i
			;print [i n]
			i: i - 1
			out: insert out ajoin [
				"" i + 1 #" " (n - i) "^M^/"
			]
			while [i < n] [
				last-obj-id: to integer! xref/1/1
				out: insert out format/pad [-10 #" " -5 " n^M^/"] reduce [xref/2 to integer! xref/1/2] #"0"
				xref: skip xref 2
				++ i
			]
		]
		;- File Trailer                                               
		out: insert out "trailer^M^/"
		; emit a copy, so the source trailer is not modified
		trailer: copy trailer
		trailer/Size: 1 + any [last-obj-id 0]
		; offsets of previous sections are not valid in the new file
		trailer/Prev: trailer/XRefStm: none
		emit-val trailer
		out: insert out ajoin ["^M^/startxref^M^/" -1 + index? xref-pos "^M^/%%EOF^M^/"]

		also head out out: none ; return result and release the internal value
	]

	identify: function [data [binary!]][
		parse data ["%PDF-" to end]
	]
]