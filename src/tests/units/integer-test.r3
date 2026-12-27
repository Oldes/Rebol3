Rebol [
	Title:   "Rebol3 integer test script"
	Author:  "Oldes, Peter W A Wood"
	File: 	 %integer-test.r3
	Tabs:	 4
	Needs:   quick-test
	type:    private
]

~~~start-file~~~ "integer"

===start-group=== "max/min"
	--test-- "max"
		--assert  3 == max  3 1
		--assert  3 == max  3 1.0
		--assert  3 == max  3 $1
	--test-- "min"
		--assert -3 == min -3 2
		--assert -3 == min -3 1.0
		--assert -3 == min -3 $1
===end-group===

===start-group=== "shift"
	--test-- "shift native"
		;@@ https://github.com/Oldes/Rebol-issues/issues/1125
		;@@ https://github.com/Oldes/Rebol-issues/issues/1310
		m: to-integer #{8000 0000 0000 0000}
		--assert  0 = shift 0 0
		--assert  0 = shift 0 1
		--assert  0 = shift 0 63
		--assert  0 = shift 0 -1
		--assert  1 = shift 1 0
		--assert  2 = shift 1 1
		--assert  error? try [shift 1 63]
		--assert  error? try [shift 1 64]
		--assert  0 = shift 1 -1
		--assert -1 = shift m -63
		--assert -1 = shift m -64
		--assert  m = shift/logical 1 63 ; same as above
		--assert  1 = shift/logical m -63
		--assert  0 = shift/logical m -64

	--test-- "shift-op-left"
		--assert 2 << 3 = 16
		--assert 1 <<  0 = 1
		--assert 1 <<  1 = 2
		--assert 1 << 64 = 1
		--assert 1 << 65 = 2
		--assert #{8000000000000000} = to-binary ((to-integer #{4000000000000000}) << 1)
	--test-- "shift-op-right"
		--assert 1024 >> 1 = 512
		--assert 2 >> 0 = 2
		--assert 2 >> 1 = 1
		--assert 2 >> 2 = 0
		--assert 2 >> 3 = 0

	--test-- "shift overflow"
		;@@ https://github.com/Oldes/Rebol-issues/issues/2067
		--assert -9223372036854775808 = shift/logical 1 63
		--assert error? try [shift 1 63] ; overflow
		--assert 0 = shift 1 -100

===end-group===


===start-group=== "gcd/lcm"
	--test-- "gcd"
		--assert  6 = gcd 54 24
		--assert  6 = gcd 24 54
		--assert  3 = gcd 0 3
		--assert  3 = gcd 3 0
		--assert  3 = gcd 21 -48
	--test-- "lcm"
		--assert 36 = lcm 12 18
		--assert 36 = lcm 18 12
		--assert  0 = lcm 0 1
		--assert  0 = lcm 1 0
		--assert  0 = lcm 0 0

===end-group===


