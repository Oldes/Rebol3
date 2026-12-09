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
