Rebol [
	Title:   "Rebol codecs JSON test script"
	Author:  "Oldes"
	File: 	 %codecs-test-json.r3
	Tabs:	 4
	Needs:   [%../quick-test-module.r3]
	type:    private
]

~~~start-file~~~ "Codecs JSON"

try [import 'json]
if find codecs 'JSON [
	===start-group=== "JSON codec"
	--test-- "JSON encode/decode"
		data: #[a: 1 b: #[c: 2.0] d: "^/^-"]
		str: encode 'JSON data
		--assert data = decode 'JSON str
		; Github is using "+1" and "-1" keys in the `reactions` data now
		--assert ["+1" 1] = to block! decode 'JSON {{"+1": 1}}
	--test-- "Decode unicode escaped char"
	;@@ https://github.com/Oldes/Rebol-issues/issues/2546
		--assert [test: {"<}] = to block! decode 'json {{"test": "\"\u003c"}}

	--test-- "Decode literals"
		--assert true  = decode 'json "true"
		;; `decode` treats falsy results as a missing codec, so use `load-json` here
		--assert false = load-json "false"
		--assert none? load-json "null"
		--assert error? try [decode 'json "True"]
		--assert error? try [decode 'json "NULL"]

	--test-- "Decode numbers"
		--assert 0     = decode 'json "0"
		--assert -1    = decode 'json "-1"
		--assert 1.5   = decode 'json "1.5"
		--assert 100.0 = decode 'json "1e2"
		--assert -0.05 = decode 'json "-0.5E-1"
		--assert error? try [decode 'json "01"]
		--assert error? try [decode 'json "+1"]
		--assert error? try [decode 'json ".5"]
		--assert error? try [decode 'json "1."]

	--test-- "Decode strings"
		--assert ""  = decode 'json {""}
		--assert "a" = decode 'json { "a" }
		--assert {"\/^H^L^/^M^-} = decode 'json {"\"\\\/\b\f\n\r\t"}
		--assert "A^(E9)^(20AC)" = decode 'json {"\u0041\u00e9\u20AC"}
		;; raw chars from DEL up are valid (JSON.stringify does not escape them)
		--assert "^(7F)^(80)^(9F)^(010D)" = decode 'json {"^(7F)^(80)^(9F)^(010D)"}
		;; raw control chars must be escaped
		--assert error? try [decode 'json {"^(1F)"}]
		--assert error? try [decode 'json {"a^/b"}]
		;; invalid escapes
		--assert error? try [decode 'json {"\x"}]
		--assert error? try [decode 'json {"\U0041"}]
		--assert error? try [decode 'json {"\u12"}]
		--assert error? try [decode 'json {"abc}]

	--test-- "Decode escaped backslash followed by escape-like text"
		;; escapes must be decoded only once
		--assert {\u0041} = decode 'json {"\\u0041"}
		--assert {\n}     = decode 'json {"\\n"}
		--assert {\A}     = decode 'json {"\\\u0041"}
		--assert {\"}     = decode 'json {"\\\""}

	--test-- "Decode unicode escape after a control char escape"
		--assert "^/A"  = decode 'json {"\n\u0041"}
		--assert "^-<x" = decode 'json {"\t\u003cx"}
		--assert {\<}   = decode 'json {"\\\u003c"}

	--test-- "Decode surrogate pairs"
		--assert "^(1F600)"   = decode 'json {"\uD83D\uDE00"}
		--assert "^(1F600)"   = decode 'json {"\ud83d\ude00"}
		--assert "a^(1F600)b" = decode 'json {"a\uD83D\uDE00b"}
		--assert "^(10FFFF)"  = decode 'json {"\uDBFF\uDFFF"}
		--assert "^(10000)^(10000)" = decode 'json {"\uD800\uDC00\uD800\uDC00"}
		--assert "^(00)"      = decode 'json {"\u0000"}
		--assert "^(FFFF)"    = decode 'json {"\uFFFF"}

	--test-- "Decode lone surrogates as U+FFFD"
		--assert "^(FFFD)"    = decode 'json {"\uD83D"}
		--assert "^(FFFD)x"   = decode 'json {"\uD83Dx"}
		--assert "^(FFFD)A"   = decode 'json {"\uD83D\u0041"}
		--assert "^(FFFD)^/"  = decode 'json {"\uD83D\n"}
		--assert "^(FFFD)"    = decode 'json {"\uDE00"}
		--assert "^(FFFD)^(FFFD)" = decode 'json {"\uDE00\uD83D"}
		--assert "^(FFFD)^(1F600)" = decode 'json {"\uD83D\uD83D\uDE00"}
		--assert error? try [decode 'json {"\uD83D\uDE0"}]

	--test-- "Decode arrays"
		--assert [] = decode 'json "[]"
		--assert [] = decode 'json "[ ]"
		--assert [1 [2 [3]] []] = decode 'json "[1,[2,[3]],[]]"
		--assert (reduce [1 "a" true]) = decode 'json { [ 1 ,^/^-"a" , true ] }
		--assert error? try [decode 'json "[1,]"]
		--assert error? try [decode 'json "[1"]
		--assert error? try [decode 'json "[1] x"]

	--test-- "Decode objects"
		--assert map? m: decode 'json "{}"
		--assert empty? m
		--assert map? m: decode 'json {{"a": null, "b": [1], "c": {"d": "e"}}}
		--assert none? m/a
		--assert [1] = m/b
		--assert "e" = m/c/d
		--assert error? try [decode 'json {{"a"}}]
		--assert error? try [decode 'json {{"a":1,}}]
		--assert error? try [decode 'json {{a:1}}]

	--test-- "Decode error position"
		;; `near` is the expected rest of the input, or none at its end
		near?: func [json near][
			near: either near [mold near]["<end of input>"]
			all [error? e: load-json json  e/arg1 = join "Invalid JSON string. Near: " near]
		]
		--assert near? "[1,]"       "]"
		--assert near? {{"a":1,}}   "^}"
		--assert near? {{"a" 1}}    "1^}"
		--assert near? "[1] x"      "x"
		--assert near? "[1, tru]"   "tru]"
		--assert near? {["a^-b"]}   {^-b"]}
		--assert near? ""           none
		--assert near? "  "         none

	--test-- "Encode chars outside of the BMP"
		--assert {"^(1F600)"} = to-json "^(1F600)"
		--assert {"\uD83D\uDE00"} = to-json/ascii "^(1F600)"
		--assert {"\uD800\uDC00"} = to-json/ascii "^(10000)"
		--assert {"\uDBFF\uDFFF"} = to-json/ascii "^(10FFFF)"
		--assert {"\uFFFF"} = to-json/ascii "^(FFFF)"
		--assert {"a\uD83D\uDE00\u010D"} = to-json/ascii "a^(1F600)^(010D)"

	--test-- "Decode top-level values"
		--assert "a" = load-json {"a"}
		--assert 1   = load-json "1"
		--assert 1   = load-json " ^-^/^M1^M^/^- "
		--assert [1] = load-json "^M^/^- [ 1 ] ^M^/"
		--assert error? try [load-json ""]
		--assert error? try [load-json "1 2"]
		--assert error? try [load-json {"a" "b"}]

	--test-- "Decode whitespace"
		;; only space, tab, LF and CR are JSON whitespace
		--assert [1 2] = load-json "[ 1 ,^-2^/]"
		--assert error? try [load-json "^L1"]
		--assert error? try [load-json "^K1"]
		--assert error? try [load-json "[1^(A0)]"]
		--assert error? try [load-json "[1^(3000)]"]

	--test-- "Decode more numbers"
		--assert 0       = load-json "-0"
		--assert 0.0     = load-json "0.0"
		--assert 100.0   = load-json "1E+2"
		--assert 0.01    = load-json "1e-2"
		--assert 1500.0  = load-json "1.5e3"
		--assert 9223372036854775807 = load-json "9223372036854775807"
		--assert [1.0 -2500.0 0 0.1] = load-json "[1.0, -2.5e+3, 0, 1E-1]"
		--assert error? try [load-json "-"]
		--assert error? try [load-json "1e"]
		--assert error? try [load-json "1e+"]
		--assert error? try [load-json "0x10"]
		--assert error? try [load-json "1,5"]
		--assert error? try [load-json "NaN"]
		--assert error? try [load-json "Infinity"]

	--test-- "Decode out of range numbers"
		;; Rebol has no bigint (yet)
		--assert all [error? e: try [load-json "9223372036854775808"]  e/id = 'codec-failed]
		--assert all [error? e: try [load-json "[-9223372036854775809]"]  e/id = 'codec-failed]
		--assert all [error? e: try [load-json {{"a":123456789012345678901234567890}}]  e/id = 'codec-failed]
		--assert all [error? e: try [load-json "1e400"]  e/id = 'codec-failed]
		--assert all [error? e: try [load-json "-1e400"]  e/id = 'codec-failed]
		--assert -9223372036854775808 = load-json "-9223372036854775808"
		--assert 0.0 = load-json "1e-400"

	--test-- "Decode object keys"
		;; keys valid as words are words, others stay strings
		--assert [a 1]       = to block! load-json {{"a":1}}
		--assert [čau 1]     = to block! load-json {{"čau":1}}
		--assert [true 1]    = to block! load-json {{"true":1}}
		--assert ["a b" 1]   = to block! load-json {{"a b":1}}
		--assert ["a:b" 1]   = to block! load-json {{"a:b":1}}
		--assert ["a/b" 1]   = to block! load-json {{"a/b":1}}
		--assert ["1" 1]     = to block! load-json {{"1":1}}
		--assert ["" 1]      = to block! load-json {{"":1}}
		--assert ["-1" 1 "+1" 2] = to block! load-json {{"-1":1, "+1":2}}
		--assert ["a b" 1]   = to block! load-json {{"a\u0020b":1}}
		;; the last duplicate key wins
		--assert [a 2]       = to block! load-json {{"a":1,"a":2}}
		;; keys are case-sensitive
		--assert 2 = length? load-json {{"A":1,"a":2}}

	--test-- "Decode nested values"
		--assert [[[[[[[[[[1]]]]]]]]]] = load-json "[[[[[[[[[[1]]]]]]]]]]"
		--assert (reduce [true false none]) = load-json "[true,false,null]"
		--assert #[a: #[b: #[c: []]]] = load-json {{"a":{"b":{"c":[]}}}}
		--assert [] = select select select load-json {{"a":{"b":{"c":[]}}}} 'a 'b 'c
		--assert #[a: [1 #[b: #(none)]]] = load-json {{"a":[1,{"b":null}]}}
		--assert error? try [load-json "[,1]"]
		--assert error? try [load-json "{,}"]
		--assert error? try [load-json {{"a":}}]
		--assert error? try [load-json {{"a" "b"}}]
		--assert error? try [load-json "[1 2]"]
		--assert error? try [load-json "[1]]"]
		--assert error? try [load-json "{}}"]

	--test-- "Decode binary and file input"
		--assert ["č"] = decode 'json to binary! {["č"]}
		;; UTF-8 BOM is ignored
		--assert [1] = decode 'json #{EFBBBF5B315D}
		file: %tmp-codecs-test.json
		write file {{"a": [1, "č"]}}
		--assert #[a: [1 "č"]] = decode 'json file
		--assert #[a: [1 "č"]] = load file
		save file #[b: [#(true) "č"]]
		--assert {{"b":[true,"č"]}} = read/string file
		--assert #[b: [#(true) "č"]] = load file
		try [delete file]

	--test-- "Encode basic values"
		--assert "null"  = to-json none
		--assert "true"  = to-json true
		--assert "false" = to-json false
		--assert "1"     = to-json 1
		--assert "-1.5"  = to-json -1.5
		--assert "1.0"   = to-json 1.0
		--assert "0.5"   = to-json 50%
		--assert "2147483648" = to-json 2147483648
		--assert "[null,true,false]" = to-json reduce [none true false]

	--test-- "Encode strings"
		--assert {""}    = to-json ""
		--assert {"a/b"} = to-json "a/b"
		--assert {"\"\\\b\f\n\r\t"} = to-json {"\^H^L^/^M^-}
		--assert {"\u0000\u001F"} = to-json "^(00)^(1F)"
		--assert {"^(7F)^(80)^(010D)"} = to-json "^(7F)^(80)^(010D)"
		--assert {"^(7F)\u0080\u010D"} = to-json/ascii "^(7F)^(80)^(010D)"
		--assert {"</script>"} = to-json "</script>"

	--test-- "Encode chars"
		--assert {"a"} = to-json #"a"
		--assert {"\""} = to-json #"^""
		--assert {"\u0000"} = to-json #"^(00)"
		--assert {"^(1F600)"} = to-json #"^(1F600)"
		--assert {"\uD83D\uDE00"} = to-json/ascii #"^(1F600)"
		--assert {["a","b"]} = to-json [#"a" #"b"]
		--assert {{"x":"y"}} = to-json #[#"x" #"y"]

	--test-- "Encode binary as base64"
		--assert {""} = to-json #{}
		--assert {"AQI="} = to-json #{0102}
		--assert {["AQI=","/w=="]} = to-json [#{0102} #{FF}]
		--assert {{"a":"AQI="}} = to-json #[a: #{0102}]
		;; no line breaks in long data
		bin: head insert/dup copy #{} #{FF} 100
		--assert (ajoin [{"} enbase/flat bin 64 {"}]) = to-json bin
		--assert bin = debase load-json to-json bin 64

	--test-- "Encode blocks and maps"
		--assert "[]"   = to-json []
		--assert "{}"   = to-json #[]
		--assert "{}"   = to-json make object! []
		--assert "[{}]" = to-json reduce [#[]]
		--assert {[1,[2],"a"]} = to-json [1 [2] "a"]
		--assert {{"a":1}} = to-json #[a: 1]
		--assert {{"a":{"b":{}}}} = to-json #[a: #[b: #[]]]
		--assert {{"a":1,"b":null}} = to-json make object! [a: 1 b: none]
		--assert {{"a b":1}} = to-json #["a b" 1]
		--assert {{"1":2}} = to-json #[1 2]
		--assert {{"1":"a","b":2}} = to-json #[1 "a" "b" 2]

	--test-- "Encode other datatypes"
		--assert {"word"} = to-json 'word
		--assert {"file"} = to-json %file
		--assert {"http://x.cz"} = to-json http://x.cz
		--assert {"#issue"} = to-json #issue
		--assert {"1x2"} = to-json 1x2
		--assert {"1.2.3"} = to-json 1.2.3
		--assert {"1-Jan-2020"} = to-json 1-Jan-2020
		--assert "[1,2]" = to-json quote (1 2)
		--assert {["a","b"]} = to-json first [a/b]

	--test-- "Encode pretty"
		--assert "[]" = to-json/pretty [] "  "
		--assert "{}" = to-json/pretty #[] "  "
		--assert "[^/  1,^/  [^/    2,^/    3^/  ],^/  {^/    ^"a^": 1^/  }^/]" = to-json/pretty [1 [2 3] #[a: 1]] "  "
		--assert "{^/^-^"a^": []^/}" = to-json/pretty #[a: []] "^-"
		--assert "{^/^-^"a^": 1,^/^-^"b^": [^/^-^-1,^/^-^-2^/^-]^/}" = to-json/pretty #[a: 1 b: [1 2]] "^-"

	--test-- "Encode/decode structures round-trip"
		foreach data reduce [
			[]
			#[]
			[1 -2 3.5 "a" #(true) #(false) #(none)]
			#[a: 1 b: [1 2 #[c: "d"]] e: #[]]
			#["a b" 1 c: "^/\u"]
			[[[[1]]] #[x: [[]]]]
		][
			--assert data = load-json to-json data
			--assert data = load-json to-json/ascii data
			--assert data = load-json to-json/pretty data "  "
		]

	--test-- "Encode/decode strings round-trip"
		foreach str [
			""
			"a^/b^-c^M^H^L"
			{"\/}
			"^(00)^(1F)^(7F)^(80)"
			"^(010D)^(0159)^(20AC)"
			"^(1F600)^(10000)^(10FFFF)"
			{\u0041}
		][
			--assert str = decode 'json encode 'json str
			--assert str = decode 'json to-json/ascii str
		]

	===end-group===
]

~~~end-file~~~