===start-group=== "multiply"
	--test-- "0 * 1"
		i: 0
		j: 1
		--assert strict-equal? 0 0 * 1
		--assert strict-equal? 0 multiply 0 1
		--assert strict-equal? 0 i * j
		--assert strict-equal? 0 multiply i j

	--test-- "0 * -1"
		i: 0
		j: -1
		--assert strict-equal? 0 0 * -1
		--assert strict-equal? 0 multiply 0 -1
		--assert strict-equal? 0 i * j
		--assert strict-equal? 0 multiply i j

	--test-- "0 * -2147483648"
		i: 0
		j: -2147483648
		--assert strict-equal? 0 0 * -2147483648
		--assert strict-equal? 0 multiply 0 -2147483648
		--assert strict-equal? 0 i * j
		--assert strict-equal? 0 multiply i j

	--test-- "0 * 2147483647"
		i: 0
		j: 2147483647
		--assert strict-equal? 0 0 * 2147483647
		--assert strict-equal? 0 multiply 0 2147483647
		--assert strict-equal? 0 i * j
		--assert strict-equal? 0 multiply i j

	--test-- "0 * 65536"
		i: 0
		j: 65536
		--assert strict-equal? 0 0 * 65536
		--assert strict-equal? 0 multiply 0 65536
		--assert strict-equal? 0 i * j
		--assert strict-equal? 0 multiply i j

	--test-- "0 * 256"
		i: 0
		j: 256
		--assert strict-equal? 0 0 * 256
		--assert strict-equal? 0 multiply 0 256
		--assert strict-equal? 0 i * j
		--assert strict-equal? 0 multiply i j

	--test-- "0 * 16777216"
		i: 0
		j: 16777216
		--assert strict-equal? 0 0 * 16777216
		--assert strict-equal? 0 multiply 0 16777216
		--assert strict-equal? 0 i * j
		--assert strict-equal? 0 multiply i j

	--test-- "1 * -1"
		i: 1
		j: -1
		--assert strict-equal? -1 1 * -1
		--assert strict-equal? -1 multiply 1 -1
		--assert strict-equal? -1 i * j
		--assert strict-equal? -1 multiply i j

	--test-- "1 * -2147483648"
		i: 1
		j: -2147483648
		--assert strict-equal? -2147483648 1 * -2147483648
		--assert strict-equal? -2147483648 multiply 1 -2147483648
		--assert strict-equal? -2147483648 i * j
		--assert strict-equal? -2147483648 multiply i j

	--test-- "1 * 2147483647"
		i: 1
		j: 2147483647
		--assert strict-equal? 2147483647 1 * 2147483647
		--assert strict-equal? 2147483647 multiply 1 2147483647
		--assert strict-equal? 2147483647 i * j
		--assert strict-equal? 2147483647 multiply i j

	--test-- "1 * 65536"
		i: 1
		j: 65536
		--assert strict-equal? 65536 1 * 65536
		--assert strict-equal? 65536 multiply 1 65536
		--assert strict-equal? 65536 i * j
		--assert strict-equal? 65536 multiply i j

	--test-- "1 * 256"
		i: 1
		j: 256
		--assert strict-equal? 256 1 * 256
		--assert strict-equal? 256 multiply 1 256
		--assert strict-equal? 256 i * j
		--assert strict-equal? 256 multiply i j

	--test-- "1 * 16777216"
		i: 1
		j: 16777216
		--assert strict-equal? 16777216 1 * 16777216
		--assert strict-equal? 16777216 multiply 1 16777216
		--assert strict-equal? 16777216 i * j
		--assert strict-equal? 16777216 multiply i j

	--test-- "-1 * -2147483648"
		i: -1
		j: -2147483648
		--assert strict-equal? 2147483648 -1 * -2147483648
		--assert strict-equal? 2147483648 multiply -1 -2147483648
		--assert strict-equal? 2147483648 i * j
		--assert strict-equal? 2147483648 multiply i j

	--test-- "-1 * 2147483647"strict-equal? 
		i: -1
		j: 2147483647
		--assert strict-equal? -2147483647 -1 * 2147483647
		--assert strict-equal? -2147483647 multiply -1 2147483647
		--assert strict-equal? -2147483647 i * j
		--assert strict-equal? -2147483647 multiply i j

	--test-- "-1 * 65536"
		i: -1
		j: 65536
		--assert strict-equal? -65536 -1 * 65536
		--assert strict-equal? -65536 multiply -1 65536
		--assert strict-equal? -65536 i * j
		--assert strict-equal? -65536 multiply i j

	--test-- "-1 * 256"
		i: -1
		j: 256
		--assert strict-equal? -256 -1 * 256
		--assert strict-equal? -256 multiply -1 256
		--assert strict-equal? -256 i * j
		--assert strict-equal? -256 multiply i j

	--test-- "-1 * 16777216"
		i: -1
		j: 16777216
		--assert strict-equal? -16777216 -1 * 16777216
		--assert strict-equal? -16777216 multiply -1 16777216
		--assert strict-equal? -16777216 i * j
		--assert strict-equal? -16777216 multiply i j

	--test-- "-2147483648 * 2147483647"
		i: -2147483648
		j: 2147483647
		--assert strict-equal? -4611686016279904256 -2147483648 * 2147483647
		--assert strict-equal? -4611686016279904256 multiply -2147483648 2147483647
		--assert strict-equal? -4611686016279904256 i * j
		--assert strict-equal? -4611686016279904256 multiply i j

	--test-- "-2147483648 * 65536"
		i: -2147483648
		j: 65536
		--assert strict-equal? -140737488355328 -2147483648 * 65536
		--assert strict-equal? -140737488355328 multiply -2147483648 65536
		--assert strict-equal? -140737488355328 i * j
		--assert strict-equal? -140737488355328 multiply i j

	--test-- "-2147483648 * 256"
		i: -2147483648
		j: 256
		--assert strict-equal? -549755813888 -2147483648 * 256
		--assert strict-equal? -549755813888 multiply -2147483648 256
		--assert strict-equal? -549755813888 i * j
		--assert strict-equal? -549755813888 multiply i j

	--test-- "-2147483648 * 16777216"
		i: -2147483648
		j: 16777216
		--assert strict-equal? -36028797018963968 -2147483648 * 16777216
		--assert strict-equal? -36028797018963968 multiply -2147483648 16777216
		--assert strict-equal? -36028797018963968 i * j
		--assert strict-equal? -36028797018963968 multiply i j

	--test-- "2147483647 * 65536"
		i: 2147483647
		j: 65536
		--assert strict-equal? 140737488289792 2147483647 * 65536
		--assert strict-equal? 140737488289792 multiply 2147483647 65536
		--assert strict-equal? 140737488289792 i * j
		--assert strict-equal? 140737488289792 multiply i j

	--test-- "2147483647 * 256"
		i: 2147483647
		j: 256
		--assert strict-equal? 549755813632 2147483647 * 256
		--assert strict-equal? 549755813632 multiply 2147483647 256
		--assert strict-equal? 549755813632 i * j
		--assert strict-equal? 549755813632 multiply i j

	--test-- "2147483647 * 16777216"
		i: 2147483647
		j: 16777216
		--assert strict-equal? 36028797002186752 2147483647 * 16777216
		--assert strict-equal? 36028797002186752 multiply 2147483647 16777216
		--assert strict-equal? 36028797002186752 i * j
		--assert strict-equal? 36028797002186752 multiply i j

	--test-- "65536 * 256"
		i: 65536
		j: 256
		--assert strict-equal? 16777216 65536 * 256
		--assert strict-equal? 16777216 multiply 65536 256
		--assert strict-equal? 16777216 i * j
		--assert strict-equal? 16777216 multiply i j

	--test-- "65536 * 16777216"
		i: 65536
		j: 16777216
		--assert strict-equal? 1099511627776 65536 * 16777216
		--assert strict-equal? 1099511627776 multiply 65536 16777216
		--assert strict-equal? 1099511627776 i * j
		--assert strict-equal? 1099511627776 multiply i j

	--test-- "256 * 16777216"
		i: 256
		j: 16777216
		--assert strict-equal? 4294967296 256 * 16777216
		--assert strict-equal? 4294967296 multiply 256 16777216
		--assert strict-equal? 4294967296 i * j
		--assert strict-equal? 4294967296 multiply i j

