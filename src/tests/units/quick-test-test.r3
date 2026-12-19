Rebol [
	Title:   "Rebol3 quick-test module test script"
	Author:  "Oldes"
	File: 	 %quick-test-test.r3
	Tabs:	 4
	Needs:   [quick-test]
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
		;; the modules dir must be set before the test script's header is processed
		either modules [ajoin [{ --do "system/options/modules: } mold dir {"}]][""]
		#" " to-local-file test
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
		--assert has? "FAIL:^[[0m a (1)^/      the detail"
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
		--assert has? "Number of Tests Skipped:        1"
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

~~~end-file~~~
