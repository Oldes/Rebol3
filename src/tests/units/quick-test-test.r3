Rebol [
	Title:   "Rebol3 quick-test module test script"
	Author:  "Oldes"
	File: 	 %quick-test-test.r3
	Tabs:	 4
	Needs:   quick-test
	type:    private
]

~~~start-file~~~ "quick-test module"

;; Each test runs a small test script in a new Rebol process, so it has its
;; own counters and its exit code can be checked.
qt-file: clean-path %../../modules/quick-test.reb
qt-dir:  clean-path %tmp-quick-test/
qt-out:  copy ""
qt-err:  copy ""
make-dir qt-dir

qt-run: func [
	"Runs a test script in a new Rebol process; returns its exit code"
	body [string!]
	/modules "Load quick-test by name (Needs) from this modules dir"
	dir [file!]
	/args "Script's command-line arguments"
	str [string!]
	/local test
][
	write test: join qt-dir %test.r3 either modules [
		ajoin ["Rebol [Needs: [quick-test]]^/" body]
	][	ajoin ["Rebol []^/import " mold qt-file lf body] ]
	clear qt-out
	clear qt-err
	;; the test must be the top-level script: a script evaluated by DO does
	;; not pass its QUIT code on (so no launcher script is used)
	call/shell/output/error/input ajoin [
		to-local-file system/options/boot
		" --no-color"  ;; the output is checked as plain text
		;; the modules dir must be set before the test script's header is processed
		either modules [ajoin [{ --do "system/options/modules: } mold dir {"}]][""]
		#" " to-local-file test
		either args [join #" " str][""]
	] qt-out qt-err none
]
has?: func [text [string!]][did find qt-out text]

===start-group=== "Exit code (***end-run***/quit)"
	--test-- "all passed"
		--assert 0 = qt-run {***start-run*** "r" --check-- "a" [true] ***end-run***/quit}
	--test-- "a failed assertion"
		--assert 1 = qt-run {***start-run*** "r" --check-- "a" [false] ***end-run***/quit}
	--test-- "without /quit the failures are returned"
		--assert 0 = qt-run {
			***start-run*** "r"
			--test-- "t" --assert false --assert none
			print ["failures:" ***end-run***]
		}
		--assert has? "failures: 2"
	--test-- "file totals are added to the run"
		--assert 0 = qt-run {
			***start-run*** "r"
			~~~start-file~~~ "f1" --check-- "a" [false] ~~~end-file~~~
			~~~start-file~~~ "f2" --check-- "b" [true]  ~~~end-file~~~
			print ["failures:" ***end-run***]
		}
		--assert has? "failures: 1"
	--test-- "tests outside of a file count too"
		--assert 0 = qt-run {
			***start-run*** "r"
			~~~start-file~~~ "f" --check-- "a" [false] ~~~end-file~~~
			--check-- "b" [false]
			print ["failures:" ***end-run***]
		}
		--assert has? "failures: 2"
===end-group===

===start-group=== "--check--"
	--test-- "true passes"
		--assert 0 = qt-run {***start-run*** "r" --check-- "a" [1 = 1] ***end-run***/quit}
	--test-- "a string is a failure with its detail"
		--assert 1 = qt-run {***start-run*** "r" --check-- "a" ["the detail"] ***end-run***/quit}
		--assert has? "the detail"
	--test-- "an error is a failure"
		--assert 1 = qt-run {***start-run*** "r" --check-- "a" [1 / 0] ***end-run***/quit}
		--assert has? "zero-divide"
	--test-- "other value is a failure"
		--assert 1 = qt-run {***start-run*** "r" --check-- "a" [42] ***end-run***/quit}
		--assert has? "got 42"
	--test-- "returns the result"
		--assert 0 = qt-run {***start-run*** "r" print ["result:" mold --check-- "a" ["x"]] ***end-run***}
		--assert has? {result: "x"}
	--test-- "detail in the failure summary"
		--assert 1 = qt-run {***start-run*** "r" --check-- "a" ["the detail"] ***end-run***/quit}
		--assert has? "^/Failed:^/    a #1^/        the detail^/"
===end-group===

===start-group=== "--assert"
	--test-- "a string is a failure with its detail"
		--assert 1 = qt-run {***start-run*** "r" --test-- "t" --assert "why" ***end-run***/quit}
		--assert has? "why"
	--test-- "none is a failure"
		--assert 1 = qt-run {***start-run*** "r" --test-- "t" --assert none ***end-run***/quit}
===end-group===

===start-group=== "--skip--"
	--test-- "skipped tests are counted, not failed"
		--assert 0 = qt-run {***start-run*** "r" ~~~start-file~~~ "f" --skip-- "s" ~~~end-file~~~ ***end-run***/quit}
		--assert has? "0 tests: 0 passed, 0 failed, 1 skipped"
===end-group===

===start-group=== "Output"
	--test-- "test results"
		--assert 1 = qt-run {
			***start-run*** "r"
			~~~start-file~~~ "f"
			===start-group=== "g"
				--test-- "passes" --assert true
				--check-- "fails" ["why"]
				--skip-- "skipped"
			===end-group===
			--check-- "outside a group" [true]
			~~~end-file~~~
			***end-run***/quit
		}
		--assert has? "^/== f^/  -- g^/    [ ok ] passes^/    [FAIL] fails #1^/           why^/    [skip] skipped^/  [ ok ] outside a group^/"
		--assert has? "^/ == f: 3 tests: 2 passed, 1 failed, 1 skipped (3 assertions, 1 failed)"
		--assert has? "^/  Tests:      3  (2 passed, 1 failed, 1 skipped)^/  Assertions: 3  (2 passed, 1 failed)^/"
		--assert has? "^/Failed:^/    f > g > fails #1^/        why^/"
	--test-- "a group ends the previous one"
		--assert 1 = qt-run {
			~~~start-file~~~ "f"
			===start-group=== "g1" --check-- "a" [true]
			===start-group=== "g2" --check-- "b" ["why"]
			~~~end-file~~~
			~~~start-file~~~ "f2" --check-- "c" [true] ~~~end-file~~~
			***end-run***/quit
		}
		--assert has? "^/  -- g1^/    [ ok ] a^/  -- g2^/    [FAIL] b #1^/"
		--assert has? "    f > g2 > b #1"
		;; a new file starts without a group
		--assert has? "^/== f2^/  [ ok ] c^/"
	--test-- "a line ends a file"
		--assert 0 = qt-run {~~~start-file~~~ "f" --check-- "a" [true] ~~~end-file~~~}
		--assert has? " == f: 1 test: 1 passed, 0 failed (1 assertion, 0 failed) ^/----------"
	--test-- "the file's path from its header"
		--assert 0 = qt-run {
			system/script/header/file: %test.r3
			~~~start-file~~~ "f" ~~~end-file~~~
		}
		--assert has? ajoin ["^/== f " to-local-file join qt-dir %test.r3 "^/"]
	--test-- "a test with more failed assertions is one failed test"
		--assert 1 = qt-run {***start-run*** "r" --test-- "t" --assert false --assert 1 = 1 --assert none ***end-run***/quit}
		--assert has? "[FAIL] t #1"
		--assert has? "[FAIL] t #3"
		--assert has? "^/  Tests:      1  (0 passed, 1 failed)^/  Assertions: 3  (1 passed, 2 failed)^/"
	--test-- "an error is one line"
		--assert 1 = qt-run {***start-run*** "r" --check-- "a" [1 / 0] ***end-run***/quit}
		--assert has? "Math error: attempt to divide by zero (Math/zero-divide)^/"
	--test-- "more files are counted in the run"
		--assert 0 = qt-run {
			***start-run*** "r"
			~~~start-file~~~ "a" --check-- "x" [true] ~~~end-file~~~
			~~~start-file~~~ "b" --check-- "y" [true] ~~~end-file~~~
			***end-run***/quit
		}
		--assert has? "^/  Files:      2^/  Tests:      2  (2 passed, 0 failed)^/"
	--test-- "run summary"
		--assert 0 = qt-run {***start-run*** "r" --check-- "a" [true] ***end-run***/quit}
		--assert has? "^/ *** r: PASSED ^/"
		--assert 1 = qt-run {***start-run*** "r" --check-- "a" [false] ***end-run***/quit}
		--assert has? "^/ *** r: FAILED ^/"
		;; the summary is the end of the output (after the failures)
		digit: charset "0123456789"
		--assert did parse qt-out [
			thru "^/Failed:" thru "^/=====" thru " *** r: FAILED " thru "^/  Time:       "
			some digit #"." 3 digit " s^/=====" thru newline end
		]
	--test-- "no color codes with --no-color"
		--assert 1 = qt-run {***start-run*** "r" --check-- "a" [false] --skip-- "s" ***end-run***/quit}
		--assert not find qt-out "^[["
===end-group===

===start-group=== "Network"
	--test-- "network-test?"
		--assert 0 = qt-run {
			***start-run*** "r" ~~~start-file~~~ "f"
			if network-test? "remote" [--check-- "remote" [true]]
			~~~end-file~~~ ***end-run***/quit
		}
		--assert has? "1 test: 1 passed, 0 failed"
	--test-- "network-test? with --no-network"
		--assert 0 = qt-run/args {
			***start-run*** "r" ~~~start-file~~~ "f"
			if network-test? "remote" [--check-- "remote" [false]]
			~~~end-file~~~ ***end-run***/quit
		} "--no-network"
		--assert has? "[skip] remote (--no-network)"
		--assert has? "0 tests: 0 passed, 0 failed, 1 skipped"
===end-group===

===start-group=== "Needs: [quick-test]"
	--test-- "loaded by name from the modules dir"
		mod-dir: make-dir join qt-dir %modules/
		write join mod-dir %quick-test.reb read qt-file
		--assert 0 = qt-run/modules {
			***start-run*** "r"
			--check-- "loaded" [module? system/modules/quick-test]
			--check-- "dialect" [value? '--check--]
			***end-run***/quit
		} mod-dir
	--test-- "a failure still sets the exit code"
		--assert 1 = qt-run/modules {***start-run*** "r" --check-- "a" [false] ***end-run***/quit} mod-dir
===end-group===

try [delete-dir qt-dir]

===start-group=== "Platform"
	--test-- "posix-host?"
		--assert logic? posix-host?
		--assert posix-host? = did exists? %/bin/sh
===end-group===

~~~end-file~~~
