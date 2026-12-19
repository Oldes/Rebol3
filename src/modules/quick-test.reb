Rebol [
	Title:   "Rebol simple testing framework"
	Name:    quick-test
	Type:    module
	Options: [delay]
	Version: 0.4.0
	Author:  ["Peter W A Wood" "Oldes"]
	File:    https://raw.githubusercontent.com/Oldes/Rebol3/master/src/modules/quick-test.reb
	Purpose: {
		A small test dialect. A test script loads it with `Needs: [quick-test]`,
		wraps its tests in ***start-run*** / ***end-run***/quit and so can be
		run by any Rebol3 (exits with 1 when an assertion failed).
	}
	Rights:  "Copyright (C) 2012-2026 Peter W A Wood, Oldes. All rights reserved."
	License: "BSD-3 - https://github.com/red/red/blob/master/BSD-3-License.txt"
	History: [
		0.4.0 "Oldes: moved to src/modules; --check--, --skip--, string details, ***end-run***/quit"
		0.3.0 "Oldes: modified to be as a Rebol3's module"
		0.2.0 "Peter's version, which he was using in Red development with some modifications by Oldes fo use with R3"
	]
	Exports: [
		***start-run***
		~~~start-file~~~
		===start-group===
		--test--
		--check--
		--skip--
		--red--
		--assert
		--assertf~=
		--assert-er
		===end-group===
		~~~end-file~~~
		***end-run***
	]
]

;- counters
qt-run-tests: 0
qt-run-asserts: 0
qt-run-passes: 0
qt-run-failures: 0
qt-run-incompatible: 0
qt-run-skipped: 0
qt-file-tests: 0
qt-file-asserts: 0
qt-file-passes: 0
qt-file-failures: 0
qt-file-incompatible: 0
qt-file-skipped: 0
qt-test-assert: 0

;- names
qt-run-name:
qt-file-name:
qt-group-name:
qt-test-name: none

;- group switches
qt-group-name-not-printed: true
qt-group?: false
qt-red-only: false

;-state
was-quiet: false

failes: copy ""
incomp: copy ""



qt-init-group: does [
	qt-group-name-not-printed: true
	qt-group?: false
	qt-group-name: ""
]

qt-init-run: does [
	qt-run-tests:
	qt-run-asserts:
	qt-run-passes:
	qt-run-failures:
	qt-run-incompatible:
	qt-run-skipped: 0
	clear failes
	clear incomp
	qt-init-group
]

qt-init-file: does [
	qt-file-tests:
	qt-file-asserts:
	qt-file-passes:
	qt-file-failures:
	qt-file-incompatible:
	qt-file-skipped: 0
	qt-init-group
]

start-run: func[
    title [any-string!]
][
	was-quiet: system/options/quiet
	system/options/quiet: true
	qt-init-run
	qt-run-name: title
	prin "^[[7m***Starting***^[[0m "
	print title
]

start-file: func [
	title [any-string!]
][
	qt-init-file
	prin "^[[7m~~~started test~~~^[[0m "
	print title
	qt-file-name: title
	qt-group?: false
]

start-group: func [
 	title [any-string!]
][
	print ["   group:" title]
	qt-group-name: title
	qt-group?: true
]

start-test: func [
	title [any-string!]
][
	print ["    test:" title]
	qt-test-name: title
	qt-test-assert: 0
	qt-file-tests: qt-file-tests + 1
	qt-red-only: false
]

as-red-only: does [
	qt-red-only: true
]

