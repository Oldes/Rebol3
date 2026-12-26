Rebol [
	Title:   "Rebol simple testing framework"
	Name:    quick-test
	Type:    module
	Options: [delay]
	Version: 0.4.1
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
		0.4.1 @Oldes "Added `posix-host?`, `network-test?` and the --no-network option"
		0.4.0 "Oldes: moved to src/modules; --check--, --skip--, string details, ***end-run***/quit, new output"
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
		posix-host?
		network-test?
	]
]

;; True on all platforms with a Posix shell and tools (Linux, macOS, BSDs, Haiku...)
posix-host?: not find [Windows Wasm Amiga AmigaOS] system/platform

;- counters
qt-run-files: 0
qt-run-tests: 0
qt-run-failed-tests: 0
qt-run-asserts: 0
qt-run-passes: 0
qt-run-failures: 0
qt-run-incompatible: 0
qt-run-skipped: 0
qt-file-tests: 0
qt-file-failed-tests: 0
qt-file-asserts: 0
qt-file-passes: 0
qt-file-failures: 0
qt-file-incompatible: 0
qt-file-skipped: 0
qt-test-assert: 0

;- names
qt-run-start: none  ;; when the run started (for its time)
qt-run-name:
qt-file-name:
qt-group-name:
qt-test-name: none

;- group switches
qt-group?: false
qt-red-only: false

;-state
was-quiet: false
qt-test-open?: false   ;; a test was started and its result is not printed yet
qt-test-failed?: false

failes: copy ""
incomp: copy ""

