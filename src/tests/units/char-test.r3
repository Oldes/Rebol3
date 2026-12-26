Rebol [
	Title:   "Rebol3 char test script"
	Author:  "Oldes, Peter W A Wood"
	File: 	 %char-test.r3
	Tabs:	 4
	Needs:   quick-test
	type:    private
]

~~~start-file~~~ "char"

===start-group=== "char column width"
	--test-- "wide chars"
		s: "a⚡b"
		--assert 2 = s/2/width
===end-group===

===start-group=== "++ & --"
	--test-- "++ and -- char!"
		a: #"a"
		--assert #"a" == ++ a
		--assert #"b" == -- a
		--assert #"a" == a

===end-group===

===start-group=== "Char arithmetic over 16 bits"
	;@@ https://github.com/Oldes/Rebol3/issues/1556
	--test-- "it is not limited to 0xFFFF"
		--assert 0#10061 = to integer! #"b" + 0#FFFF
		--assert #"b" = (#"b" + 0#FFFF - 0#FFFF)
	--test-- "out of the Unicode range is an error"
		--assert error? try [#"b" + 0#110000]
		--assert error? try [#"a" - 98]
===end-group===

~~~end-file~~~