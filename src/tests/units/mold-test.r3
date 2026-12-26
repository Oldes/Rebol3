Rebol [
	Title:   "Rebol MOLD test script"
	Author:  "bitbegin"
	File: 	 %mold-test.r3
	Tabs:	 4
	Needs:   quick-test
	type:    private
]

#include  %../../../quick-test/quick-test.red

~~~start-file~~~ "MOLD"

===start-group=== "string-basic"

	--test-- "mold-string-baseic-1"
		a: ""				;-- literal: ""
		b: {""}
		--assert b = mold a

	--test-- "mold-string-baseic-2"
		a: {}				;-- literal: ""
		b: {""}
		--assert b = mold a

	--test-- "mold-string-baseic-3"
		a: "{}"				;-- literal: "{}"
		b: {"{}"}
		--assert b = mold a

	--test-- "mold-string-baseic-4"
		a: {""}				;-- literal: {""}
		b: {{""}}
		--assert b = mold a

	--test-- "mold-string-baseic-5"
		a: "{"				;-- literal: "{"
		b: {"^{"}
		--assert b = mold a

	--test-- "mold-string-baseic-6"
		a: "}"				;-- literal: "}"
		b: {"^}"}
		--assert b = mold a

	--test-- "mold-string-baseic-7"
		a: {"}				;-- literal: {"}
		b: {{"}}
		--assert b = mold a

	--test-- "mold-string-baseic-8"
		a: {""}				;-- literal: {""}
		b: {{""}}
		--assert b = mold a

	--test-- "mold-string-baseic-9"
		a: "}{"				;-- literal: "}{"
		b: {"^}^{"}
		--assert b = mold a

	--test-- "mold-string-baseic-10"
		a: "^""				;-- literal: {"}
		b: {{"}}
		--assert b = mold a

	--test-- "mold-string-baseic-11"
		a: "^"{"			;-- literal: {"^{}
		b: {^{"^^^{^}}
		--assert b = mold a

	--test-- "mold-string-baseic-12"
		a: "^"{}"			;-- literal: {"{}}
		b: {{"{}}}
		--assert b = mold a

	--test-- "mold-string-baseic-13"
		a: "^"}{"			;-- literal: {"^}^{}
		b: {{"^^}^^{}}
		--assert b = mold a

	--test-- "mold-string-baseic-14"
		a: {^{}				;-- literal: "{"
		b: {"^{"}
		--assert b = mold a

	--test-- "mold-string-baseic-15"
		a: {^{"}			;-- literal: {^{"}
		b: {^{^^^{"^}}
		--assert b = mold a

	--test-- "mold-string-baseic-16"
		a: "{{{"			;-- literal: "{{{"
		b: {"^{^{^{"}
		--assert b = mold a

	--test-- "mold-string-baseic-17"
		a: "}}}"			;-- literal: "}}}"
		b: {"^}^}^}"}
		--assert b = mold a

	--test-- "mold-string-baseic-18"
		a: "{{{}}}}"		;-- literal: "{{{}}}}"
		b: {"{{{}}}^}"}
		--assert b = mold a

	--test-- "mold-string-baseic-19"
		a: "}{}"			;-- literal: "}{}"
		b: {"^}{}"}
		--assert b = mold a

	--test-- "mold-string-baseic-20"
		a: "}{{}"			;-- literal: "}{{}"
		b: {"^}^{^{^}"}
		--assert b = mold a

	--test-- "mold-string-baseic-21"
		a: "}{{}}"			;-- literal: "}{{}}"
		b: {"^}{{}}"}
		--assert b = mold a

	--test-- "mold-string-baseic-22"
		a: "{}{"			;-- literal: "{}{"
		b: {"{}^{"}
		--assert b = mold a

	--test-- "mold-string-baseic-23"
		a: "{}{}{"			;-- literal: "{}{"
		b: {"{}{}^{"}
		--assert b = mold a

	--test-- "mold issue #1486"
		;@@ https://github.com/Oldes/Rebol-issues/issues/1486
		--assert {"^^(1E)"} = mold "^(1E)" ; double ^ because it's a string in a string

===end-group=== 

===start-group=== "mold string!"
	
	--test-- "mold-string-1"
		a: "abc"			;-- literal: "abc"
		b: {"abc"}
		--assert b = mold a

	--test-- "mold-string-2"
		a: "a^"bc"			;-- literal: {a"bc}
		b: {{a"bc}}
		--assert b = mold a

	--test-- "mold-string-3"
		a: "a{bc"			;-- literal: "a{bc"
		b: {"a^{bc"}
		--assert b = mold a

	--test-- "mold-string-4"
		a: "a}{bc"			;-- literal: "a}{bc"
		b: {"a^}^{bc"}
		--assert b = mold a

	--test-- "mold-string-5"
		a: "a}{bc"			;-- literal: "a}{bc"
		b: {{"a^^}^^{bc"}}
		--assert b = mold mold a

	--test-- "mold-string-6"
		a: "a^"b^"c"		;-- literal: {a"b"c}
		b: {{a"b"c}}
		--assert b = mold a

	--test-- "mold-string-7"
		a: "a{}bc"			;-- literal: "a{}bc"
		b: {"a{}bc"}
		--assert b = mold a

	--test-- "mold/part string!"
		--assert       "" = mold/part "abcd" -2
		--assert       "" = mold/part "abcd"  0
		--assert      {"} = mold/part "abcd"  1
		--assert     {"a} = mold/part "abcd"  2
		--assert {"abcd"} = mold/part "abcd" 10

	--test-- "mold/form string with a special chars"
	;@@ https://github.com/Oldes/Rebol-issues/issues/2574
		s: "ab"
		for i 127 159 1 [
			s/1: to char! i
			--assert all [
				2 = length? s
				i = to integer! s/1
				s/2 = #"b"
				8 = length? v: mold s
				v/2 = #"^^"
				v/3 = #"("
			]
			--assert all [
				2 = length? v: form s
				i = to integer! v/1
				v/2 = #"b"
			]
			--assert all [
				8 = length? v: mold/all s
				v/2 = #"^^"
				v/3 = #"("
			]
			--assert all [
				s = try [load save %tmp2574 s] 
			]
		]
		try [delete %tmp2574]

	--test-- "mold/form string with char above Basic Multilingual Plane"
	;@@ https://github.com/Oldes/Rebol-issues/issues/683
		--assert {"😜"} = mold to string! #{F09F989C}

	--test-- "mold string with null char"
		--assert {"^^@a"} == mold {^@a}
		--assert {{^^@"}} == mold {^@"}

	--test-- "mold/all of UTF-8 string not at head"
		--assert {#(string! "🙂b" 2)} == mold/all next "🙂b"
		--assert "b" == #(string! "🙂b" 2)
		--assert 2 == index? #(string! "🙂b" 2)
		--assert "b" == load mold/all next "🙂b"
		--assert tail? #(string! "🙂b" 3)
		--assert tail? #(string! "🙂b" 100)
		;; binary keeps index in bytes
		--assert {#(binary! #{F09F998262} 5)} == mold/all skip #{F09F998262} 4


===end-group=== 

===start-group=== "mold string! escapes"
	;; Mold_String_Series copies runs of bytes which need no escape and
	;; escapes the others by a byte class table; these pin every class.
	--test-- "mold string! control chars"
		--assert {"a^^-b"} == mold "a^-b"
		--assert {"a^^/b"} == mold "a^/b"
		--assert {"^^@^^A^^_"} == mold "^@^A^_"
		--assert {"a^^^^b"} == mold "a^^b"
	--test-- "mold string! paren escapes"
		--assert {"a^^(1E)b"} == mold "a^(1E)b"
		--assert {"a^^(7F)b"} == mold "a^(7F)b"
		--assert {"^^(80)^^(9F)"} == mold "^(80)^(9F)"
	--test-- "mold string! non-ASCII is not escaped"
		--assert {"^(A0)é€😀"} == mold "^(A0)é€😀"
		--assert {"x^^(9F)^(A0)y"} == mold "x^(9F)^(A0)y"
	--test-- "mold string! quoted or braced"
		s: append/dup copy "" #"a" 50
		--assert (ajoin [{"} s {"}]) == mold s
		append s #"a"
		--assert (ajoin ["{" s "}"]) == mold s
		--assert {{a"b}} == mold {a"b}
		--assert {"a^^/b^^/c"} == mold "a^/b^/c"
		--assert "{a^/b^/c^/d}" == mold "a^/b^/c^/d"
	--test-- "mold string! braced keeps quotes and newlines, escapes the rest"
		--assert "{a^/b^/c^/^^-^"}" == mold "a^/b^/c^/^-^""
		--assert "{a^/b^/c^/^^(7F)^^(80)é}" == mold "a^/b^/c^/^(7F)^(80)é"
	--test-- "mold string! braces"
		--assert "{a^/b^/c^/{x}}" == mold "a^/b^/c^/{x}"
		--assert "{a^/b^/c^/^^}x^^{}" == mold "a^/b^/c^/}x{"
		--assert "{a^/b^/c^/^^{x}" == mold "a^/b^/c^/{x"
	--test-- "mold string! at an index"
		--assert {"ab"} == mold next "😀ab"
		--assert {"^^-"} == mold skip "abc^-" 3
	--test-- "mold/part string! with escapes"
		--assert {"a^^} == mold/part "a^-bcdef" 3
		;; é counts as one char; the cut may fall inside an escape
		--assert {"é^^(} == mold/part "é^(80)bcdef" 3

===end-group===

===start-group=== "mold url!"
	
	--test-- "mold url"
		--assert "ftp://"  = mold ftp://
		--assert "ftp://š" = mold ftp://š
		--assert "ftp://+" = mold ftp://+
		--assert "ftp://%2b" = mold ftp://%2b
		--assert "ftp://%2B" = mold ftp://%2B
		--assert "ftp://%20" = mold ftp://%20
	--test-- "mold append url"
		--assert "ftp://a" = mold append ftp:// #"a"
		--assert "ftp://a" = mold append ftp://  "a"
		--assert "ftp://š" = mold append ftp://  "š"
		--assert "ftp://+" = mold append ftp://  "+"
		--assert "ftp://%28" = mold append ftp:// "%28"
		--assert "ftp://(" = dehex mold append ftp:// "%28"
	--test-- "mold url escaping"
		for i 0 255 1 [
			f2: try [load mold f1: append copy a:/ to char! i]
			--assert f2 == f1
		]
	--test-- "url with construction syntax needed"
		--assert {#(url! "")}  == mold clear ftp://
		--assert {#(url! "a")} == mold as url! "a"
		--assert {#(url! "a:")} == mold as url! "a:"
		--assert {#(url! ":a")} == mold as url! ":a"
		--assert {#(url! "::a")} == mold as url! "::a"
		--assert "a::"  == mold as url! "a::"
		--assert "a::a" == mold as url! "a::a"
		--assert "a:a"  == mold as url! next "aa:a"
		--assert {#(url! "aa:a" 2)} == mold/all as url! next "aa:a"
		--assert {#(url! "a:a" 2)} == mold as url! next "a:a"
		--assert {#(url! "%aa")} == mold as url! "%aa"

===end-group=== 


===start-group=== "mold file!"
	
	--test-- "mold file escaping"
		;@@ https://github.com/Oldes/Rebol-issues/issues/2491
		for i 0 255 1 [
			f2: try [load mold f1: append copy %a to char! i]
			--assert f1 == f2
		]
		;@@ https://github.com/Oldes/Rebol-issues/issues/1415
		--assert "%%5E" == mold to-file "^^"
		;@@ https://github.com/Oldes/Rebol-issues/issues/1442
		--assert "%a%02c" == mold to-file "a^Bc"
		--assert {%"a b"} == mold to-file "a^ b"

		--assert "%a@b" == mold to-file "a@b"

	--test-- "mold file with colon"
		--assert "%c:/foo" == mold %c:/foo
		--assert "%c:/foo" == mold %c:\foo
		--assert "%c:/foo" == mold %"c:/foo"
		--assert "%c:/foo" == mold %"c:\foo"
		--assert "%a:b"    == mold %a:b
		--assert "%x:"     == mold %x:
		--assert "%x:"     == mold %"x:"
		--assert {%":"}    == mold to-file ":"
		foreach s ["c:/foo" "x:" ":" ":a" "a::b" "a:b:" "%:"] [
			--assert (to-file s) == load mold to-file s
		]

	--test-- "mold file with quoted notation"
		--assert {%"a b"}             == mold as file! "a b"
		--assert {%"my file (1).txt"} == mold as file! "my file (1).txt"
		--assert {%"[a]{b}<c>"}       == mold as file! "[a]{b}<c>"
		--assert {%":"}               == mold as file! ":"
		--assert {%"a b%25"}          == mold as file! "a b%"
		--assert {%"a b%5C"}          == mold as file! "a b\"
		--assert {%"a%22b c"}         == mold as file! {a"b c}
		--assert {%"a%3Bb c"}         == mold as file! "a;b c"
		--assert {%"a%5Eb c"}         == mold as file! "a^^b c"
		--assert {%"a%09b c"}         == mold as file! "a^-b c"
		--assert "%c:%5C"             == mold as file! "c:\"
		--assert "%a%3Bb"             == mold as file! "a;b"
		--assert "%abc"               == mold %abc
	--test-- "mold quoted file escaping"
		for i 0 255 1 [
			f1: as file! rejoin ["a b" to char! i]
			--assert f1 == try [load mold f1]
		]

===end-group=== 


===start-group=== "mold char!"
	--test-- "mold invisible chars"
		;@@ https://github.com/Oldes/Rebol-issues/issues/2562
		for i 127 159 1 [
			--assert all [8 = length? v: mold to char! i  v/4 = #"("]
		]
		;@@ https://github.com/Oldes/Rebol-issues/issues/2564
		--assert #{2322C2A022} == to binary! mold to char! 160
===end-group=== 


===start-group=== "mold integer!"
	--test-- "mold min integer"
		;@@ https://github.com/Oldes/Rebol-issues/issues/2650
		--assert "-9223372036854775808" == mold 0#8000000000000000
	--test-- "mold max integer"
		--assert "9223372036854775807" == mold 0#7FFFFFFFFFFFFFFF

===end-group=== 

===start-group=== "mold-all"
	;@@ https://github.com/Oldes/Rebol-issues/issues/2159
	--test-- "mold-true" --assert "#(true)" = mold true

	--test-- "mold-all-true" --assert "#(true)" = mold/all true

	--test-- "mold-false" --assert "#(false)" = mold false

	--test-- "mold-all-false" --assert "#(false)" = mold/all false

	--test-- "mold-none" --assert "_" = mold none

	--test-- "mold-all-none" --assert "_" = mold/all none

	--test-- "mold-block" --assert "[true false none #(true) #(false) _]" = mold [true false none #(true) #(false) #(none)]

	--test-- "mold-all-block"
		--assert "[true false none #(true) #(false) _]" = mold/all [true false none #(true) #(false) #(none)]

	--test-- "mold/all block at tail"
	;@@ https://github.com/Oldes/Rebol-issues/issues/1192
		--assert "#(path! [p p] 3)" = mold/all next next 'p/p
		--assert "#(block! [a b] 3)" = mold/all next next [a b]

	--test-- "mold/all series"
	;@@ https://github.com/Oldes/Rebol-issues/issues/2022
		--assert {#(email! "")}      == mold/all #(email! "")
		--assert {#(email! "a")}     == mold/all #(email! "a")
		--assert {#(url! "")}        == mold/all #(url! "")
		--assert {#(url! "a")}       == mold/all #(url! "a")
		--assert {#(tag! "")}        == mold/all #(tag! "")
		--assert {#(image! 0x0 #{})} == mold/all #(image! 0x0 #{})
		--assert {#(path! [])}       == mold/all quote #(path! [])
		--assert {#(set-path! [])}   == mold/all quote #(set-path! [])
		--assert {#(get-path! [])}   == mold/all quote #(get-path! [])
		--assert {#(lit-path! [])}   == mold/all quote #(lit-path! [])
		--assert {#(path! [a])}      == mold/all quote #(path! [a])
		--assert {#(set-path! [a])}  == mold/all quote #(set-path! [a])
		--assert {#(get-path! [a])}  == mold/all quote #(get-path! [a])
		--assert {#(lit-path! [a])}  == mold/all quote #(lit-path! [a])
		--assert {#(path! [])}       == mold/all clear quote  a/b
		--assert {#(set-path! [])}   == mold/all clear quote  a/b:
		--assert {#(get-path! [])}   == mold/all clear quote :a/b
		--assert {#(lit-path! [])}   == mold/all clear quote 'a/b
		--assert {#(path! [b])}      == mold/all remove quote  a/b
		--assert {#(set-path! [b])}  == mold/all remove quote  a/b:
		--assert {#(get-path! [b])}  == mold/all remove quote :a/b
		--assert {#(lit-path! [b])}  == mold/all remove quote 'a/b

	--test-- "mold/all block with index over tail"
		a: [1 2 3 4]
		b: tail a
		clear a 
		--assert "[]" == mold/all b
		a: 'a/b/c/d/e
		b: tail a
		clear a 
		--assert "#(path! [])" == mold/all b
	--test-- "mold/all string with index over tail"
		a: "12345678"
		b: tail a
		clear a 
		--assert {#(string! "" 9)} == mold/all b


===end-group=== 


===start-group=== "mold object!"

	--test-- "mold/flat object!"
	;@@ https://github.com/Oldes/Rebol-issues/issues/2357
		o: make object! [
			a: [ 1 2 
				 3 4
			]
		]
		--assert "make object! [a: [1 2 3 4]]" = mold/flat o

	--test-- "mold system"
		--assert "make" = mold/part system 4
		--assert (mold/part system 12) = (copy/part mold system 12)

===end-group===

===start-group=== "mold event!"
	;@@ https://github.com/Oldes/Rebol-issues/issues/830
	--test-- "mold/flat event!"
	;@@ https://github.com/Oldes/Rebol-issues/issues/2387
		--assert "make event! [type: 'lookup]" = mold/flat make event! [type: 'lookup]

	--test-- "mold/all event!"
	;@@ https://github.com/Oldes/Rebol-issues/issues/990
		--assert event? load mold/all make event! []

	--test-- "issues/2362"
	;@@ https://github.com/Oldes/Rebol-issues/issues/2362
		p: make object! [x: "foo"]
		e: make event! [type: 'lookup port: p]
		--assert (mold/flat e) = {make event! [type: 'lookup source: make object! [x: "foo"]]}
		e: make event! [type: 'move offset: 10x20]
		--assert (mold/flat e) = {make event! [type: 'move offset: 10x20]}
		
		; only code or offset may be used!
		e: make event! [type: 'move code: 100 offset: 10x20]
		--assert (mold/flat e) = {make event! [type: 'move offset: 10x20]}
		e: make event! [type: 'move offset: 10x20 code: 100]
		--assert (mold/flat e) = {make event! [type: 'move code: 100]}

===end-group===

===start-group=== "mold block!"
	b: [
		1 2
		3 4
	]
	c: reduce [
		"A"
		b
	]
	--test-- "mold/flat block!"
	;@@ https://github.com/Oldes/Rebol-issues/issues/2388
		--assert (mold/flat b) = "[1 2 3 4]" 
		--assert (mold/flat c) = {["A" [1 2 3 4]]}

	--test-- "mold/flat/all block!"
		--assert (mold/flat/all c) = {["A" [1 2 3 4]]}
		--assert (mold/flat/all next c) = {#(block! ["A" [1 2 3 4]] 2)}

	--test-- "mold/only"
	;@@ https://github.com/Oldes/Rebol-issues/issues/732
		--assert "1 2^/3 4" = mold/only b

	--test-- "mold/part block!"
		--assert "[1 2" = mold/part/flat b 4
		--assert "[1 2 3 4]" = mold/part/flat b 100

	--test-- "issue-1439"
	;@@ https://github.com/Oldes/Rebol-issues/issues/1439
		--assert "1^/2^/3" = mold/only load "[1^/2^/3^/]"
		--assert "1 2^/3^/4" = mold/only load "[1 2^/3^/4^/]"
		--assert "1 2^/3^/4^/5" = mold/only load "[1 2^/3^/4^/5]"

	--test-- "issue-2279"
	;@@ https://github.com/Oldes/Rebol-issues/issues/2279
		--assert "[[[^/    1^/]]]" = mold load {[[[^/1^/]]]}

	--test-- "remold"
	;@@ https://github.com/Oldes/Rebol-issues/issues/983
		--assert {[[1 2 3 4] ["A" [1 2 3 4]]]} = remold/flat [b c]

===end-group===

===start-group=== "mold map!"
	--test-- "mold map!"
		m: make map! [
			a: 1
			b: 2
			c: [
				3 4
			]
		]

		--assert (mold m) = {#[
    a: 1
    b: 2
    c: [
        3 4
    ]
]}

	--test-- "mold/flat map!"
		;@@ https://github.com/Oldes/Rebol-issues/issues/2401
		--assert       "#[a: 1 b: 2 c: [3 4]]"  = mold/flat m
		--assert "#(map! [a: 1 b: 2 c: [3 4]])" = mold/flat/all m

	--test-- "mold with recursive value"
		m/c: m
		--assert "#[a: 1 b: 2 c: #[...]]" = mold/flat m
		;; there is no construction syntax for a value which contains itself
		--assert all [
			error? e: try [mold/all m]
			e/id = 'recursive-value
			e/arg1 = map!
		]
		o: object [a: 1 b: none]
		o/b: o
		--assert "make object! [a: 1 b: make object! [...]]" = mold/flat o
		--assert all [
			error? e: try [mold/all o]
			e/id = 'recursive-value
			e/arg1 = object!
		]
		--assert "make object! [a: 1 b: make object! [...]]" = mold/flat o ;; still usable after the error
		;; path, which must be molded using construction syntax, must not switch it on for the next values
		--assert "[#(path! [1 2]) make object! [a: 1 b: make object! [...]]]" = mold/flat reduce [to path! [1 2] o]
		--assert "[#(path! [1 2]) #[a: 1]]" = mold/flat reduce [to path! [1 2] #[a: 1]]

	--test-- "mold #[]"
		;@@ https://github.com/Oldes/Rebol-issues/issues/725
		--assert "#[]" = mold #[]
		--assert "#(map! [])" = mold/all #[]

===end-group===

===start-group=== "mold binary!"
	bb: system/options/binary-base ;store original value
	bin: #{FFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFF}
	--test-- "mold/flat binary!"
		system/options/binary-base: 2
		--assert (mold/flat bin) = {2#{11111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111111}}
		system/options/binary-base: 16
		--assert (mold/flat bin) = {#{FFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFF}}
		system/options/binary-base: 64
		--assert (mold/flat bin) = {64#{/////////////////////////////////////////////w==}}

	--test-- "mold/part binary!"
		bin: to-binary make image! 2 * 1920x1080
		system/options/binary-base: 2
		--assert "2#{11111" = mold/part bin 8
		system/options/binary-base: 16
		--assert "#{FFFFFF" = mold/part bin 8
		system/options/binary-base: 64
		--assert "64#{////" = mold/part bin 8

	; restore options
	bin: none
	system/options/binary-base: bb
===end-group===


===start-group=== "reform"
	--test-- "reform binary!"
		--assert "Number of input words:  25104 ^/" == reform ["Number of input words: " 25104 LF]
		--assert "dab is reversed: bad" == reform ["dab" "is reversed:" "bad"]
===end-group===


===start-group=== "form binary!"
	;-- form on binary! removes decoration..
	;@@ https://github.com/Oldes/Rebol-issues/issues/2413
	;@@ https://github.com/Oldes/Rebol-issues/issues/1999
	--test-- "form binary!"
		--assert "DEADBEEF" = form #{DEADBEEF}
		--assert "DEADBEEF" = append "" #{DEADBEEF}
		--assert     "BEEF" = form skip #{DEADBEEF} 2

===end-group===

===start-group=== "mold email!"
	--test-- "issue-159"
	;@@ https://github.com/Oldes/Rebol-issues/issues/159
		--assert "a@b" == mold a@b
	--test-- "issue-2406"
	;@@ https://github.com/Oldes/Rebol-issues/issues/2406
		--assert "a@šiška" == mold a@šiška
		--assert "a@šiška" == form a@šiška
		--assert "a@š"     == mold a@%C5%A1
		--assert "a@š"     == form a@%C5%A1
	--test-- "email with construction syntax needed"
		--assert {#(email! "")}  == mold clear a@b
		--assert {#(email! "a")} == mold as email! "a"
		--assert {#(email! "@a")} == mold as email! "@a"
		--assert {#(email! "a@")} == mold as email! "a@"
		--assert {#(email! "a@/")} == mold as email! "a@/"
		--assert {#(email! "a@@")} == mold as email! "a@@"
		--assert {#(email! "a@b@")} == mold as email! "a@b@"
		--assert {#(email! "%@b")} == mold as email! "%@b"

	--test-- "mold email starting with a prefix char"
	;@@ https://github.com/Oldes/Rebol3/issues/1481
		--assert {#(email! "#a@b")} == mold as email! "#a@b"
		--assert {#(email! "'a@b")} == mold as email! "'a@b"
		--assert {#(email! ":a@b")} == mold as email! ":a@b"
		--assert {#(email! "<a@b")} == mold as email! "<a@b"
		--assert {#(email! "#a@b")} == mold/all as email! "#a@b"
		--assert "a#b@c" == mold as email! "a#b@c"
		--assert (e: as email! "#a@b") == load mold e
===end-group===

===start-group=== "mold ref!"
	--test-- "mold ref"
		--assert "@name"  = mold @name
		--assert "@ame"   = mold next @name
		--assert "@šiška" = mold @šiška
		--assert {#(ref! "a@")} = mold to ref! "a@"
		--assert {#(ref! "a^^/b")} = mold append @a "^/b"
	--test-- "form ref"
		--assert "name"  = form @name
		--assert "ame"   = form next @name
		--assert "šiška" = form @šiška
		--assert {a@}    = form to ref! "a@"
		--assert {a^/b}  = form append @a "^/b"

===end-group===

===start-group=== "mold datetime"
	--test-- "mold datetime"
		--assert (mold 1-10-2026/1:2:3) == "1-Oct-2026/1:02:03"
	--test-- "mold/all datetime"
		--assert (mold/all 1-10-2026/1:2:3) == "2026-10-01T01:02:03"
		--assert (mold/all 1-10-2026/1:2:3+2:00) == "2026-10-01T01:02:03+02:00"
===end-group===

===start-group=== "mold image!"

	--test-- "mold empty image"
		--assert "make image! [0x0 #{}]"  = mold make image! 0x0
		--assert "make image! [10x0 #{}]" = mold make image! 10x0
		--assert "make image! [0x10 #{}]" = mold make image! 0x10

	--test-- "mold small image"
	;@@ https://github.com/Oldes/Rebol3/issues/13
		--assert (mold make image! 2x2) = {make image! [2x2 #{FFFFFFFFFFFFFFFFFFFFFFFF}]}

	--test-- "mold/flat image!"
	;@@ https://github.com/Oldes/Rebol-issues/issues/2389
		--assert (mold/flat make image! 8x1) = {make image! [8x1 #{FFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFF}]}
		--assert (mold/flat make image! 8x2) = {make image! [8x2 #{FFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFF}]}
		--assert (mold/flat make image! [1x1 0.0.0.66]) = {make image! [1x1 #{000000} #{42}]}

	--test-- "mold/flat/all image!"
		--assert (mold/all/flat make image! 8x1) = {#(image! 8x1 #{FFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFF})}
		--assert (mold/all/flat next make image! 8x1) = {#(image! 8x1 #{FFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFF} 2)}

	--test-- "mold/part image!"
		img: make image! 2 * 1920x1080
		--assert "make image! [3840x2160 #{FFFFF" = mold/part img 30
		--assert "#(image! 3840x2160 #{FFFFFFFFF" = mold/part/all img 30

===end-group===

===start-group=== "mold closure!"

	--test-- "mold/flat closure!"
	;@@ https://github.com/Oldes/Rebol-issues/issues/23
		x: closure [a] [print a]
		--assert "make closure! [[a /local][print a]]" = mold/flat :x

===end-group===

===start-group=== "mold unset!"
	;@@ https://github.com/Oldes/Rebol-issues/issues/567
	;@@ https://github.com/Oldes/Rebol-issues/issues/2508
	--test-- "mold unset!"
		--assert "#(unset)" = mold ()
		--assert "#(unset)" = mold/all ()
		--assert "#(unset!)" = mold type? () 
		--assert "#(unset!)" = mold/all type? () 
	--test-- "form unset!"
		--assert "" = form ()

===end-group===

===start-group=== "mold path!"
	;@@ https://github.com/Oldes/Rebol-issues/issues/868

	--test-- "mold path!"
		--assert "a/b" = mold 'a/b
		--assert   "b" = mold next 'a/b
		--assert    "" = mold clear 'a/b
	--test-- "mold/all path!"
		--assert "a/b" = mold/all 'a/b
		--assert "#(path! [a b] 2)" = mold/all next 'a/b
		--assert "#(path! [])"     = mold/all clear 'a/b
	--test-- "form path!"
		--assert "a/b" = form 'a/b
		--assert   "b" = form next 'a/b
		--assert    "" = form clear 'a/b

	;@@ https://github.com/Oldes/Rebol-issues/issues/1947
	--assert equal? make path! [ ] load mold/all make path! [ ]
	--assert equal? make path! [a] load mold/all make path! [a]
	--assert equal? make lit-path! [ ] load mold/all make lit-path! [ ]
	--assert equal? make lit-path! [a] load mold/all make lit-path! [a]
	--assert equal? make get-path! [ ] load mold/all make get-path! [ ]
	--assert equal? make get-path! [a] load mold/all make get-path! [a]
	--assert equal? make set-path! [ ] load mold/all make set-path! [ ]
	--assert equal? make set-path! [a] load mold/all make set-path! [a]

===end-group===


===start-group=== "mold decimal!"
	--test-- "mold decimal! digits"
		--assert "0.1" = mold 0.1
		--assert "0.3" = mold 0.1 + 0.2
		--assert "3.14159265358979" = mold pi
		--assert "-3.14159265358979" = mold negate pi
		--assert "1.0" = mold 1.0
		--assert "100.0" = mold 100.0
		--assert "1.0e20" = mold 1e20
		--assert "1.0e-7" = mold 1e-7
		--assert "0.000001" = mold 1e-6
		--assert "123456789012345.0" = mold 123456789012345.0
		--assert "1.0e15" = mold 999999999999999.9
		--assert "1.0e16" = mold 1e16
		--assert "2.2250738585072e-308" = mold 2.2250738585072014e-308
		--assert "1.79769313486232e308" = mold 1.7976931348623157e308
		--assert "0.0" = mold 0.0
		--assert "4.94065645841247e-324" = mold 4.9406564584124654e-324
		--assert "1.#INF" = mold 1.#INF
		--assert "-1.#INF" = mold -1.#INF
		--assert "1.#NaN" = mold 1.#NaN

	--test-- "mold decimal! decimal-digits"
		d: system/options/decimal-digits
		system/options/decimal-digits: 2
		--assert "0.13" = mold 0.125000001
		--assert "0.12" = mold 0.125  ; tie, rounded to even
		--assert "0.38" = mold 0.375
		--assert "1.0e2" = mold 99.5
		system/options/decimal-digits: 5
		--assert "3.1416" = mold pi
		system/options/decimal-digits: 16
		--assert "3.141592653589793" = mold pi
		--assert "0.3" = mold 0.1 + 0.2
		system/options/decimal-digits: 17
		--assert "3.141592653589793" = mold pi
		--assert "0.30000000000000004" = mold 0.1 + 0.2
		system/options/decimal-digits: d

	--test-- "mold/all decimal! shortest"
		--assert "0.1" = mold/all 0.1
		--assert "0.30000000000000004" = mold/all 0.1 + 0.2
		--assert "3.141592653589793" = mold/all pi
		--assert "1.0e20" = mold/all 1e20
		--assert "1.0e23" = mold/all 1e23
		--assert "5.0e-324" = mold/all 4.9406564584124654e-324
		--assert "2.2250738585072014e-308" = mold/all 2.2250738585072014e-308
		--assert "1.7976931348623157e308" = mold/all 1.7976931348623157e308
		--assert "9007199254740992.0" = mold/all 9007199254740993.0
		--assert "-0.1" = mold/all -0.1
		--assert "10%" = mold/all 10%
		--assert "0.1%" = mold/all 0.1%
		--assert "-1.5%" = mold/all -1.5%
		--assert "1.1x2.2" = mold/all 1.1x2.2

	--test-- "mold/all decimal! round trip"
		foreach x [0.1 0.3 1e23 5e-324 1.7976931348623157e308 2.2250738585072014e-308 123.456 -987654.321e-100] [
			--assert x == load mold/all x
		]
		random/seed 1
		--assert loop 10000 [
			x: to decimal! to binary! random/secure #{FFFFFFFFFFFFFFFF}
			if all [x == x  x <> load mold/all x] [break/return false]
			true
		]

===end-group===

===start-group=== "mold/all"
	--test-- "mold/all datatype!"
	;@@ https://github.com/Oldes/Rebol-issues/issues/219
		--assert "#(integer!)" = mold/all integer!

	--test-- "mold/all decimal!"
	;@@ https://github.com/Oldes/Rebol-issues/issues/1633
		--assert "0.1" = mold/all 0.1
		--assert "0.3" = mold/all 0.3

	--test-- "mold/all typeset!"
	;@@ https://github.com/Oldes/Rebol-issues/issues/2510
		--assert "make typeset! [integer! decimal! percent!]" = mold number!
		--assert "#(typeset! [integer! decimal! percent!])" = mold/all number!

===end-group===

===start-group=== "form error!"
	--test-- "form error!"
	;@@ https://github.com/Oldes/Rebol3/issues/252
		; no ANSI escape sequence!
		--assert parse (form try [1 / 0]) [
			{^/** Math error: attempt to divide by zero^/}
			{** Where: / try} thru #"^/"
			{** Near: 1 / 0^/}
		]

===end-group===

===start-group=== "mold error!"
	--test-- "mold error!"
	;@@ https://github.com/Oldes/Rebol-issues/issues/1003
		--assert {make error! [code: 101 type: 'Note id: 'exited arg1: _ arg2: _ arg3: _ near: _ where: _]} = mold/flat make error! [type: 'Note id: 'exited]
		--assert {#(error! [code: 101 type: Note id: exited arg1: _ arg2: _ arg3: _ near: _ where: _])} = mold/all/flat make error! [type: 'Note id: 'exited]
		--assert {#(error! [code: 401 type: Math id: overflow arg1: _ arg2: _ arg3: _ near: _ where: _])} = mold/all/flat make error! [type: 'Math id: 'overflow]
===end-group===





===start-group=== "mold/form path!"
	--test-- "mold/form path!"
	;@@ https://github.com/Oldes/Rebol-issues/issues/488
		--assert "a/b/c" = mold 'a/b/c
		--assert "a/b/c" = form 'a/b/c

	--test-- "to-path from block with newlines"
	;@@ https://github.com/Oldes/Rebol-issues/issues/493
		--assert "a/b/c" = mold to-path [
		    a
		    b
		    c
		]

===end-group===


===start-group=== "mold percent!"
	--test-- "1.#INF and 1.#NaN percents"
	;@@ https://github.com/Oldes/Rebol-issues/issues/2544
		--assert  "1.#INF" == mold to percent!  1.#INF
		--assert "-1.#INF" == mold to percent! -1.#INF
		--assert  "1.#NaN" == mold to percent!  1.#NaN
		--assert  "1.#NaN" == mold to percent! -1.#NaN
===end-group===

===start-group=== "MOLD of a non-ASCII char"
	--test-- "result is a valid Unicode string"
		--assert 4 == length? mold #"Ψ"
		--assert {#"Ψ"} == mold #"Ψ"
		--assert {#"🙂"} == mold #"🙂"
		--assert {[#"Ψ" #"a"]} == mold [#"Ψ" #"a"]
		--assert did find mold #"Ψ" "Ψ"
		--assert #{2322CEA822} == to binary! mold #"Ψ"
	--test-- "escaped chars"
		--assert {#"^^(80)"} == mold #"^(80)"
		--assert 4 == length? mold #"^(A0)"
===end-group===

===start-group=== "MOLD/PART of a string with invalid UTF-8"
	--test-- "invalid bytes are replaced"
		;; it was an infinite loop (also when displayed in the console)
		s: transcode/one #{2261FF6222}
		--assert {"a^(FFFD)b"} == mold/part s 100
		--assert {"a^(FFFD)} == mold/part s 3
		s: transcode/one #{2261FFFF6222}
		--assert {"a^(FFFD)^(FFFD)b"} == mold/part s 100
		s: transcode/one #{2261FF22}
		--assert {"a^(FFFD)"} == mold/part s 100
		s: transcode/one #{2261CE22} ;; truncated
		--assert {"a^(FFFD)"} == mold/part s 100
		--assert {"č🙂"} == mold/part "č🙂" 100
	--test-- "in a braced string"
		s: join transcode/one #{2261FF6222} {"}
		--assert "{a^(FFFD)b^"}" == mold/part s 100
===end-group===

~~~end-file~~~