assert: func [
	"Passes when the assertion is TRUE; a string counts as a failure with its detail"
	assertion [logic! none! error! string!]
	/local detail
][
	qt-file-asserts: qt-file-asserts + 1
	qt-test-assert: qt-test-assert + 1
	either true = assertion [
		qt-file-passes: qt-file-passes + 1
	][
		either qt-red-only [
			qt-file-incompatible: qt-file-incompatible + 1
		][	qt-file-failures: qt-file-failures + 1]
		if qt-group? [
			if qt-group-name-not-printed [
				prin "===group=== "
				print qt-group-name
				qt-group-name-not-printed: false
				append either qt-red-only [incomp][failes] ajoin ["^/^/In group: " qt-group-name]
			]
		]
		detail: case [
			string? assertion [assertion]
			error?  assertion [mold/flat assertion]
		]
		prin "--test-- "
		prin [qt-test-name qt-test-assert]

		print either qt-red-only [
			append incomp ajoin ["^/^[[1;35mTest:^[[0m " qt-test-name " (" qt-test-assert #")"]
			"^[[1;35m not like Red********^[[0m"
		][
			append failes ajoin ["^/^[[1;31mFAIL:^[[0m " qt-test-name " (" qt-test-assert #")"]
			"^[[1;31m FAILED**************^[[0m"
		]
		if detail [
			print ["        " detail]
			append either qt-red-only [incomp][failes] ajoin ["^/      " detail]
		]
	]
]

check: func [
	"Starts a test which passes when the code block evaluates to TRUE"
	title [any-string!]
	code  [block!] "Anything else than TRUE is a failure; a string is its detail"
	/local result
][
	start-test title
	result: try code
	assert case [
		error?  :result [:result]
		logic?  :result [:result]
		string? :result [:result]
		'else [ajoin ["got " mold/flat/part :result 80]]
	]
	:result
]

skip-test: func [
	"Counts a test which cannot run here"
	title [any-string!]
][
	print ["    skip:" title]
	qt-file-skipped: qt-file-skipped + 1
]

assert-er: func[
	assertion [logic! none! error!]
][
	if error? assertion [
		if assertion/id = 'feature-na [ exit ]
		assertion = false
	]
	assert assertion
]

assertf~=: func[
	x         [decimal!]
	y         [decimal!]
	e         [decimal!]
	/local
		diff  [decimal!]
		e1    [decimal!]
		e2    [decimal!]
][
	;; calculate tolerance to use
	;;    as e * max (1, x, y)
	e1: either x > 0.0 [ x * e ][ e1: -1.0 * x * e ]
	e2: either y > 0.0 [ y * e ][ e2: -1.0 * y * e ]
	if e  > e1 [e1: e]
	if e1 > e2 [e2: e1]

	;; perform almost equal check
	diff: either x > y [ x - y ][ y - x ]
	assert diff < e2
]

end-group: does[
	qt-init-group
]

end-file: func [] [
	print ["^[[7m~~~finished test~~~^[[0m " qt-file-name]
	print-totals qt-file-tests
	             qt-file-asserts
	             qt-file-passes
	             qt-file-failures
	             qt-file-incompatible
	             qt-file-skipped
	print ""
	qt-add-file-totals
]

qt-add-file-totals: does [
	;; update run totals (and reset the file ones, so they are not added twice)
	qt-run-passes:   qt-run-passes + qt-file-passes
	qt-run-asserts:  qt-run-asserts + qt-file-asserts
	qt-run-failures: qt-run-failures + qt-file-failures
	qt-run-tests:    qt-run-tests + qt-file-tests
	qt-run-incompatible: qt-run-incompatible + qt-file-incompatible
	qt-run-skipped:  qt-run-skipped + qt-file-skipped
	qt-init-file
]

end-run: func [
	"Prints the run totals; returns the number of failed assertions"
	/quit "Quit with the exit code 1 when any assertion failed (0 otherwise)"
][
	;; tests used without ~~~start-file~~~ (or a file not ended) count too
	qt-add-file-totals
	system/options/quiet: was-quiet

	prin "^[[7m***Finished***^[[0m "
	print qt-run-name
	print-totals qt-run-tests
	             qt-run-asserts
	             qt-run-passes
	             qt-run-failures
	             qt-run-incompatible
	             qt-run-skipped

	if qt-run-failures <> 0 [
	prin "^/^/****************TEST FAILURES****************"
	print failes
	]
	if qt-run-incompatible <> 0 [
	prin "^/^/***********NOT COMPATIBLE WITH RED***********"
	print incomp
	]
	if quit [lib/quit/return either qt-run-failures > 0 [1][0]]
	qt-run-failures
]

print-totals: func [
	tests     [integer!]
	asserts   [integer!]
	passes    [integer!]
	failures  [integer!]
	incompat  [integer!]
	skipped   [integer!]
][
	prin  "  Number of Tests Performed:      "
	print tests
	prin  "  Number of Assertions Performed: "
	print asserts
	prin  "  Number of Assertions Passed:    "
	print passes
	prin  "  Number of Assertions Failed:    "
	print failures
	prin  "  Number of Assertions Red-diff:  "
	print incompat
	prin  "  Number of Tests Skipped:        "
	print skipped
]

;- exported functions used as a "test dialect"
***start-run***:   :start-run
~~~start-file~~~:  :start-file
===start-group===: :start-group
--test--:          :start-test
--check--:         :check
--skip--:          :skip-test
--red--:           :as-red-only
--assert:          :assert
--assertf~=:       :assertf~=
--assert-er:       :assert-er
===end-group===:   :end-group
~~~end-file~~~:    :end-file
***end-run***:     :end-run
