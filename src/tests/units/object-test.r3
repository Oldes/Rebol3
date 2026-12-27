Rebol [
	Title:   "Rebol object test script"
	Author:  "Oldes"
	File: 	 %object-test.r3
	Tabs:	 4
	Needs:   quick-test
	type:    private
]

~~~start-file~~~ "Object"

===start-group=== "Set OBJECT"

--test-- "set OBJECT OBJECT"
	;@@ https://github.com/Oldes/Rebol-issues/issues/2358
	
	 def: object [int: ser: fce: none dec: 42.0]
	data: object [ser: "ah" foo: 'nothing int: 1 fce: does [int: int * 2] ]
	new: copy def
	set new data
	append new/ser "a"
	new/fce

	--assert [int ser fce dec] = words-of new ; only source keys were used
	--assert     2 = new/int  ; fce multiplied the int value
	--assert     1 = data/int ; data were not modified
	--assert  42.0 = new/dec  ; dec value was not modified
	--assert  "ah" = data/ser ; original serie not modified
	--assert "aha" = new/ser  ; only the new one

--test-- "set/only OBJECT OBJECT"
	o: object [a: b: c: none] set o object [a: 1 d: 3]
	--assert all [o/a = 1 none? o/b none? o/c]
	o: object [a: b: c: none] set/only o o2: object [a: 1 d: 3] o
	--assert all [object? o/a object? o/b object? o/c o/a = o/b  o/a = o2]
	; note that if unsed /only, the setter is not being copied
	o2/a: 23
	--assert o/a/a = 23


===end-group===



===start-group=== "EXTEND object"
	--test-- "put object"
		obj: object []
		--assert 1 = put obj 'a 1 ; extends with a new key/value
		--assert 1 = obj/a
		--assert 2 = put obj 'a 2 ; overwrites existing
		--assert 2 = obj/a
		--assert 3 = put obj 'b 3
		--assert 3 = obj/b
		--assert unset? put obj 'b #(unset)
		--assert unset? obj/b
	
	--test-- "any-word as an object's key"
		obj: object []
		--assert 1 = try [put obj quote 'a 1]
		--assert 2 = try [put obj quote :b 2]
		--assert 3 = try [put obj quote c: 3]
		--assert 4 = try [put obj quote #d 4]
		--assert [a: 1 b: 2 c: 3 d: 4] == body-of obj
		foreach [k v] ['a 1 :b 2 c: 3 #d 4] [
			--assert not error? try [obj/:k: v * 10]
		]
		--assert [a: 10 b: 20 c: 30 d: 40] == body-of obj

	--test-- "compare extended objects"
		;@@ https://github.com/Oldes/Rebol-issues/issues/2507
		--assert equal? #(object! [a: 1]) #(object! [a: 1])
		--assert equal? #(object! [a: 1]) make object! [a: 1]
		put obj: #(object! []) 'a 1
		--assert equal? obj #(object! [a: 1])
		append obj: #(object! []) [a 1]
		--assert equal? obj #(object! [a: 1])

	--test-- "extend object"
		obj: object []
		--assert 1 = extend obj 'a 1
		--assert 1 = obj/a
	;@@ https://github.com/Oldes/Rebol-issues/issues/789
		--assert object? append obj [b 2]
		--assert 2 = obj/b
		--assert object? insert obj [c 3]
		--assert 3 = obj/c
	--test-- "append with duplicates"
	;@@ https://github.com/Oldes/Rebol-issues/issues/1979
		--assert all [
			object? append obj: object [] [b: 2 b: 3 b: 4]
			[b] = words-of obj
			obj/b == 4
		]
	--test-- "extend object with hidden value"
	;@@ https://github.com/Oldes/Rebol-issues/issues/1140
	;@@ https://github.com/Oldes/Rebol-issues/issues/2532
		obj: object [a: 1 protect/hide 'a test: does [a]]
		--assert all [
			error? e: try [extend obj 'a 2]
			e/id = 'hidden
			obj/test == 1
		]
		--assert all [
			error? e: try [append obj [a: 2]]
			e/id = 'hidden
			obj/test == 1
		]

	--test-- "append/part object!"
	;@@ https://github.com/Oldes/Rebol-issues/issues/1754
		--assert []          == body-of append/part make object! [] [a 1 b 2 c 3] 1
		--assert [a: 1]      == body-of append/part make object! [] [a 1 b 2 c 3] 2
		--assert [a: 1]      == body-of append/part make object! [] [a 1 b 2 c 3] 3
		--assert [a: 1 b: 2] == body-of append/part make object! [] [a 1 b 2 c 3] 4
		--assert [a: 1 b: 2] == body-of append/part make object! [] b: [a 1 b 2 c 3] find b 'c
		--assert [a: 1 b: 2] == body-of append/part make object! [a: 10] [a 1 b 2 c 3] 4
		--assert [b: 2 c: 3] == body-of append/part make object! [] tail [a 1 b 2 c 3] -4
	--test-- "append/dup object!"
		--assert []     == body-of append/dup make object! [] [a 1] 0
		--assert [a: 1] == body-of append/dup make object! [] [a 1] 1
		--assert [a: 1] == body-of append/dup make object! [] [a 1] 10

	--test-- "bind to object"
	;@@ https://github.com/Oldes/Rebol-issues/issues/890
		o: make object! [a: 0]
		--assert all [error? e: try [bind 's o] e/id = 'not-in-context]
		--assert all [
			's = bind/new 's o
			[a s] = keys-of o
			unset? :o/s
		]
	--test-- "bind to error"
	;@@ https://github.com/Oldes/Rebol-issues/issues/894
	;@@ https://github.com/Oldes/Rebol-issues/issues/2704
		e: make error! "foo"
		--assert all [
			[:arg1] = spec: system/catalog/errors/(e/type)/(e/id)
			["foo"] = reduce bind system/catalog/errors/(e/type)/(e/id) e
		]

	--test-- "append with protected word leaves object unchanged"
		o: make object! [a: 1 b: 2]
		protect in o 'b
		--assert all [
			error? e: try [append o [a: 10 c: 3 b: 20]]
			e/id = 'locked-word
		]
		--assert o/a = 1
		--assert o/b = 2
		--assert 2 = length? o
		--assert none? in o 'c
	--test-- "append with hidden word leaves object unchanged"
		o: make object! [a: 1 h: 2]
		protect/hide in o 'h
		--assert all [
			error? e: try [append o [a: 10 h: 3 c: 4]]
			e/id = 'hidden
		]
		--assert o/a = 1
		--assert 2 = length? o
	--test-- "append with duplicate new word still works"
		o: make object! [a: 1]
		append o [c: 3 c: 4]
		--assert o/c = 4
		--assert 2 = length? o
===end-group===


===start-group=== "APPEND on object with non-block argument"
	--test-- "append word"
		o: make object! [a: 1]
		append o 'x
		--assert word? in o 'x
		--assert 2 = length? o
	--test-- "append/part word"
		o: make object! [a: 1]
		append/part o 'y 2
		--assert word? in o 'y
		--assert 2 = length? o
	--test-- "append invalid argument"
		o: make object! [a: 1]
		--assert error? try [append o 1]
		--assert 1 = length? o
===end-group===


===start-group=== "APPEND on object with existing words"
	--test-- "append existing words only"
		o: make object! [a: 1 b: 2]
		append o [a: 10 b: 20]
		--assert o/a = 10
		--assert o/b = 20
		--assert 2 = length? o
	--test-- "copy is not affected"
		o: make object! [a: 1]
		c: copy o
		append o [a: 10]
		--assert c/a = 1
		append o [b: 2]
		--assert none? in c 'b
		--assert o/b = 2
===end-group===


===start-group=== "APPEND on object - binding table after error"
	--test-- "locked word error with new words collected"
		o: make object! [a: 1 b: 2]
		protect in o 'b
		--assert error? try [append o [x: 1 y: 2 b: 3]]
		o2: make object! [x: 10 y: 20]
		--assert [x y] = words-of o2
		--assert o2/y = 20
		unprotect in o 'b
		append o [x: 5]
		--assert o/x = 5
		--assert 3 = length? o
	--test-- "invalid key error with new words collected"
		o: make object! [a: 1]
		--assert error? try [append o [x: 1 2 3]]
		--assert 1 = length? o
		append o [x: 1]
		--assert o/x = 1
===end-group===


===start-group=== "Object equality with shared word list"
	--test-- "copy equal / not equal"
		o: make object! [a: 1 b: "x"]
		c: copy o
		--assert equal? o c
		c/b: "y"
		--assert not equal? o c
	--test-- "child without new words"
		p: make object! [a: 1 b: 2]
		c1: make p [a: 3]
		c2: make p [a: 3]
		--assert equal? c1 c2
		c2/b: 4
		--assert not equal? c1 c2
	--test-- "hidden field in shared word list is skipped"
		o: make object! [a: 1 h: 2]
		c: copy o
		--assert equal? o c
		;; protect no longer hides the value in the prototype object
		protect/hide in o 'h
		--assert not equal? o c ;; not same anymore
		--assert all [
			[a]   = words-of o
			[a h] = words-of c
		]
===end-group===


===start-group=== "Object equality of words"
	--test-- "objects created differently"
		o1: make object! [a: 1]
		o2: append make object! [] [a: 1]
		o3: make object! #[a: 1]
		--assert equal? o1 o2
		--assert strict-equal? o1 o2
		--assert strict-equal? o1 o3
	--test-- "word case"
		o1: make object! [a: 1]
		o2: make object! [A: 1]
		--assert equal? o1 o2
		--assert not strict-equal? o1 o2
===end-group===


===start-group=== "Hashed word lookup in large objects"
	--test-- "lookup in large object"
		o: make object! collect [repeat i 100 [keep to set-word! ajoin ["w" i] keep i]]
		--assert 1 = select o 'w1
		--assert 100 = select o 'w100
		--assert 50 = select o 'W50
		--assert 50 = o/w50
		--assert none? select o 'w101
	--test-- "words added after the index was built"
		append o [w101: 101]
		--assert 101 = select o 'w101
		put o 'w102 102
		--assert 102 = o/W102
		repeat i 200 [put o to word! ajoin ["x" i] i]   ; forces index rebuilds
		--assert 200 = select o 'x200
		--assert 1 = select o 'w1
	--test-- "copy gets its own index"
		c: copy o
		append c [only-in-copy: 1]
		--assert none? select o 'only-in-copy
		--assert 1 = select c 'only-in-copy
		--assert 100 = select c 'w100
	--test-- "hidden word"
		protect/hide in o 'w2
		--assert none? select o 'w2
		--assert none? in o 'w2
	--test-- "index survives recycle"
		recycle
		--assert 50 = select o 'w50
		--assert 200 = select c 'x200
===end-group===


===start-group=== "Extending objects with a shared word list"
	--test-- "extend object many times"
		o: make object! []
		repeat i 3000 [extend o to word! ajoin ["ext" i] i]
		--assert 3000 = length? words-of o
		--assert 'ext1 = first words-of o
		--assert 'ext3000 = last words-of o
		--assert all [o/ext1 = 1  o/ext1500 = 1500  o/ext3000 = 3000]
	--test-- "append to object many times"
		o: make object! []
		repeat i 3000 [append o reduce [to word! ajoin ["ext" i] i]]
		--assert 3000 = length? words-of o
		--assert all [o/ext1 = 1  o/ext1500 = 1500  o/ext3000 = 3000]
	--test-- "extend copied object and its source"
		o1: make object! [a: 1]
		o2: copy o1
		extend o1 'b 2
		extend o2 'c 3
		extend o1 'd 4
		append o2 [e: 5 f: 6]
		--assert [a: 1 b: 2 d: 4] = body-of o1
		--assert [a: 1 c: 3 e: 5 f: 6] = body-of o2
	--test-- "extend derived object and its prototype"
		o1: make object! [a: 1]
		o2: make o1 []
		o3: make o1 [a: 2]
		extend o2 'b 2
		extend o1 'c 3
		append o3 [d: 4]
		--assert [a: 1 c: 3] = body-of o1
		--assert [a: 1 b: 2] = body-of o2
		--assert [a: 2 d: 4] = body-of o3
	--test-- "copy of an already extended object"
		o1: make object! [a: 1]
		extend o1 'b 2
		o2: copy o1
		extend o1 'c 3
		extend o2 'd 4
		--assert [a: 1 b: 2 c: 3] = body-of o1
		--assert [a: 1 b: 2 d: 4] = body-of o2
	--test-- "extend closure's context"
		c: closure [x][context? 'x]
		o1: c 1
		o2: c 2
		extend o1 'y 10
		--assert all [o1/x = 1  o1/y = 10]
		--assert all [o2/x = 2  none? in o2 'y]
		--assert none? in c 3 'y
===end-group===


===start-group=== "TRIM on object/module/error"
	--test-- "trim object"
		o: make object! [a: 1 b: none c: 3]
		t: trim o
		--assert object? t
		--assert [a c] = words-of t
	--test-- "trim module keeps type and spec"
		m: module [title: "Trim test"] [a: 1 b: none]
		t: trim m
		--assert module? t
		--assert "Trim test" = title-of t
		--assert t/a = 1
		--assert none? in t 'b
	--test-- "trim error returns object"
		e: try [1 / 0]
		t: trim e
		--assert object? t
		--assert t/id = 'zero-divide
===end-group===


===start-group=== "RESOLVE object"
	;@@ https://github.com/Oldes/Rebol-issues/issues/1107
	;@@ https://github.com/Oldes/Rebol-issues/issues/1108
	src: object [a: 10 b: 20 c: 30]
	--test-- "resolve object"
		append o1: object [a: 1] 'b
		--assert o1 = resolve o1 src
		--assert all [o1/a: 1 o1/b = 20]
		--assert none? find o1 'c
	--test-- "resolve/all object"
		append o2: object [a: 1] 'b
		--assert o2 = resolve/all o2 src
		--assert all [o2/a: 10 o2/b = 20]
		--assert none? find o2 'c
	--test-- "resolve/extend object"
		append o3: object [a: 1] 'b
		--assert o3 = resolve/extend o3 src
		--assert all [o3/a: 1 o3/b = 20 o3/c = 30]
	--test-- "resolve/all/extend object"
		append o4: object [a: 1] 'b
		--assert o4 = resolve/all/extend o4 src
		--assert all [o4/a: 10 o4/b = 20 o4/c = 30]
	--test-- "resolve/all/only object"
		o5: object [a: 1 b: 2 c: 3]
		--assert o5 = resolve/all/only o5 src [b]
		--assert all [o5/a: 1 o5/b = 20 o5/c = 3]
===end-group===


===start-group=== "MAKE object"

	;@@ https://github.com/Oldes/Rebol-issues/issues/711
	--test-- "make object bounds-check v1"
		a: make object! [a: 1 b: func [c] [exit]]
		d: 0
		--assert error? try [make a [set 'd b]]
		--assert d = 0
		protect/hide in a 'a
		--assert error? try [make a [set 'd b]]
		--assert d = 0

	--test-- "make object bounds-check v2"
		a: make object! [b: func [c] [exit] a: 1]
		protect in a 'a
		--assert error? try [make a [set 'd b]]
		--assert d = 0

	--test-- "make object bounds-check v3"
		a: make object! [a: 1] b: func [c] [exit]
		protect in a 'a
		--assert error? try [make a [set 'd b]]
		--assert d = 0

	--test-- "issue-1863"
	;@@ https://github.com/Oldes/Rebol-issues/issues/1863
		--assert all [
			o1: make object! [a: 1 f: does [a]]
			o2: make object! [a: 2]
			o3: make o1 o2
			2 == o3/f
		]
	--test-- "issue-1874"
	;@@ https://github.com/Oldes/Rebol-issues/issues/1874
		a: make object! [b: []]
		c: make a []
		d: make a make object! []
		--assert not same? a/b c/b
		--assert not same? a/b d/b

	--test-- "issue-2049"
	;@@ https://github.com/Oldes/Rebol-issues/issues/2049
		; when cloning an object, functions are cloned:
		o: make object! [n: 'o f: func [] [n]]
		--assert 'o = o/f
		p: make o [n: 'p]
		--assert 'p = p/f

		; while closures are ignored:
		o: make object! [n: 'o f: closure [] [n]]
		--assert 'o = o/f
		p: make o [n: 'p]
		--assert 'p = p/f

	--test-- "issue-2050"
	;@@ https://github.com/Oldes/Rebol-issues/issues/2050
		o: make object! [n: 'o b: reduce [func [] [n]]]
		p: make o [n: 'p]
		--assert 'o = o/b/1

	--test-- "issue-2045-a"
	;@@ https://github.com/Oldes/Rebol-issues/issues/2045
		a: 1
		f: func [] [a]
		g: :f
		o1: make object! [a: 2 g: :f]
		o2: make o1 [a: 3 g: :f]
		o3: make o1 [a: 4]
		--assert 1 = g
		--assert 1 = o1/g
		--assert 1 = o2/g
		--assert 1 = o3/g
	--test-- "issue-2045-b"
		a: 1
		b: [a]
		c: b
		o1: make object! [a: 2 c: b]
		o2: make o1 [a: 3 c: b]
		o3: make o1 [a: 4]
		--assert 1 = do c
		--assert 1 = do o1/c
		--assert 1 = do o2/c
		--assert 1 = do o3/c

	--test-- "issue-2118"
	;@@ https://github.com/oldes/rebol-issues/issues/2118
		--assert error? try [object [a: b:]]
		--assert all [
			not error? try [o: construct [a: b:]]
			none? o/a
			none? o/b
		]

	--test-- "construct"
	;@@ https://github.com/Oldes/Rebol-issues/issues/651
	;@@ https://github.com/Oldes/Rebol-issues/issues/2502
		--assert logic? get in construct [a: true] 'a
		--assert logic? get in construct [a: false] 'a
		--assert logic? get in construct [a: on] 'a
		--assert logic? get in construct [a: off] 'a
		--assert logic? get in construct [a: yes] 'a
		--assert logic? get in construct [a: no] 'a
		--assert none? get in construct [a: none] 'a
		--assert none? get/any in construct head insert tail [a:]() 'a
		--assert word? get in construct [a: b] 'a
		--assert lit-word? get in construct [a: 'b] 'a
		--assert get-word? get in construct [a: :b] 'a
		--assert path? get in construct [a: b/c] 'a
		--assert lit-path? get in construct [a: 'b/c] 'a
		--assert get-path? get in construct [a: :b/c] 'a

	--test-- "construct/only"
	;@@ https://github.com/Oldes/Rebol-issues/issues/687
	;@@ https://github.com/Oldes/Rebol-issues/issues/2176
		--assert word? get in construct/only [a: true] 'a
		--assert word? get in construct/only [a: false] 'a
		--assert word? get in construct/only [a: on] 'a
		--assert word? get in construct/only [a: off] 'a
		--assert word? get in construct/only [a: yes] 'a
		--assert word? get in construct/only [a: no] 'a
		--assert word? get in construct/only [a: none] 'a
		--assert unset? get/any in construct/only head insert tail [a:]() 'a
		--assert word? get in construct/only [a: b] 'a
		--assert lit-word? get in construct/only [a: 'b] 'a
		--assert path? get in construct/only [a: b/c] 'a
		--assert lit-path? get in construct/only [a: 'b/c] 'a

	--test-- "construct {a: 1}"
	;@@ https://github.com/Oldes/Rebol-issues/issues/1554
		--assert ["1"] = values-of construct "a: 1"
		--assert ["1"] = values-of construct to-binary "a: 1"
		--assert ["1" "yes"] = values-of construct "a: 1^/b: yes"
		--assert ["1 b: yes"] = values-of construct "a: 1 b: yes" ; there is not the newline!
	;@@ https://github.com/Oldes/Rebol-issues/issues/2499
		--assert ["a b c"] = values-of construct "f: a b^M^/ c"
		--assert ["a b c"] = values-of construct "f: a b^M^/    c"

	--test-- "red-issue-4765"
		a4765: make object! [ x: 1 show: does [x] ]
		b4765: make object! [ x: 2 y: 3 show: does [reduce [x y]] ]
		c4765: make a4765 b4765
		--assert a4765/show == 1
		--assert b4765/show == [2 3]

		a4765x: make object! [ x: 1 show: does [x] ]
		b4765x: make object! [ x: 2 show: does [reduce [x y]] y: 3]
		c4765x: make a4765x b4765x
		--assert a4765x/show == 1
		--assert b4765x/show == [2 3]

===end-group===


===start-group=== "Compare object"
	--test-- "issue-281"
	;@@ https://github.com/Oldes/Rebol-issues/issues/281
		a: context [b: "test" c: 123]
		b: context [b: "test" c: 123]
		--assert a = b
		--assert equal? a b
		--assert not same? a b

	--test-- "compare objects with circular references"
		o1: object [a: 1 ref: none]  o1/ref: o1
		o2: object [a: 1 ref: none]  o2/ref: o2
		o3: object [a: 2 ref: none]  o3/ref: o3
		--assert o1 = o2
		--assert o1 <> o3
		a: object [x: 1 p: none]  b: object [x: 1 p: none]
		a/p: b  b/p: a
		--assert a = b
		--assert did find reduce [o3 o1] o2

	--test-- "hidden field does not stop comparison"
		o1: make object! [a: 1 h: 2 b: 3]
		o2: make object! [a: 1 h: 2 b: 4]
		protect/hide in o1 'h
		protect/hide in o2 'h
		--assert not equal? o1 o2
	--test-- "fields hidden in both are skipped"
		o1: make object! [a: 1 h: 2 b: 3]
		o2: make object! [a: 1 h: 9 b: 3]
		protect/hide in o1 'h
		protect/hide in o2 'h
		--assert equal? o1 o2
	--test-- "field hidden in only one object"
		o1: make object! [a: 1 h: 2 b: 3]
		o2: make object! [a: 1 h: 2 b: 3]
		protect/hide in o1 'h
		--assert not equal? o1 o2
===end-group===



===start-group=== "Object actions"
	--test-- "empty?"
	;@@ https://github.com/Oldes/Rebol-issues/issues/1669
	--assert empty? object []
	--assert empty? #(object! [])
	--test-- "length?"
	--assert 0 = length? object []
	--assert 0 = length? #(object! [])

===end-group===


===start-group=== "IN object"
	--test-- "in ctx paren!"
	;@@ https://github.com/Oldes/Rebol-issues/issues/566
	--assert "(1 + 1)" = mold in context [] to paren! [1 + 1] ;- no crash
	--assert 10 = do in context [a: 1 b: 9] to paren! [a + b]
	a: 500
	--assert 1500 = do in context [b: 1000] to paren! [a + b]

	--test-- "unset in ctx"
	ctx: context [a: 1 b: 2 c: 3]
	--assert unset? unset in ctx 'a
	--assert unset? unset bind [b c] ctx
	--assert all [
		unset? :ctx/a
		unset? :ctx/b
		unset? :ctx/c
	]
	;@@ https://github.com/Oldes/Rebol-wishes/issues/28
	--assert none? unset in ctx 'd


===end-group===


===start-group=== "SELECT/FIND on object"
	--test-- "select/find existing and missing word"
		o: make object! [a: 1 h: 2]
		--assert 1 = select o 'a
		--assert none? select o 'x
		--assert find o 'a
		--assert none? find o 'x
	--test-- "select/find hidden word"
		protect/hide in o 'h
		--assert none? select o 'h
		--assert none? find o 'h
===end-group===


===start-group=== "APPEND on OBJECT"
	;@@ https://github.com/Oldes/Rebol-issues/issues/551
	;@@ https://github.com/Oldes/Rebol-issues/issues/708
	--test-- "issue-708"
		o: object []
		append o 'x
		--assert unset? o/x
		append o [y] ; does nothing now!
		--assert [x] = keys-of o
		append o [y 100]
		--assert o/y = 100
		--assert object? append o [x: 1 y: 2]
		--assert o/x = 1
		--assert o/y = 2

	--test-- "append on protected object"
		o: object [a: 1]
		protect o
		--assert error? err: try [append o [a: 2]] 
		--assert err/id = 'protected
		unprotect o

	--test-- "issue-75"
	;@@ https://github.com/Oldes/Rebol-issues/issues/75
		o: make object! [a: 1]
		o2: make o [] ; no new words, so words block shared!
		append o2 [b 2]
		--assert [a b] = words-of o2
		--assert [a] = words-of o

	--test-- "issue-2076"
	;@@ https://github.com/Oldes/Rebol-issues/issues/2076
		--assert object? o: context? use [x] ['x]
		--assert object? append o 'self

	--test-- "issue-2531"
	;@@ https://github.com/Oldes/Rebol-issues/issues/2531
		--assert none? foreach x [1] [context? 'x]

===end-group===

===start-group=== "PROTECT object!"
	;@@ https://github.com/Oldes/Rebol-issues/issues/1014
	--test-- "protect object"
		; To prevent adding words to o, and prevent modification of words already in o: 
		o: protect object [a: object [b: 10]]
		--assert     protected?  o
		--assert not protected? 'o
		--assert     protected? 'o/a
		--assert not protected? 'o/a/b
		--assert     error? try [extend o 'c 3]
		--assert     error? try [append o 'd]
		--assert     error? try [o/a: 0]
		--assert not error? try [o/a/b: 0] ;;@@ https://github.com/Oldes/Rebol-issues/issues/1170

	--test-- "protect/words object!"
		; To allow adding words to o, but prevent modification to words already in o:
		o: protect/words object [a: object [b: 10]]
		--assert not error? try [extend o 'c 3]
		--assert not error? try [append o 'd]
		--assert     error? try [o/a: 0]
		--assert not error? try [o/a/b: 0]

	--test-- "protect/deep object!"
		; To prevent adding words to o, modification of words already in o, or their contents:
		o: protect/deep object [a: object [b: 10]]
		--assert     error? try [extend o 'c 3]
		--assert     error? try [append o 'd]
		--assert     error? try [o/a: 0]
		--assert     error? try [o/a/b: 0]

	--test-- "protect/words/deep object!"
		; To allow adding words to o, but prevent modification of words already in o or their contents: 
		o: protect/words/deep object [a: object [b: 10]]
		--assert not error? try [extend o 'c 3]
		--assert not error? try [append o 'd]
		--assert     error? try [o/a: 0]
		--assert     error? try [o/a/b: 0]

	--test-- "unset with protected value"
		;@@ https://github.com/Oldes/Rebol-issues/issues/961
		o: protect/deep make object! [w: 0]
		--assert error? try [unset in o 'w]

	--test-- "protected inner object"
		o: object [a: 1 o: object [a: 2]]
		protect/words/deep 'o/o
		--assert not protected? 'o/a
		--assert     protected? 'o/o
		--assert     protected? 'o/o/a


===end-group===


===start-group=== "UNPROTECT object!"
	;@@ https://github.com/Oldes/Rebol-issues/issues/1015
	--test-- "unprotect object"
		; To allow adding words to o, and allow modification of words already in o, but not affect their values:
		o: unprotect protect/deep o: object [a: 10 b: [20]]
		--assert not error? try [extend o 'c 3]
		--assert not error? try [append o 'd]
		--assert not error? try [o/a: 0]
		--assert     error? try [append o/b 0]

	--test-- "unprotect/words object!"
		; To allow modification of words already in o, but not affect their values or the object itself: 
		o: unprotect/words protect/deep o: object [a: 10 b: [20]]
		--assert     error? try [extend o 'c 3]
		--assert     error? try [append o 'd]
		--assert not error? try [o/a: 0]
		--assert     error? try [append o/b 0]

	--test-- "unprotect/deep object!"
		; To allow adding words to o, and allow modification of words already in o or their values:
		o: unprotect/deep protect/deep o: object [a: 10 b: [20]]
		--assert not error? try [extend o 'c 3]
		--assert not error? try [append o 'd]
		--assert not error? try [o/a: 0]
		--assert not error? try [append o/b 0]

	--test-- "unprotect/words/deep object!"
		; To allow modification of words already in o and their contents, but not affect the object itself: 
		o: unprotect/words/deep protect/deep o: object [a: 10 b: [20]]
		--assert     error? try [extend o 'c 3]
		--assert     error? try [append o 'd]
		--assert not error? try [o/a: 0]
		--assert not error? try [append o/b 0]

===end-group===



===start-group=== "USE"
	--test-- "issue-197"
	;@@ https://github.com/Oldes/Rebol-issues/issues/197
	--assert object? o: use [a] [context? 'a]
	--assert [a] = words-of o

===end-group===

===start-group=== "Object's evaluation"
	--test-- "OBJECT passes RETURN/EXIT to the caller"
		obj-f1: does [object [return 1] 2]
		obj-f2: does [context [x: 1 exit] 2]
		--assert 1 = obj-f1
		--assert unset? obj-f2

	--test-- "OBJECT passes BREAK and THROW"
		--assert 1 = loop 2 [object [break/return 1] 2]
		--assert 3 = catch [object [throw 3] 4]

	--test-- "OBJECT still returns the object"
		--assert did all [
			o: object [a: 1 b: a + 1]
			object? o
			o/b = 2
		]
		--assert did all [
			o: context [a: 1]
			o/a = 1
		]
===end-group===


~~~end-file~~~