;; Colors (plain text when the host has no ANSI helpers; they follow --no-color)
c-red:    any [select lib 'as-red    :form]
c-green:  any [select lib 'as-green  :form]
c-yellow: any [select lib 'as-yellow :form]
c-purple: any [select lib 'as-purple :form]
c-gray:   any [select lib 'as-gray   :form]

;; Raw ANSI codes (empty with --no-color) and a line across the terminal
qt-ansi: func [code [word!]][any [attempt [select system/options/ansi code] ""]]
qt-hline: func [
	/with char [char!] "Fill character (default: -)"
	/local cols
][
	;; the width is not reliable when the output is not a terminal (piped in CI or
	;; by CALL, where it may be 0), so 80 columns are used then
	cols: attempt [query system/ports/output 'window-cols]
	unless all [integer? cols cols > 20] [cols: 80]
	char: any [char #"-"]
	either any-function? select lib 'print-hline [
		lib/print-hline/with/width char cols - 1
	][	print append/dup copy "" char cols - 1 ]
]

qt-indent: does [either qt-group? ["    "]["  "]]

form-seconds: func [
	"Forms seconds with 3 decimals, like 1.050 s"
	value [decimal!] /local ms
][
	ms: to integer! round value * 1000
	ajoin [to integer! ms / 1000 #"." next form 1000 + remainder ms 1000 " s"]
]

count-of: func [n [integer!] word [string!]][ajoin [n SP word either n = 1 [""][#"s"]]]

form-error: func [
	"Forms an error as one line: its message, type and id"
	err [error!] /local text
][
	text: trim form err
	if find/match text "** " [text: skip text 3]
	text: copy/part text any [find text newline tail text]
	ajoin [text " (" err/type #"/" err/id #")"]
]

qt-script-file: func [
	"Returns the local path of the script which is being evaluated (from its header), or none"
	/local file
][
	all [
		object? system/script/header
		file? file: select system/script/header 'file
		to-local-file clean-path either #"/" = first file [file][
			join any [system/script/path what-dir] file
		]
	]
]

qt-close-test: does [
	;; a test's result is printed when the next one (or a group, file or run) starts
	if qt-test-open? [
		unless qt-test-failed? [print ajoin [qt-indent c-green "[ ok ]" SP qt-test-name]]
		qt-test-open?: false
	]
]

qt-where: does [
	ajoin collect [
		if qt-file-name  [keep qt-file-name keep " > "]
		if all [qt-group? not empty? qt-group-name] [keep qt-group-name keep " > "]
		keep any [qt-test-name "-"]
	]
]

qt-init-group: does [
	qt-group?: false
	qt-group-name: ""
]

qt-init-run: does [
	qt-run-files:
	qt-run-tests:
	qt-run-failed-tests:
	qt-run-asserts:
	qt-run-passes:
	qt-run-failures:
	qt-run-incompatible:
	qt-run-skipped: 0
	clear failes
	clear incomp
	qt-file-name: none
	qt-init-group
]

qt-init-file: does [
	qt-file-tests:
	qt-file-failed-tests:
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
	qt-run-start: now/precise
	print ajoin [lf c-yellow ajoin ["*** " title]]
]

start-file: func [
	title [any-string!]
	/local file
][
	qt-close-test
	qt-init-file
	qt-file-name: title
	qt-run-files: qt-run-files + 1
	print ajoin [
		lf c-yellow ajoin ["== " title]
		either file: qt-script-file [ajoin [SP c-gray file]][""]
	]
]

start-group: func [
	"Starts a group of tests (it also ends the previous one, so ===end-group=== is optional)"
 	title [any-string!]
][
	end-group
	print ajoin ["  " c-yellow ajoin ["-- " title]]
	qt-group-name: title
	qt-group?: true
]

start-test: func [
	title [any-string!]
][
	qt-close-test
	qt-test-name: title
	qt-test-assert: 0
	qt-file-tests: qt-file-tests + 1
	qt-red-only: false
	qt-test-open?: true
	qt-test-failed?: false
]

as-red-only: does [
	qt-red-only: true
]

assert: func [
	"Passes when the assertion is TRUE; a string counts as a failure with its detail"
	assertion [logic! none! error! string!]
	/local detail where
][
	qt-file-asserts: qt-file-asserts + 1
	qt-test-assert: qt-test-assert + 1
	either true = assertion [
		qt-file-passes: qt-file-passes + 1
	][
		either qt-red-only [
			qt-file-incompatible: qt-file-incompatible + 1
		][
			qt-file-failures: qt-file-failures + 1
			unless qt-test-failed? [qt-file-failed-tests: qt-file-failed-tests + 1]
		]
		qt-test-failed?: true
		detail: case [
			string? assertion [assertion]
			error?  assertion [form-error assertion]
		]
		where: ajoin [qt-where " #" qt-test-assert]
		print ajoin [
			qt-indent
			either qt-red-only [c-purple "[diff]"][c-red "[FAIL]"]
			SP any [qt-test-name "-"] c-gray ajoin [" #" qt-test-assert]
		]
		if detail [print ajoin [qt-indent "       " c-gray detail]]
		append either qt-red-only [incomp][failes] ajoin [
			"^/    " where
			either detail [ajoin ["^/        " detail]][""]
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
	qt-close-test
	:result
]

skip-test: func [
	"Counts a test which cannot run here"
	title [any-string!]
][
	qt-close-test
	print ajoin [qt-indent c-purple "[skip]" SP title]
	qt-file-skipped: qt-file-skipped + 1
]

;; Scripts evaluated with the `--no-network` argument skip tests which need a network.
no-network?: did find any [system/options/args []] "--no-network"

network-test?: func [
	"Returns TRUE when tests using a network are allowed, else reports them as skipped"
	title [any-string!] "What is skipped"
][
	if no-network? [skip-test join title " (--no-network)"]
	not no-network?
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
	qt-close-test
	qt-init-group
]

form-totals: func [
	"Forms a summary of test counts"
	tests failed skipped asserts failures incompat
	/plain "Without colors"
	/local red green purple gray
][
	set [red green purple gray] reduce either plain [
		[:form :form :form :form]
	][	[:c-red :c-green :c-purple :c-gray] ]
	ajoin [
		count-of tests "test" ": "
		green ajoin [tests - failed " passed"]
		", " either failed > 0 [red ajoin [failed " failed"]][ajoin [failed " failed"]]
		either skipped > 0 [ajoin [", " purple ajoin [skipped " skipped"]]][""]
		either incompat > 0 [ajoin [", " purple ajoin [incompat " not like Red"]]][""]
		gray ajoin [" (" count-of asserts "assertion" ", " failures " failed)"]
	]
]

end-file: func [] [
	qt-close-test
	;; inverse colors, so the end of a file is easy to find
	print ajoin [
		qt-ansi 'invert
		qt-ansi either qt-file-failures > 0 ['bright-red]['bright-green]
		" == " qt-file-name ": "
		form-totals/plain qt-file-tests qt-file-failed-tests qt-file-skipped
		                  qt-file-asserts qt-file-failures qt-file-incompatible
		SP qt-ansi 'reset
	]
	qt-hline
	qt-add-file-totals
	qt-file-name: none
]

qt-add-file-totals: does [
	;; update run totals (and reset the file ones, so they are not added twice)
	qt-run-passes:   qt-run-passes + qt-file-passes
	qt-run-asserts:  qt-run-asserts + qt-file-asserts
	qt-run-failures: qt-run-failures + qt-file-failures
	qt-run-tests:    qt-run-tests + qt-file-tests
	qt-run-failed-tests: qt-run-failed-tests + qt-file-failed-tests
	qt-run-incompatible: qt-run-incompatible + qt-file-incompatible
	qt-run-skipped:  qt-run-skipped + qt-file-skipped
	qt-init-file
]

end-run: func [
	"Prints the run totals; returns the number of failed assertions"
	/quit "Quit with the exit code 1 when any assertion failed (0 otherwise)"
	/local failed? time w num
][
	qt-close-test
	;; tests used without ~~~start-file~~~ (or a file not ended) count too
	qt-add-file-totals
	system/options/quiet: was-quiet
	failed?: qt-run-failures > 0
	;; the counts are right aligned
	w: length? form max qt-run-files max qt-run-tests qt-run-asserts
	num: func [n][head insert/dup form n SP w - length? form n]

	;; details first, so the summary is the last thing in a log
	if failed? [
		print ajoin [lf c-red "Failed:" failes]
	]
	if qt-run-incompatible <> 0 [
		print ajoin [lf c-purple "Not like Red:" incomp]
	]
	print ""
	qt-hline/with #"="
	print ajoin [
		qt-ansi 'invert
		qt-ansi either failed? ['bright-red]['bright-green]
		" *** " any [qt-run-name "Tests"] ": " either failed? ["FAILED"]["PASSED"] SP
		qt-ansi 'reset
	]
	if qt-run-files > 0 [
		print ajoin ["  Files:      " num qt-run-files]
	]
	print ajoin [
		"  Tests:      " num qt-run-tests "  ("
		c-green ajoin [qt-run-tests - qt-run-failed-tests " passed"] ", "
		either qt-run-failed-tests > 0 [c-red ajoin [qt-run-failed-tests " failed"]][ajoin [qt-run-failed-tests " failed"]]
		either qt-run-skipped > 0 [ajoin [", " c-purple ajoin [qt-run-skipped " skipped"]]][""]
		")"
	]
	print ajoin [
		"  Assertions: " num qt-run-asserts "  ("
		c-green ajoin [qt-run-passes " passed"] ", "
		either failed? [c-red ajoin [qt-run-failures " failed"]][ajoin [qt-run-failures " failed"]]
		either qt-run-incompatible > 0 [ajoin [", " c-purple ajoin [qt-run-incompatible " not like Red"]]][""]
		")"
	]
	if qt-run-start [
		time: to decimal! difference now/precise qt-run-start
		print ajoin [
			"  Time:       "
			either time < 60 [form-seconds time][round/to to time! time 0:0:1]
		]
	]
	qt-hline/with #"="
	if quit [lib/quit/return either failed? [1][0]]
	qt-run-failures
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
