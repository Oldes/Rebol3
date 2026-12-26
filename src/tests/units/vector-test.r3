Rebol [
	Title:   "Rebol vector test script"
	Author:  "Oldes"
	File: 	 %vector-test.r3
	Tabs:	 4
	Needs:   quick-test
	type:    private
]

~~~start-file~~~ "VECTOR"

===start-group=== "VECTOR"

--test-- "issue/2346"
	;@@ https://github.com/Oldes/Rebol-issues/issues/2346
	--assert [] = to-block make vector! 0

--test-- "issue/1036"
	;@@ https://github.com/Oldes/Rebol-issues/issues/1036
	--assert 2 = index? load mold/all next make vector! [integer! 32 4 [1 2 3 4]]

--test-- "issue/1026"
	;@@ https://github.com/Oldes/Rebol-issues/issues/1026
	--assert #(int32! []) == make vector! 0
	--assert #(int32! []) == make vector! []
	
--test-- "VECTOR can be initialized using a block with CHARs"
	;@@ https://github.com/Oldes/Rebol-issues/issues/2348
	--assert vector? v: make vector! [integer! 8 [#"^(00)" #"^(01)" #"^(02)" #"a" #"b"]]
	--assert  0 = v/1
	--assert 98 = v/5

	--assert vector? v: make vector! [integer! 16 [#"^(00)" #"^(01)" #"^(02)" #"a" #"b"]]
	--assert  0 = v/1
	--assert 98 = v/5

--test-- "Make vector with get-words"
	data: [1 2 3 4]
	size: 2
	--assert {#(uint8! [1 2 3 4])}   == mold make vector! [uint8! :data]
	--assert {#(uint8! [1 2])}       == mold make vector! [uint8! :size :data] ;; truncates
	index: 3
	--assert {#(uint8! [3 4])}       == mold make vector! [uint8! :data :index]
	size: 4
	--assert {#(uint8! [3 4])}       == mold make vector! [uint8! :size [1 2 3 4 5] :index]
	--assert {#(uint8! [1 2 3 4] 3)} == mold/all make vector! [uint8! :size [1 2 3 4 5] :index]

	;; Using large data
	data: append/dup copy [] 1 10000
	--assert {#(uint8! [1 1])}   == mold make vector! [uint8! 2 :data]
	--assert {#(uint8! 2x2 [1 1 1 1])}   == mold/flat make vector! [uint8! 2x2 :data]

--test-- "Make vector using direct values"
	--assert (make vector! [1 2 3 4]) == #(int64! [1 2 3 4])
	--assert (make vector! [1.0 2]) == #(float64! [1.0 2.0])

--test-- "Make empty vector"
	--assert #(uint8! []) == transcode/one "#(uint8!)"
	--assert #(uint32! []) == transcode/one "#(uint32!)"
	--assert #(float32! []) == transcode/one "#(float32!)"

--test-- "Make vector with negative size is a range error"
	--assert all [error? e: try [make vector! [u8! -5]]   e/id = 'out-of-range]
	--assert all [error? e: try [make vector! -5]         e/id = 'out-of-range]
	--assert all [error? e: try [make vector! [u8! -2x3]] e/id = 'out-of-range]
	--assert all [error? e: try [make vector! [u8! 2x-3]] e/id = 'out-of-range]

--test-- "Make vector from binary"
	--assert #(uint8! []) == attempt [to vector! #{}]
	--assert #(uint8! [1 255]) == attempt [to vector! #{01FF}]

--test-- "Make vector! from another vector"
	f: make vector! [float32! [0.0 1.5 254.5 255.0]]
	--assert (make vector! [uint8! :f]) == make vector! [uint8! [0 1 254 255]]
	--assert (make vector! [float64! :f]) == make vector! [float64! [0.0 1.5 254.5 255.0]]
	i: make vector! [int16! [-1 300 7]]
	--assert (make vector! [float32! :i]) == make vector! [float32! [-1.0 300.0 7.0]]
	;; same conversion as from a block: out of range values wrap
	--assert (make vector! [int8! :i]) == make vector! [int8! [-1 44 7]]
	;; from the vector's index, and padded when the size is larger
	n: next i
	--assert (make vector! [int32! :n]) == make vector! [int32! [300 7]]
	--assert (make vector! [int32! 4 :i]) == make vector! [int32! [-1 300 7 0]]
	pt!: make struct! [x [double!]]
	pts: make vector! [:pt! 2]
	--assert error? try [make vector! [float64! :pts]]

--test-- "Random shuffle of vector vs. block"
	;@@ https://github.com/Oldes/Rebol-issues/issues/910
	;@@ https://github.com/Oldes/Rebol-issues/issues/947
	v1: make vector! [integer! 32 5 [1 2 3 4 5]]
	v2: random v1
	--assert same? v1 v2
	b1: [1 2 3 4 5]
	b2: random b1
	--assert same? b1 b2

--test-- "Some vector! formats are invalid"
	;@@ https://github.com/Oldes/Rebol-issues/issues/350
	--assert error? try [make vector! [- decimal! 32]]
	--assert error? try [make vector! [- integer! 32]]

--test-- "FIRST, LAST on vector"
	;@@ https://github.com/Oldes/Rebol-issues/issues/459
	v: make vector! [integer! 8 [1 2 3]]
	--assert 1 = first v
	--assert 3 = last v
	--assert 1 = v/1
	--assert 3 = v/3

--test-- "HEAD, TAIL on vector"
	;@@ https://github.com/Oldes/Rebol-issues/issues/462
	v: #(u8! [1 2 3])
	--assert tail? tail v
	--assert head? head v

--test-- "to-block vector!"
	;@@ https://github.com/Oldes/Rebol-issues/issues/865
	--assert [0 0] = to-block make vector! [integer! 32 2]
	--assert [1 2] = to block! #(u16! [1 2])

--test-- "to-binary vector!"
	;@@ https://github.com/Oldes/Rebol-issues/issues/2590
	--assert #{01000200} = to binary! #(u16! [1 2])
	--assert #{0100000002000000} = to binary! #(i32! [1 2])
	--assert #{0000803F00000040} = to binary! #(f32! [1 2])
	--assert #{01000000000000000200000000000000} = to binary! #(i64! [1 2])
	--assert #{000000000000F03F0000000000000040} = to binary! #(f64! [1 2])
	;@@ https://github.com/Oldes/Rebol-issues/issues/2518
	--assert #{0200} = to binary! next #(u16! [1 2])
	--assert #{02000000} = to binary! next #(i32! [1 2])
	--assert #{00000040} = to binary! next #(f32! [1 2])
	--assert #{0200000000000000} = to binary! next #(i64! [1 2])
	--assert #{0000000000000040} = to binary! next #(f64! [1 2])
	;@@ https://github.com/Oldes/Rebol-issues/issues/2458
	--assert #{01000200} = to binary! protect #(u16! [1 2])

--test-- "LOAD/MOLD on vector"
	--assert v = load mold/all v
	--assert v = do load mold v
	;@@ https://github.com/Oldes/Rebol-issues/issues/1036
	--assert 2 = index? load mold/all next make vector! [integer! 32 4 [1 2 3 4]]

--test-- "Conversion from VECTOR to BINARY"
	;@@ https://github.com/Oldes/Rebol-issues/issues/2347
	--assert #{0102} = to binary! make vector! [integer! 8 [1 2]]
	--assert #{01000200} = to binary! make vector! [integer! 16 [1 2]]
	--assert #{0100000002000000} = to binary! make vector! [integer! 32 [1 2]]
	--assert 1 = to integer! head reverse to binary! make vector! [integer! 64 [1]]
	--assert #{0000803F} = to binary! make vector! [decimal! 32 [1.0]]
	--assert 1.0 = to decimal! head reverse to binary! make vector! [decimal! 64 [1.0]]

--test-- "VECTOR can be initialized using binary data"
	;@@ https://github.com/Oldes/Rebol-issues/issues/1410
	--assert vector? v: make vector! [integer! 16 #{010002000300}]
	--assert 1 = v/1
	--assert 3 = v/3

	b: to binary! make vector! [decimal! 32 [1.0 -1.0]]
	v: make vector! compose [decimal! 32 (b)]
	--assert v/1 = 1.0
	--assert v/2 = -1.0
	--assert b = to binary! v

--test-- "Croping input specification when size and series is provided"
	--assert 2 = length? v: make vector! [integer! 16 2 [1 2 3 4]]
	--assert 2 = v/2
	--assert none? v/3
	--assert 1 = length? v: make vector! [integer! 16 1 #{01000200}]
	--assert none? v/2
	;- It's not supported to specify size with the construction syntax anymore
	;--assert 1 = length? v: #(i16! 1 #{01000200})
	;--assert none? v/2

--test-- "Extending input specification when size and series is provided"
	--assert 4 = length? v: make vector! [integer! 16 4 [1 2]]
	--assert 2 = v/2
	--assert 0 = v/4
	--assert none? v/5

--test-- "Vector created with specified index"
	;@@ https://github.com/Oldes/Rebol-issues/issues/1038
	--assert 2 = index? v: make vector! [integer! 16 [1 2] 2]
	--assert 2 = index? v: make vector! [integer! 16 #{01000200} 2]
	--assert 2 = index? v: #(i16! [1 2] 2)
	--assert 2 = index? v: #(i16! #{01000200} 2)

--test-- "MOLD of unsigned vector"
	;@@ https://github.com/Oldes/Rebol-issues/issues/756
	--assert "#(int32! [0 0])" = mold make vector! [signed integer! 32 2]
	--assert "#(uint32! [0 0])" = mold make vector! [unsigned integer! 32 2]
	--assert "#(int32! [0 0])" = mold/all make vector! [signed integer! 32 2]
	--assert "#(uint32! [0 0])" = mold/all make vector! [unsigned integer! 32 2]

--test-- "MOLD/flat on vector"
	;@@ https://github.com/Oldes/Rebol-issues/issues/2349
	--assert (mold/flat make vector! [integer! 8 12]) = {#(int8! [0 0 0 0 0 0 0 0 0 0 0 0])}
	--assert (mold/all/flat make vector! [integer! 8 12]) = "#(int8! [0 0 0 0 0 0 0 0 0 0 0 0])"
	--assert (mold make vector! [integer! 8  2]) = "#(int8! [0 0])"
	--assert (mold make vector! [integer! 8 20]) = {#(int8! [
    0 0 0 0 0 0 0 0 0 0
    0 0 0 0 0 0 0 0 0 0
])}
	v: make vector! [integer! 8 20]
	--assert (mold reduce [
	1 2
	v
	3 4
]) = {[
    1 2 #(int8! [
        0 0 0 0 0 0 0 0 0 0
        0 0 0 0 0 0 0 0 0 0
    ])
    3 4
]}

--test-- "MOLD/flat on shaped vector"
	v: #(u8! 3x2 [1 2 3 4 5 6])
	--assert (mold/flat v) == "#(uint8! 3x2 [1 2 3 4 5 6])"
	--assert (mold/all/flat v) == "#(uint8! 3x2 [1 2 3 4 5 6])"
	--assert not find mold/flat v "^/"

--test-- "ACCESSORS on vector"
	v: make vector! [unsigned integer! 16 2]
	--assert 16 = v/size
	--assert  2 = v/length
	--assert 'integer! = v/type
	--assert false     = v/signed

--test-- "REVERSE on vector"
	;@@ https://github.com/Oldes/Rebol-issues/issues/2515
	--assert #(u8!  [3 2 1]) = reverse #(u8!  [1 2 3])
	--assert #(u16! [3 2 1]) = reverse #(u16! [1 2 3])
	--assert #(u32! [3 2 1]) = reverse #(u32! [1 2 3])
	--assert #(u64! [3 2 1]) = reverse #(u64! [1 2 3])
	--assert #(i8!  [3 2 1]) = reverse #(i8!  [1 2 3])
	--assert #(i16! [3 2 1]) = reverse #(i16! [1 2 3])
	--assert #(i32! [3 2 1]) = reverse #(i32! [1 2 3])
	--assert #(i64! [3 2 1]) = reverse #(i64! [1 2 3])
	--assert #(f32! [3.0 2.0 1.0]) = reverse #(f32! [1 2 3])
	--assert #(f64! [3.0 2.0 1.0]) = reverse #(f64! [1 2 3])

	--assert #(u8!  [2 1 3]) = reverse/part #(u8!  [1 2 3]) 2
	--assert #(u16! [2 1 3]) = reverse/part #(u16! [1 2 3]) 2
	--assert #(u32! [2 1 3]) = reverse/part #(u32! [1 2 3]) 2
	--assert #(u64! [2 1 3]) = reverse/part #(u64! [1 2 3]) 2
	--assert #(i8!  [2 1 3]) = reverse/part #(i8!  [1 2 3]) 2
	--assert #(i16! [2 1 3]) = reverse/part #(i16! [1 2 3]) 2
	--assert #(i32! [2 1 3]) = reverse/part #(i32! [1 2 3]) 2
	--assert #(i64! [2 1 3]) = reverse/part #(i64! [1 2 3]) 2
	--assert #(f32! [2.0 1.0 3.0]) = reverse/part #(f32! [1 2 3]) 2
	--assert #(f64! [2.0 1.0 3.0]) = reverse/part #(f64! [1 2 3]) 2

	--assert #(u8!  [1 3 2]) = head reverse next #(u8!  [1 2 3])
	--assert #(u16! [1 3 2]) = head reverse next #(u16! [1 2 3])
	--assert #(u32! [1 3 2]) = head reverse next #(u32! [1 2 3])
	--assert #(u64! [1 3 2]) = head reverse next #(u64! [1 2 3])
	--assert #(i8!  [1 3 2]) = head reverse next #(i8!  [1 2 3])
	--assert #(i16! [1 3 2]) = head reverse next #(i16! [1 2 3])
	--assert #(i32! [1 3 2]) = head reverse next #(i32! [1 2 3])
	--assert #(i64! [1 3 2]) = head reverse next #(i64! [1 2 3])
	--assert #(f32! [1.0 3.0 2.0]) = head reverse next #(f32! [1 2 3])
	--assert #(f64! [1.0 3.0 2.0]) = head reverse next #(f64! [1 2 3])
===end-group===


===start-group=== "query vector"
	--test-- "QUERY on vector as object"
		;@@ https://github.com/Oldes/Rebol-issues/issues/2352
		v: make vector! [unsigned integer! 16 2]
		o: query v object!
		--assert object? o
		--assert not o/signed
		--assert o/type = 'integer!
		--assert o/size = 16
		--assert o/length = 2
		--assert o/minimum = 0
		--assert o/maximum = 0
	--test-- "QUERY on vector"
		--assert [element-type signed type size length shape shaped minimum maximum range sum mean median mode variance sample-variance population-deviation sample-deviation] = query v none
		--assert [16 integer!] = query v [:size :type]
		--assert block? b: query v [signed length]
		--assert all [not b/signed b/length = 2]
		--assert 16 = query v 'size
		--assert 16 = size? v
	--test-- "REFLECT on vector"
		--assert 16 = reflect v 'size
		--assert  2 = reflect v 'length
		--assert 'integer! = reflect v 'type
		--assert false = reflect v 'signed
		--assert [uint16! 2] = reflect v 'spec
		--assert [uint16! 2] = spec-of v
		--assert [uint8! 2x2] = spec-of #(u8! 2x2)
		;; signed and float spellings round-trip too
		--assert (spec-of #(i16! 2x2 [1 2 3 4])) = [int16! 2x2]
		--assert (spec-of #(f32! 2x2 [1 2 3 4])) = [float32! 2x2]
		--assert error? try [reflect v 'foo]

	--test-- "QUERY vector fields"
		v: #(i16! [1 2 3 4])
		--assert 4  = query v 'length
		--assert 4  = query v 'LENGTH
		--assert 10 = query v 'sum
		--assert [length: 4 sum: 10] = query v [length sum]
		--assert [4 2.5] = query v [:length :median]
		--assert error? try [query v 'foo]
		--assert error? try [query v [foo]]
	--test-- "QUERY vector block is not modified"
		b: [:length 'mean]
		query v b
		--assert get-word? first b
		--assert lit-word? second b
	--test-- "QUERY vector words"
		--assert (query v 'words) = words-of system/standard/vector-info
		--assert (query v none)   = words-of system/standard/vector-info
	--test-- "QUERY vector object"
		o: query v object!
		--assert o/length = 4
		--assert o/sum    = 10
		--assert o/median = 2.5
		--assert o/mean   = 2.5
		--assert o/shape  = 4x1
	--test-- "query empty vector object"
		o: query #(i16! []) object!
		--assert o/length = 0
		--assert none? o/sum
		
===end-group===



===start-group=== "VECTOR from binary data"

	--test-- "binary is copied verbatim in native byte order"
		;; the raw COPY_MEM means TO BINARY! round-trips exactly
		v: #(u16! [1 2 3])
		--assert v == make vector! compose [u16! (to binary! v)]
		v: #(i32! [-1 2 3])
		--assert v == make vector! compose [i32! (to binary! v)]
		v: #(f64! [1.5 -2.5])
		--assert v == make vector! compose [f64! (to binary! v)]
		;; ...and via the compact syntax
		--assert (transcode/one {#(u16! #{010002000300})}) == make vector! [u16! #{010002000300}]

	--test-- "binary length is clamped to the allocation"
		--assert 2 = length? v: make vector! [u16! 2 #{010002000300}]
		--assert v == #(u16! [1 2])
		--assert 4 = length? v: make vector! [u8! 2x2 #{0102030405}]
		--assert v == #(u8! 2x2 [1 2 3 4])

	--test-- "binary shorter than one element is rejected"
		;; APPEND already traps on this -- the constructors must agree
		--assert all [error? e: try [append #(i16! [1 2]) #{03}]  e/id = 'invalid-data]
		--assert error? try [make vector! [i16! #{03}]]
		--assert error? try [make vector! [i32! #{0102}]]
		--assert error? try [make vector! [f64! #{01020304}]]
		--assert error? transcode/one/error {#(i16! #{03})}
		;; but an empty binary stays legal
		--assert #(uint8! [])  == make vector! [u8! #{}]
		--assert #(uint16! []) == make vector! [u16! #{}]
		--assert #(uint8! [])  == to vector! #{}

	--test-- "partial trailing bytes are dropped, not rejected"
		;; 3 bytes into a u16! vector -- one whole element, one stray byte
		--assert 1 = length? v: make vector! [u16! #{010002}]
		--assert v == #(u16! [1])

	--test-- "shape and binary data together"
		--assert (make vector! [u8! 2x2 #{01020304}]) == #(u8! 2x2 [1 2 3 4])
		--assert all [
			m: make vector! [u16! 2x2 #{0100020003000400}]
			m/shape = 2x2
			(pick m 2x2) == 4
		]

===end-group===


===start-group=== "VECTOR compact construction"
	;@@ https://github.com/Oldes/Rebol-issues/issues/2396
	--test-- "Compact construction syntax (empty)"
		;- Not supported anymore!
		;--assert (mold #(i8! ))  == "#(int8! [])"
		;--assert (mold #(i16!))  == "#(int16! [])"
		;--assert (mold #(i32!))  == "#(int32! [])"
		;--assert (mold #(i64!))  == "#(int64! [])"
		;--assert (mold #(u8! ))  == "#(uint8! [])"
		;--assert (mold #(u16!))  == "#(uint16! [])"
		;--assert (mold #(u32!))  == "#(uint32! [])"
		;--assert (mold #(u64!))  == "#(uint64! [])"
		;--assert (mold #(f32! )) == "#(float32! [])"
		;--assert (mold #(f64! )) == "#(float64! [])"

	--test-- "Compact construction syntax (size)"
		;- Not supported anymore!
		;--assert (mold #(i8!  3)) == "#(int8! [0 0 0])"
		;--assert (mold #(i16! 3)) == "#(int16! [0 0 0])"
		;--assert (mold #(i32! 3)) == "#(int32! [0 0 0])"
		;--assert (mold #(i64! 3)) == "#(int64! [0 0 0])"
		;--assert (mold #(u8!  3)) == "#(uint8! [0 0 0])"
		;--assert (mold #(u16! 3)) == "#(uint16! [0 0 0])"
		;--assert (mold #(u32! 3)) == "#(uint32! [0 0 0])"
		;--assert (mold #(u64! 3)) == "#(uint64! [0 0 0])"
		;--assert (mold #(f32! 3)) == "#(float32! [0.0 0.0 0.0])"
		;--assert (mold #(f64! 3)) == "#(float64! [0.0 0.0 0.0])"

	--test-- "Compact construction syntax (data)"
		--assert (mold #(i8!  [1 2])) == "#(int8! [1 2])"
		--assert (mold #(i16! [1 2])) == "#(int16! [1 2])"
		--assert (mold #(i32! [1 2])) == "#(int32! [1 2])"
		--assert (mold #(i64! [1 2])) == "#(int64! [1 2])"
		--assert (mold #(u8!  [1 2])) == "#(uint8! [1 2])"
		--assert (mold #(u16! [1 2])) == "#(uint16! [1 2])"
		--assert (mold #(u32! [1 2])) == "#(uint32! [1 2])"
		--assert (mold #(u64! [1 2])) == "#(uint64! [1 2])"
		--assert (mold #(f32! [1 2])) == "#(float32! [1.0 2.0])"
		--assert (mold #(f64! [1 2])) == "#(float64! [1.0 2.0])"

	--test-- "Compact construction syntax (data with index)"
		--assert (mold v: #(i8!  [1 2] 2)) == "#(int8! [2])"
		--assert 2 = index? v
		--assert (mold v: #(i16! [1 2] 2)) == "#(int16! [2])"
		--assert 2 = index? v
		--assert (mold v: #(i32! [1 2] 2)) == "#(int32! [2])"
		--assert 2 = index? v
		--assert (mold v: #(i64! [1 2] 2)) == "#(int64! [2])"
		--assert 2 = index? v
		--assert (mold v: #(u8!  [1 2] 2)) == "#(uint8! [2])"
		--assert 2 = index? v
		--assert (mold v: #(u16! [1 2] 2)) == "#(uint16! [2])"
		--assert 2 = index? v
		--assert (mold v: #(u32! [1 2] 2)) == "#(uint32! [2])"
		--assert 2 = index? v
		--assert (mold v: #(u64! [1 2] 2)) == "#(uint64! [2])"
		--assert 2 = index? v
		--assert (mold v: #(f32!  [1 2] 2)) == "#(float32! [2.0])"
		--assert 2 = index? v
		--assert (mold v: #(f64!  [1 2] 2)) == "#(float64! [2.0])"
		--assert 2 = index? v
===end-group===

===start-group=== "VECTOR mold float32"
	--test-- "mold float32 vector"
	;; shortest digits which read back as the same float32
		v: #(f32! [0.1 3.3 100000.1 1e-10 1234.5678 -2.5 3.4028235e38])
		--assert (mold v) == "#(float32! [0.1 3.3 100000.1 1.0e-10 1234.5677 -2.5 3.4028235e38])"
		--assert (mold/all v) == "#(float32! [0.1 3.3 100000.1 1.0e-10 1234.5677 -2.5 3.4028235e38])"
		--assert (mold #(f32! [0 1 16777216])) == "#(float32! [0.0 1.0 16777216.0])"
		--assert (mold #(f64! [0.1 3.3])) == "#(float64! [0.1 3.3])"

	--test-- "mold/all float32 vector round trip"
		random/seed 1
		v: make vector! [f32! 1000]
		repeat i 1000 [v/:i: (random 2.0) - 1.0 * (10.0 ** ((random 60) - 30))]
		--assert v == load mold/all v
		--assert v == load mold v

===end-group===

===start-group=== "VECTOR semi-compact construction"
	;@@ https://github.com/Oldes/Rebol-issues/issues/2396
	--test-- "Compact construction syntax (empty)"
		--assert (mold make vector! [i8! ]) == "#(int8! [])"
		--assert (mold make vector! [i16!]) == "#(int16! [])"
		--assert (mold make vector! [i32!]) == "#(int32! [])"
		--assert (mold make vector! [i64!]) == "#(int64! [])"
		--assert (mold make vector! [u8! ]) == "#(uint8! [])"
		--assert (mold make vector! [u16!]) == "#(uint16! [])"
		--assert (mold make vector! [u32!]) == "#(uint32! [])"
		--assert (mold make vector! [u64!]) == "#(uint64! [])"
		--assert (mold make vector! [f32!]) == "#(float32! [])"
		--assert (mold make vector! [f64!]) == "#(float64! [])"

	--test-- "Compact construction syntax (empty, long names)"
		--assert (mold make vector! [int8! ])  == "#(int8! [])"
		--assert (mold make vector! [int16!])  == "#(int16! [])"
		--assert (mold make vector! [int32!])  == "#(int32! [])"
		--assert (mold make vector! [int64!])  == "#(int64! [])"
		--assert (mold make vector! [uint8! ]) == "#(uint8! [])"
		--assert (mold make vector! [byte!  ]) == "#(uint8! [])"
		--assert (mold make vector! [uint16!]) == "#(uint16! [])"
		--assert (mold make vector! [uint32!]) == "#(uint32! [])"
		--assert (mold make vector! [uint64!]) == "#(uint64! [])"
		--assert (mold make vector! [float!])  == "#(float32! [])"
		--assert (mold make vector! [double!]) == "#(float64! [])"

	--test-- "Compact construction syntax (size)"
		--assert (mold make vector! [i8!  3]) == "#(int8! [0 0 0])"
		--assert (mold make vector! [i16! 3]) == "#(int16! [0 0 0])"
		--assert (mold make vector! [i32! 3]) == "#(int32! [0 0 0])"
		--assert (mold make vector! [i64! 3]) == "#(int64! [0 0 0])"
		--assert (mold make vector! [u8!  3]) == "#(uint8! [0 0 0])"
		--assert (mold make vector! [u16! 3]) == "#(uint16! [0 0 0])"
		--assert (mold make vector! [u32! 3]) == "#(uint32! [0 0 0])"
		--assert (mold make vector! [u64! 3]) == "#(uint64! [0 0 0])"
		--assert (mold make vector! [f32! 3]) == "#(float32! [0.0 0.0 0.0])"
		--assert (mold make vector! [f64! 3]) == "#(float64! [0.0 0.0 0.0])"

	--test-- "Compact construction syntax (data)"
		--assert (mold make vector! [i8!  [1 2]]) == "#(int8! [1 2])"
		--assert (mold make vector! [i16! [1 2]]) == "#(int16! [1 2])"
		--assert (mold make vector! [i32! [1 2]]) == "#(int32! [1 2])"
		--assert (mold make vector! [i64! [1 2]]) == "#(int64! [1 2])"
		--assert (mold make vector! [u8!  [1 2]]) == "#(uint8! [1 2])"
		--assert (mold make vector! [u16! [1 2]]) == "#(uint16! [1 2])"
		--assert (mold make vector! [u32! [1 2]]) == "#(uint32! [1 2])"
		--assert (mold make vector! [u64! [1 2]]) == "#(uint64! [1 2])"
		--assert (mold make vector! [f32! [1 2]]) == "#(float32! [1.0 2.0])"
		--assert (mold make vector! [f64! [1 2]]) == "#(float64! [1.0 2.0])"

	--test-- "Compact construction syntax (data with index)"
		--assert (mold v: make vector! [i8!  [1 2] 2]) = "#(int8! [2])"
		--assert 2 = index? v
		--assert (mold v: make vector! [i16! [1 2] 2]) = "#(int16! [2])"
		--assert 2 = index? v
		--assert (mold v: make vector! [i32! [1 2] 2]) = "#(int32! [2])"
		--assert 2 = index? v
		--assert (mold v: make vector! [i64! [1 2] 2]) = "#(int64! [2])"
		--assert 2 = index? v
		--assert (mold v: make vector! [u8!  [1 2] 2]) = "#(uint8! [2])"
		--assert 2 = index? v
		--assert (mold v: make vector! [u16! [1 2] 2]) = "#(uint16! [2])"
		--assert 2 = index? v
		--assert (mold v: make vector! [u32! [1 2] 2]) = "#(uint32! [2])"
		--assert 2 = index? v
		--assert (mold v: make vector! [u64! [1 2] 2]) = "#(uint64! [2])"
		--assert 2 = index? v
		--assert (mold v: make vector! [f32! [1 2] 2]) = "#(float32! [2.0])"
		--assert 2 = index? v
		--assert (mold v: make vector! [f64! [1 2] 2]) = "#(float64! [2.0])"
		--assert 2 = index? v

	--test-- "Construction syntax"
		--assert (mold v: #(i8!  [1 2] 2)) = "#(int8! [2])"
		--assert 2 = index? v
		--assert (mold v: #(i16! [1 2] 2)) = "#(int16! [2])"
		--assert 2 = index? v
		--assert (mold v: #(i32! [1 2] 2)) = "#(int32! [2])"
		--assert 2 = index? v
		--assert (mold v: #(i64! [1 2] 2)) = "#(int64! [2])"
		--assert 2 = index? v
		--assert (mold v: #(u8!  [1 2] 2)) = "#(uint8! [2])"
		--assert 2 = index? v
		--assert (mold v: #(u16! [1 2] 2)) = "#(uint16! [2])"
		--assert 2 = index? v
		--assert (mold v: #(u32! [1 2] 2)) = "#(uint32! [2])"
		--assert 2 = index? v
		--assert (mold v: #(u64! [1 2] 2)) = "#(uint64! [2])"
		--assert 2 = index? v
		--assert (mold v: #(f32! [1 2] 2)) = "#(float32! [2.0])"
		--assert 2 = index? v
		--assert (mold v: #(f64! [1 2] 2)) = "#(float64! [2.0])"
		--assert 2 = index? v
===end-group===

===start-group=== "VECTOR math"

--test-- "VECTOR 8bit integer add/subtract"
	v: #(u8![1 2 3 4])
	--assert (v: v + 200) = #(u8![201 202 203 204])
	; the values are truncated on overflow:
	--assert (v: v + 200) = #(u8![145 146 147 148])
	--assert (v: v - 400) = #(u8![1 2 3 4])
	v: subtract (add v 10) 10
	--assert v = #(u8![1 2 3 4])
	v: 1 + v
	--assert v = #(u8![2 3 4 5])
	v: -1.0 + v
	--assert v = #(u8![1 2 3 4])

	v: #(i8![1 2 3 4])
	--assert (v: v + 125) = #(i8![126 127 -128 -127])
	--assert (v: v - 125) = #(i8![1 2 3 4])

--test-- "VECTOR 8bit integer multiply"
	v: #(u8![1 2 3 4])
	--assert (v: v * 4) = #(u8![4 8 12 16])
	; the values are truncated on overflow:
	--assert (v: v * 20) = #(u8![80 160 240 64]) ;64 = (16 * 20) - 256

	v: #(i8![1 2 3 4])
	--assert (v: v * 2.0) = #(i8![2 4 6 8])
	; the decimal is first converted to integer (2):
	--assert (v: v * 2.4) = #(i8![4 8 12 16])
	v: divide (multiply v 2) 2
	--assert v = #(i8![4 8 12 16])

--test-- "VECTOR 16bit integer multiply"
	v: #(u16![1 2 3 4])
	--assert (v: v * 4)  = #(u16![4 8 12 16])
	--assert (v: v * 20) = #(u16![80 160 240 320])
	v: multiply v 2
	--assert v = #(u16![160 320 480 640])

	v: #(u16![1 2 3 4])
	--assert (10   * v) = #(u16![10 20 30 40])
	--assert (10.0 * v) = #(u16![10 20 30 40])

	; the values are truncated on overflow:
	v: #(u16![1 2 3 4])
	--assert (v: v * 10000) = #(u16![10000 20000 30000 40000])
	--assert (v: v * 10.0)  = #(u16![34464 3392 37856 6784])

--test-- "VECTOR 16bit integer divide"
	v: #(u16![80 160 240 320])
	v: v / 20 / 2
	v: divide v 2
	--assert v = #(u16![1 2 3 4])
	--assert error? try [10 / v]
	--assert error? try [ v / 0] 

--test-- "VECTOR 32bit decimal add/subtract"
	v: #(f32![1 2 3 4])
	--assert (v: v + 200) = #(f32![201 202 203 204])
	--assert (v: v + 0.5) = #(f32![201.5 202.5 203.5 204.5])
	; notice the precision lost with 32bit decimal value:
	v: v - 0.1
	--assert 2013 = to integer! 10 * v/1 ; result is not 201.4 as would be with 64bit

--test-- "VECTOR 64bit decimal add/subtract"
	v: #(f64![1 2 3 4])
	--assert (v: v + 200) = #(f64![201 202 203 204])
	--assert (v: v + 0.5) = #(f64![201.5 202.5 203.5 204.5])
	--assert (v: v - 0.1) = #(f64![201.4 202.4 203.4 204.4])

--test-- "VECTOR 64bit decimal multiply/divide"
	v: #(f64![1 2 3 4])
	--assert (v: v * 20.5) = #(f64![20.5 41.0 61.5 82.0])
	--assert (v: v / 20.5) = #(f64![1.0 2.0 3.0 4.0])

--test-- "VECTOR math operation with vector not at head"
	v: #(i8![1 2 3 4])
	--assert (2 + skip v 2) = #(i8![5 6])
	--assert v = #(i8![1 2 3 4])

--test-- "VECTOR + vector"
	--assert (#(i8! [1 2]) + #(i8! [3 4])) = #(i8! [4 6])
	--assert (#(i16! [1 2]) + #(i16! [3 4 5])) = #(i16! [4 6])
	--assert (#(u32! [1 2]) + #(u32! [1 3 4] 2)) = #(u32! [4 6])
	--assert (#(f64! [1 1 2] 2) + #(f64! [1 3 4] 2)) = #(f64! [4 6])

--test-- "VECTOR - vector"
	--assert (#(i8! [4 6]) - #(i8! [3 4])) = #(i8! [1 2])
	--assert (#(i16! [4 6]) - #(i16! [3 4 5])) = #(i16! [1 2])
	--assert (#(u32! [4 6]) - #(u32! [1 3 4] 2)) = #(u32! [1 2])
	--assert (#(f64! [1 4 6] 2) - #(f64! [1 3 4] 2)) = #(f64! [1 2])

--test-- "VECTOR * vector"
	--assert (#(i8! [1 2]) * #(i8! [3 4])) = #(i8! [3 8])
	--assert (#(i16! [1 2]) * #(i16! [3 4 5])) = #(i16! [3 8])
	--assert (#(u32! [1 2]) * #(u32! [1 3 4] 2)) = #(u32! [3 8])
	--assert (#(f64! [1 1 2] 2) * #(f64! [1 3 4] 2)) = #(f64! [3 8])

--test-- "VECTOR / vector"
	--assert (#(i8! [10 20]) / #(i8! [2 4])) = #(i8! [5 5])
	--assert (#(i16! [10 20]) / #(i16! [2 4 5])) = #(i16! [5 5])
	--assert (#(u32! [10 20]) / #(u32! [1 2 4] 2)) = #(u32! [5 5])
	--assert (#(f64! [1 10 20] 2) / #(f64! [1 2 4] 2)) = #(f64! [5 5])

;@@ https://github.com/Oldes/Rebol-issues/issues/2524
;@@ https://github.com/Oldes/Rebol-issues/issues/2617
--test-- "VECTOR or"
	--assert (#(int8!  [1 2 3 4]) or 2) == #(int8!  [3 2 3 6])
	--assert (#(int16! [1 2 3 4]) or 2) == #(int16! [3 2 3 6])
	--assert (#(int32! [1 2 3 4]) or 2) == #(int32! [3 2 3 6])
	--assert (#(int64! [1 2 3 4]) or 2) == #(int64! [3 2 3 6])
	--assert (#(uint8!  [1 2 3 4]) or 2) == #(uint8!  [3 2 3 6])
	--assert (#(uint16! [1 2 3 4]) or 2) == #(uint16! [3 2 3 6])
	--assert (#(uint32! [1 2 3 4]) or 2) == #(uint32! [3 2 3 6])
	--assert (#(uint64! [1 2 3 4]) or 2) == #(uint64! [3 2 3 6])
	--assert all [error? e: try [#(float32! [1 2]) or 1]  e/id = 'not-related]
	--assert all [error? e: try [#(float64! [1 2]) or 1]  e/id = 'not-related]

--test-- "VECTOR and"
	--assert (#(int8!  [1 2 3 4]) and 10) == #(int8!  [0 2 2 0])
	--assert (#(int16! [1 2 3 4]) and 10) == #(int16! [0 2 2 0])
	--assert (#(int32! [1 2 3 4]) and 10) == #(int32! [0 2 2 0])
	--assert (#(int64! [1 2 3 4]) and 10) == #(int64! [0 2 2 0])
	--assert (#(uint8!  [1 2 3 4]) and 10) == #(uint8!  [0 2 2 0])
	--assert (#(uint16! [1 2 3 4]) and 10) == #(uint16! [0 2 2 0])
	--assert (#(uint32! [1 2 3 4]) and 10) == #(uint32! [0 2 2 0])
	--assert (#(uint64! [1 2 3 4]) and 10) == #(uint64! [0 2 2 0])
	--assert all [error? e: try [#(float32! [1 2]) and 1]  e/id = 'not-related]
	--assert all [error? e: try [#(float64! [1 2]) and 1]  e/id = 'not-related]

--test-- "VECTOR xor"
	--assert (#(int8!  [1 2 3 4]) xor 2) == #(int8!  [3 0 1 6])
	--assert (#(int16! [1 2 3 4]) xor 2) == #(int16! [3 0 1 6])
	--assert (#(int32! [1 2 3 4]) xor 2) == #(int32! [3 0 1 6])
	--assert (#(int64! [1 2 3 4]) xor 2) == #(int64! [3 0 1 6])
	--assert (#(uint8!  [1 2 3 4]) xor 2) == #(uint8!  [3 0 1 6])
	--assert (#(uint16! [1 2 3 4]) xor 2) == #(uint16! [3 0 1 6])
	--assert (#(uint32! [1 2 3 4]) xor 2) == #(uint32! [3 0 1 6])
	--assert (#(uint64! [1 2 3 4]) xor 2) == #(uint64! [3 0 1 6])
	--assert all [error? e: try [#(float32! [1 2]) xor 2]  e/id = 'not-related]
	--assert all [error? e: try [#(float64! [1 2]) xor 2]  e/id = 'not-related]

--test-- "VECTOR remainder"
	--assert (#(int8!  [1 2 3 4]) % 2) == #(int8!  [1 0 1 0])
	--assert (#(int16! [1 2 3 4]) % 2) == #(int16! [1 0 1 0])
	--assert (#(int32! [1 2 3 4]) % 2) == #(int32! [1 0 1 0])
	--assert (#(int64! [1 2 3 4]) % 2) == #(int64! [1 0 1 0])
	--assert (#(uint8!  [1 2 3 4]) % 2) == #(uint8!  [1 0 1 0])
	--assert (#(uint16! [1 2 3 4]) % 2) == #(uint16! [1 0 1 0])
	--assert (#(uint32! [1 2 3 4]) % 2) == #(uint32! [1 0 1 0])
	--assert (#(uint64! [1 2 3 4]) % 2) == #(uint64! [1 0 1 0])
	--assert (#(float32! [1 2 3 4]) % 2) == #(float32! [1 0 1 0])
	--assert (#(float64! [1 2 3 4]) % 2) == #(float64! [1 0 1 0])
--test-- "VECTOR remainder with zero"
	--assert all [error? e: try [#(int8! [1 2]) % 0]  e/id = 'zero-divide]
	--assert all [error? e: try [#(float32! [1 2]) % 0]  e/id = 'zero-divide]
	--assert all [error? e: try [#(float64! [1 2]) % 0]  e/id = 'zero-divide]

--test-- "VECTOR or vector"
	--assert (#(int8!  [1 2 3 4]) or #(i8! [5 6 7 8])) == #(int8! [5 6 7 12])
	--assert (#(int16! [1 2 3 4]) or #(i16! [5 6 7 8])) == #(int16! [5 6 7 12])
	--assert (#(int32! [1 2 3 4]) or #(i32! [5 6 7 8])) == #(int32! [5 6 7 12])
	--assert (#(int64! [1 2 3 4]) or #(i64! [5 6 7 8])) == #(int64! [5 6 7 12])
	--assert (#(uint8!  [1 2 3 4]) or #(u8! [5 6 7 8])) == #(uint8!  [5 6 7 12])
	--assert (#(uint16! [1 2 3 4]) or #(u16! [5 6 7 8])) == #(uint16! [5 6 7 12])
	--assert (#(uint32! [1 2 3 4]) or #(u32! [5 6 7 8])) == #(uint32! [5 6 7 12])
	--assert (#(uint64! [1 2 3 4]) or #(u64! [5 6 7 8])) == #(uint64! [5 6 7 12])
	--assert all [error? e: try [#(float32! [1 2]) or #(float32! [1 2])]  e/id = 'not-related]
	--assert all [error? e: try [#(float64! [1 2]) or #(float64! [1 2])]  e/id = 'not-related]

--test-- "VECTOR and vector"
	--assert (#(int8!  [1 2 3 4]) and #(i8! [5 6 7 8])) == #(int8!  [1 2 3 0])
	--assert (#(int16! [1 2 3 4]) and #(i16! [5 6 7 8])) == #(int16! [1 2 3 0])
	--assert (#(int32! [1 2 3 4]) and #(i32! [5 6 7 8])) == #(int32! [1 2 3 0])
	--assert (#(int64! [1 2 3 4]) and #(i64! [5 6 7 8])) == #(int64! [1 2 3 0])
	--assert (#(uint8!  [1 2 3 4]) and #(u8! [5 6 7 8])) == #(uint8!  [1 2 3 0])
	--assert (#(uint16! [1 2 3 4]) and #(u16! [5 6 7 8])) == #(uint16! [1 2 3 0])
	--assert (#(uint32! [1 2 3 4]) and #(u32! [5 6 7 8])) == #(uint32! [1 2 3 0])
	--assert (#(uint64! [1 2 3 4]) and #(u64! [5 6 7 8])) == #(uint64! [1 2 3 0])
	--assert all [error? e: try [#(float32! [1 2]) and #(float32! [1 2])]  e/id = 'not-related]
	--assert all [error? e: try [#(float64! [1 2]) and #(float64! [1 2])]  e/id = 'not-related]

--test-- "VECTOR xor vector"
	--assert (#(int8!  [1 2 3 4]) xor #(i8! [5 6 7 8])) == #(int8! [4 4 4 12])
	--assert (#(int16! [1 2 3 4]) xor #(i16! [5 6 7 8])) == #(int16! [4 4 4 12])
	--assert (#(int32! [1 2 3 4]) xor #(i32! [5 6 7 8])) == #(int32! [4 4 4 12])
	--assert (#(int64! [1 2 3 4]) xor #(i64! [5 6 7 8])) == #(int64! [4 4 4 12])
	--assert (#(uint8!  [1 2 3 4]) xor #(u8! [5 6 7 8])) == #(uint8!  [4 4 4 12])
	--assert (#(uint16! [1 2 3 4]) xor #(u16! [5 6 7 8])) == #(uint16! [4 4 4 12])
	--assert (#(uint32! [1 2 3 4]) xor #(u32! [5 6 7 8])) == #(uint32! [4 4 4 12])
	--assert (#(uint64! [1 2 3 4]) xor #(u64! [5 6 7 8])) == #(uint64! [4 4 4 12])
	--assert all [error? e: try [#(float32! [1 2]) xor #(float32! [1 2])]  e/id = 'not-related]
	--assert all [error? e: try [#(float64! [1 2]) xor #(float64! [1 2])]  e/id = 'not-related]

--test-- "VECTOR remainder vector"
	--assert (#(int8!  [1 2 3 4]) % #(i8! [2 2 2 2])) == #(int8!  [1 0 1 0])
	--assert (#(int16! [1 2 3 4]) % #(i16! [2 2 2 2])) == #(int16! [1 0 1 0])
	--assert (#(int32! [1 2 3 4]) % #(i32! [2 2 2 2])) == #(int32! [1 0 1 0])
	--assert (#(int64! [1 2 3 4]) % #(i64! [2 2 2 2])) == #(int64! [1 0 1 0])
	--assert (#(uint8!  [1 2 3 4]) % #(u8! [2 2 2 2])) == #(uint8!  [1 0 1 0])
	--assert (#(uint16! [1 2 3 4]) % #(u16! [2 2 2 2])) == #(uint16! [1 0 1 0])
	--assert (#(uint32! [1 2 3 4]) % #(u32! [2 2 2 2])) == #(uint32! [1 0 1 0])
	--assert (#(uint64! [1 2 3 4]) % #(u64! [2 2 2 2])) == #(uint64! [1 0 1 0])
	--assert (#(float32! [1 2 3 4]) % #(float32! [2 2 2 2])) == #(float32! [1 0 1 0])
	--assert (#(float64! [1 2 3 4]) % #(float64! [2 2 2 2])) == #(float64! [1 0 1 0])

--test-- "operations on empty vectors"
	--assert (copy #(u32! [])) == #(u32! [])
	--assert (copy #(f64! [])) == #(f64! [])
	--assert 0 = length? copy #(u8! [])
	--assert (copy/part #(u32! [1 2 3]) 0) == #(u32! [])
	--assert (#(u32! []) + 1) == #(u32! [])
	--assert (#(u32! []) * 2) == #(u32! [])
	--assert (#(u32! []) + #(u32! [])) == #(u32! [])
	--assert 0 = length? take/part #(u32! []) 5

===end-group===

===start-group=== "VECTOR op vector (remaining element types)"

	--test-- "VECTOR + vector (i32 i64 u8 u64 f32)"
		--assert (#(i32! [1 -2]) + #(i32! [3 4])) == #(i32! [4 2])
		--assert (#(i64! [1 -2]) + #(i64! [3 4])) == #(i64! [4 2])
		--assert (#(u8!  [1 200]) + #(u8! [3 100])) == #(u8! [4 44])                    ;; wraps
		--assert (#(u64! [1 0#FFFFFFFFFFFFFFFF]) + #(u64! [3 2])) == #(u64! [4 1])      ;; wraps
		--assert (#(f32! [1.5 2]) + #(f32! [0.25 4])) == #(f32! [1.75 6])

	--test-- "VECTOR - vector (i32 i64 u8 u16 u64 f32)"
		--assert (#(i32! [4 6]) - #(i32! [3 10])) == #(i32! [1 -4])
		--assert (#(i64! [4 6]) - #(i64! [3 10])) == #(i64! [1 -4])
		--assert (#(u8!  [4 1]) - #(u8!  [3 2])) == #(u8!  [1 255])                     ;; wraps
		--assert (#(u16! [4 1]) - #(u16! [3 2])) == #(u16! [1 65535])                   ;; wraps
		--assert (#(u64! [4 0]) - #(u64! [3 1])) == #(u64! [1 0#FFFFFFFFFFFFFFFF])      ;; wraps
		--assert (#(f32! [1.75 6]) - #(f32! [0.25 4])) == #(f32! [1.5 2])

	--test-- "VECTOR * vector (i32 i64 u8 u64 f32)"
		--assert (#(i32! [3 -4]) * #(i32! [5 6])) == #(i32! [15 -24])
		--assert (#(i64! [3 -4]) * #(i64! [5 6])) == #(i64! [15 -24])
		--assert (#(u8!  [16 3]) * #(u8!  [20 4])) == #(u8! [64 12])                    ;; 320 wraps to 64
		--assert (#(u64! [3 0#8000000000000000]) * #(u64! [5 2])) == #(u64! [15 0])     ;; wraps
		--assert (#(f32! [1.5 -2]) * #(f32! [0.5 4])) == #(f32! [0.75 -8])

	--test-- "VECTOR / vector (i32 i64 u8 u16 u64 f32)"
		--assert (#(i32! [10 -7]) / #(i32! [2 2])) == #(i32! [5 -3])                     ;; truncates toward zero
		--assert (#(i64! [10 -7]) / #(i64! [2 2])) == #(i64! [5 -3])
		--assert (#(u8!  [200 7]) / #(u8!  [10 2])) == #(u8! [20 3])
		--assert (#(u16! [60000 7]) / #(u16! [3 2])) == #(u16! [20000 3])
		;; must be an unsigned division (signed would give -1)
		--assert (#(u64! [0#FFFFFFFFFFFFFFFE 10]) / #(u64! [2 3])) == #(u64! [0#7FFFFFFFFFFFFFFF 3])
		--assert (#(f32! [1 3]) / #(f32! [4 2])) == #(f32! [0.25 1.5])

===end-group===


===start-group=== "VECTOR ´minimum/maximum"
	vi08: #(i8!  [1 -2 0])
	vi16: #(i16! [1 -2 0])
	vi32: #(i32! [1 -2 0])
	vi64: #(i64! [1 -2 0])
	vu08: #(u8!  [1 2 0])
	vu16: #(u16! [1 2 0])
	vu32: #(u32! [1 2 0])
	vu64: #(u64! [1 2 0])
	vf32: #(f32! [1 -2 0])
	vf64: #(f64! [1 -2 0])
	--test-- "Find minimum of the vector"
		--assert vi08/min == -2
		--assert vi16/min == -2
		--assert vi32/min == -2
		--assert vi64/min == -2
		--assert vu08/min ==  0
		--assert vu16/min ==  0
		--assert vu32/min ==  0
		--assert vu64/min ==  0
		--assert vf32/min == -2.0
		--assert vf64/min == -2.0
		;; it can be used also full word
		--assert vi08/minimum == -2
	--test-- "Find maximum of the vector"
		--assert vi08/max == 1
		--assert vi16/max == 1
		--assert vi32/max == 1
		--assert vi64/max == 1
		--assert vu08/max == 2
		--assert vu16/max == 2
		--assert vu32/max == 2
		--assert vu64/max == 2
		--assert vf32/max == 1.0
		--assert vf64/max == 1.0
		--assert vi08/maximum == 1

	--test-- "Find min/max using query v1"
		--assert [minimum: -2   maximum: 1]   == query vi08 [minimum maximum]
		--assert [minimum: -2   maximum: 1]   == query vi16 [minimum maximum]
		--assert [minimum: -2   maximum: 1]   == query vi32 [minimum maximum]
		--assert [minimum: -2   maximum: 1]   == query vi64 [minimum maximum]
		--assert [minimum:  0   maximum: 2]   == query vu08 [minimum maximum]
		--assert [minimum:  0   maximum: 2]   == query vu16 [minimum maximum]
		--assert [minimum:  0   maximum: 2]   == query vu32 [minimum maximum]
		--assert [minimum:  0   maximum: 2]   == query vu64 [minimum maximum]
		--assert [minimum: -2.0 maximum: 1.0] == query vf32 [minimum maximum]
		--assert [minimum: -2.0 maximum: 1.0] == query vf64 [minimum maximum]
	--test-- "Find min/max using query v2"
		--assert [-2   1]   == query vi08 [:minimum :maximum]
		--assert [-2   1]   == query vi16 [:minimum :maximum]
		--assert [-2   1]   == query vi32 [:minimum :maximum]
		--assert [-2   1]   == query vi64 [:minimum :maximum]
		--assert [ 0   2]   == query vu08 [:minimum :maximum]
		--assert [ 0   2]   == query vu16 [:minimum :maximum]
		--assert [ 0   2]   == query vu32 [:minimum :maximum]
		--assert [ 0   2]   == query vu64 [:minimum :maximum]
		--assert [-2.0 1.0] == query vf32 [:minimum :maximum]
		--assert [-2.0 1.0] == query vf64 [:minimum :maximum]

	vi08: #(i8!  [])
	vi16: #(i16! [])
	vi32: #(i32! [])
	vi64: #(i64! [])
	vu08: #(u8!  [])
	vu16: #(u16! [])
	vu32: #(u32! [])
	vu64: #(u64! [])
	vf32: #(f32! [])
	vf64: #(f64! [])
	--test-- "Find minimum of the empty vector"
		--assert none? vi08/min
		--assert none? vi16/min
		--assert none? vi32/min
		--assert none? vi64/min
		--assert none? vu08/min
		--assert none? vu16/min
		--assert none? vu32/min
		--assert none? vu64/min
		--assert none? vf32/min
		--assert none? vf64/min
	--test-- "Find maximum of the empty vector"
		--assert none? vi08/max
		--assert none? vi16/max
		--assert none? vi32/max
		--assert none? vi64/max
		--assert none? vu08/max
		--assert none? vu16/max
		--assert none? vu32/max
		--assert none? vu64/max
		--assert none? vf32/max
		--assert none? vf64/max

	--test-- "clamp vector"
		v: #(float32! [-1.5 0.5 300.0])
		--assert same? v clamp v 0 255                         ;; modified in place
		--assert v == #(float32! [0.0 0.5 255.0])
		v: #(int16! [-5 10 500])
		--assert (clamp v 0.5 255.5) == #(int16! [1 10 255])   ;; decimal bounds rounded inwards
		v: #(uint8! [0 100 200])
		--assert (clamp v -10 300) == #(uint8! [0 100 200])    ;; bounds wider than the type
		--assert (clamp v 300 400) == #(uint8! [255 255 255])  ;; bounds above the type
		v: #(float64! [1.0 2.0 3.0])
		clamp next v 0 1.5                                     ;; from the index
		--assert v == #(float64! [1.0 1.5 1.5])
		--assert error? try [clamp v 0 1.0.0]
	--test-- "clamp vector (all integer types)"
		v: #(int8! [-128 0 127])
		--assert (clamp v -200 200) == #(int8! [-128 0 127])        ;; bounds wider than the type
		--assert (clamp v -10 10) == #(int8! [-10 0 10])
		v: #(int8! [-128 0 127])
		--assert (clamp v -300 -200) == #(int8! [-128 -128 -128])   ;; bounds below the type

		v: #(int32! [-2147483647 0 2147483647])
		--assert (clamp v -3000000000 3000000000) == #(int32! [-2147483647 0 2147483647])
		--assert (clamp v -5 5) == #(int32! [-5 0 5])
		v: #(int32! [-10 0 10])
		--assert (clamp v -2.5 2.5) == #(int32! [-2 0 2])           ;; negative min rounds up

		v: #(int64! [-9223372036854775807 0 9223372036854775807])
		--assert (clamp v -100 100) == #(int64! [-100 0 100])

		v: #(uint16! [0 1000 65535])
		--assert (clamp v -1 70000) == #(uint16! [0 1000 65535])
		--assert (clamp v 100 200) == #(uint16! [100 200 200])
		--assert (clamp v -10 -5) == #(uint16! [0 0 0])             ;; bounds below the type
		v: #(uint16! [0 5 10])
		--assert (clamp v 0.1 9.9) == #(uint16! [1 5 9])            ;; decimal bounds rounded inwards

		v: #(uint32! [0 5 4294967295])
		--assert (clamp v -1 5000000000) == #(uint32! [0 5 4294967295])
		--assert (clamp v 1 4294967294) == #(uint32! [1 5 4294967294])

		v: #(uint64! [0 5 9223372036854775807])
		--assert (clamp v -1 9223372036854775807) == #(uint64! [0 5 9223372036854775807])
		--assert (clamp v 1 100) == #(uint64! [1 5 100])
	--test-- "clamp vector (decimal types)"
		v: #(float32! [-1000.5 0.25 1000.5])
		--assert (clamp v -2000 2000) == #(float32! [-1000.5 0.25 1000.5])  ;; wide bounds change nothing
		--assert (clamp v -0.5 0.5) == #(float32! [-0.5 0.25 0.5])          ;; decimal bounds used as they are
		v: #(float32! [1.0 2.0 3.0])
		clamp next v 1.5 2.5                                                ;; from the index
		--assert v == #(float32! [1.0 2.0 2.5])

		v: #(float64! [-1000.5 0.25 1000.5])
		--assert (clamp v -2000.0 2000.0) == #(float64! [-1000.5 0.25 1000.5])
		--assert (clamp v -0.75 0.125) == #(float64! [-0.75 0.125 0.125])
		v: #(float64! [-5.5 0.0 5.5])
		--assert (clamp v -2 2) == #(float64! [-2.0 0.0 2.0])               ;; integer bounds
		v: #(float64! [1e300 -1e300])
		--assert (clamp v -1e10 1e10) == #(float64! [1e10 -1e10])
===end-group===


===start-group=== "VECTOR statictics"
;@@ https://github.com/Oldes/Rebol-issues/issues/2648
	--test-- "Query modes"
		all-modes: query #(u8![]) none
		--assert all-modes
		== [element-type signed type size length shape shaped minimum maximum range sum mean median mode variance sample-variance population-deviation sample-deviation]
		all-get-modes: collect [foreach m all-modes [keep to get-word! m]]
		--assert all-get-modes
		== [:element-type :signed :type :size :length :shape :shaped :minimum :maximum :range :sum :mean :median :mode :variance :sample-variance :population-deviation :sample-deviation]
	
	--test-- "int8! vector statictics"
	v: #(int8! [-2 -1 1 2 4])
	--assert (query v all-modes) == [
		element-type: int8!
	    signed: #(true)
	    type: integer!
	    size: 8
	    length: 5
	    shape: 5x1
	    shaped: #(false)
	    minimum: -2
	    maximum: 4
	    range: 6
	    sum: 4
	    mean: 0.8
	    median: 1.0
	    mode: _
	    variance: 4.56
	    sample-variance: 5.7
	    population-deviation: 2.13541565040626
	    sample-deviation: 2.38746727726266
	]

	--assert (query v all-get-modes) 
	== [int8! #(true) integer! 8 5 5x1 #(false) -2 4 6 4 0.8 1.0 _ 4.56 5.7 2.13541565040626 2.38746727726266]

	--test-- "uint64! vector statictics"
	v: #(uint64! [4 9 11 12 17])
	--assert (query v all-modes) == [
		element-type: uint64!
	    signed: #(false)
	    type: integer!
	    size: 64
	    length: 5
	    shape: 5x1
	    shaped: #(false)
	    minimum: 4
	    maximum: 17
	    range: 13
	    sum: 53
	    mean: 10.6
	    median: 11.0
	    mode: _
	    variance: 17.84
	    sample-variance: 22.3
	    population-deviation: 4.22374241638857
	    sample-deviation: 4.72228758124704
	]

	--assert (query v all-get-modes) 
	== [uint64! #(false) integer! 64 5 5x1 #(false) 4 17 13 53 10.6 11.0 _ 17.84 22.3 4.22374241638857 4.72228758124704]

	--test-- "float64! vector statictics"
	v: #(float64! [1.62 1.72 1.64 1.7 1.78 1.64 1.65 1.64 1.66 1.74])
	--assert (query v all-modes) == [
		element-type: float64!
	    signed: #(true)
	    type: decimal!
	    size: 64
	    length: 10
	    shape: 10x1
	    shaped: #(false)
	    minimum: 1.62
	    maximum: 1.78
	    range: 0.16
	    sum: 16.79
	    mean: 1.679
	    median: 1.655
	    mode: [[1.64] 3]
	    variance: 0.002529
	    sample-variance: 0.00281
	    population-deviation: 0.0502891638427207
	    sample-deviation: 0.0530094331227943
	]

	--assert (query v all-get-modes)
	== [float64! #(true) decimal! 64 10 10x1 #(false) 1.62 1.78 0.16 16.79 1.679 1.655 [[1.64] 3] 0.002529 0.00281 0.0502891638427207 0.0530094331227943]

	--test-- "QUERY on empty vector"
	--assert (query #(u8! []) all-get-modes) == [uint8! #(false) integer! 8 0 0x1 #(false) _ _ _ _ _ _ _ _ _ _ _]

	--test-- "QUERY on single value vector"
	--assert (query #(u8! [1])  all-modes) == [
		element-type: uint8!
	    signed: #(false)
	    type: integer!
	    size: 8
	    length: 1
	    shape: 1x1
	    shaped: #(false)
	    minimum: 1
	    maximum: 1
	    range: 0
	    sum: 1
	    mean: 1.0
	    median: 1.0
	    mode: _
	    variance: 0.0
	    sample-variance: _
	    population-deviation: 0.0
	    sample-deviation: _
	]
	--assert (query #(u8! [1]) all-get-modes)
	== [uint8! #(false) integer! 8 1 1x1 #(false) 1 1 0 1 1.0 1.0 _ 0.0 _ 0.0 _]

	--test-- "median covers the same range as the other statistics"
		v: skip #(i8! [100 1 2 3]) 1     ;; visible = [1 2 3]
		--assert 2.0 = v/mean
		--assert 2.0 = v/median          ;; over the whole series it'd be 2.5
		--assert 1   = v/minimum
		--assert 3   = v/maximum

	--test-- "QUERY on vector not at head"
		v: next #(int8! [100 1 2 3])
		--assert (query v all-modes) == [
			element-type: int8!
		    signed: #(true)
		    type: integer!
		    size: 8
		    length: 3
		    shape: 3x1
		    shaped: #(false)
		    minimum: 1
		    maximum: 3
		    range: 2
		    sum: 6
		    mean: 2.0
		    median: 2.0
		    mode: _
		    variance: 0.666666666666667
		    sample-variance: 1.0
		    population-deviation: 0.816496580927726
		    sample-deviation: 1.0
		]
		v: tail v
		--assert (query v all-modes) == [
			element-type: int8!
		    signed: #(true)
		    type: integer!
		    size: 8
		    length: 0
		    shape: 0x1
		    shaped: #(false)
		    minimum: _
		    maximum: _
		    range: _
		    sum: _
		    mean: _
		    median: _
		    mode: _
		    variance: _
		    sample-variance: _
		    population-deviation: _
		    sample-deviation: _
		]

	--test-- "statistics of uint64 vectors above 2^^63"
		v: make vector! [uint64! [-1]]          ;; 18446744073709551615
		--assert 1.8446744073709552e19 = query v 'mean
		--assert 1.8446744073709552e19 = query v 'median

	--test-- "vector mode"
		v: #(uint8! [3 1 3 1 2])
		--assert [[1 3] 2] = v/mode
		--assert [[1.5] 3] = query #(float64! [1.5 2.0 1.5 1.5]) 'mode
		--assert none? query #(int16! [1 2 3]) 'mode
		--assert none? query #(int16! []) 'mode
		v: #(int32! [5 5 1 2 2 3])
		--assert [[2] 2] = query skip v 2 'mode
		--assert v = #(int32! [5 5 1 2 2 3])
		--assert [mode: [[2 5] 2] median: 2.5] = query v [mode median]

	--test-- "vector mode of structs"
		v: make vector! [#(struct! [x [int32!]]) [1 2 2 3]]
		r: v/mode
		--assert 2 = r/2
		--assert 1 = length? r/1
		--assert 2 = r/1/1/x
		r/1/1/x: 99              ;; the mode is a copy, not a view
		--assert 2 = v/2/x
		v: make vector! [#(struct! [x [int32!]]) [1 2 3]]
		--assert none? v/mode
		--assert none? query v 'mode
===end-group===


===start-group=== "VECTOR Compare"
	--test-- "compare vectors"
	;@@  https://github.com/Oldes/Rebol-issues/issues/458
	--assert equal? (make vector! 3)(make vector! 3)
	--assert not equal? #(u16! [1 2]) #(u16! [1 2 3])
	--assert #(u16! [1 2]) = #(u16! [1 2])
	--assert #(u16! [1 2]) < #(u16! [1 2 0])
	--assert #(u16! [1 2]) < #(u16! [1 2 1])
	--assert #(u16! [1 2]) < #(u16! [2 2])
	--assert #(u16! [2 2]) > #(u16! [1 2])

	--test-- "compare vectors - i64"
		vi1: #(int64! [-1 2]) vi2: #(int64! [1 2])
		--assert vi1 < vi2
		--assert not (vi1 > vi2)
		--assert vi1 = vi1
		--assert #(i64! [9223372036854775807]) > #(i64! [9223372036854775806]) 

	--test-- "compare vectors - u64"
		vi1: #(uint64! [1 2]) vi2: #(uint64! [1 3])
		--assert vi1 < vi2
		--assert not (vi1 > vi2)
		--assert #(u64! [0#FFFFFFFFFFFFFFFF]) > #(u64! [0#FEFFFFFFFFFFFFFF])

	--test-- "compare vectors - f32"
		vf1: #(f32! [-1 2]) vf2: #(f32! [1 2])
		--assert vf1 < vf2
		--assert not (vf1 > vf2)
		--assert vf1 = vf1

	--test-- "compare vectors - f64 - negative zero"
		vz1: #(float64! [-0.0])
		vz2: #(float64! [ 0.0])
		--assert vz1 = vz2
		--assert not vz1 < vz2
		--assert not vz1 > vz2

	--test-- "compare vectors - cross-signedness at 64-bit width"
		vs: #(i64! [-1])
		vu: #(u64! [0#FFFFFFFFFFFFFFFF])  ;; UINT64_MAX — same bit pattern as -1 in two's complement
		--assert not vs = vu   ;; must NOT silently treat as equal
		--assert     vs < vu   ;; -1 is numerically far less than UINT64_MAX

		--assert #(u64! [1 2])  = #(u32! [1 2])
		--assert #(i64! [1 2])  = #(i32! [1 2])
		--assert #(i64! [1 2]) != #(i32! [1 3])
		--assert #(i64! [-1])   = #(i32! [-1])
		--assert #(i64! [-1])   < #(i32! [0])
		--assert #(i64! [-1])  != #(u32! [-1])

	--test-- "cross-category loose equality now works, no trap"
		--assert #(i32! [1 2]) = #(f32! [1.0 2.0])
		--assert #(f64! [1.0 2.0]) = #(i64! [1 2])
		--assert #(u16! [1 2]) = #(f64! [1.0 2.0])

	--test-- "...but strict equality still separates them"
		--assert      #(i32! [1 2]) !== #(f32! [1.0 2.0])
		--assert not (#(i32! [1 2])  == #(f32! [1.0 2.0]))

	--test-- "ordering across categories"
		--assert #(i32! [1]) < #(f32! [1.5])
		--assert #(f32! [0.5]) < #(i32! [1])
		--assert #(i32! [2]) > #(f64! [1.999])

	--test-- "PRECISION: must not collapse via double-widening"
		--assert not (#(i64! [9007199254740993]) = #(f64! [9007199254740992.0]))
		--assert #(i64! [9007199254740993]) > #(f64! [9007199254740992.0])

	--test-- "out-of-range floats resolve by magnitude, not by overflowing the cast"
		--assert #(i64! [ 9223372036854775807]) < #(f64! [ 1e30])
		--assert #(i64! [-9223372036854775808]) > #(f64! [-1e30])

	--test-- "-0.0 against integer zero"
		--assert #(i32! [0]) = #(f64! [-0.0])


===end-group===


===start-group=== "VECTOR copy"

--test-- "COPY"
	;@@ https://github.com/Oldes/Rebol-issues/issues/463
	;@@ https://github.com/Oldes/Rebol-issues/issues/2400
	v1: #(u16! [1 2])
	v2: v1
	v3: copy v2
	--assert     same? v1 v2
	--assert not same? v1 v3
	v2/1: 3
	--assert v1/1 = 3
	--assert v3/1 = 1
	

--test-- "COPY/PART"
	;@@ https://github.com/Oldes/Rebol-issues/issues/2399
	v: #(u16! [1 2 3 4])
	--assert           2 = length? copy/part v 2
	--assert #{01000200} = to-binary copy/part v 2
	--assert #{03000400} = to-binary copy/part skip v 2 2

===end-group===


===start-group=== "TAKE"
	;@@ https://github.com/Oldes/Rebol-issues/issues/2714
	--test-- "take of vector!"
		v: #(i32! [10 20 30 40 50])
		--assert (take v) == 10
		--assert (take/last v) == 50
		--assert (take/part v 2) == #(i32! [20 30])
		--assert (take/part/last v 1) == #(i32! [40])
		--assert empty? v
		--assert none? take v
		--assert none? take/last v

	--test-- "take/part with count exceeding remaining length should clamp, not error"
		v: #(i32! [1 2 3])
		--assert (take/part v 100) == #(i32! [1 2 3])

	--test-- "take of vector! not at head"
		v: #(i32! [10 20 30 40 50])
		v2: skip v 2                    ; v2 view starts at "30" (index 2)
		--assert (take v2) == 30        ; default take is relative to current position, not absolute head
		--assert v2 == #(i32! [40 50])
		--assert  v == #(i32! [10 20 40 50]) ; same underlying series -- shrinks for both refs

	--test-- "take/last of vector! not at head"
		v: #(i32! [10 20 30 40 50])
		v2: skip v 3                    ; view = [40 50]
		--assert (take/last v2) == 50
		--assert v2 == #(i32! [40])
		--assert v == #(i32! [10 20 30 40])

	--test-- "take/part of vector! not at head - v1"
		v: skip #(i32! [10 20 30 40 50]) 2
		--assert (take/part v 2) == #(i32! [30 40])
		--assert v == #(i32! [50])
		--assert (head v) == #(i32! [10 20 50])

	--test-- "take/part of vector! not at head - v2"
		v: #(i32! [10 20 30 40 50])
		v2: skip v 1                    ; view = [20 30 40 50]
		--assert (take/part v2 2) == #(i32! [20 30])
		--assert v2 == #(i32! [40 50])
		--assert v == #(i32! [10 40 50])

	--test-- "take/part with negative length"
		;; negative /part takes backwards from the current position
		v: #(u8! [1 2 3 4 5 6])
		--assert (take/part tail v -2) == #(u8! [5 6])
		--assert v == #(u8! [1 2 3 4])

		v: #(u8! [1 2 3 4 5 6])
		--assert (take/part skip v 3 -2) == #(u8! [2 3])
		--assert v == #(u8! [1 4 5 6])

		;; clamped at the head, like blocks
		v: #(u8! [1 2 3])
		--assert (take/part skip v 1 -5) == #(u8! [1])
		--assert v == #(u8! [2 3])

		;; zero and head-position cases
		v: #(u8! [1 2 3])
		--assert (take/part v -2) == #(u8! [])
		--assert v == #(u8! [1 2 3])

	--test-- "take/part/last of vector! not at head"
		v: skip #(i32! [10 20 30 40 50]) 2
		--assert (take/part/last v 4) == #(i32! [30 40 50])
		--assert empty? v
		--assert (head v) == #(i32! [10 20])

	--test-- "take/part/last with negative length"
		;; matches block behaviour -- /last already counts back from the tail
		v: #(u8! [1 2 3 4 5 6])
		--assert (take/part/last v -2) == #(u8! [])
		--assert v == #(u8! [1 2 3 4 5 6])
		--assert (take/part/last [1 2 3 4 5 6] -2) == []

	--test-- "take/part/last must not reach before the current index"
		v: #(i32! [10 20 30 40 50])
		v2: skip v 3                    ; view = [40 50], only 2 elements visible
		--assert (take/part/last v2 5) == #(i32! [40 50])   ; clamp to what's visible, not the full tail
		--assert empty? v2
		--assert v == #(i32! [10 20 30])   ; the hidden prefix [10 20 30] must survive untouched

	--test-- "take/last exactly at the visible boundary"
		v: #(i32! [10 20 30 40 50])
		v2: skip v 2                    ; view = [30 40 50], visible = 3
		--assert (take/part/last v2 3) == #(i32! [30 40 50])   ; exactly all visible elements
		--assert empty? v2
		--assert v == #(i32! [10 20])

===end-group===


===start-group=== "PICK"
	--test-- "PICK of vector!"
	;@@  https://github.com/Oldes/Rebol-issues/issues/748
	v: #(u32! [1 2 3])
	--assert all [
		1   = pick v 1
		2   = pick v 2
		none? pick v -1
		none? pick v 0
		none? pick v 10
	]
===end-group===


===start-group=== "POKE"
	--test-- "POKE into vector!"
	v: #(u32! [1 2 3])
	--assert all [
		10 = poke v 1 10
		10 = pick v 1
	]
	;@@  https://github.com/Oldes/Rebol-issues/issues/2427
	--assert all [
		error? err: try [poke v 10 1]
		err/id = 'out-of-range
	]
	--assert all [
		error? err: try [poke v 0 1]
		err/id = 'out-of-range
	]

	--test-- "POKE into decimal vector"
	;@@ https://github.com/metaeducation/rebol-issues/issues/2508
	--assert all [
		vector? a: make vector! [decimal! 32 3]
		1.0 = poke a 1 1.0
		1.0 = a/1
		1.0 = pick a 1
	]
===end-group===


===start-group=== "FIND-MAX / FIND-MIN"
	;@@ https://github.com/Oldes/Rebol-issues/issues/460
	v: #(i32! [1 2 3 -1])
	--test-- "FIND-MAX vector!" --assert  3 = first find-max v
	--test-- "FIND-MIN vector!" --assert -1 = first find-min v
===end-group===


===start-group=== "SORT"
	;@@ https://github.com/Oldes/Rebol-issues/issues/1101
	--test-- "SORT vector!"
		--assert  #(i8!  [1 2 3 4]) == sort #(i8!  [2 4 1 3])
		--assert  #(i16! [1 2 3 4]) == sort #(i16! [2 4 1 3])
		--assert  #(i32! [1 2 3 4]) == sort #(i32! [2 4 1 3])
		--assert  #(i64! [1 2 3 4]) == sort #(i64! [2 4 1 3])
		--assert  #(f32! [1 2 3 4]) == sort #(f32! [2 4 1 3])
		--assert  #(f64! [1 2 3 4]) == sort #(f64! [2 4 1 3])
		v: #(uint32! [4294967295 0 2147483648 1])
		--assert (sort v) == #(uint32! [0 1 2147483648 4294967295])
		v: #(uint64! [9223372036854775807 0 4294967296 1])
		--assert (sort v) == #(uint64! [0 1 4294967296 9223372036854775807])
	--test-- "SORT/reverse vector!"
		--assert  #(i8!  [4 3 2 1]) == sort/reverse #(i8!  [2 4 1 3])
		--assert  #(i16! [4 3 2 1]) == sort/reverse #(i16! [2 4 1 3])
		--assert  #(i32! [4 3 2 1]) == sort/reverse #(i32! [2 4 1 3])
		--assert  #(i64! [4 3 2 1]) == sort/reverse #(i64! [2 4 1 3])
		--assert  #(f32! [4 3 2 1]) == sort/reverse #(f32! [2 4 1 3])
		--assert  #(f64! [4 3 2 1]) == sort/reverse #(f64! [2 4 1 3])
		v: #(uint16! [65535 0 32768 1])
		--assert (sort/reverse v) == #(uint16! [65535 32768 1 0])
		v: #(uint32! [4294967295 0 2147483648 1])
		--assert (sort/reverse v) == #(uint32! [4294967295 2147483648 1 0])
		v: #(uint64! [9223372036854775807 0 4294967296 1])
		--assert (sort/reverse v) == #(uint64! [9223372036854775807 4294967296 1 0])
	--test-- "SORT/part vector!"
		--assert  #(i8!  [1 2 4 3]) == sort/part #(i8!  [2 4 1 3]) 3
		--assert  #(i16! [1 2 4 3]) == sort/part #(i16! [2 4 1 3]) 3
		--assert  #(i32! [1 2 4 3]) == sort/part #(i32! [2 4 1 3]) 3
		--assert  #(i64! [1 2 4 3]) == sort/part #(i64! [2 4 1 3]) 3
		--assert  #(f32! [1 2 4 3]) == sort/part #(f32! [2 4 1 3]) 3
		--assert  #(f64! [1 2 4 3]) == sort/part #(f64! [2 4 1 3]) 3
	--test-- "SORT/part/reverse vector!"
		--assert  #(i8!  [4 2 1 3]) == sort/part/reverse #(i8!  [2 4 1 3]) 3
		--assert  #(i16! [4 2 1 3]) == sort/part/reverse #(i16! [2 4 1 3]) 3
		--assert  #(i32! [4 2 1 3]) == sort/part/reverse #(i32! [2 4 1 3]) 3
		--assert  #(i64! [4 2 1 3]) == sort/part/reverse #(i64! [2 4 1 3]) 3
		--assert  #(f32! [4 2 1 3]) == sort/part/reverse #(f32! [2 4 1 3]) 3
		--assert  #(f64! [4 2 1 3]) == sort/part/reverse #(f64! [2 4 1 3]) 3
	--test-- "SORT next vector!"
		--assert  #(i8!  [2 1 3 4]) == head sort next #(i8!  [2 4 1 3])
		--assert  #(i16! [2 1 3 4]) == head sort next #(i16! [2 4 1 3])
		--assert  #(i32! [2 1 3 4]) == head sort next #(i32! [2 4 1 3])
		--assert  #(i64! [2 1 3 4]) == head sort next #(i64! [2 4 1 3])
		--assert  #(f32! [2 1 3 4]) == head sort next #(f32! [2 4 1 3])
		--assert  #(f64! [2 1 3 4]) == head sort next #(f64! [2 4 1 3])
	--test-- "SORT/reverse next vector!"
		--assert  #(i8!  [2 4 3 1]) == head sort/reverse next #(i8!  [2 4 1 3])
		--assert  #(i16! [2 4 3 1]) == head sort/reverse next #(i16! [2 4 1 3])
		--assert  #(i32! [2 4 3 1]) == head sort/reverse next #(i32! [2 4 1 3])
		--assert  #(i64! [2 4 3 1]) == head sort/reverse next #(i64! [2 4 1 3])
		--assert  #(f32! [2 4 3 1]) == head sort/reverse next #(f32! [2 4 1 3])
		--assert  #(f64! [2 4 3 1]) == head sort/reverse next #(f64! [2 4 1 3])
	--test-- "SORT/part next vector!"
		--assert  #(i8!  [2 1 4 3]) == head sort/part next #(i8!  [2 4 1 3]) 2
		--assert  #(i16! [2 1 4 3]) == head sort/part next #(i16! [2 4 1 3]) 2
		--assert  #(i32! [2 1 4 3]) == head sort/part next #(i32! [2 4 1 3]) 2
		--assert  #(i64! [2 1 4 3]) == head sort/part next #(i64! [2 4 1 3]) 2
		--assert  #(f32! [2 1 4 3]) == head sort/part next #(f32! [2 4 1 3]) 2
		--assert  #(f64! [2 1 4 3]) == head sort/part next #(f64! [2 4 1 3]) 2
	--test-- "SORT/part/reverse next vector!"
		--assert  #(i8!  [2 4 1 3]) == head sort/part/reverse next #(i8!  [2 4 1 3]) 2
		--assert  #(i16! [2 4 1 3]) == head sort/part/reverse next #(i16! [2 4 1 3]) 2
		--assert  #(i32! [2 4 1 3]) == head sort/part/reverse next #(i32! [2 4 1 3]) 2
		--assert  #(i64! [2 4 1 3]) == head sort/part/reverse next #(i64! [2 4 1 3]) 2
		--assert  #(f32! [2 4 1 3]) == head sort/part/reverse next #(f32! [2 4 1 3]) 2
		--assert  #(f64! [2 4 1 3]) == head sort/part/reverse next #(f64! [2 4 1 3]) 2

	--test-- "SORT/compare with a field offset"
		;; sort records of 2 by their second field
		--assert (sort/skip/compare #(i32! [1 30  2 10  3 20]) 2 2)
		      == #(i32! [2 10  3 20  1 30])
		;; offset 1 is the default ordering
		--assert (sort/skip/compare #(i32! [3 30  1 10  2 20]) 2 1)
		      == #(i32! [1 10  2 20  3 30])
		--assert (sort/skip/compare/reverse #(i32! [1 30  2 10  3 20]) 2 2)
		      == #(i32! [1 30  3 20  2 10])

	--test-- "SORT/compare with a block of offsets"
		;; primary field 2, tie-broken by field 1
		--assert (sort/skip/compare #(i32! [2 10  1 10  3 5]) 2 [2 1])
		      == #(i32! [3 5  1 10  2 10])

	--test-- "SORT/compare validation matches blocks"
		--assert all [error? e: try [sort/compare #(i32! [1 2 3 4]) 1]        e/id = 'invalid-arg]
		--assert all [error? e: try [sort/skip/compare #(i32! [1 2 3 4]) 2 0] e/id = 'invalid-arg]
		--assert all [error? e: try [sort/skip/compare #(i32! [1 2 3 4]) 2 3] e/id = 'invalid-arg]
		--assert all [error? e: try [sort/skip/compare/all #(i32! [1 2 3 4]) 2 1] e/id = 'bad-refines]
		--assert all [error? e: try [sort/skip/compare #(i32! [1 2 3 4]) 2 [1 9]] e/id = 'invalid-arg]

	--test-- "SORT/compare with a function is still unsupported"
		--assert all [
			error? e: try [sort/compare #(i8! [2 4 1 3]) func [a b][a < b]]
			e/id = 'feature-na
		]

	--test-- "SORT/skip vector!"
		--assert (sort/skip #(i32! [3 30 1 10 2 20]) 2) == #(i32! [1 10 2 20 3 30])
		--assert (sort/skip #(u8!  [3 30 1 10 2 20]) 2) == #(u8!  [1 10 2 20 3 30])
		--assert (sort/skip #(f64! [3 30 1 10 2 20]) 2) == #(f64! [1 10 2 20 3 30])
		;; skip 1 is plain sort
		--assert (sort/skip #(i32! [2 4 1 3]) 1) == #(i32! [1 2 3 4])

	--test-- "SORT/skip/reverse vector!"
		--assert (sort/skip/reverse #(i32! [3 30 1 10 2 20]) 2) == #(i32! [3 30 2 20 1 10])

	--test-- "SORT/skip sorts whole rows of a shaped vector"
		m: make vector! [u8! 3x2 [4 5 6 1 2 3]]
		sort/skip m 3
		--assert m == #(u8! 3x2 [1 2 3 4 5 6])
		--assert m/shape = 3x2

		m: make vector! [u8! 3x3 [7 8 9 1 2 3 4 5 6]]
		sort/skip m to integer! first m/shape
		--assert m == #(u8! 3x3 [1 2 3 4 5 6 7 8 9])

	--test-- "SORT/skip on a vector not at head"
		v: #(i32! [99 3 30 1 10])
		sort/skip next v 2
		--assert v == #(i32! [99 1 10 3 30])

	--test-- "SORT/skip compares only the leading field"
		--assert (sort/skip #(i32! [3 3 30  1 1 20  1 2 10]) 3)
		      == #(i32! [1 2 10  1 1 20  3 3 30])

	--test-- "SORT/skip/all compares whole records"
		--assert (sort/skip/all #(i32! [3 3 30  1 1 20  1 2 10]) 3)
		      == #(i32! [1 1 20  1 2 10  3 3 30])
		;; ties on the first two fields fall through to the third
		--assert (sort/skip/all #(i32! [1 1 30  1 1 10  1 1 20]) 3)
		      == #(i32! [1 1 10  1 1 20  1 1 30])

	--test-- "SORT/skip/all/reverse is the exact reverse ordering"
		--assert (sort/skip/all/reverse #(i32! [1 1 20  3 3 30  1 2 10]) 3)
		      == #(i32! [3 3 30  1 2 10  1 1 20])

	--test-- "SORT/all without /skip is a no-op"
		--assert (sort/all #(i32! [2 4 1 3])) == #(i32! [1 2 3 4])

	--test-- "SORT/skip argument validation"
		--assert all [error? e: try [sort/skip #(i8! [1 2 3 4]) 0]   e/id = 'out-of-range]
		--assert all [error? e: try [sort/skip #(i8! [1 2 3 4]) -2]  e/id = 'out-of-range]
		--assert all [error? e: try [sort/skip #(i8! [1 2]) 5]       e/id = 'out-of-range]
		;; length must be a whole number of records -- matches block behaviour
		--assert all [error? e: try [sort/skip #(i8! [1 2 3 4 5]) 2] e/id = 'out-of-range]
		--assert           error? try [sort/skip [1 2 3 4 5] 2]
		;; ...but a 1-element series short-circuits before validation
		--assert (sort/skip #(i8! [1]) 5) == #(i8! [1])
		--assert (sort/skip [1] 5) == [1]

===end-group===


===start-group=== "sort/case with vectors"

	--test-- "element type as primary /case key, deterministic across permutations"
		--assert (sort/case [#(f32! [1.0]) #(i32! [1])]) == [#(i32! [1]) #(f32! [1.0])]
		--assert (sort/case [#(i32! [1]) #(f32! [1.0])]) == [#(i32! [1]) #(f32! [1.0])]

	--test-- "VECT_TYPE enum order: signed ints, then unsigned, then floats"
		--assert (sort/case [#(f64! [0]) #(u8! [0]) #(i64! [0]) #(i8! [0]) #(f32! [0]) #(u64! [0])])
		                 == [#(i8! [0]) #(i64! [0]) #(u8! [0]) #(u64! [0]) #(f32! [0]) #(f64! [0])]

	--test-- "type outranks value under /case"
		--assert (sort/case [#(i32! [99]) #(f32! [-99.0])]) == [#(i32! [99]) #(f32! [-99.0])]

	--test-- "plain sort ignores element type, orders purely by value"
		--assert (sort [#(i32! [99]) #(f32! [-99.0])]) == [#(f32! [-99.0]) #(i32! [99])]
		--assert (sort [#(f32! [1.0]) #(i32! [0]) #(i64! [2])])
		            == [#(i32! [0]) #(f32! [1.0]) #(i64! [2])]

	--test-- "same element type: /case and plain sort agree"
		--assert (sort/case [#(i32! [3]) #(i32! [1]) #(i32! [2])]) == [#(i32! [1]) #(i32! [2]) #(i32! [3])]
		--assert (sort      [#(i32! [3]) #(i32! [1]) #(i32! [2])]) == [#(i32! [1]) #(i32! [2]) #(i32! [3])]

	--test-- "type vs shape precedence under /case"
		--assert (sort/case [#(f32! 6x1 [0 0 0 0 0 0]) #(i32! 3x2 [0 0 0 0 0 0])])
		                 == [#(i32! 3x2 [0 0 0 0 0 0]) #(f32! 6x1 [0 0 0 0 0 0])]

	--test-- "element type outranks shape under /case"
		;; i32! has rows=3, f32! has rows=1 -- type wins, so i32! sorts first
		--assert (sort/case [#(f32! 6x1 [0 0 0 0 0 0]) #(i32! 2x3 [0 0 0 0 0 0])])
		                 == [#(i32! 2x3 [0 0 0 0 0 0]) #(f32! 6x1 [0 0 0 0 0 0])]

	--test-- "shape still decides within a same-element-type group"
		--assert (sort/case [#(i32! 2x3 [0 0 0 0 0 0]) #(i32! 6x1 [0 0 0 0 0 0])])
		                 == [#(i32! 6x1 [0 0 0 0 0 0]) #(i32! 2x3 [0 0 0 0 0 0])]

	--test-- "plain sort ignores element type, shape still primary"
		--assert (sort [#(f32! 6x1 [0 0 0 0 0 0]) #(i32! 2x3 [0 0 0 0 0 0])])
		            == [#(f32! 6x1 [0 0 0 0 0 0]) #(i32! 2x3 [0 0 0 0 0 0])]

===end-group===


===start-group=== "Vector modification actions"
	;@@ https://github.com/Oldes/Rebol-issues/issues/1326
	;@@ https://github.com/Oldes/Rebol-issues/issues/2527
	--test-- "APPEND vector number"
		--assert (append #(i8! [1 2]) 3) == #(i8! [1 2 3])
		--assert (append next #(i16! [1 2]) 3) == #(i16! [1 2 3])
		--assert (append #(i32! [1 2]) 3.5) == #(i32! [1 2 3])
		--assert (append/part #(i64! [1 2]) 3 2) == #(i64! [1 2 3])
		--assert (append/dup #(f32! [1 2]) 3 2) == #(f32! [1 2 3 3])
	
	--test-- "APPEND vector block"
		--assert (append #(i8! [1 2]) [3 4]) == #(i8! [1 2 3 4])
		--assert (append #(i16! [1 2]) [3.5 4.1]) == #(i16! [1 2 3 4])
		--assert (append next #(i32! [1 2]) [3 4]) == #(i32! [1 2 3 4])
		--assert (append/part #(i64! [1 2]) [3 4] 1) == #(i64! [1 2 3])
		--assert (append/part #(f32! [1 2]) [3 4] 3) == #(f32! [1 2 3 4])
		--assert (append/dup  #(f64! [1 2]) [3 4] 2) == #(f64! [1 2 3 4 3 4])

	--test-- "APPEND vector vector"
		--assert (append #(i8! [1 2]) #(i8! [3 4])) == #(i8! [1 2 3 4])
		--assert (append #(i16! [1 2]) #(f32! [3.5 4.1])) == #(i16! [1 2 3 4])
		--assert (append next #(i32! [1 2]) #(i8! [3 4])) == #(i32! [1 2 3 4])
		--assert (append/part #(i64! [1 2]) #(i8! [3 4]) 1) == #(i64! [1 2 3])
		--assert (append/part #(f32! [1 2]) #(i8! [3 4]) 3) == #(f32! [1 2 3 4])
		--assert (append/dup  #(f64! [1 2]) #(i8! [3 4]) 2) == #(f64! [1 2 3 4 3 4])

	--test-- "APPEND vector binary"
		--assert (append #(i8! [1 2]) #{0304}) == #(i8! [1 2 3 4])
		--assert (append #(i16! [1 2]) #{03000400})   == #(i16! [1 2 3 4])
		--assert (append next #(i8! [1 2]) #{0304})   == #(i8! [1 2 3 4])
		--assert (append/part #(i8! [1 2]) #{0304} 1) == #(i8! [1 2 3])
		--assert (append/part #(i8! [1 2]) #{0304} 3) == #(i8! [1 2 3 4])
		--assert (append/dup  #(i8! [1 2]) #{0304} 2) == #(i8! [1 2 3 4 3 4])
	--test-- "APPEND vector binary (invalid)"
		--assert all [
			error? e: try [append #(i16! [1 2]) #{03}]
			e/id = 'invalid-data
			e/arg1 = #{03}
		]
		--assert all [
			error? e: try [append/part #(i16! [1 2]) #{0304} 1]
			e/id = 'invalid-data
			e/arg1 = #{0304}
		]

	--test-- "INSERT/APPEND from a same-type vector not at head"
		--assert (append #(i32! [1 2]) next #(i32! [3 4])) == #(i32! [1 2 4])
		--assert (append #(i64! [1 2]) skip #(i64! [3 4 5]) 2) == #(i64! [1 2 5])
		--assert all [
			(insert v: #(i32! [1 2]) next #(i32! [3 4])) == #(i32! [1 2])
			v == #(i32! [4 1 2])
		]
		;; width 1 was already correct -- regression guard
		--assert (append #(i8! [1 2]) next #(i8! [3 4])) == #(i8! [1 2 4])

	--test-- "INSERT vector number"
		--assert all [
			(insert v: #(i8! [1 2]) 3) == #(i8! [1 2])
			v == #(i8! [3 1 2])
		]
		--assert all [
			(insert next v: #(i8! [1 2]) 3) == #(i8! [2])
			v == #(i8! [1 3 2])
		]
		--assert all [
			(insert v: #(i8! [1 2]) 3.5) == #(i8! [1 2])
			v == #(i8! [3 1 2])
		]
		--assert all [
			(insert/part v: #(i8! [1 2]) 3 2) == #(i8! [1 2])
			v == #(i8! [3 1 2])
		]
		--assert all [
			(insert/dup v: #(i8! [1 2]) 3 2) == #(i8! [1 2])
			v == #(i8! [3 3 1 2])
		]

	--test-- "INSERT vector block"
		--assert all [
			(insert v: #(i8! [1 2]) [3 4]) == #(i8! [1 2])
			v == #(i8! [3 4 1 2])
		]
		--assert all [
			(insert v: #(i8! [1 2]) [3.5 4.1]) == #(i8! [1 2])
			v == #(i8! [3 4 1 2])
		]
		--assert all [
			(insert next v: #(i8! [1 2]) [3 4]) == #(i8! [2])
			v == #(i8! [1 3 4 2])
		]
		--assert all [
			(insert/part v: #(i8! [1 2]) [3 4] 1) == #(i8! [1 2])
			v == #(i8! [3 1 2])
		]
		--assert all [
			(insert/part v: #(i8! [1 2]) [3 4] 3) == #(i8! [1 2])
			v == #(i8! [3 4 1 2])
		]
		--assert all [
			(insert/dup v: #(i8! [1 2]) [3 4] 2) == #(i8! [1 2])
			v == #(i8! [3 4 3 4 1 2])
		]

	--test-- "INSERT vector vector"
		--assert all [
			(insert v: #(i8! [1 2]) #(i8! [3 4])) == #(i8! [1 2])
			v == #(i8! [3 4 1 2])
		]
		--assert all [
			(insert v: #(i16! [1 2]) #(f32! [3.5 4.1])) == #(i16! [1 2])
			v == #(i16! [3 4 1 2])
		]
		--assert all [
			(insert next v: #(i32! [1 2]) #(i8! [3 4])) == #(i32! [2])
			v == #(i32! [1 3 4 2])
		]
		--assert all [
			(insert/part v: #(i64! [1 2]) #(i8! [3 4]) 1) == #(i64! [1 2])
			v == #(i64! [3 1 2])
		]
		--assert all [
			(insert/part v: #(f32! [1 2]) #(i8! [3 4]) 3) == #(f32! [1 2])
			v == #(f32! [3 4 1 2])
		]
		--assert all [
			(insert/dup v: #(f64! [1 2]) #(i8! [3 4]) 2) == #(f64! [1 2])
			v == #(f64! [3 4 3 4 1 2])
		]

	--test-- "CHANGE vector number"
		--assert all [
			(change v: #(i8! [1 2]) 3) == #(i8! [2])
			v == #(i8! [3 2])
		]
		--assert all [
			(change next v: #(i8! [1 2 3]) 4) == #(i8! [3])
			v == #(i8! [1 4 3])
		]
		--assert all [
			(change/part v: #(i8! [1 2]) 3 1) == #(i8! [2])
			v == #(i8! [3 2])
		]
		--assert all [
			(change/part v: #(i8! [1 2]) 3 3) == #(i8! [])
			v == #(i8! [3])
		]
		--assert all [
			(change/dup v: #(i8! [1 2]) 3 2) == #(i8! [])
			v == #(i8! [3 3])
		]

	--test-- "CHANGE vector block"
		--assert all [
			(change v: #(i8! [1 2]) [3 4]) == #(i8! [])
			v == #(i8! [3 4])
		]
		--assert all [
			(change v: #(i8! [1 2]) [3.5 4.1]) == #(i8! [])
			v == #(i8! [3 4])
		]
		--assert all [
			(change v: #(i8! [1 2 3]) [3 4]) == #(i8! [3])
			v == #(i8! [3 4 3])
		]
		--assert all [
			(change next v: #(i8! [1 2 3]) [3 4]) == #(i8! [])
			v == #(i8! [1 3 4])
		]
		--assert all [
			(change/part v: #(i8! [1 2]) [3 4] 1) == #(i8! [2])
			v == #(i8! [3 4 2])
		]
		--assert all [
			(change/part v: #(i8! [1 2]) [3 4] 3) == #(i8! [])
			v == #(i8! [3 4])
		]
		--assert all [
			(change/dup v: #(i8! [1 2]) [3 4] 2) == #(i8! [])
			v == #(i8! [3 4 3 4])
		]
		--assert all [
			(change/dup v: #(i8! [1 2 3 4 5]) [6 7] 2) == #(i8! [5])
			v == #(i8! [6 7 6 7 5])
		]

	--test-- "CHANGE vector vector"
		--assert all [
			(change v: #(i8! [1 2]) #(i8! [3 4])) == #(i8! [])
			v == #(i8! [3 4])
		]
		--assert all [
			(change v: #(i16! [1 2]) #(f32! [3.5 4.1])) == #(i16! [])
			v == #(i16! [3 4])
		]
		--assert all [
			(change v: #(i32! [1 2 3]) #(i8! [3 4])) == #(i32! [3])
			v == #(i32! [3 4 3])
		]
		--assert all [
			(change next v: #(i64! [1 2 3]) #(i8! [3 4])) == #(i64! [])
			v == #(i64! [1 3 4])
		]
		--assert all [
			(change/part v: #(f32! [1 2]) #(i8! [3 4]) 1) == #(f32! [2])
			v == #(f32! [3 4 2])
		]
		--assert all [
			(change/part v: #(f64! [1 2]) #(i8! [3 4]) 3) == #(f64! [])
			v == #(f64! [3 4])
		]
		--assert all [
			(change/dup v: #(i8! [1 2]) #(u16! [3 4]) 2) == #(i8! [])
			v == #(i8! [3 4 3 4])
		]
		--assert all [
			(change/dup v: #(i16! [1 2 3 4 5]) #(u32! [6 7]) 2) == #(i16! [5])
			v == #(i16! [6 7 6 7 5])
		]

	--test-- "CLEAR vector"
		--assert all [
			v: #(i8! [1 2])
			(clear v) == #(i8! [])
			empty? v
		]
		--assert all [
			v: #(u32! [4294967295 1])
			(clear next v) == #(u32! [])
			v == #(u32! [4294967295])
		]
===end-group===

===start-group=== "MATRIX (shaped vectors)"
	--test-- "Compact construction: shape without full data zero-fills"
		--assert (transcode/one {#(u8! 2x2))}      ) == #(uint8! 2x2 [0 0 0 0])
		--assert (transcode/one {#(u8! 2x2 []))}   ) == #(uint8! 2x2 [0 0 0 0])
		--assert (transcode/one {#(u8! 2x2 [1 2]))}) == #(uint8! 2x2 [1 2 0 0])
		;; matches the make spelling
		--assert #(u8! 2x2) == make vector! [u8! 2x2]
		;; rows 1 -- no annotation, but still allocated
		--assert (mold #(i32! 3x1)) == "#(int32! [0 0 0])"
		;; the plain-size form stays rejected (integer slot is the index)
		--assert error? transcode/one/error {#(u8! 2)}
	--test-- "Make shaped vector"
		--assert all [
			vector? try [m: make vector! [u8! 3x2 [1 2 3 4 5 6]]]
			m/shape = 3x2
			m/3 == 3
			m/(3x1) == 3
			(pick m 2x2) == 5
			m/(3x1): 33
			poke m 2x2 55
			m/(3x1) == 33
			(pick m 2x2) == 55
		]
		--assert all [
			vector? try [m: make vector! [u8! 2x3 [1 2 3 4 5 6]]]   ; 2 cols, 3 rows (X=cols, Y=rows)
			(pick m 1x1) == 1    
			(pick m 2x1) == 2    ;; second column, first row
			(pick m 1x2) == 3    ;; first column, second row
			(pick m 2x3) == 6    ;; last col, last row
			(pick m 3x1) == none ;; col 3 doesn't exist (only 2 cols)
			(pick m 1x4) == none ;; row 4 doesn't exist (only 3 rows)
		]
		;; degenerate case for a plain vector
		--assert all [
			v: #(f64! [10 20 30])
			(pick v 3x1) == 30.0 ;; matches pick v 3
			(pick v 1x2) == none ;; only 1 row exists
		]

	--test-- "pair indexing follows the view"
		m: make vector! [u8! 3x2 [1 2 3 4 5 6]]
		v: next m
		--assert v/shape = 5x1
		--assert not v/shaped
		--assert (pick v 1x1) = 2        ;; first visible element
		--assert none? pick v 1x2        ;; only one row now
		--assert (pick m 1x2) = 4        ;; whole view still addresses the grid

	--test-- "reshape requires a whole view"
		m: make vector! [u8! 3x2 [1 2 3 4 5 6]]
		v: next m
		--assert error? try [v/shape: 5x1]
		--assert error? try [v/shape: 1x5]
		m/shape: 2x3
		--assert m/shape = 2x3

	--test-- "pair and scalar indexing both follow the cursor"
		--assert all [
			vector? try [m: make vector! [u8! 3x2 [1 2 3 10 20 30]]] ;; 3 cols, 2 rows
			m2: skip m 3          ;; cursor at the start of the second row
			m2/shape = 3x1        ;; a partial view is one row of what it can see
			not m2/shaped
			(pick m2 1)   == 10   ;; scalar pick is cursor-relative
			(pick m2 1x1) == 10   ;; ...and so is pair pick
			(pick m2 2x1) == 20
			none? pick m2 1x2     ;; only one row in this view
			(pick m 1x2)  == 10   ;; the whole view still addresses the grid
		]

	--test-- "Math ops with shaped vectors"
		;; both shaped, matching shape -- elementwise, result inherits shape
		a: #(u16! 2x3 [1 2 3 4 5 6])
		b: #(u16! 2x3 [10 20 30 40 50 60])
		--assert (a + b) == #(u16! 2x3 [11 22 33 44 55 66])
		--assert (b + a) == #(u16! 2x3 [11 22 33 44 55 66])
		;; both shaped, same total length but different shape -- must trap, not silently truncate
		c: #(u16! 3x2 [1 2 3 4 5 6])
		--assert error? try [a + c]  ; 2x3 vs 3x2 -- same 6 elements, incompatible shape
		--assert error? try [c + a]
		;; both shaped, genuinely different length -- must trap
		d: #(u16! 2x2 [1 2 3 4])
		--assert error? try [a + d]
		--assert error? try [d + a]
		;; one shaped, one plain, matching total length -- allowed, inherits shaped side's shape
		e: #(u16! [1 1 1 1 1 1])
		--assert (a + e) == #(u16! 2x3 [2 3 4 5 6 7])
		--assert (e + a) == #(u16! 2x3 [2 3 4 5 6 7])
		;; mismatched-length plain-vs-shaped
		f: #(u16! [1 1 1 1])   ; 4 elements, vs a's 6
		--assert error? try [a + f]
		--assert error? try [f + a]
		;; Scalar broadcast still carries shape through
		--assert (a + 1) == #(u16! 2x3 [2 3 4 5 6 7])
		--assert (1 + a) == #(u16! 2x3 [2 3 4 5 6 7])
		;; * elementwise multiplication
		--assert (a * b) == #(u16! 2x3 [10 40 90 160 250 360])

	--test-- "Math with a skipped shaped operand must not inherit the shape"
		a: #(u16! 2x3 [1 2 3 4 5 6])
		e: #(u16! [1 1 1 1 1])
		--assert all [
			r: (skip a 1) + e
			r = #(uint16! [3 4 5 6 7])
			r/shape == 5x1
		]
	
	--test-- "Shaped vectors compare"
		g: #(u16! 3x2 [1 2 3 4 5 6])
		h: #(u16! 2x3 [1 2 3 4 5 6])
		--assert not (g = h)
		--assert not (g == h)
		--assert     (g != h)
		;; same shape, same content -- still equal, no regression
		i: #(u16! 2x3 [1 2 3 4 5 6])
		--assert (h = i)
		--assert (h == i)
		;; plain vs. shaped, same flat content
		p: #(u16! [1 2 3 4 5 6])
		--assert not (p = h)

	--test-- "reshape"
		m: make vector! [u8! 3x2 [1 2 3 4 5 6]]
		--assert (m/shape: 2x3) = 2x3
		--assert m/shape = 2x3
		--assert error? try [m/shape: 3x20]
		m/shape: 6x1
		--assert m/shape == 6x1

	--test-- "reshape is per-value"
		m: make vector! [u8! 3x2 [1 2 3 4 5 6]]
		a: m
		a/shape: 2x3
		--assert m/shape = 3x2

	--test-- "mold of shaped vector"
		--assert (mold #(u8! 3x2 [1 2 3 4 5 6])) == {#(uint8! 3x2 [
    1 2 3
    4 5 6
])}
	--test-- "mold round-trip of shaped vector"
		m: make vector! [u8! 3x2 [1 2 3 4 5 6]]
		--assert equal? m load mold m
		--assert not find mold next m "3x2"
		--assert equal? (next m) (load mold/all next m)
		--assert not find mold/flat m "^/"

	--test-- "CHANGE is allowed when the length is unchanged"
		--assert all [
			r: change v: #(u8! 2x2 [1 2 3 4]) 10
			v == #(u8! 2x2 [10 2 3 4])
			2 = index? r
			r == skip v 1          ;; same series, same index, same shape
			r/shape = 3x1          ;; value is treated as unshaped
		]
		--assert all [
			r: change v: #(u8! 2x2 [1 2 3 4]) [10 20]
			v == #(u8! 2x2 [10 20 3 4])
			3 = index? r
		]
		--assert all [
			r: skip #(u8! 2x2 [1 2 3 4]) 1
			r/shape = 3x1
		]

	--test-- "CHANGE that would alter the length still traps"
		v: #(u8! 2x2 [1 2 3 4])
		--assert all [error? e: try [change/part v 9 2]     e/id = 'fixed-sized-series]
		--assert all [error? e: try [change/dup  v 9 8]     e/id = 'fixed-sized-series]
		--assert all [error? e: try [change skip v 3 [1 2]] e/id = 'fixed-sized-series]
		;; and the vector is untouched after the trap
		--assert v == #(u8! 2x2 [1 2 3 4])

	--test-- "Shaped vectors are zeroed with change/dup, not clear"
		m: make vector! [u8! 3x2 [1 2 3 4 5 6]]
		--assert all [error? e: try [clear m]  e/id = 'fixed-sized-series]
		change/dup m 0 length? m
		--assert m == #(u8! 3x2 [0 0 0 0 0 0])
		--assert m/shape = 3x2

	--test-- "COPY of a shaped vector"
		m: make vector! [u8! 3x2 [1 2 3 4 5 6]]
		--assert all [r: copy m  r/shape = 3x2  r == m  not same? r m]
		;; the copy is length-locked too
		--assert all [r: copy m  error? try [append r 7]]

	--test-- "partial COPY drops the shape"
		m: make vector! [u8! 3x2 [1 2 3 4 5 6]]
		--assert all [r: copy/part m 4     r/shape == 4x1  r == #(u8! [1 2 3 4])]
		--assert all [r: copy skip m 1     r/shape == 5x1]
		;; ...and is not length-locked
		--assert all [r: copy/part m 4     vector? append r 7]

===end-group===

===start-group=== "VECTOR of STRUCTs"
	point: make struct! [x [int32!] y [int32!]]

--test-- "make a vector of structs"
	--assert vector? v: make vector! [:point 3]
	--assert 3 = length? v
	;; the data are zero filled and give the number of elements
	--assert {#(vector! #(struct! [x [int32!] y [int32!]]) #{000000000000000000000000000000000000000000000000})} = mold/all/flat v

--test-- "make a vector of structs with initial data"
	--assert vector? v: make vector! [:point #{0100000002000000}]
	--assert 1 = length? v
	--assert v == load mold/all v

--test-- "make a vector of structs using get-words"
	size: 2
	data: #{0100000002000000}
	--assert vector? v: make vector! [:point :size :data]
	--assert 2 = length? v

--test-- "vector of structs construction syntax"
	--assert vector? v: load {#(vector! #(struct! [x [int32!] y [int32!]]) #{00000000000000000000000000000000})}
	--assert 2 = length? v
	--assert v = make vector! [:point 2]
	--assert 2 = index? load {#(vector! #(struct! [x [int32!] y [int32!]]) #{01000000020000000300000004000000} 2)}

--test-- "vector of registered structs is molded using the name"
	register point2d!: #(struct! [x [int32!] y [int32!]])
	--assert {#(vector! #(struct! point2d!) #{00000000000000000000000000000000})} = mold/flat make vector! [:point2d! 2]
	--assert (make vector! [:point2d! 2]) == load mold/all make vector! [:point2d! 2]

--test-- "a registered struct may be used just by its name"
	--assert vector? v: make vector! [point2d! 2]
	--assert 2 = length? v
	--assert v == make vector! [:point2d! 2]
	--assert v == load {#(vector! point2d! #{00000000000000000000000000000000})}
	;; an unknown word is still an error
	--assert error? try [make vector! [nonsense! 2]]
	--assert error? try [load {#(vector! nonsense! #{0000})}]

--test-- "vector of structs must not hold Rebol values"
	holder: make struct! [val [rebval!]]
	--assert error? try [make vector! [:holder 2]]

--test-- "element of a vector of structs is limited to 255 bytes"
	--assert struct? big: make struct! [data [uint8! [256]]]
	--assert error? try [make vector! [:big 1]]
	small: make struct! [data [uint8! [255]]]
	--assert vector? make vector! [:small 1]

--test-- "an empty vector of structs"
	--assert vector? v: make vector! [:point 0]
	--assert 0 = length? v
	--assert empty? v
	--assert none? pick v 1
	--assert [] = to block! v
	--assert {#(vector! #(struct! [x [int32!] y [int32!]]) #{})} = mold/all/flat v
	--assert v == load mold/all v
	--assert v == copy v

--test-- "vector of structs: not supported actions"
	--assert error? try [v + 1]

===end-group===

===start-group=== "VECTOR of STRUCTs initial values"
	pt!: make struct! [a [double!] b [double!] r [double!]]
	point: make struct! [x [int32!] y [int32!]]

--test-- "the values of all fields follow each other"
	vs: make vector! [:pt! [1.0 2.0 0.0  3.0 4.0 0.0  5.0 6.0 0.0]]
	--assert 3 = length? vs
	--assert [1.0 3.0 5.0] = collect [foreach e vs [keep e/a]]
	--assert [2.0 4.0 6.0] = collect [foreach e vs [keep e/b]]
	--assert [0.0 0.0 0.0] = collect [foreach e vs [keep e/r]]

--test-- "a block of values per element"
	vs: make vector! [:pt! [[a: 1.0 b: 2.0] [a: 3.0 b: 4.0] [a: 5.0 b: 6.0]]]
	--assert 3 = length? vs
	--assert [1.0 3.0 5.0] = collect [foreach e vs [keep e/a]]
	;; the unnamed fields are left zero
	--assert [0.0 0.0 0.0] = collect [foreach e vs [keep e/r]]
	;; the inner block may also hold just the values
	vs: make vector! [:pt! [[1.0 2.0 3.0] [4.0 5.0 6.0]]]
	--assert 2 = length? vs
	--assert 3.0 = vs/1/r
	--assert 4.0 = vs/2/a

--test-- "a struct per element"
	a: make struct! [a [double!] b [double!] r [double!]]
	b: make struct! [a [double!] b [double!] r [double!]]
	a/a: 1.0
	b/a: 2.0
	vs: make vector! reduce [:pt! reduce [a b]]
	--assert 2 = length? vs
	--assert [1.0 2.0] = collect [foreach e vs [keep e/a]]
	;; the structs are copied, not referenced
	a/a: 9.0
	--assert 1.0 = vs/1/a

--test-- "set-words initialize just one element"
	vs: make vector! [:pt! [a: 1.0 b: 2.0]]
	--assert 1 = length? vs
	--assert 1.0 = vs/1/a
	--assert 2.0 = vs/1/b

--test-- "an empty block makes an empty vector"
	vs: make vector! [:pt! []]
	--assert vector? vs
	--assert 0 = length? vs

--test-- "the number of values must fit the fields"
	--assert error? try [make vector! [:pt! [1.0 2.0]]]
	--assert error? try [make vector! [:pt! [1.0 2.0 3.0 4.0]]]
	;; a bad value type is refused too
	--assert error? try [make vector! [:pt! [1.0 2.0 "x"]]]
	--assert error? try [make vector! [:pt! [[a: 1.0 z: 2.0]]]]
	--assert error? try [make vector! reduce [:pt! reduce [make struct! [q [int32!]]]]]

--test-- "the values may be combined with the number of elements"
	vs: make vector! [:pt! 3 [1.0 2.0 3.0]]
	--assert 3 = length? vs
	--assert 1.0 = vs/1/a
	--assert 0.0 = vs/2/a
	;; but they must fit into it
	--assert error? try [make vector! [:pt! 1 [1.0 2.0 3.0  4.0 5.0 6.0]]]

--test-- "the values may be combined with a shape"
	v: make vector! [:point 2x2 [1 1  2 2  3 3  4 4]]
	--assert 2x2 = v/shape
	--assert 4 = length? v
	--assert 3 = v/1x2/x
	--assert error? try [make vector! [:point 2x1 [1 1  2 2  3 3]]]

--test-- "the values may be used in the construction syntax"
	v: load {#(vector! #(struct! [x [int32!] y [int32!]]) [1 2  3 4])}
	--assert vector? v
	--assert 2 = length? v
	--assert 3 = v/2/x

===end-group===


===start-group=== "VECTOR of STRUCTs element access"
	point: make struct! [x [int32!] y [int32!]]

--test-- "pick an element of a vector of structs"
	v: make vector! [:point 3]
	--assert struct? s: pick v 2
	--assert 0 = s/x
	--assert none? pick v 4
	--assert none? pick v 0
	--assert struct? pick (skip v 2) -1        ;; relative to the current position
	--assert none? pick v -1                   ;; nothing before the head

--test-- "an element is a view into the vector's data"
	v: make vector! [:point 3]
	s: pick v 2
	s/x: 42
	--assert 42 = v/2/x
	--assert 0  = v/1/x

--test-- "path access into a vector of structs"
	v: make vector! [:point 3]
	v/1/x: 1
	v/3/y: 7
	--assert 1 = v/1/x
	--assert 0 = v/1/y
	--assert 7 = v/3/y
	--assert none? v/4
	--assert error? try [v/4/x: 1]
	--assert error? try [v/0/x: 1]

--test-- "poke a vector of structs"
	v: make vector! [:point 3]
	s: make struct! [x [int32!] y [int32!]]
	s/x: 5
	poke v 1 s
	--assert 5 = v/1/x
	;; the poked struct is copied, not referenced
	s/x: 6
	--assert 5 = v/1/x
	;; only a struct of the same specification is accepted
	--assert error? try [poke v 1 make struct! [a [int32!]]]
	--assert error? try [poke v 1 5]
	--assert error? try [poke v 4 s]
	--assert error? try [poke v 0 s]

--test-- "foreach over a vector of structs gives views"
	v: make vector! [:point 3]
	n: 0
	foreach s v [n: n + 1  s/x: n]
	--assert 3 = n
	--assert 1 = v/1/x
	--assert 3 = v/3/x

===end-group===


===start-group=== "VECTOR of STRUCTs and the GC"

--test-- "the data of a vector of structs are not scanned by the GC"
	;; A struct of the same size as the internal Rebol value used to be
	;; scanned as if the vector was a block of values - and as the data are
	;; zero filled, the GC reported an unexpected end and crashed.
	val-size: length? make struct! [v [rebval!]]
	same!: make struct! compose/deep [data [uint8! [(val-size)]]]
	--assert val-size = length? same!
	--assert vector? v: make vector! [:same! 1000]
	recycle
	--assert 1000 = length? v
	--assert 0 = v/1/data/1

--test-- "a copied or taken part is not scanned either"
	val-size: length? make struct! [v [rebval!]]
	same!: make struct! compose/deep [data [uint8! [(val-size)]]]
	v: make vector! [:same! 100]
	c: copy v
	t: take/part v 10
	recycle
	--assert 100 = length? c
	--assert  10 = length? t
	--assert  90 = length? v

--test-- "a large vector of structs may be created"
	;; the allocation itself triggers the recycle
	pixel!: make struct! [n [double!] r [double!] g [double!] b [double!]]
	--assert vector? pixels: make vector! reduce [:pixel! 800 * 640]
	--assert 512000 = length? pixels
	pixels/1/r: 1.0
	recycle
	--assert 1.0 = pixels/1/r
	--assert 0.0 = pixels/512000/b

===end-group===



===start-group=== "VECTOR of STRUCTs copy and conversion"
	point: make struct! [x [int32!] y [int32!]]

--test-- "copy a vector of structs"
	v: make vector! [:point 3]
	v/2/x: 42
	--assert vector? c: copy v
	--assert 3 = length? c
	--assert c == v
	;; the copy has its own data
	c/2/x: 1
	--assert 42 = v/2/x
	--assert c <> v

--test-- "copy/part a vector of structs"
	v: make vector! [:point 3]
	v/3/y: 7
	--assert 2 = length? copy/part v 2
	--assert 1 = length? c: copy skip v 2
	--assert 7 = c/1/y
	--assert vector? c: copy/part v 0
	--assert 0 = length? c
	--assert c == make vector! [:point 0]

--test-- "convert a vector of structs to a block"
	v: make vector! [:point 2]
	v/1/x: 1
	v/2/y: 2
	--assert block? b: to block! v
	--assert 2 = length? b
	--assert struct? b/1
	--assert 1 = b/1/x
	--assert 2 = b/2/y
	;; the block holds copies - it does not share the vector's data
	b/1/x: 9
	--assert 1 = v/1/x
	--assert [] = to block! make vector! [:point 0]

===end-group===

===start-group=== "VECTOR of STRUCTs modification"
	point: make struct! [x [int32!] y [int32!]]

--test-- "clear a vector of structs"
	v: make vector! [:point 3]
	v/2/x: 42
	--assert vector? clear v
	--assert 0 = length? v
	--assert v == make vector! [:point 0]
	--assert {#(vector! #(struct! [x [int32!] y [int32!]]) #{})} = probe mold/all/flat v

--test-- "clear a vector of structs from a position"
	v: make vector! [:point 3]
	v/1/x: 1
	v/2/x: 2
	--assert 0 = length? c: clear skip v 1
	--assert 1 = length? head c
	--assert 1 = length? v
	--assert 1 = v/1/x

--test-- "append a struct to a vector of structs"
	v: make vector! [:point 0]
	s: make struct! [x [int32!] y [int32!]]
	s/x: 1
	--assert vector? append v s
	--assert 1 = length? v
	--assert 1 = v/1/x
	;; the appended data are copies
	s/x: 2
	--assert 1 = v/1/x
	append v s
	--assert 2 = length? v
	--assert 2 = v/2/x

--test-- "append/dup a struct to a vector of structs"
	v: make vector! [:point 0]
	s: make struct! [x [int32!] y [int32!]]
	s/y: 9
	--assert 3 = length? append/dup v s 3
	--assert 9 = v/3/y

--test-- "append a block of structs"
	v: make vector! [:point 0]
	a: make point []
	b: make struct! [x [int32!] y [int32!]]
	a/x: 1
	b/x: 2
	--assert 2 = length? append v reduce [a b]
	--assert 1 = v/1/x
	--assert 2 = v/2/x

--test-- "append a vector of structs"
	v: make vector! [:point 2]
	v/1/x: 7
	--assert 4 = length? c: append copy v v
	--assert 7 = c/3/x

--test-- "append a binary to a vector of structs"
	v: make vector! [:point 0]
	--assert 1 = length? append v #{0100000002000000}
	--assert 1 = v/1/x
	--assert 2 = v/1/y

--test-- "only a struct of the same specification may be appended"
	v: make vector! [:point 0]
	--assert error? try [append v 1]
	--assert error? try [append v "x"]
	--assert error? try [append v make struct! [a [int32!]]]
	--assert error? try [append v reduce [1]]
	--assert error? try [append v make vector! [int32! 2]]
	--assert 0 = length? v

--test-- "structs cannot be appended to a numeric vector"
	--assert error? try [append make vector! [int32! 0] make struct! [x [int32!] y [int32!]]]

--test-- "insert a struct into a vector of structs"
	v: make vector! [:point 2]
	v/1/x: 1
	s: make struct! [x [int32!] y [int32!]]
	s/x: 5
	insert v s
	--assert 3 = length? v
	--assert 5 = v/1/x
	--assert 1 = v/2/x
	insert skip v 2 s
	--assert 4 = length? v
	--assert 5 = v/3/x

--test-- "insert returns the position after the inserted data"
	v: make vector! [:point 2]
	s: make struct! [x [int32!] y [int32!]]
	s/x: 1
	--assert 2 = index? insert v s
	--assert 3 = length? head v
	--assert 4 = index? insert/dup head v s 3

--test-- "insert into an empty vector of structs"
	v: make vector! [:point 0]
	s: make struct! [x [int32!] y [int32!]]
	s/x: 5
	insert v s
	--assert 1 = length? head v
	--assert 5 = v/1/x

--test-- "insert at the tail of a vector of structs"
	v: make vector! [:point 2]
	s: make struct! [x [int32!] y [int32!]]
	s/x: 9
	insert tail v s
	--assert 3 = length? head v
	--assert 9 = v/3/x
	--assert 0 = v/1/x

--test-- "insert keeps the elements after the position"
	v: make vector! [:point 3]
	v/1/x: 1
	v/2/x: 2
	v/3/x: 3
	s: make struct! [x [int32!] y [int32!]]
	s/x: 8
	insert skip v 1 s
	--assert 4 = length? v
	--assert [1 8 2 3] = collect [foreach e v [keep e/x]]

--test-- "insert a block of structs"
	v: make vector! [:point 1]
	a: make struct! [x [int32!] y [int32!]]
	b: make struct! [x [int32!] y [int32!]]
	a/x: 1
	b/x: 2
	insert v reduce [a b]
	--assert 3 = length? v
	--assert [1 2 0] = collect [foreach e v [keep e/x]]

--test-- "insert/part a block of structs"
	v: make vector! [:point 0]
	a: make struct! [x [int32!] y [int32!]]
	b: make struct! [x [int32!] y [int32!]]
	a/x: 1
	b/x: 2
	insert/part v reduce [a b] 1
	--assert 1 = length? v
	--assert 1 = v/1/x

--test-- "insert a vector of structs"
	v: make vector! [:point 2]
	v/1/x: 1
	v/2/x: 2
	w: make vector! [:point 1]
	w/1/x: 7
	insert v w
	--assert 3 = length? v
	--assert [7 1 2] = collect [foreach e v [keep e/x]]

--test-- "insert/part a vector of structs"
	v: make vector! [:point 0]
	w: make vector! [:point 3]
	w/1/x: 1
	w/2/x: 2
	w/3/x: 3
	insert/part v w 2
	--assert 2 = length? v
	--assert [1 2] = collect [foreach e v [keep e/x]]

--test-- "insert a binary into a vector of structs"
	v: make vector! [:point 1]
	insert v #{0100000002000000}
	--assert 2 = length? v
	--assert 1 = v/1/x
	--assert 2 = v/1/y
	--assert 0 = v/2/x

--test-- "insert/dup a struct into a vector of structs"
	v: make vector! [:point 1]
	s: make struct! [x [int32!] y [int32!]]
	s/x: 4
	insert/dup v s 2
	--assert 3 = length? v
	--assert [4 4 0] = collect [foreach e v [keep e/x]]
	;; a zero or negative dup count inserts nothing
	insert/dup v s 0
	--assert 3 = length? v
	insert/dup v s -1
	--assert 3 = length? v

--test-- "only a struct of the same specification may be inserted"
	v: make vector! [:point 1]
	--assert error? try [insert v 1]
	--assert error? try [insert v "x"]
	--assert error? try [insert v make struct! [a [int32!]]]
	--assert error? try [insert v reduce [make struct! [a [int32!]]]]
	--assert error? try [insert v make vector! [int32! 2]]
	--assert 1 = length? v
	--assert 0 = v/1/x

--test-- "change an element of a vector of structs"
	v: make vector! [:point 3]
	s: make struct! [x [int32!] y [int32!]]
	s/x: 8
	change skip v 1 s
	--assert 3 = length? v
	--assert 8 = v/2/x
	--assert 0 = v/1/x
	--assert 0 = v/3/x
	s/x: 255
	--assert tail? change/part next v s 2
	--assert 2 = length? v
	--assert 255 = v/2/x

--test-- "take a struct from a vector of structs"
	v: make vector! [:point 3]
	v/1/x: 1
	v/2/x: 2
	v/3/x: 3
	--assert struct? s: take v
	--assert 1 = s/x
	--assert 2 = length? v
	--assert [2 3] = collect [foreach e v [keep e/x]]
	;; the taken struct is a copy - it does not share the vector's data
	poke s 'x 9
	--assert 2 = v/1/x

--test-- "take/last a struct from a vector of structs"
	v: make vector! [:point 3]
	v/1/x: 1
	v/3/x: 3
	s: take/last v
	--assert 3 = s/x
	--assert 2 = length? v
	--assert 1 = v/1/x

--test-- "take from a position"
	v: make vector! [:point 3]
	v/1/x: 1
	v/2/x: 2
	v/3/x: 3
	s: take skip v 1
	--assert 2 = s/x
	--assert [1 3] = collect [foreach e head v [keep e/x]]

--test-- "take from an empty vector of structs"
	v: make vector! [:point 0]
	--assert none? take v
	--assert vector? t: take/part v 1
	--assert 0 = length? t
	--assert t == make vector! [:point 0]

--test-- "take/part a vector of structs"
	v: make vector! [:point 4]
	v/1/x: 1
	v/2/x: 2
	v/3/x: 3
	v/4/x: 4
	--assert vector? t: take/part v 2
	--assert 2 = length? t
	--assert [1 2] = collect [foreach e t [keep e/x]]
	--assert 2 = length? v
	--assert [3 4] = collect [foreach e v [keep e/x]]
	;; the taken part has its own data
	t/1/x: 9
	--assert 3 = v/1/x

--test-- "take/part/last a vector of structs"
	v: make vector! [:point 3]
	v/3/x: 3
	--assert 1 = length? t: take/part/last v 1
	--assert 3 = t/1/x
	--assert 2 = length? v
	;; asking for more than there is takes all of it
	--assert 2 = length? take/part v 10
	--assert 0 = length? v

--test-- "remove an element of a vector of structs"
	v: make vector! [:point 3]
	v/1/x: 1
	v/2/x: 2
	v/3/x: 3
	--assert vector? remove v
	--assert 2 = length? v
	--assert [2 3] = collect [foreach e v [keep e/x]]

--test-- "remove returns the vector at the same position"
	v: make vector! [:point 3]
	v/1/x: 1
	v/2/x: 2
	v/3/x: 3
	--assert 2 = index? remove skip v 1
	--assert [1 3] = collect [foreach e head v [keep e/x]]

--test-- "remove/part a vector of structs"
	v: make vector! [:point 4]
	v/1/x: 1
	v/2/x: 2
	v/3/x: 3
	v/4/x: 4
	remove/part v 2
	--assert 2 = length? v
	--assert [3 4] = collect [foreach e v [keep e/x]]
	;; /part accepts a position as well
	v: make vector! [:point 4]
	v/4/x: 4
	remove/part v skip v 3
	--assert 1 = length? v
	--assert 4 = v/1/x

--test-- "remove/part with a zero or negative length does nothing"
	v: make vector! [:point 2]
	v/1/x: 1
	remove/part v 0
	--assert 2 = length? v
	remove/part v -1
	--assert 2 = length? v
	--assert 1 = v/1/x

--test-- "remove at the tail of a vector of structs"
	v: make vector! [:point 2]
	remove tail v
	--assert 2 = length? v
	;; removing more than there is removes the rest
	remove/part v 10
	--assert 0 = length? v

--test-- "remove from an empty vector of structs"
	v: make vector! [:point 0]
	--assert vector? remove v
	--assert 0 = length? v

--test-- "remove/key is not supported for a vector of structs"
	v: make vector! [:point 2]
	--assert error? try [remove/key v 1]

===end-group===

===start-group=== "VECTOR of STRUCTs protection"
	point: make struct! [x [int32!] y [int32!]]

--test-- "a protected vector of structs cannot be poked"
	v: protect make vector! [:point 2]
	--assert error? try [poke v 1 make struct! [x [int32!] y [int32!]]]
	unprotect v

--test-- "a protected vector of structs cannot be modified"
	v: make vector! [:point 3]
	v/1/x: 1
	protect v
	;; reading is still allowed
	--assert 1 = v/1/x
	--assert struct? s: pick v 1
	--assert 3 = length? v
	--assert vector? c: copy v
	;; but not any modification
	--assert error? try [poke v 1 make struct! [x [int32!] y [int32!]]]
	--assert error? try [v/1: make struct! [x [int32!] y [int32!]]]
	--assert error? try [v/2/x: 2]
	--assert error? try [clear v]
	--assert 1 = v/1/x
	;; the copy is not protected
	c/2/x: 2
	--assert 2 = c/2/x
	unprotect v
	v/2/x: 2
	--assert 2 = v/2/x

--test-- "a struct view taken before PROTECT still writes"
	;; the view shares the data series, so the protection is not on the view
	v: make vector! [:point 2]
	s: pick v 1
	protect v
	--assert error? try [v/1/x: 1]
	s/x: 1               ;; @@ should this be refused too?
	--assert 1 = v/1/x
	unprotect v

--test-- "a protected vector of structs cannot be appended to"
	v: protect make vector! [:point 1]
	--assert error? try [append v make struct! [x [int32!] y [int32!]]]
	--assert error? try [insert v make struct! [x [int32!] y [int32!]]]
	unprotect v

--test-- "a protected vector of structs cannot be taken from"
	v: protect make vector! [:point 2]
	--assert error? try [take v]
	--assert error? try [take/part v 1]
	unprotect v

--test-- "a protected vector of structs cannot be removed from"
	v: protect make vector! [:point 2]
	--assert error? try [remove v]
	--assert error? try [remove/part v 1]
	unprotect v
	--assert 1 = length? remove v

===end-group===



===start-group=== "FIND and SELECT for vectors"
;@@ https://github.com/Oldes/Rebol3/issues/2916
--test-- "find a value in a numeric vector"
	v: #(i32! [1 2 3 2 1])
	--assert 2 = index? find v 2
	--assert 1 = index? find v 1
	--assert none? find v 9
	;; the result is the vector at the found position
	--assert vector? find v 3
	--assert 3 = first find v 3

--test-- "find/last and find/reverse in a numeric vector"
	v: #(i32! [1 2 3 2 1])
	--assert 4 = index? find/last v 2
	--assert 5 = index? find/last v 1
	--assert 2 = index? find/reverse skip v 2 2
	--assert none? find/reverse v 2          ;; nothing before the head
	--assert 4 = index? find/reverse tail v 2

--test-- "find/tail /part /skip /match in a numeric vector"
	v: #(i32! [1 2 3 2 1])
	--assert 3 = index? find/tail v 2
	--assert none? find/part v 3 2
	--assert 3 = index? find/part v 3 3
	--assert 1 = index? find/skip v 1 2
	--assert none? find/skip v 2 2
	--assert 1 = index? find/match v 1
	--assert none? find/match v 2

--test-- "find compares the value, not its type"
	--assert 2 = index? find #(i32! [1 2 3]) 2.0
	--assert 2 = index? find #(f64! [1.0 2.0]) 2
	--assert none? find #(i32! [1 2 3]) 2.5
	;; a value which cannot be in the vector is simply not found
	--assert none? find #(i32! [1 2 3]) "2"
	--assert none? find #(i32! [1 2 3]) none

--test-- "select in a numeric vector"
	v: #(i32! [1 2 3])
	--assert 2 = select v 1
	--assert 3 = select v 2
	;; nothing follows the last element
	--assert none? select v 3
	--assert none? select v 9

--test-- "find a struct in a vector of structs"
	v: make vector! [:point 3]
	v/1/x: 1
	v/2/x: 2
	v/3/x: 3
	s: make struct! [x [int32!] y [int32!]]
	s/x: 2
	--assert 2 = index? find v s
	--assert 3 = index? find/tail v s
	s/x: 9
	--assert none? find v s
	;; all the fields must match
	s/x: 3
	s/y: 1
	--assert none? find v s

--test-- "find/last a struct in a vector of structs"
	v: make vector! [:point 4]
	v/2/x: 1
	v/4/x: 1
	s: make struct! [x [int32!] y [int32!]]
	s/x: 1
	--assert 2 = index? find v s
	--assert 4 = index? find/last v s

--test-- "only a struct of the same specification can be found"
	v: make vector! [:point 2]
	--assert none? find v make struct! [a [int32!]]
	--assert none? find v 0
	--assert none? find v "x"

--test-- "select in a vector of structs"
	v: make vector! [:point 3]
	v/1/x: 1
	v/2/x: 2
	s: make struct! [x [int32!] y [int32!]]
	s/x: 1
	--assert struct? e: select v s
	--assert 2 = e/x
	;; the selected element is a view into the vector
	poke e 'y 7
	--assert 7 = v/2/y
	;; nothing follows the last element
	poke s 'x 0
	poke s 'y 0
	--assert none? select skip v 2 s
===end-group===


===start-group=== "VECTOR of STRUCTs shape"
	point: make struct! [x [int32!] y [int32!]]

--test-- "make a shaped vector of structs"
	--assert vector? v: make vector! [:point 3x2]
	--assert 6 = length? v
	--assert 3x2 = v/shape
	--assert v/shaped
	--assert 64 = v/size          ;; the element size in bits

--test-- "a plain vector of structs is not shaped"
	v: make vector! [:point 6]
	--assert 6x1 = v/shape
	--assert not v/shaped

--test-- "the shape of a vector of structs must be positive"
	--assert error? try [make vector! [:point 0x2]]
	--assert error? try [make vector! [:point 2x0]]

--test-- "a shaped vector of structs may be initialized"
	v: make vector! [:point 2x2 #{0100000000000000020000000000000003000000000000000400000000000000}]
	--assert 4 = length? v
	--assert 2x2 = v/shape
	--assert [1 2 3 4] = collect [foreach e v [keep e/x]]

--test-- "the shape of a vector of structs may be changed"
	v: make vector! [:point 4]
	v/shape: 2x2
	--assert 2x2 = v/shape
	;; the shape must match the number of elements
	--assert error? try [v/shape: 3x2]
	--assert error? try [v/shape: 0x4]

--test-- "a pair addresses an element of a shaped vector of structs"
	v: make vector! [:point 2x2]
	v/1/x: 1
	v/2/x: 2
	v/3/x: 3
	v/4/x: 4
	--assert 1 = v/1x1/x
	--assert 2 = v/2x1/x
	--assert 3 = v/1x2/x
	--assert 4 = v/2x2/x
	v/2x2/y: 9
	--assert 9 = v/4/y
	--assert none? v/3x1
	--assert error? try [v/3x1/x: 1]

--test-- "mold a shaped vector of structs puts each row on its own line"
	v: make vector! [:point 2x2]
	v/1/x: 1
	v/3/x: 2
	m: mold/all v
	--assert not none? find m "2x2"
	--assert not none? find m lf
	--assert v == load m
	w: load m
	--assert 2x2 = w/shape

--test-- "a copy of a shaped vector of structs keeps the shape"
	v: make vector! [:point 2x2]
	c: copy v
	--assert 2x2 = c/shape
	;; a partial copy has no shape of its own
	c: copy/part v 2
	--assert 2x1 = c/shape

--test-- "the statistics of a vector of structs are not available"
	v: make vector! [:point 2x2]
	--assert error? try [v/sum]
	--assert error? try [v/minimum]
	--assert error? try [v/signed]
	--assert error? try [v/element-type]

===end-group===


===start-group=== "AS - coercing vectors"
	rgba:  make struct! [r [uint8!] g [uint8!] b [uint8!] a [uint8!]]
	point: make struct! [x [int32!] y [int32!]]

--test-- "coerce a numeric vector to a vector of structs"
	px: make vector! [uint32! 2]
	v: as rgba px
	--assert vector? v
	--assert 2 = length? v
	--assert struct? v/1
	--assert 0 = v/1/r

--test-- "the coerced vector shares the data"
	px: make vector! [uint32! 2]
	v: as rgba px
	v/1/r: 1
	v/1/g: 2
	v/1/b: 3
	v/1/a: 4
	--assert 0#04030201 = px/1
	px/2: 0
	v/2/b: 255
	--assert 0#00FF0000 = px/2
	;; the original value keeps its own element type
	--assert integer? px/1

--test-- "coerce a vector of structs back to numbers"
	v: make vector! [:rgba 2]
	v/1/r: 1
	px: as 'uint32! v
	--assert vector? px
	--assert 1 = px/1
	--assert integer? px/1
	;; still the same data
	px/2: 0#04030201
	--assert 1 = v/2/r
	--assert 2 = v/2/g
	--assert 3 = v/2/b
	--assert 4 = v/2/a

--test-- "a registered struct may be used by its name"
	register color!: #(struct! [r [uint8!] g [uint8!] b [uint8!] a [uint8!]])
	px: make vector! [uint32! 1]
	v: as color! px
	--assert struct? v/1

--test-- "the element size must stay the same"
	--assert error? try [as rgba make vector! [uint8! 4]]
	--assert error? try [as rgba make vector! [uint64! 2]]
	--assert error? try [as point make vector! [uint32! 2]]
	--assert error? try [as 'uint8! make vector! [uint32! 2]]
	--assert error? try [as 'uint16! make vector! [:rgba 2]]
	;; the same size is fine
	--assert vector? as 'int32! make vector! [uint32! 2]

--test-- "only an element type can be the target"
	px: make vector! [uint32! 2]
	--assert error? try [as block! px]
	--assert error? try [as 1 px]
	--assert error? try [as 'nonsense! px]

--test-- "a struct holding Rebol values cannot be used"
	holder: make struct! [val [rebval!]]
	--assert error? try [as holder make vector! [uint64! 2]]

--test-- "the shape and the position are kept"
	px: make vector! [uint32! 2x2]
	v: as rgba skip px 1
	--assert 3 = length? v
	--assert 2 = index? v
	v: as rgba px
	--assert 2x2 = v/shape

===end-group===


===start-group=== "TO VECTOR! from an IMAGE"
	rgba: make struct! [r [uint8!] g [uint8!] b [uint8!] a [uint8!]]

--test-- "convert an image to a vector"
	img: make image! 3x2
	--assert vector? v: to vector! img
	--assert 6 = length? v
	--assert 3x2 = v/shape
	;; a new image is white and fully opaque
	--assert 0#FFFFFFFF = v/1

--test-- "the components are normalized to the RGBA order"
	img: make image! 2x1
	img/1: 1.2.3
	v: as rgba to vector! img
	--assert 1 = v/1/r
	--assert 2 = v/1/g
	--assert 3 = v/1/b
	--assert 255 = v/1/a
	;; which is the same order as the RGBA binary conversion
	--assert #{010203FF} = copy/part to binary! img 4

--test-- "the pixels are converted in rows"
	img: make image! 2x2
	img/1: 255.0.0
	img/4: 0.0.255
	v: as rgba to vector! img
	--assert 255 = v/1/r
	--assert 255 = v/4/b
	--assert 255 = v/1x1/r
	--assert 255 = v/2x2/b

--test-- "the alpha channel is kept"
	img: make image! 1x1
	img/1: 1.2.3.4
	v: as rgba to vector! img
	--assert 4 = v/1/a

--test-- "the vector holds a copy of the pixels"
	img: make image! 2x1
	v: to vector! img
	img/1: 0.0.0
	--assert 0#FFFFFFFF = v/1      ;; the vector is not changed

--test-- "convert an empty image"
	img: make image! 0x0
	--assert vector? v: to vector! img
	--assert 0 = length? v

===end-group===


if any-function? :interpolate [
===start-group=== "INTERPOLATE"
	--test-- "interpolate"
		p: #(float32! [0.0 1.0])
		--assert (interpolate p #(float64! [0.0 10.0]) 5) == #(float64! [0.0 2.5 5.0 7.5 10.0])
		;; the values' element type; integers are rounded to the nearest
		--assert (interpolate p #(uint8! [0 255]) 3) == #(uint8! [0 128 255])
		;; uneven positions, two values for each
		--assert (interpolate/stride #(int32! [0 1 3]) #(int32! [0 100  10 110  30 130]) 4 2)
			== #(int32! [0 100  10 110  20 120  30 130])
		;; sampled at given positions; the end values outside them
		--assert (interpolate p #(float64! [1.0 3.0]) #(float32! [-1.0 0.5 2.0])) == #(float64! [1.0 2.0 3.0])
		;; a single position
		--assert (interpolate #(float32! [5.0]) #(float32! [7.0]) 2) == #(float32! [7.0 7.0])
		--assert empty? interpolate p #(float32! [0.0 1.0]) 0

	--test-- "interpolate/into"
		out: make vector! [uint8! 4]
		--assert 2 = index? interpolate/into p #(float64! [0.0 300.0]) 2 next out
		--assert out == #(uint8! [0 0 255 0])       ;; saturated to the target's type

	--test-- "interpolate refuses invalid input"
		--assert error? try [interpolate #(int8! [1 0]) #(int8! [0 1]) 2]          ;; not ascending
		--assert error? try [interpolate p #(int8! [0 1 2]) 2]                     ;; values do not match
		--assert error? try [interpolate/stride p #(int8! [0 1]) 2 2]
		--assert error? try [interpolate/stride p #(int8! [0 1]) 2 0]
		--assert error? try [interpolate p #(int8! [0 1]) -1]
		--assert error? try [interpolate/into p #(int8! [0 1]) 3 make vector! [int8! 2]]  ;; no room
===end-group===
]

mx: try [import 'matrix]   ;; module exports nothing - reach the words through it
if module? mx [
;; float comparison helper (elementwise, with tolerance)
near?: func [a [vector!] b [vector!] /local i][
	all [
		(length? a) = (length? b)
		none? repeat i length? a [
			if 1E-9 < abs (to decimal! a/:i) - (to decimal! b/:i) [break/return true]
		]
	]
]

===start-group=== "TRANSPOSE"
	--test-- "transpose swaps rows and columns"
		m: #(i32! 3x2 [1 2 3  4 5 6])         ;; 3 cols, 2 rows
		--assert all [
			t: mx/transpose m
			t == #(i32! 2x3 [1 4  2 5  3 6])
			t/shape = 2x3
			m == #(i32! 3x2 [1 2 3  4 5 6])   ;; source untouched
			not same? m t
		]

	--test-- "transpose is its own inverse"
		--assert all [m: #(u8! 3x2 [1 2 3 4 5 6])  m == mx/transpose mx/transpose m]
		--assert all [s: #(f64! 2x2 [1 2 3 4])     s == mx/transpose mx/transpose s]

	--test-- "transpose of a plain vector gives a column"
		--assert all [
			c: mx/transpose #(u8! [1 2 3])
			c/shape = 1x3
			c/shaped
			(pick c 1x2) = 2
		]
===end-group===

===start-group=== "IDENTITY"
	--test-- "identity modifies in place"
		--assert all [
			m: make vector! [u8! 4x4]
			same? m mx/identity m
			m == #(u8! 4x4 [1 0 0 0  0 1 0 0  0 0 1 0  0 0 0 1])
			m/shape = 4x4
		]

	--test-- "identity clears existing contents"
		--assert all [
			m: make vector! [i16! 2x2 [9 9 9 9]]
			mx/identity m
			m == #(i16! 2x2 [1 0 0 1])
		]

	--test-- "identity on float types"
		--assert all [
			m: make vector! [f64! 2x2 [5 5 5 5]]
			mx/identity m
			m == #(f64! 2x2 [1.0 0.0 0.0 1.0])
		]

	--test-- "identity copy leaves the original alone"
		--assert all [
			m: make vector! [u8! 2x2 [9 9 9 9]]
			i: mx/identity copy m
			m == #(u8! 2x2 [9 9 9 9])
			i == #(u8! 2x2 [1 0 0 1])
		]

	--test-- "identity requires a square matrix"
		--assert error? try [mx/identity make vector! [u8! 3x2]]
		--assert error? try [mx/identity make vector! [u8! 3]]
===end-group===

===start-group=== "TRACE"
	--test-- "trace sums the diagonal"
		--assert 15 = mx/trace #(i32! 3x3 [1 2 3  4 5 6  7 8 9])
		--assert  5 = mx/trace #(u8!  2x2 [1 2  3 4])
		--assert integer? mx/trace #(i32! 2x2 [1 2 3 4])

	--test-- "trace of a float matrix returns a decimal"
		--assert all [
			d: mx/trace #(f64! 2x2 [1.5 2.0  3.0 2.5])
			decimal? d
			d = 4.0
		]

	--test-- "trace requires a square matrix"
		--assert error? try [mx/trace #(i32! 3x2 [1 2 3 4 5 6])]
===end-group===

===start-group=== "DIAGONAL"
	--test-- "diagonal of a square matrix"
		--assert all [
			d: mx/diagonal #(i32! 3x3 [1 2 3  4 5 6  7 8 9])
			d == #(i32! [1 5 9])
			not d/shaped                  ;; returned unshaped
		]

	--test-- "diagonal of a non-square matrix stops at the shorter side"
		--assert (mx/diagonal #(i32! 3x2 [1 2 3  4 5 6])) == #(i32! [1 5])
		--assert (mx/diagonal #(i32! 2x3 [1 2  3 4  5 6])) == #(i32! [1 4])
===end-group===

===start-group=== "SWAP-ROWS"
	--test-- "swap-rows modifies in place"
		--assert all [
			m: make vector! [u8! 3x2 [1 2 3  4 5 6]]
			same? m mx/swap-rows m 1 2
			m == #(u8! 3x2 [4 5 6  1 2 3])
			m/shape = 3x2
		]

	--test-- "swapping a row with itself is a no-op"
		--assert all [
			m: make vector! [u8! 3x2 [1 2 3  4 5 6]]
			mx/swap-rows m 2 2
			m == #(u8! 3x2 [1 2 3  4 5 6])
		]

	--test-- "swap-rows range checks"
		--assert error? try [mx/swap-rows make vector! [u8! 3x2] 0 1]
		--assert error? try [mx/swap-rows make vector! [u8! 3x2] 1 3]
		--assert error? try [mx/swap-rows make vector! [u8! 3x2] -1 1]
===end-group===

===start-group=== "ROTATE"
	;;  1 2 3
	;;  4 5 6
	--test-- "rotate clockwise"
		--assert all [
			r: mx/rotate #(i32! 3x2 [1 2 3  4 5 6])
			r == #(i32! 2x3 [4 1  5 2  6 3])
			r/shape = 2x3
		]

	--test-- "rotate counter-clockwise"
		--assert all [
			r: mx/rotate/left #(i32! 3x2 [1 2 3  4 5 6])
			r == #(i32! 2x3 [3 6  2 5  1 4])
		]

	--test-- "rotate twice keeps the shape"
		--assert all [
			r: mx/rotate/twice #(i32! 3x2 [1 2 3  4 5 6])
			r == #(i32! 3x2 [6 5 4  3 2 1])
			r/shape = 3x2
		]

	--test-- "four clockwise rotations return the original"
		m: #(u8! 3x2 [1 2 3  4 5 6])
		--assert m == mx/rotate mx/rotate mx/rotate mx/rotate m

	--test-- "/twice wins over /left"
		;; pins current behaviour: ref_twice is tested first
		--assert (mx/rotate/left/twice #(i32! 3x2 [1 2 3  4 5 6]))
		      == (mx/rotate/twice     #(i32! 3x2 [1 2 3  4 5 6]))
===end-group===

===start-group=== "MATMUL"
	--test-- "matrix product"
		;; A = 2x3, B = 3x2  ->  2x2
		--assert all [
			a: #(i32! 3x2 [1 2 3  4 5 6])
			b: #(i32! 2x3 [7 8  9 10  11 12])
			r: mx/matmul a b
			r == #(i32! 2x2 [58 64  139 154])
			r/shape = 2x2
			a == #(i32! 3x2 [1 2 3  4 5 6])     ;; operands untouched
		]

	--test-- "matmul is not commutative"
		--assert all [
			a: #(i32! 3x2 [1 2 3  4 5 6])
			b: #(i32! 2x3 [7 8  9 10  11 12])
			r: mx/matmul b a
			r/shape = 3x3
			not equal? (mx/matmul a b) r
		]

	--test-- "multiplying by the identity"
		--assert all [
			m: #(f64! 3x3 [1 2 3  4 5 6  7 8 9])
			i: mx/identity copy m
			m == mx/matmul m i
			m == mx/matmul i m
		]

	--test-- "row vector times matrix"
		--assert (mx/matmul #(i32! [1 2 3]) #(i32! 2x3 [7 8  9 10  11 12]))
		      == #(i32! [58 64])

	--test-- "matrix times column vector"
		--assert all [
			col: mx/transpose #(i32! [7 9 11])
			col/shape = 1x3
			r: mx/matmul #(i32! 3x2 [1 2 3  4 5 6]) col
			r == #(i32! 1x2 [58 139])
		]

	--test-- "matmul dimension and type checks"
		--assert error? try [mx/matmul #(i32! 3x2 [1 2 3 4 5 6]) #(i32! 3x2 [1 2 3 4 5 6])]
		--assert error? try [mx/matmul #(i32! 2x2 [1 2 3 4])     #(f64! 2x2 [1 2 3 4])]
		--assert error? try [mx/matmul #(i32! [1 2 3])           #(i32! [4 5 6])]

	--test-- "matmul truncates on store"
		;; 100*100 + 100*100 = 20000 -> 32 as u8
		--assert (mx/matmul #(u8! 2x1 [100 100]) #(u8! 1x2 [100 100])) == #(u8! [32])
===end-group===

===start-group=== "KRONECKER"
	--test-- "kronecker product"
		;; [1 2; 3 4] (x) [0 5; 6 7]
		--assert all [
			k: mx/kronecker #(i32! 2x2 [1 2  3 4]) #(i32! 2x2 [0 5  6 7])
			k == #(i32! 4x4 [
				 0  5   0 10
				 6  7  12 14
				 0 15   0 20
				18 21  24 28
			])
			k/shape = 4x4
		]

	--test-- "kronecker with the 1x1 identity is a copy"
		--assert (mx/kronecker #(i32! 2x2 [1 2 3 4]) #(i32! [1])) == #(i32! 2x2 [1 2 3 4])

	--test-- "kronecker of non-square operands"
		;; (1x2) (x) (2x1) -> shape follows cols*cols x rows*rows
		--assert all [
			k: mx/kronecker #(u8! 1x2 [1 2]) #(u8! 2x1 [3 4])
			k/shape = 2x2
			k == #(u8! 2x2 [3 4  6 8])
		]

	--test-- "kronecker type check"
		--assert error? try [mx/kronecker #(i32! 2x2 [1 2 3 4]) #(u8! 2x2 [1 2 3 4])]
===end-group===

===start-group=== "empty vectors"
	--test-- "empty vectors pass through the shape-preserving commands"
		--assert (mx/transpose #(u8! [])) == #(u8! [])
		--assert (mx/diagonal  #(u8! [])) == #(u8! [])
		--assert (mx/rotate    #(u8! [])) == #(u8! [])
		;; ...but the square-only ones reject them
		--assert error? try [mx/identity #(u8! [])]
		--assert error? try [mx/trace    #(u8! [])]
		--assert error? try [mx/matmul   #(u8! []) #(u8! [])]
===end-group===

===start-group=== "commands follow the view"
	--test-- "a partial view is one row"
		m: #(i32! 3x2 [1 2 3  4 5 6])
		--assert all [v: next m  v/shape = 5x1]
		--assert all [t: mx/transpose next m  t/shape = 1x5  t == #(i32! 1x5 [2 3 4 5 6])]
		--assert all [d: mx/diagonal next m   d == #(i32! [2])]
		--assert error? try [mx/identity next #(u8! 2x2 [1 2 3 4])]

	--test-- "whole views still see the grid"
		--assert all [t: mx/transpose #(i32! 3x2 [1 2 3 4 5 6])  t/shape = 2x3]
===end-group===

===start-group=== "mezzanine helpers"
	--test-- "square?"
		--assert     mx/square? #(u8! 2x2 [1 2 3 4])
		--assert not mx/square? #(u8! 3x2 [1 2 3 4 5 6])
		--assert     mx/square? #(u8! [5])            ;; 1x1

	--test-- "symmetric?"
		--assert     mx/symmetric? #(i32! 2x2 [1 2  2 1])
		--assert     mx/symmetric? #(i32! 3x3 [1 2 3  2 4 5  3 5 6])
		--assert not mx/symmetric? #(i32! 2x2 [1 2  3 4])
		--assert not mx/symmetric? #(i32! 3x2 [1 2 3 4 5 6])

	--test-- "as-float"
		--assert all [
			f: mx/as-float #(i32! 2x2 [1 2 3 4])
			f/element-type = 'float64!
			f/shape = 2x2
			f == #(f64! 2x2 [1.0 2.0 3.0 4.0])
		]
		;; already float -- plain copy, original untouched
		--assert all [
			m: #(f32! 2x2 [1 2 3 4])
			f: mx/as-float m
			f/element-type = 'float32!
			not same? m f
		]

	--test-- "row and col"
		m: #(i32! 3x2 [1 2 3  4 5 6])
		--assert all [r: mx/row m 1  r == #(i32! [1 2 3])  not r/shaped]
		--assert all [r: mx/row m 2  r == #(i32! [4 5 6])]
		--assert all [c: mx/col m 2  c == #(i32! 1x2 [2 5])  c/shaped]
		--assert error? try [mx/row m 3]
		--assert error? try [mx/col m 4]
		--assert error? try [mx/row m 0]

	--test-- "augment"
		--assert all [
			a: mx/augment #(i32! 2x2 [1 2  3 4]) #(i32! 1x2 [5 6])
			a == #(i32! 3x2 [1 2 5  3 4 6])
			a/shape = 3x2
		]
		--assert error? try [mx/augment #(i32! 2x2 [1 2 3 4]) #(i32! 1x3 [5 6 7])]
		--assert error? try [mx/augment #(i32! 2x2 [1 2 3 4]) #(u8!  1x2 [5 6])]
===end-group===

===start-group=== "linear algebra"
	--test-- "rref"
		--assert all [
			m: mx/rref mx/as-float #(i32! 3x2 [1 2 3  4 5 6])
			near? m #(f64! 3x2 [1.0 0.0 -1.0  0.0 1.0 2.0])
		]

	--test-- "determinant"
		--assert -2.0 = mx/determinant #(i32! 2x2 [1 2  3 4])
		--assert  1.0 = mx/determinant #(f64! 3x3 [1 0 0  0 1 0  0 0 1])
		--assert (abs -3.0 - mx/determinant #(i32! 3x3 [1 2 3  4 5 6  7 8 10])) < 1E-9
		--assert 1E-9 > abs mx/determinant #(i32! 3x3 [1 2 3  4 5 6  7 8 9])   ;; singular
		--assert error? try [mx/determinant #(i32! 3x2 [1 2 3 4 5 6])]

	--test-- "determinant does not modify its argument"
		m: #(i32! 2x2 [1 2 3 4])
		mx/determinant m
		--assert m == #(i32! 2x2 [1 2 3 4])

	--test-- "invert"
		--assert all [
			i: mx/invert #(f64! 2x2 [4 7  2 6])
			near? i #(f64! 2x2 [0.6 -0.7  -0.2 0.4])
			i/shape = 2x2
		]
		;; A * inv(A) = I
		--assert all [
			m: #(f64! 3x3 [2 1 1  1 3 2  1 0 0])
			near? (mx/matmul m mx/invert m) (mx/identity copy m)
		]
		--assert error? try [mx/invert #(i32! 3x2 [1 2 3 4 5 6])]

	--test-- "invert rejects a singular matrix"
		--assert error? try [mx/invert #(f64! 3x3 [1 2 3  4 5 6  7 8 9])]
		--assert error? try [mx/invert #(f64! 2x2 [1 2  2 4])]
		--assert error? try [mx/invert #(f64! 2x2 [0 0  0 0])]

	--test-- "solve"
		;;  2x +  y =  5
		;;   x + 3y = 10
		--assert all [
			x: mx/solve #(f64! 2x2 [2 1  1 3]) #(f64! 1x2 [5 10])
			near? x #(f64! 1x2 [1.0 3.0])
			x/shape = 1x2
		]
		--assert error? try [mx/solve #(f64! 3x2 [1 2 3 4 5 6]) #(f64! 1x2 [1 2])]
		--assert error? try [mx/solve #(f64! 2x2 [1 2 3 4])     #(f64! 1x3 [1 2 3])]
===end-group===

===start-group=== "COL"
	--test-- "col extracts a strided column"
		m: #(i32! 3x2 [1 2 3  4 5 6])
		--assert all [c: mx/col m 1  c == #(i32! 1x2 [1 4])  c/shape = 1x2]
		--assert all [c: mx/col m 2  c == #(i32! 1x2 [2 5])]
		--assert all [c: mx/col m 3  c == #(i32! 1x2 [3 6])]
		--assert m == #(i32! 3x2 [1 2 3  4 5 6])      ;; source untouched

	--test-- "col keeps the element type"
		--assert all [c: mx/col #(f64! 2x2 [1 2  3 4]) 2  c == #(f64! 1x2 [2.0 4.0])]
		--assert all [c: mx/col #(u8!  2x2 [1 2  3 4]) 1  c/element-type = 'uint8!]

	--test-- "col of a plain vector"
		;; a plain vector is one row, so every column is a single element
		--assert all [c: mx/col #(u8! [7 8 9]) 2  c == #(u8! [8])]

	--test-- "col and row agree on the transpose"
		m: #(i32! 3x2 [1 2 3  4 5 6])
		--assert all [
			a: mx/col m 2
			b: mx/transpose mx/row mx/transpose m 2
			a == b
		]

	--test-- "col range checks"
		--assert error? try [mx/col #(u8! 3x2 [1 2 3 4 5 6]) 0]
		--assert error? try [mx/col #(u8! 3x2 [1 2 3 4 5 6]) 4]
		--assert error? try [mx/col #(u8! 3x2 [1 2 3 4 5 6]) -1]
		--assert error? try [mx/col #(u8! []) 1]
===end-group===

===start-group=== "SWAP-COLS"
	--test-- "swap-cols modifies in place"
		--assert all [
			m: make vector! [u8! 3x2 [1 2 3  4 5 6]]
			same? m mx/swap-cols m 1 3
			m == #(u8! 3x2 [3 2 1  6 5 4])
			m/shape = 3x2
		]

	--test-- "swapping a column with itself is a no-op"
		--assert all [
			m: make vector! [u8! 3x2 [1 2 3  4 5 6]]
			mx/swap-cols m 2 2
			m == #(u8! 3x2 [1 2 3  4 5 6])
		]

	--test-- "two swaps restore the original"
		--assert all [
			m: make vector! [i32! 3x2 [1 2 3  4 5 6]]
			mx/swap-cols m 1 2
			mx/swap-cols m 1 2
			m == #(i32! 3x2 [1 2 3  4 5 6])
		]

	--test-- "swap-cols is the transpose of swap-rows"
		--assert all [
			a: make vector! [i32! 3x2 [1 2 3  4 5 6]]
			b: mx/transpose a
			mx/swap-cols a 1 3
			mx/swap-rows b 1 3
			a == mx/transpose b
		]

	--test-- "swap-cols range checks"
		--assert error? try [mx/swap-cols make vector! [u8! 3x2] 0 1]
		--assert error? try [mx/swap-cols make vector! [u8! 3x2] 1 4]
		--assert error? try [mx/swap-cols make vector! [u8! 3x2] -1 1]
===end-group===

===start-group=== "SUBMATRIX"
	--test-- "submatrix extracts a region"
		m: #(i32! 4x3 [1 2 3 4  5 6 7 8  9 10 11 12])
		--assert all [
			s: mx/submatrix m 2x2 2x2
			s == #(i32! 2x2 [6 7  10 11])
			s/shape = 2x2
		]
		--assert all [s: mx/submatrix m 1x1 4x3  s == m]
		--assert all [s: mx/submatrix m 1x1 1x1  s == #(i32! [1])]
		--assert m == #(i32! 4x3 [1 2 3 4  5 6 7 8  9 10 11 12])

	--test-- "submatrix degenerate regions match row and col"
		m: #(i32! 4x3 [1 2 3 4  5 6 7 8  9 10 11 12])
		--assert all [s: mx/submatrix m 1x2 4x1  s == mx/row m 2]
		--assert all [s: mx/submatrix m 3x1 1x3  s == mx/col m 3]

	--test-- "submatrix keeps the element type"
		--assert all [
			s: mx/submatrix #(f32! 2x2 [1 2  3 4]) 1x1 2x1
			s/element-type = 'float32!
		]

	--test-- "submatrix bounds checks"
		m: #(i32! 4x3 [1 2 3 4  5 6 7 8  9 10 11 12])
		--assert error? try [mx/submatrix m 0x1 2x2]      ;; origin below 1
		--assert error? try [mx/submatrix m 1x0 2x2]
		--assert error? try [mx/submatrix m 1x1 0x2]      ;; empty size
		--assert error? try [mx/submatrix m 1x1 2x0]
		--assert error? try [mx/submatrix m 4x1 2x1]      ;; runs off the right
		--assert error? try [mx/submatrix m 1x3 1x2]      ;; runs off the bottom
		--assert error? try [mx/submatrix m 1x1 5x3]
===end-group===

===start-group=== "SET-DIAGONAL"
	--test-- "set-diagonal from a number"
		--assert all [
			m: make vector! [i32! 3x3 [1 2 3  4 5 6  7 8 9]]
			same? m mx/set-diagonal m 0
			m == #(i32! 3x3 [0 2 3  4 0 6  7 8 0])
		]
		--assert all [
			m: make vector! [f64! 2x2 [9 9  9 9]]
			mx/set-diagonal m 1.5
			m == #(f64! 2x2 [1.5 9.0  9.0 1.5])
		]

	--test-- "set-diagonal with 1 is identity on a cleared matrix"
		--assert all [
			m: make vector! [u8! 3x3]
			mx/set-diagonal m 1
			m == mx/identity make vector! [u8! 3x3]
		]

	--test-- "set-diagonal from a vector"
		--assert all [
			m: make vector! [i32! 3x3 [1 1 1  1 1 1  1 1 1]]
			mx/set-diagonal m #(i32! [7 8 9])
			m == #(i32! 3x3 [7 1 1  1 8 1  1 1 9])
			(mx/diagonal m) == #(i32! [7 8 9])
		]

	--test-- "set-diagonal on a non-square matrix uses the shorter side"
		--assert all [
			m: make vector! [i32! 3x2 [1 1 1  1 1 1]]
			mx/set-diagonal m 0
			m == #(i32! 3x2 [0 1 1  1 0 1])
		]

	--test-- "set-diagonal argument checks"
		;; a vector source must match the element type
		--assert error? try [mx/set-diagonal make vector! [i32! 2x2] #(u8! [1 2])]
		;; ...and must be at least as long as the diagonal
		--assert error? try [mx/set-diagonal make vector! [i32! 3x3] #(i32! [1 2])]
		;; a longer source is fine -- the extra elements are ignored
		--assert all [
			m: make vector! [i32! 2x2]
			mx/set-diagonal m #(i32! [5 6 7 8])
			m == #(i32! 2x2 [5 0  0 6])
		]
===end-group===

===start-group=== "NORM"
	--test-- "Frobenius norm"
		--assert 5.0 = mx/norm #(i32! 2x1 [3 4])
		--assert 5.0 = mx/norm #(f64! 2x2 [3 0  0 4])
		--assert 0.0 = mx/norm #(u8! 2x2 [0 0  0 0])
		--assert 0.0 = mx/norm #(u8! [])
		--assert decimal? mx/norm #(i32! 2x2 [1 2 3 4])

	--test-- "max norm"
		--assert 4.0 = mx/norm/max #(i32! 2x1 [3 4])
		--assert 7.0 = mx/norm/max #(i32! 2x2 [1 -7  3 4])     ;; absolute value
		--assert 0.0 = mx/norm/max #(u8! [])

	--test-- "norm ignores the shape"
		--assert (mx/norm #(i32! 4x1 [1 2 3 4])) = (mx/norm #(i32! 2x2 [1 2  3 4]))

	--test-- "norm of the identity"
		;; sqrt of the order
		--assert 1E-9 > abs (mx/norm mx/identity make vector! [f64! 4x4]) - 2.0
===end-group===

===start-group=== "RANK"
	--test-- "rank of a full-rank matrix"
		--assert 3 = mx/rank #(f64! 3x3 [1 0 0  0 1 0  0 0 1])
		--assert 2 = mx/rank #(i32! 2x2 [1 2  3 4])
		--assert 3 = mx/rank #(i32! 3x3 [1 2 3  4 5 6  7 8 10])

	--test-- "rank of a singular matrix"
		;; third row is the first two combined
		--assert 2 = mx/rank #(i32! 3x3 [1 2 3  4 5 6  7 8 9])
		--assert 1 = mx/rank #(i32! 2x2 [1 2  2 4])
		--assert 0 = mx/rank #(i32! 2x2 [0 0  0 0])

	--test-- "rank of non-square matrices"
		--assert 2 = mx/rank #(i32! 3x2 [1 2 3  4 5 6])
		--assert 2 = mx/rank #(i32! 2x3 [1 2  3 4  5 6])
		--assert 1 = mx/rank #(i32! 3x2 [1 2 3  2 4 6])   ;; second row is a multiple

	--test-- "rank of degenerate inputs"
		--assert 0 = mx/rank #(u8! [])
		--assert 1 = mx/rank #(u8! [5])
		--assert 0 = mx/rank #(u8! [0])
		--assert 1 = mx/rank #(i32! [1 2 3])              ;; a plain vector is one row

	--test-- "rank agrees with determinant on singularity"
		--assert all [
			m: #(f64! 3x3 [1 2 3  4 5 6  7 8 9])
			3 > mx/rank m
			0.0 = mx/determinant m
			error? try [mx/invert m]
		]
		--assert all [
			m: #(f64! 3x3 [1 2 3  4 5 6  7 8 10])
			3 = mx/rank m
			0.0 <> mx/determinant m
		]
===end-group===

] ;end of matrix module text

===start-group=== "Explicit vector size"
	;@@ https://github.com/Oldes/Rebol3/issues/1266
	--test-- "explicit size has precedence over the number of values"
		--assert 1 = length? v: make vector! [integer! 32 1 [1 2]]
		--assert v = #(int32! [1])
		;; same as with image
		--assert 1 = length? make image! [1x1 #{000000000000}]
===end-group===

~~~end-file~~~