===end-group===


===start-group=== "integer to binary conversion"
	--test-- "issue-550"
	;@@ https://github.com/Oldes/Rebol-issues/issues/550
		--assert #{0000000000000001} = to binary! 1
		--assert #{00000000000000FF} = to binary! 255
		--assert #{0000000000000100} = to binary! 256
		--assert #{FFFFFFFFFFFFFFFF} = to binary! -1
		--assert #{FFFFFFFFFFFFFFFE} = to binary! -2
===end-group===


===start-group=== "++ & --"
	--test-- "++ and -- integer!"
	;@@ https://github.com/Oldes/Rebol-issues/issues/554
		a: 1
		--assert 1 = ++ a
		--assert 2 = -- a
		--assert 1 = a

===end-group===


===start-group=== "Division of the minimal integer by -1"
	;; the result does not fit into 64 bits; it was crashing with a floating point exception
	--test-- "integer-divide"
		imin: -9223372036854775808
		--assert all [error? e: try [imin // -1] e/id = 'overflow]
		--assert all [error? e: try [integer-divide imin -1] e/id = 'overflow]
		--assert  9223372036854775807 == (imin + 1 // -1)
		--assert -9223372036854775808 == (imin // 1)
		--assert  4611686018427387904 == (imin // -2)
	--test-- "mod / modulo"
		--assert 0 == mod imin -1
		--assert 0 == modulo imin -1
		--assert 0 == modulo/floor imin -1
		--assert 0 == (imin %% -1)
		--assert 0 == (imin % -1)
	--test-- "other divisors are not affected"
		--assert -2 == mod imin 3
		--assert  1 == modulo imin 3
		--assert  0 == modulo 5 -1
		--assert -5 == (5 // -1)
===end-group===


===start-group=== "Integer division with decimals out of the integer range"
	--test-- "out of range"
		;; it was returning a wrong value
		foreach code [
			[1e30 // 2]
			[-1e30 // 2]
			[1e30 // -1]
			[1e30% // 2]
			[2 // 1e30]
			[9223372036854775807.0 // 1] ;; it is 2 ** 63 as a decimal
			[1.#INF // 1]
			[1 // -1.#INF]
			[1.#NaN // 1]
			[integer-divide 1e30 2]
		][
			--assert all [error? e: try code  e/id = 'overflow]
		]
	--test-- "in range"
		--assert  2 == (23.9 // 10.9)
		--assert -2 == (-23.9 // 10)
		--assert  2 == (250% // 1)
		--assert 9223372036854774784 == (9223372036854774784.0 // 1)
		--assert -9223372036854775808 == (-9223372036854775808.0 // 1)
		--assert all [error? e: try [10 // 0.5] e/id = 'zero-divide]
===end-group===


===start-group=== "integer-divide"
	--test-- "integer-divide"
		--assert 2 == integer-divide 23 10
		--assert 2 == integer-divide 23.5 10
		--assert 2 == integer-divide 23 10.5
		--assert all [error? e: try [integer-divide 2 0] e/id = 'zero-divide]

	--test-- "//"
		--assert 2 == (23 // 10)
		--assert 2 == (23.5 // 10)
		--assert 2 == (23 // 10.5)
		--assert all [error? e: try [2 // 0] e/id = 'zero-divide]
===end-group===


===start-group=== "integer issues"
	--test-- "issue-502"
	;@@ https://github.com/Oldes/Rebol-issues/issues/502
		--assert error? e: try [set 1 1]
		--assert e/id = 'expect-arg

	--test-- "issue-126"
	;@@ https://github.com/Oldes/Rebol-issues/issues/126
		--assert error? try [to integer! "11111111111111111111111"]

	--test-- "issue-260"
	;@@ https://github.com/Oldes/Rebol-issues/issues/260
		--assert not same? 97 #"a"


	--test-- "issue-288"
	;@@ https://github.com/Oldes/Rebol-issues/issues/288
		--assert all [
			error? e: try [1 + "2"]
			e/id = 'expect-arg
		]

	--test-- "issue-569"
	;@@ https://github.com/Oldes/Rebol-issues/issues/569
		--assert not strict-equal? 1 $1
		
===end-group===


===start-group=== "RANDOM integer!"
	--test-- "Random range"
	;@@ https://github.com/Oldes/Rebol-issues/issues/1053
		two-to-62: to integer! 2 ** 62
		a: (to integer! #{7ffffffffffffffe}) / 3
		b: two-to-62 - a
		count: 10000
		random/seed 0
		f: 0
		loop count [if (random a) <= b [f: f + 1]]
		--assert (b / a) = round/to (f / count) 0.1

	--test-- "random max integer"
		--assert positive? random 0#7FFFFFFFFFFFFFFF
		--assert positive? random/secure 0#7FFFFFFFFFFFFFFF
	--test-- "random min integer"
		--assert negative? random 0#8000000000000000
		--assert negative? random/secure 0#8000000000000000
	--test-- "random -1 (0#FFFFFFFFFFFFFFFF)"
		--assert -1 = random 0#FFFFFFFFFFFFFFFF
	--test-- "random above 62-bit range produces high values"
		--assert loop 100 [if (random 0#7FFFFFFFFFFFFFFF) > 0#4000000000000000 [break/return true] false]
	--test-- "random just above 62-bit stays in range"
		--assert loop 1000 [
			x: random 0#4000000000000001
			if any [x < 1 x > 0#4000000000000001] [break/return false]
			true
		]
	--test-- "random large range is reproducible with seed"
		random/seed 1 a: random 0#7FFFFFFFFFFFFFFF
		random/seed 1 b: random 0#7FFFFFFFFFFFFFFF
		--assert a = b
===end-group===


===start-group=== "PRIME?"
	--test-- "prime?"
		--assert not prime? 42
		--assert prime? 43
		--assert prime? 99'504'028'301'131
===end-group===

===start-group=== "factorial"
	--test-- "factorial"
		--assert error? try [factorial -1]
		--assert 1 == factorial 0
		--assert 1 == factorial 1
		--assert 2 == factorial 2
		--assert 6 == factorial 3
		--assert 2432902008176640000 == factorial 20
		--assert 7.25741561530799e306 = factorial 170
		--assert error? try [factorial 171]
===end-group===

===start-group=== "Integer overflow boundaries"
	max-i64: 9223372036854775807
	min-i64: -9223372036854775807 - 1
	--test-- "i64 add overflow"
		--assert max-i64 = (max-i64 - 1 + 1)
		--assert error? try [max-i64 + 1]
		--assert error? try [min-i64 + -1]
		--assert -1 = (max-i64 + min-i64)
	--test-- "i64 sub overflow"
		--assert min-i64 = (-9223372036854775807 - 1)
		--assert error? try [min-i64 - 1]
		--assert error? try [max-i64 - -1]
		--assert error? try [0 - min-i64]
		--assert max-i64 = (-1 - min-i64)
	--test-- "i64 mul overflow"
		--assert min-i64 = (min-i64 * 1)
		--assert min-i64 = (1 * min-i64)
		--assert error? try [min-i64 * -1]
		--assert error? try [-1 * min-i64]
		--assert error? try [min-i64 * 2]
		--assert min-i64 = (4294967296 * -2147483648)
		--assert min-i64 = (-4294967296 * 2147483648)
		--assert error? try [4294967296 * 2147483648]
		--assert error? try [-4294967296 * -2147483648]
		--assert 9223372030926249001 = (3037000499 * 3037000499)
		--assert error? try [3037000500 * 3037000500]
		--assert error? try [-3037000500 * 3037000500]
		--assert 0 = (min-i64 * 0)
===end-group===

===start-group=== "mold/form"
	;; Form_Int_Len writes two digits at a time; these pin its output at
	;; every digit count boundary and at both ends of the 64-bit range.
	--test-- "mold integer"
		--assert "0" == mold 0
		--assert "-1" == mold -1
		--assert "9" == mold 9
		--assert "10" == mold 10
		--assert "-10" == mold -10
		--assert "99" == mold 99
		--assert "100" == mold 100
		--assert "101" == mold 101
		--assert "-100" == mold -100
		--assert "9223372036854775807" == mold 9223372036854775807
		--assert "-9223372036854775808" == mold -9223372036854775808
	--test-- "mold integer at powers of 10"
		n: 1
		repeat i 18 [
			--assert (ajoin ["1" append/dup copy "" #"0" i]) == mold n: n * 10
			--assert (append/dup copy "" #"9" i) == mold n - 1
			--assert (ajoin ["-1" append/dup copy "" #"0" i]) == mold negate n
		]
	--test-- "form integer"
		--assert "123456789" == form 123456789
		--assert "-987654321" == form -987654321
		--assert "1234567890123" == to string! 1234567890123
	--test-- "integers formed inside other values"
		--assert "a-12b" == ajoin ["a" -12 "b"]
		--assert "[1 -22 333]" == mold [1 -22 333]
		--assert "1.22.255" == mold 1.22.255
		--assert "9-Feb-2000" == mold 9-Feb-2000
		--assert "1-Jan-2000/10:00-10:30" == mold 1-Jan-2000/10:00-10:30
		--assert "1.0e-20" == mold 1e-20
		--assert "1.0e100" == mold 1e100
===end-group===

===start-group=== "Integer out of the 64-bit range"
	;@@ https://github.com/Oldes/Rebol3/issues/1307
	--test-- "it is an error, not a clamped value"
		--assert error? transcode/one/error "9999999999999999999"
		--assert error? transcode/one/error "-9999999999999999999"
		--assert error? transcode/one/error "9223372036854775808"
		--assert error? transcode/one/error "-9223372036854775809"
		--assert error? try [to integer! "9999999999999999999"]
	--test-- "limits are still valid"
		--assert 0#7FFFFFFFFFFFFFFF == transcode/one "9223372036854775807"
		--assert 0#8000000000000000 == transcode/one "-9223372036854775808"
===end-group===

~~~end-file~~~
