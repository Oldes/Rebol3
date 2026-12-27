Rebol [
	Title:   "Rebol3 CALL test script"
	Author:  "Oldes"
	File: 	 %call-test.r3
	Tabs:	 4
	Needs:   quick-test
	type:    private
]

~~~start-file~~~ "CALL"

out-buffer: copy ""
err-buffer: copy ""

rebol-cmd: func[cmd][
	clear out-buffer
	clear err-buffer
	cmd: rejoin [to-local-file system/options/boot #" " cmd]
	;; stdin is not inherited (no TTY), so a security request is denied
	;; automatically instead of waiting for a key forever
	call/shell/output/error/input cmd out-buffer err-buffer none
]

;; These tests run the Rebol executable with Rebol's own command-line options,
;; so they are skipped when this script is evaluated by another host (Siskin).
unless all [
	0 = rebol-cmd {--do "prin 42"}
	out-buffer == "42"
][
	--skip-- "CALL (system/options/boot does not take Rebol's command-line options)"
	~~~end-file~~~
	quit
]

===start-group=== "Command-Line Interface (/shell)"
	;@@ https://github.com/Oldes/Rebol-issues/issues/2228
	;@@ https://github.com/Oldes/Rebol-issues/issues/2519
	--test-- "--do"
		;@@ https://github.com/Oldes/Rebol-issues/issues/2467
		--assert 0 = rebol-cmd {--do "print 1 + 2"}
		--assert out-buffer = "3^/"
	--test-- "script args 1"
		;@@ https://github.com/Oldes/Rebol-issues/issues/1890
		--assert 0 = rebol-cmd {files/print-args.r3 a}
		--assert out-buffer = {["a"]^/["a"]^/}
		--assert 0 = rebol-cmd {files/print-args.r3 a b}
		--assert out-buffer = {["a" "b"]^/["a" "b"]^/}
		--assert 0 = rebol-cmd {files/print-args.r3 a "b c"}
		--assert out-buffer = {["a" "b c"]^/["a" "b c"]^/}
		either posix-host? [
			; single quotes are not used in Windows' command line
			--assert 0 = rebol-cmd {files/print-args.r3 a 'b " c'}
			--assert out-buffer = {["a" {b " c}]^/["a" {b " c}]^/}
		][
			--assert 0 = rebol-cmd {files/print-args.r3 a "b \" c"}
			--assert out-buffer = {["a" {b " c}]^/["a" {b " c}]^/}
		]
	--test-- "script args 2"
		;@@ https://github.com/Oldes/Rebol-issues/issues/2227
		--assert 0 = rebol-cmd {-v}
		--assert not none? find/match out-buffer {Rebol/}
		;; `--version` without a value prints the version (not the usage)
		--assert 0 = rebol-cmd {--version}
		--assert out-buffer == join version newline
		--assert 0 = rebol-cmd {--version --quiet}
		--assert out-buffer == join version newline
		--assert 0 = rebol-cmd {files/print-args.r3 -v}
		--assert out-buffer = {["-v"]^/["-v"]^/}
		--assert 0 = rebol-cmd {files/print-args.r3 -x}
		--assert out-buffer = {["-x"]^/["-x"]^/}
		--assert 0 = rebol-cmd {files/print-args.r3 -- -x}
		--assert out-buffer = {["--" "-x"]^/["--" "-x"]^/}
		--assert 0 = rebol-cmd {files/print-args.r3 -v -- -x}
		--assert out-buffer = {["-v" "--" "-x"]^/["-v" "--" "-x"]^/}
		--assert 0 = rebol-cmd {--args "a b" files/print-args.r3 -v}
		--assert out-buffer = {["a b" "-v"]^/["a b"]^/}
		--assert 0 = rebol-cmd {--args "á b" files/print-args.r3 -v}
		--assert out-buffer = {["á b" "-v"]^/["á b"]^/}

		; providing script using --script option
		;@@ https://github.com/Oldes/Rebol-issues/issues/2469
		--assert 0 = rebol-cmd {--script files/print-args.r3 --args "a b" -- -v}
		--assert out-buffer = {["a b" "-v"]^/["a b"]^/}
		--assert 0 = rebol-cmd {--script files/print-args.r3 1 2}
		--assert out-buffer = {["1" "2"]^/["1" "2"]^/}
		--assert 0 = rebol-cmd {--args 1 --script files/print-args.r3 2}
		--assert out-buffer = {["1" "2"]^/["1"]^/}
	--test-- "option values"
		;; empty value must not be read past its end
		--assert 0 = rebol-cmd {--do ""}
		--assert out-buffer = ""
		;; values with `-` as the second char are valid values
		--assert 0 = rebol-cmd {--do "a-b: 3 print a-b"}
		--assert out-buffer = "3^/"
		--assert 0 = rebol-cmd {--args "a-b" files/print-args.r3}
		--assert out-buffer = {["a-b"]^/["a-b"]^/}
		;; single dash values are still accepted
		--assert 0 = rebol-cmd {--args "-x" files/print-args.r3}
		--assert out-buffer = {["-x"]^/["-x"]^/}
		;; repeated option: the last value is used (the previous is released)
		--assert 0 = rebol-cmd {--do "print 1" --do "print 2"}
		--assert out-buffer = "2^/"
		--assert 0 = rebol-cmd {--args "a" --args "b" files/print-args.r3}
		--assert out-buffer = {["b"]^/["b"]^/}
	--test-- "missing option value"
		;; value option followed by another --option is a usage error
		;; (help is shown and the script is not evaluated)
		--assert 0 = rebol-cmd {--args --quiet files/print-args.r3 a b}
		--assert not find out-buffer {["a" "b"]}
		--assert 0 = rebol-cmd {--script --quiet files/print-args.r3 a}
		--assert not find out-buffer {["a"]}
	--test-- "output into a cleared buffer"
		;; stale bytes after the new tail must not be counted
		buf: append/dup copy "" "x" 200
		clear buf
		--assert 0 = call/shell/output rejoin [
			to-local-file system/options/boot { --args "á b" files/print-args.r3}
		] buf
		--assert 16 = length? buf
		--assert buf = {["á b"]^/["á b"]^/}
	--test-- "script args 3"
		;@@ https://github.com/Oldes/Rebol-issues/issues/2140
		cmd: "files/print-args.r3"
		repeat i 1000 [append append cmd #" " i]
		--assert 0 = rebol-cmd cmd
		--assert #{F41512F56B85D5805C62E6587C26A969DC3D41AE} = checksum out-buffer 'sha1
		if posix-host? [
			--assert 0 = rebol-cmd {--do "print system/options/args quit" `seq 1 1000`}
			--assert #{17900469C3C78A614B60FEE4E3851EF6BAF9D876} =  checksum out-buffer 'sha1
		]
	--test-- "--secure"
		--assert 0 = rebol-cmd {--secure none --do "probe system/options/secure"}
		--assert out-buffer == {none^/}
		;; invalid word is ignored (-s used, so the policy is not set from it)
		--assert 0 = rebol-cmd {-s --secure "foo bar" --do "probe system/options/secure"}
		--assert out-buffer == {_^/}
		--assert 0 = rebol-cmd {-s --secure 1 --do "probe system/options/secure"}
		--assert out-buffer == {_^/}
		;; invalid value without -s is a usage error
		--assert 1 = rebol-cmd {--secure "foo bar" --do "print {unexpected}"}
		--assert not find out-buffer "unexpected"
	--test-- "SECURE file policy of not existing path"
		;; must be stored as an exception, not replace the whole file policy
		--assert 0 = rebol-cmd {-s --do "d: to-file {/no/such/dir/} secure (reduce [d [ask write]]) probe select secure query d"}
		--assert out-buffer == "[allow read ask write allow execute]^/"
	--test-- "SECURE file policy reduction"
		;; exception is redundant only when equal to its nearest parent (or global) policy
		--assert 0 = rebol-cmd {-s --do "a: to-file {/a/} b: to-file {/a/b/} c: to-file {/a/b/c.reb} secure (reduce [a [ask write] b 'allow c [ask write]]) p: secure query probe select p b probe select p c"}
		--assert out-buffer == "allow^/[allow read ask write allow execute]^/"
	--test-- "SECURE file throw - reading a directory"
	;@@ https://github.com/Oldes/Rebol3/issues/2844
		--assert 0 = rebol-cmd {-s --do "secure [file throw] probe all [error? e: try [read %./] e/id] probe all [error? e: try [read %/] e/id]"}
		--assert out-buffer == "security^/security^/"
	--test-- "SECURE extension throw"
	;@@ https://github.com/Oldes/Rebol3/issues/2842
		if exists? %test-x64.rebx [
			--assert 0 = rebol-cmd {-s --do "secure [extension throw] probe all [error? e: try [import %test-x64.rebx] e/id]"}
			--assert out-buffer == "security^/"
		]
	--test-- "SECURE eval limit"
		;; it was failing with: limit-usage has no value
		--assert 0 = rebol-cmd {-s --do "secure [eval 5000000] print {in limit}"}
		--assert out-buffer == "in limit^/"
		--assert 101 = rebol-cmd {-s --do "secure [eval 1000000] print {before} loop 10000000 [1] print {unexpected}"}
		--assert out-buffer == "before^/"
	--test-- "SECURE memory limit"
		--assert 0 = rebol-cmd {-s --do "secure [memory 100000000] loop 200 [make binary! 1000000] print {in limit}"}
		--assert out-buffer == "in limit^/"
		--assert 101 = rebol-cmd {-s --do "secure [memory 100000000] print {before} make binary! 200000000 print {unexpected}"}
		--assert out-buffer == "before^/"
	--test-- "SECURE limits cannot be set directly"
		--assert 0 = rebol-cmd {-s --do "probe value? 'limit-usage"}
		--assert out-buffer == "#(false)^/"
	--test-- "SECURE startup policies"
		;; default policy protects startup script and modules from silent modification
		if all [system/options/data system/options/modules] [
			--assert 0 = rebol-cmd {--do "p: secure query probe select p system/options/data/user.reb probe select p system/options/modules"}
			--assert out-buffer == "[allow read ask write allow execute]^/[allow read ask write allow execute]^/"
		]
	--test-- "default SECURE policy without HOME"
		;; home is NONE, so it must not be used in the default policy
		;; (REBOL_HOME is set, so there is still a valid data directory)
		if posix-host? [
			clear out-buffer
			clear err-buffer
			--assert 0 = call/shell/output/error/input rejoin [
				{unset HOME; REBOL_HOME="} to-local-file first split-path system/options/boot {" }
				to-local-file system/options/boot { --do "print 1"}
			] out-buffer err-buffer none ;; no TTY, so it cannot wait on a security request
			--assert out-buffer = "1^/"
		]
	--test-- "missing data folder is reported on stderr"
		if posix-host? [
			clear out-buffer
			clear err-buffer
			--assert 0 = call/shell/output/error/input rejoin [
				{unset HOME REBOL_HOME; } to-local-file system/options/boot { -q --do "print 1"}
			] out-buffer err-buffer none
			--assert out-buffer = "1^/"
			--assert did find err-buffer "Could not locate a data folder"
			;; not possible to create the folder
			clear out-buffer
			clear err-buffer
			--assert 0 = call/shell/output/error/input rejoin [
				{env REBOL_HOME=/dev/null/x } to-local-file system/options/boot { -q --do "print 1"}
			] out-buffer err-buffer none
			--assert out-buffer = "1^/"
			--assert did find err-buffer "Could not establish a data folder"
		]
	--test-- "NO_COLOR env variable"
		;@@ https://no-color.org/
		old: get-env "NO_COLOR"
		set-env "NO_COLOR" "1"
		--assert 0 = rebol-cmd {--do "probe system/options/no-color"}
		--assert out-buffer = "#(true)^/"
		if posix-host? [
			;; empty value must be ignored (not possible to set it on Windows)
			set-env "NO_COLOR" ""
			--assert 0 = rebol-cmd {--do "probe system/options/no-color"}
			--assert out-buffer = "#(false)^/"
		]
		;; --no-color option still works
		set-env "NO_COLOR" none
		--assert 0 = rebol-cmd {--no-color --do "probe system/options/no-color"}
		--assert out-buffer = "#(true)^/"
		set-env "NO_COLOR" old
	--test-- "--help"
		;; prints the version banner followed by the usage
		--assert 0 = rebol-cmd {--help}
		--assert did find/match out-buffer join version newline
		--assert 0 = rebol-cmd {--quiet --help}
		--assert not find/match out-buffer version
===end-group===


===start-group=== "Command-Line Interface"
	--test-- "Block input"
	;@@ https://github.com/Oldes/Rebol-issues/issues/2582
	--assert all [
		file? try [write %issue-2582.r3 {Rebol [] print now}]
		tmp: clear ""
		0 = call/wait/output reduce [system/options/boot %issue-2582.r3] tmp
		date? transcode/one tmp
	]
	delete %issue-2582.r3
	--test-- "Block input with word!, get-word! and get-path!"
	--assert all [
		file? try [write %probe-args.r3 {Rebol [] probe system/options/args}]
		tmp: clear ""
		url: http://example.org
		;; not using reduce in this test...
		0 = call/wait/output [:system/options/boot %probe-args.r3 :url foo] tmp
		["http://example.org" "foo"] = transcode/one tmp
	]
	delete %probe-args.r3

	--test-- "call/info with a nonexistent command"
		;@@ https://github.com/Oldes/Rebol3/issues/2779
		info: call/info "nonexistent-command-2779"
		--assert object? info
		--assert 0 = info/id
		--assert string? info/error

	--test-- "call/wait with a process killed by a signal"
		if system/platform <> 'Windows [
			;; the shell kills itself with SIGKILL (9) => 128 + 9
			--assert 137 = call/wait/shell "kill -9 $$"
			info: call/info/wait/shell "kill -9 $$"
			--assert 137 = info/exit-code
			--assert 0 < info/id
			--assert none? select info 'error
		]

===end-group===


===start-group=== "Error pipe"
	--test-- "User controlled error output"
		;@@ https://github.com/Oldes/Rebol-issues/issues/2468
		--assert 0 = rebol-cmd {--do "prin 1 modify system/ports/output 'error on prin 2 modify system/ports/output 'error off prin 3"}
		--assert "13" = out-buffer
		--assert "2"  = err-buffer

	--test-- "Error printed to stderr"
		;@@ https://github.com/Oldes/Rebol-issues/issues/1862
		--assert 1 = rebol-cmd {--do "prin 2 1 / 0"}
		--assert "2" = out-buffer
		--assert not none? find err-buffer "Math error"
===end-group===


===start-group=== "LAUNCH"
	--test-- "launch"
		;@@ https://github.com/Oldes/Rebol-issues/issues/1403
		--assert 0 < launch %files/launched.r3 ;; returns a process id if not used /wait 
	--test-- "do launch"
		;@@ https://github.com/Oldes/Rebol-issues/issues/914
		--assert 0:0:1 > delta-time [do %files/launch.r3] ;; should not wait
	--test-- "do launch/wait"
		;; Let both already launched scripts finish first. All of them append to the same
		;; file, and when it is done at the same moment, some line may be lost.
		wait 3
		--assert did exists? %files/launched.txt
		try [delete %files/launched.txt]
		--assert 0:0:2 < delta-time [do %files/launch-wait.r3] ;; should wait
		--assert 2 = try [length? read/lines %files/launched.txt]

	--test-- "do launch/with"
		--assert all [
			file? write %args.r3 {Rebol[] args: system/options/args forall args [args/1: transcode/one args/1] save %temp args}
			0 == launch/with/wait %args.r3 args: [2 {a "b" c} %"foo space"]
			args == load %temp
		]
		delete %temp
		delete %args.r3

	try [delete %files/launched.txt]
===end-group===


===start-group=== "Raw input"
	--test-- "Pipe input"
		;@@ https://github.com/Oldes/Rebol-issues/issues/2613
		;; Reading stdin returns only data available at the moment (like POSIX `read`),
		;; and the writer may send its output in more chunks (`print` = value + newline),
		;; so read until the end of input (an empty result) to avoid a race.
		read-stdin: { --cgi --do "bin: copy #{} while [not empty? b: read/binary system/ports/input][append bin b] probe bin"}
		--assert all [
			0 = rebol-cmd rejoin [
				{--do "print 123 flush system/ports/output" | }
				to-local-file system/options/boot 
				read-stdin
			]
			find ["#{3132330A}^/" "#{313233}^/"] out-buffer ;; on Windows there is the CR char! 
			err-buffer == ""
		]
		--assert all [
			0 = rebol-cmd rejoin [
				{--do "prin 123 flush system/ports/output" | }
				to-local-file system/options/boot 
				read-stdin
			]
			out-buffer == "#{313233}^/"
			err-buffer == ""
		]
		--assert all [
			0 = rebol-cmd rejoin [
				{--do "prin {} flush system/ports/output" | }
				to-local-file system/options/boot 
				read-stdin
			]
			out-buffer == "#{}^/"
			err-buffer == ""
		]
	--test-- "Resolve length of bytes available on stdin"
		;@@ https://github.com/Oldes/Rebol-issues/issues/2614
		;; The reader may query stdin before the writer has written anything,
		;; so poll for a while until some bytes are available (max ~1s).
		query-stdin: { --cgi --do "n: 0 loop 100 [if 0 < n: query system/ports/input 'length [break] wait 0.01] prin n"}
		--assert all [
			0 = rebol-cmd rejoin [
				{ --cgi --do "prin {}" | }
				to-local-file system/options/boot 
				query-stdin
			]
			out-buffer == "0"
			err-buffer == ""
		]
		--assert all [
			0 = rebol-cmd rejoin [
				{ --cgi --do "prin {1}" | }
				to-local-file system/options/boot 
				query-stdin
			]
			out-buffer == "1"
			err-buffer == ""
		]
	--test-- "Input with null byte"
	;@@ https://github.com/Oldes/Rebol-issues/issues/2668
		clear out-buffer
		--assert all [
			0 = call/shell/output/input rejoin [
				to-local-file system/options/boot
				{ --cgi --do "prin length? read system/ports/input"}
			] out-buffer #{cafe001e} 
			out-buffer == "4"
		]
		clear out-buffer
		--assert all [
			0 = call/shell/output/input rejoin [
				to-local-file system/options/boot
				{ --cgi --do "prin length? read system/ports/input"}
			] out-buffer "one^@two"
			out-buffer == "7"
		]
	--test-- "Large binary input"
		;; input larger than the pipe buffer is written in more chunks
		bin: append/dup copy #{} #{0102030405060708} 100000 ;; 800kB
		clear out-buffer
		--assert all [
			0 = call/shell/output/input rejoin [
				to-local-file system/options/boot
				{ --cgi --do "bin: copy #{} while [not empty? b: read/binary system/ports/input][append bin b] prin checksum bin 'sha1"}
			] out-buffer bin
			out-buffer == form checksum bin 'sha1
		]
===end-group===

===start-group=== "QUIT exit code"
	--test-- "quit"
		--assert 0 = rebol-cmd {--do "quit"}
	--test-- "quit/return"
		--assert 3 = rebol-cmd {--do "quit/return 3"}
		--assert 0 = rebol-cmd {--do "quit/return none"}
	--test-- "a caught quit/return is not the exit code"
		;; a plain QUIT used to reuse the integer of an earlier (caught) QUIT/RETURN
		--assert 0 = rebol-cmd {--do "catch/quit [quit/return 3] quit"}
		--assert 0 = rebol-cmd {--do "catch/quit [quit/return 3] print 1"}
		--assert 5 = rebol-cmd {--do "catch/quit [quit/return 3] quit/return 5"}
	--test-- "quit/return of other values"
		;; true is success, any other non-integer value is 1
		--assert 0 = rebol-cmd {--do "quit/return true"}
		--assert 1 = rebol-cmd {--do "quit/return false"}
		--assert 1 = rebol-cmd {--do "quit/return 'x"}
		--assert 1 = rebol-cmd {--do "quit/return 1.5"}
		--assert 1 = rebol-cmd {--do "catch/quit [quit/return 3] quit/return 'x"}
===end-group===

===start-group=== "ANSI colors"
	;@@ https://github.com/Oldes/Rebol3/issues/108
	--test-- "NO_COLOR and --no-color"
		code: {--do "prin as-red 1"}
		no-color: get-env 'NO_COLOR
		set-env 'NO_COLOR none
		--assert 0 = rebol-cmd code
		--assert did find out-buffer "^["
		--assert 0 = rebol-cmd join "--no-color " code
		--assert out-buffer = "1"
		set-env 'NO_COLOR "1"
		--assert 0 = rebol-cmd code
		--assert out-buffer = "1"
		set-env 'NO_COLOR no-color
===end-group===

===start-group=== "Binary written to the standard output"
	run-code: func [code /local out err][
		;; using a file, because the code contains spaces and quotes
		write %tmp-output.r3 join "Rebol [] " code
		out: copy #{} err: copy #{}
		call/wait/output/error reduce [system/options/boot "-q" "-s" %tmp-output.r3] out err
		reduce [out err]
	]
	--test-- "raw bytes are written"
		foreach [code result] [
			{write system/ports/output #{4142}}        #{4142}
			{write/binary system/ports/output #{4142}} #{4142}
			{write system/ports/output #{00FFC0}}      #{00FFC0}
			{write system/ports/output next #{414243}} #{4243}
			{write system/ports/output #{}}            #{}
			{write system/ports/output "AB"}           #{4142}
			{prin #{4142}}                             #{34313432} ;; not changed
		][
			--assert result == first run-code code
		]
	--test-- "large binary"
		--assert (append/dup copy #{} 255 100000) == first run-code {write system/ports/output append/dup copy #{} 255 100000}
	--test-- "error output"
		--assert [#{} #{C3BF}] == run-code {modify system/ports/output 'error true write system/ports/output #{C3BF}}
	delete %tmp-output.r3
===end-group===

===start-group=== "Partial read of the standard input"
	run-input: func [code input /local out][
		;; using a file, because the code contains spaces and quotes
		write %tmp-input.r3 join {Rebol [] in: system/ports/input } code
		out: copy #{}
		call/wait/input/output reduce [system/options/boot "-q" "-s" %tmp-input.r3] input out
		transcode/one out
	]
	--test-- "read/part"
		code: {probe reduce [read/part in 2 read/part in 2 read/part in 2 read/part in 2]}
		--assert [#{6162} #{6364} #{6566} #{}]   == run-input code "abcdef"
		--assert [#{6162} #{6364} #{6566} #{0A}] == run-input code "abcdef^/"
		--assert [#{6162} #{0A63} #{640A} #{}]   == run-input code "ab^/cd^/"
	--test-- "empty line is not the end of input"
		--assert [#{0A} #{}] == run-input {probe reduce [read/part in 2 read/part in 2]} "^/"
	--test-- "all bytes are preserved"
		--assert [#{1B} #{00FF} #{1B}] == run-input {probe reduce [read/part in 1 read/part in 2 read/part in 9]} #{1B00FF1B}
	--test-- "read without /part continues"
		;; new-line at tail is removed there as before
		--assert [#{61} #{62} #{0A6364} #{}] == run-input
			{probe reduce [read/part in 1 read/part in 1 read in read in]}
			either posix-host? ["ab^/cd^/"]["ab^/cd^M^/"]
	--test-- "read/part/string"
		--assert ["ač" "🙂" "b" ""] == run-input {probe collect [loop 4 [keep read/part/string in 3]]} to binary! "ač🙂b"
	--test-- "zero length"
		--assert [#{} #{6162}] == run-input {probe reduce [read/part in 0 read/part in 9]} "ab"
	--test-- "query length"
		--assert [4 2] == run-input {read/part in 2 n: query in 'length read/part in 2 probe reduce [n query in 'length]} "abcdef"
	--test-- "invalid use"
		--assert [#(true) #(true)] == run-input {probe reduce [error? try [read/part in -1] error? try [read/part/lines in 1]]} "ab"
	--test-- "large input"
		bin: append/dup copy #{} #{0102030405060A0D} 10000 ;; 80kB
		--assert (checksum bin 'sha1) == run-input {
			bin: copy #{} while [not empty? b: read/part in 1000][if 1000 < length? b [quit] append bin b]
			probe checksum bin 'sha1
		} bin
	--test-- "INPUT after a partial read"
		--assert [#{61} "bc"] == run-input {probe reduce [read/part in 1 input]} either posix-host? ["abc^/"]["abc^M^/"]
	delete %tmp-input.r3
===end-group===

===start-group=== "system/ports/error"
	run-output: func [code /local out err][
		write %tmp-error.r3 join {Rebol [] } code
		out: copy "" err: copy ""
		call/wait/output/error reduce [system/options/boot "-q" "-s" %tmp-error.r3] out err
		reduce [out err]
	]
	--test-- "write"
		--assert port? system/ports/error
		--assert ["13" "2"] == run-output {prin 1 write system/ports/error "2" prin 3}
		--assert ["13" "2"] == run-output {prin 1 write system/ports/error 2 write system/ports/output 3}
		--assert ["" "č"]   == run-output {write system/ports/error #{C48D}}
	--test-- "as the output of PRINT"
		--assert ["13" "2"] == run-output {prin 1 system/ports/output: system/ports/error prin 2 system/ports/output: system/ports/input prin 3}
	--test-- "with modified output"
		--assert ["4" "123"] == run-output {modify system/ports/output 'error true prin 1 write system/ports/error 2 prin 3 modify system/ports/output 'error false prin 4}
	delete %tmp-error.r3
===end-group===

===start-group=== "Input data"
	echo-input: func [input /local out][
		write %tmp-echo.r3 {
			Rebol [] in: system/ports/input data: copy #{}
			while [not empty? bin: read/part in 1000][append data bin]
			write system/ports/output data
		}
		out: copy #{}
		call/wait/input/output reduce [system/options/boot "-q" "-s" %tmp-echo.r3] input out
		out
	]
	--test-- "string input is UTF-8 encoded"
		foreach str reduce ["abc" "ač🙂b" next "čž" "a^/b" append/dup copy "" "č" 10000][
			--assert (to binary! str) == echo-input str
		]
	--test-- "empty input"
		;; error on Posix, never ended on Windows
		--assert #{} == echo-input ""
		--assert #{} == echo-input #{}
	--test-- "binary input is not modified"
		--assert #{00FFC0} == echo-input #{00FFC0}
	--test-- "string output is UTF-8 decoded"
		call/wait/input/output reduce [system/options/boot "-q" "-s" %tmp-echo.r3] "ač🙂b" out: copy ""
		--assert out == "ač🙂b"
	--test-- "large input while the output is not consumed yet"
		;; both processes were waiting for each other
		write %tmp-echo.r3 {
			Rebol [] in: system/ports/input
			while [not empty? bin: read/part in 1000][write system/ports/output bin]
		}
		bin: make binary! 1000000
		repeat i 250000 [append bin skip to binary! i 4]
		call/wait/input/output reduce [system/options/boot "-q" "-s" %tmp-echo.r3] bin out: copy #{}
		--assert bin == out
	--test-- "input which is not completely read"
		write %tmp-echo.r3 {Rebol [] write system/ports/output read/part system/ports/input 5}
		--assert 0 = call/wait/input/output reduce [system/options/boot "-q" "-s" %tmp-echo.r3] bin out: copy #{}
		--assert (copy/part bin 5) == out
		write %tmp-echo.r3 {Rebol [] quit/return 3}
		--assert 3 = call/wait/input reduce [system/options/boot "-q" "-s" %tmp-echo.r3] bin
	delete %tmp-echo.r3
===end-group===

~~~end-file~~~