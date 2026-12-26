Rebol [
	Title:   "Rebol3 port! test script"
	Author:  "Oldes, Peter W A Wood"
	File: 	 %port-test.r3
	Tabs:	 4
	Needs:   quick-test
	type:    private
]

~~~start-file~~~ "port"


===start-group=== "directory port"

	;@@ https://github.com/Oldes/Rebol-issues/issues/2320
	--test-- "port-issue-2320"
		--assert  %port-issue-2320/ = make-dir %port-issue-2320/
		--assert  port? p: open %port-issue-2320/
		--assert  empty? p
		--assert  not open? close p
		--assert  error? try [empty? p] ;@@ or should it reopen it instead?
		--assert  not empty? open %./
		--assert  not error? [delete %port-issue-2320/]
	--test-- "query directory info"
		;@@ https://github.com/Oldes/Rebol-issues/issues/1712
		--assert (words-of system/standard/file-info) = query %. none
		--assert 'dir     = query %. 'type
		--assert date?      query %. 'date
		--assert what-dir = query %. 'name
		;@@ https://github.com/Oldes/Rebol-issues/issues/2305
		--assert      none? query %. 'size
	--test-- "query directory type"
		;@@ https://github.com/Oldes/Rebol-issues/issues/606
		make-dir %dir-606/
		--assert all [
			object? d: query %dir-606 object!
			d/type = 'dir
			object? d: query %dir-606/ object!
			d/type = 'dir
			d/size = none
		]
		delete %dir-606/

	--test-- "create dir"
		;@@ https://github.com/Oldes/Rebol-issues/issues/2525
		--assert all [
			not error? try [create %issue-2525/]
			exists? %issue-2525/
			delete  %issue-2525/
			true
		]
		--assert all [
			not error? try [create %issue-2525-ěšč/]
			exists? %issue-2525-ěšč/
			delete  %issue-2525-ěšč/
			true
		]

	--test-- "make-dir/delete/exists? with path without a slash"
		;@@ https://github.com/Oldes/Rebol-issues/issues/499
		--assert %dir-606/ = make-dir %dir-606
		--assert not error? try [delete %dir-606]
		--assert not exists? %dir-606

	--test-- "make-dir if file exists"
		;@@ https://github.com/Oldes/Rebol-issues/issues/1777
		--assert not error? try [write %issue-1777.txt "test"]
		--assert error? er: try [make-dir %issue-1777.txt/]
		--assert er/id = 'no-create
		--assert not error? try [delete %issue-1777.txt]

	--test-- "open %."
		;@@ https://github.com/Oldes/Rebol-issues/issues/117
		--assert port? p: open %.
		--assert 'dir  = p/scheme/name
		--assert 'dir  = p/spec/scheme
		--assert  %./  = p/spec/ref
		--assert port? close p

	--test-- "open wildcard"
		;@@ https://github.com/Oldes/Rebol-issues/issues/158
		--assert all [
			port? p: try [open %*.r3]
			'dir  = p/scheme/name
			'dir  = p/spec/scheme
			%*.r3 = p/spec/ref
			port? close p
		]

	--test-- "DIR?"
		;@@ https://github.com/Oldes/Rebol-issues/issues/602
		; dir? only checks if the last char is / or \
		--assert dir? %doesnotexists/
		--assert not dir? %doesnotexists
		--assert dir? %./
		--assert not dir? %.
		; dir?/check
		--assert not dir?/check %doesnotexists
		--assert dir?/check %.
		--assert dir?/check %./

	--test-- "READ on existing dir-name"
		;@@ https://github.com/Oldes/Rebol-issues/issues/635
		;@@ https://github.com/Oldes/Rebol-issues/issues/1675
		;@@ https://github.com/Oldes/Rebol-issues/issues/2379
		--assert block? b1: read %.
		--assert block? b2: read %./
		--assert b1 = b2
		;@@ https://github.com/Oldes/Rebol-issues/issues/604
		--assert 'dir = exists? %.
		--assert 'dir = exists? %./

	--test-- "READ on non-existing dir-name"
		;@@ https://github.com/Oldes/Rebol-issues/issues/500
		--assert error? e: try [read %carl-for-president/]
		--assert e/id = 'cannot-open

	--test-- "READ dir with single file"
		;@@ https://github.com/Oldes/Rebol-issues/issues/611
		make-dir %dir-611/
		write %dir-611/foo "foo"
		--assert [%foo] = read  %dir-611/
		delete %dir-611/foo
		delete %dir-611/

	--test-- "READ wildcard"
		;@@ https://github.com/Oldes/Rebol-issues/issues/158
		--assert all [block? b: try [read %../*.r3]         not empty? b]
		--assert all [block? b: try [read %../run-tests.?3] not empty? b]
		--assert all [block? b: try [read %files/*.r3]      not empty? b]
		--assert all [block? b: try [read %../*.xxx]            empty? b]

	--test-- "DELETE-DIR"
		;@@ https://github.com/Oldes/Rebol-issues/issues/1545
		--assert all [
			not error? try [make-dir/deep %temp-dir/sub-dir/]
			not error? try [write %temp-dir/file "hello"]
			not error?      delete-dir %temp-dir/
			not exists? %temp-dir/
		]
		;@@ https://github.com/Oldes/Rebol-issues/issues/2447
		--assert all [
			logic? v: try [delete %not-exists/]
			not v
		]
		--assert error? try [delete %/]
if system/platform = 'Windows [
;@@ it looks that on Linux there is no lock on opened file
		--assert all [
			all [
				not error? try [make-dir/deep %temp-dir/]
				; open a file for writing in the directory
				p: open/write %temp-dir/file
				; and see that the directory cannot be deleted
				error? e: delete-dir %temp-dir/
				e/id = 'no-delete
				exists? %temp-dir/
			]
			all [
				; closing the file
				close p
				; and now the file and dir are both deleted
				not error? delete-dir %temp-dir/
			]
		]
]

	--test-- "CHANGE-DIR"
		;@@ https://github.com/Oldes/Rebol-issues/issues/2446
		--assert what-dir = change-dir %.
		--assert all [
			error? e: try [change-dir %issues/2446]
			e/id = 'cannot-open
			e/arg1 = join what-dir %issues/2446/
		]
		;@@ https://github.com/Oldes/Rebol-issues/issues/2448
		dir: pwd
		--assert pwd = to-rebol-file get-env "PWD"
		change-dir %../
		--assert pwd = to-rebol-file get-env "PWD"
		change-dir dir

	--test-- "RENAME dir"
		;@@ https://github.com/Oldes/Rebol-issues/issues/1533
		--assert all [
			not error? try [make-dir %temp-dir/]
			not error? try [rename %temp-dir/ %new-dir/]
			exists? %new-dir/
			not error? try [delete-dir %new-dir/]
		]

if system/platform = 'Windows [
	--test-- "read %/"
	;@@ https://github.com/Oldes/Rebol-issues/issues/2031
		--assert all [
			block? drives: read %/
			not empty? drives
			2 = length? drives/1
			#"/" = last drives/1
		]
]
	--test-- "exists? %/"
	;@@ https://github.com/Oldes/Rebol-issues/issues/2317
		--assert 'dir = exists? %/       ;@@ https://github.com/Oldes/Rebol-issues/issues/612
		--assert object? info: query %/ object!
		--assert info/name = %/
		--assert info/type = 'dir
		--assert none? info/size
		either system/platform = 'Windows [
			--assert none? info/modified
		][
			; on linux %/ is just a normal directory root
			--assert date? info/modified
		]
		
	--test-- "unicode directory"
	;@@ https://github.com/Oldes/Rebol-issues/issues/2555
		dir: what-dir
		subdir: %obrázky/
		full: dir/:subdir
		--assert try [
			full == make-dir subdir
			full == change-dir subdir
			full == what-dir
		]
		--assert dir = change-dir dir
		--assert not error? try [delete %obrázky/]

===end-group===

===start-group=== "file port"
	--test-- "query file info"
		;@@ https://github.com/Oldes/Rebol-issues/issues/1712
		file: %files/alice29.txt.gz
		--assert (words-of system/standard/file-info) = query file none
		--assert 'file = query file 'type
		--assert date?   query file 'modified
		--assert 51732 = query file 'size
		--assert [file 51732] = query file [:type :size]
		--assert [type: file size: 51732] = query file [type size]

	--test-- "query file name"
		;@@ https://github.com/Oldes/Rebol-issues/issues/2442
		file: %files/čeština.txt
		--assert not none? find (query file 'name) file

	--test-- "query file info (port)"
		;@@ https://github.com/Oldes/Rebol-issues/issues/2008
		file: open %files/alice29.txt.gz
		--assert (words-of system/standard/file-info) = query file none
		--assert 'file = query file 'type
		--assert date?   query file 'modified
		--assert 51732 = query file 'size
		--assert [file 51732] = query file [:type :size]
		--assert [type: file size: 51732] = query file [type size]
		close file

	--test-- "write/lines"
		;@@ https://github.com/Oldes/Rebol-issues/issues/2102
		write/lines %tmp.txt {a^/}
		--assert ["a" ""] = read/lines %tmp.txt
		;@@ https://github.com/Oldes/Rebol-issues/issues/2429
		--assert "a^/b^/" = read/string write/lines %tmp.txt ["a" "b"]
		;@@ https://github.com/Oldes/Rebol-issues/issues/612
		--assert 'file = exists? %tmp.txt
		delete %tmp.txt

	--test-- "read/lines - issue/1794"
		--assert 1 = length? read/lines %files/issue-1794.txt

	--test-- "read/string - issue/622"
		;@@ https://github.com/Oldes/Rebol-issues/issues/622
			; making file where is one CRLF and one LF
			write %files/issue-622.txt to-binary "a^M^/b^/c"
			--assert "a^M^/b^/c" = to string! read %files/issue-622.txt
			--assert "a^/b^/c" = deline to string! read %files/issue-622.txt
			--assert "a^/b^/c" = read/string %files/issue-622.txt
			delete %files/issue-622.txt

	--test-- "read write CRLF conversion"
		;@@ https://github.com/Oldes/Rebol-issues/issues/2586
		;; In these tests are used #"a" and #"á" to have internally plain and wide strings
		;; write/binary keeps the linefeeds without modifications
		--assert     #{0A} = read write/binary %tmp next "a^/"
		--assert     #{0A} = read write/binary %tmp next "á^/"
		--assert   #{0D0A} = read write/binary %tmp next "a^M^/"
		--assert   #{0D0A} = read write/binary %tmp next "á^M^/"
		--assert #{0D0D0A} = read write/binary %tmp next "a^M^M^/"
		--assert #{0D0D0A} = read write/binary %tmp next "á^M^M^/"
		--assert #{0D0A0A} = read write/binary %tmp next "a^M^/^/"
		--assert #{0D0A0A} = read write/binary %tmp next "á^M^/^/"
		;; it is possible to get the original string using implicit conversion
		--assert "a^/"     = to string! read write/binary %tmp "a^/"
		--assert "á^/"     = to string! read write/binary %tmp "á^/"
		--assert "a^M^/"   = to string! read write/binary %tmp "a^M^/"
		--assert "á^M^/"   = to string! read write/binary %tmp "á^M^/"
		--assert "a^M^M^/" = to string! read write/binary %tmp "a^M^M^/"
		--assert "á^M^M^/" = to string! read write/binary %tmp "á^M^M^/"
		--assert "a^M^/^/" = to string! read write/binary %tmp "a^M^/^/"
		--assert "á^M^/^/" = to string! read write/binary %tmp "á^M^/^/"
;@@ Should we keep this conversion? Now (since 3.19.5) it is not enabled.
;-		either system/platform = 'Windows [
;-			;; on Windows `write` converts LF to CRLF by default (if the input is string!)
;-			--assert     #{0D0A} = read write %tmp next "a^/"
;-			--assert     #{0D0A} = read write %tmp next "á^/"
;-			;; when there is already CRLF, it does not write it like CRCRLF!
;-			--assert     #{0D0A} = read write %tmp next "a^M^/"
;-			--assert     #{0D0A} = read write %tmp next "á^M^/"
;-			--assert   #{0D0D0A} = read write %tmp next "a^M^M^/"
;-			--assert   #{0D0D0A} = read write %tmp next "á^M^M^/"
;-			--assert #{0D0A0D0A} = read write %tmp next "a^M^/^/"
;-			--assert #{0D0A0D0A} = read write %tmp next "á^M^/^/"
;-		][
			;; on all other platforms it doesn't modify!
			--assert     #{0A} = read write %tmp next "a^/"
			--assert     #{0A} = read write %tmp next "á^/"
			--assert   #{0D0A} = read write %tmp next "a^M^/"
			--assert   #{0D0A} = read write %tmp next "á^M^/"
			--assert #{0D0D0A} = read write %tmp next "a^M^M^/"
			--assert #{0D0D0A} = read write %tmp next "á^M^M^/"
			--assert #{0D0A0A} = read write %tmp next "a^M^/^/"
			--assert #{0D0A0A} = read write %tmp next "á^M^/^/"
;-		]
		;; read/string converts CRLF (or plain CR) to LF
		--assert   "^/" = read/string write/binary %tmp next "a^/"
		--assert   "^/" = read/string write/binary %tmp next "á^/"
		--assert   "^/" = read/string write/binary %tmp next "a^M"
		--assert   "^/" = read/string write/binary %tmp next "á^M"
		--assert   "^/" = read/string write/binary %tmp next "a^M^/"
		--assert   "^/" = read/string write/binary %tmp next "á^M^/"
		--assert "^/^/" = read/string write/binary %tmp next "a^M^M^/"
		--assert "^/^/" = read/string write/binary %tmp next "á^M^M^/"
		--assert "^/^/" = read/string write/binary %tmp next "a^M^/^/"
		--assert "^/^/" = read/string write/binary %tmp next "á^M^/^/"


	--test-- "write file result - wish/2337"
		;@@ https://github.com/Oldes/Rebol-issues/issues/2337
		--assert file? write %foo "hello"
		;@@ https://github.com/Oldes/Rebol-issues/issues/67
		--assert "test" = read/string write %foo "test"
		delete %foo

	--test-- "write non binary data to file"
		;@@ https://github.com/Oldes/Rebol3/issues/16
		--assert "make object! [^/    type: 'foo^/]" = read/string write %foo object [type: 'foo]
		--assert "[a: 1]" = read/string write %foo [a: 1]
		--assert "<foo>"  = read/string write %foo <foo>
		delete %foo

	--test-- "open/close file"
		;@@ https://github.com/Oldes/Rebol-issues/issues/1456
		;@@ https://github.com/Oldes/Rebol-issues/issues/1453
		file: %tmp-1456
		write file "abc"
		--assert #{616263} = read file
		port: open file
		--assert #{616263} = read port
		--assert open? port
		--assert empty? read port ; because the port is still open, but we are at tail already
		close port
		--assert not open? port
		--assert #{616263} = read port ;port was not one, so it's opened for read action
		--assert not open? port ;but was closed again by read
		--assert #{616263} = read port ;so next read is again full
		delete %tmp-1456

	--test-- "write/part"
		;@@ https://github.com/Oldes/Rebol-issues/issues/445
		a: make binary! 100000
		insert/dup a #{00} 100000
		write %zeroes-445.txt a
		; write junk bug
		f: open %zeroes-445.txt
		write/part f #{1020304050} 100
		close f
		--assert 2851051 = checksum read %zeroes-445.txt 'crc24
		delete %zeroes-445.txt

	--test-- "write/append"
		;@@ https://github.com/Oldes/Rebol-issues/issues/443
		--assert all [
			not error? try [write %issue-443 "test"]
			not error? try [write/append %issue-443 "443"]
			"test443" = read/string %issue-443
			not error? try [delete %issue-443]
		]

	--test-- "write/seek"
		;@@ https://github.com/Oldes/Rebol-issues/issues/552
		--assert file? write %file-552 to-binary "Hello World!"
		--assert port? f: open/seek %file-552
		--assert "Hello World!" = to-string read/seek f 0
		--assert file? write/seek f to-binary "a" 4  ; In range
		--assert file? write/seek f to-binary " Goodbye World!" 12  ; Out of range
		--assert "Hella World! Goodbye World!" = to-string read/seek f 0
		--assert port? close f
		try [delete %file-552]
		--assert all [
			port? p: open/new %file-552
			file? write p "a"
			0 = length? p
			1 = size? p
			tail? read p
			file? write p "b"
			0 = length? p
			2 = size? p
			tail? read p
			#{6162} = read/seek p 0
			tail? read p
			file? write back p "xy"
			#{617879} = read head p
			#{617879} = read/seek p 0
			0 = length? p
			3 = size? p
			port? close p
			not error? try [delete %file-552]
		]

	--test-- "read/part"
		;@@ https://github.com/Oldes/Rebol-issues/issues/2505
		--assert all [
			file? write %12345 "12345"
			port? p: open/read/seek %12345
			#{31}   == read/part p 1 ; advances!
			#{3233} == read/part p 2
			#{3132} == read/part head p 2
			#{}     == read/part tail p 2
			#{35}   == read/part tail p -1 ;- no crash!
			#{3435} == read/part tail p -2
			all [error? e: try [read/part p -20]  e/id = 'out-of-range]
			port? close p
			not error? try [delete %12345]
		]
	--test-- "skip/at on file port"
		write %12345 "12345"
		p: open/read/seek %12345
		;@@ https://github.com/Oldes/Rebol-issues/issues/2506
		--assert all [
			1 = index? head p
			3 = index? skip p 2
			5 = index? skip p 2
			6 = index? tail p
			6 = index? skip p 20
			1 = index? skip head p -10
			1 = index? back head p  
			1 = index? back back head p
		]
		--assert all [
			6 = index? tail p
			6 = index? at p 20
			2 = index? at p 2
			2 = index? at p 2
			1 = index? at p 0
			1 = index? at p -10
		]
		--assert all [
			6 = index? tail p
			6 = index? atz p 20
			3 = index? atz p 2
			3 = index? atz p 2
			1 = index? atz p 0
			1 = index? atz p -10
		]
		--assert all [
			5 = indexz? tail p
			5 = indexz? atz p 20
			2 = indexz? atz p 2
			2 = indexz? atz p 2
			0 = indexz? atz p 0
			0 = indexz? atz p -10
		]
		close p
		delete %12345

	--test-- "CLEAR file port"
		;@@ https://github.com/Oldes/Rebol-issues/issues/812
		--assert all [
			file? write %file-812 "Hello World!"
			port? f: open %file-812
			"Hello World!" = read/string f
			13 = index? f
			port? clear f ; this actually does not clear the file as we are at the end of the stream
			0  = length? f
			12 =   size? f
			"Hello" = read/seek/string/part f 0 5
			6  =  index? f
			7  = length? f
			12 =   size? f
			port? clear f ; this should truncate the file
			0 = length? f
			5 =   size? f
			port? close f
			all [ ; It is not allowed because the port is no longer open
				error? e: try [length? f]
				e/id = 'not-open
			]
			all [ ; It is not allowed to clear a port that is not open
				error? e: try [clear f]
				e/id = 'not-open
			]
			port? f: open %file-812
			port? clear f ; this should clear the file completely, because the position is at its head
			0 = size? f
			port? close f
			0 = size? %file-812
			not error? try [delete %file-812]
		]
		--assert all [
			file? write %file-812-b "Hello World!"
			port? f: skip open %file-812-b 5
			6 = index? f
			port? clear f ; this should truncate the file
			0 = length? f
			5 = size? f   ; becase that is number of all bytes in the file
			port? close f
			5 = size? %file-812-b
			not error? try [delete %file-812-b]
		]
		;; When the port is opened with a read-only policy, there must be an error on clear.
		--assert all [
			file? write %file-812-c "No clear!"
			port? f: open/read %file-812-c
			error? e: try [clear f]
			e/id = 'write-error
			port? close f
			not error? try [delete %file-812-c]
		]



	--test-- "RENAME file"
		;@@ https://github.com/Oldes/Rebol-issues/issues/446
		--assert all [
			not error? try [write %issue-446 "test"]
			not error? try [rename %issue-446 %issue-446.txt]
			"test" = read/string %issue-446.txt
			not error? try [delete %issue-446.txt]
		]
	--test-- "DELETE file"
		;@@ https://github.com/Oldes/Rebol-issues/issues/2447
		--assert all [
			logic? v: try [delete %not-exists]
			not v
		]
		; create locked file...
		p: open %issue-2447

		either system/platform = 'Windows [
		; should not be possible to delete it on Windows..
			--assert error? try [delete %issue-2447]
		][
		; on Posix it can be deleted
			--assert not error? try [delete %issue-2447]
		]
		; close the file handle...
		close p
		if system/platform = 'Windows [
			; now it may be deleted..
			--assert  port? try [delete %issue-2447]
		]
		; validate...
		--assert not exists? %issue-2447

	--test-- "WRITE/APPEND file-port"
		--assert all [
			not error? try [
				p: open/new %issue-1894
				write/append p #{CAFE 00}
				write/append p newline
				write/append p #"č"    ;; 2 bytes in UTF-8
				write/append p #"😀"   ;; 4 bytes in UTF-8
				close p
				p: open %issue-1894
				write/append p #{00 DEAD}
				close p
			]
			#{CAFE 00 0A C48D F09F9880 00 DEAD} = read %issue-1894
		]

	--test-- "APPEND file-port"
		;@@ https://github.com/Oldes/Rebol-issues/issues/1894
		--assert all [
			not error? try [
				p: open/new %issue-1894
				append p "Hello"
				append p newline
				close p
				p: open %issue-1894
				append p #{5265626F6C}
				close p
			]
			"Hello^/Rebol" = read/string %issue-1894
		]
		p: open %issue-1894
		--assert all [error? e: try [append/dup p LF 10]  e/id = 'bad-refines]
		--assert all [error? e: try [append/only p "aa"]  e/id = 'bad-refines]
		close p
		try [delete %issue-1894]

if all [system/platform != 'Windows exists? %/proc/cpuinfo] [
	--test-- "Reading from /proc files on Linux"
	;@@ https://github.com/Oldes/Rebol-issues/issues/2303
		;; reading complete file
		--assert all [
			not error? info: try [read %/proc/cpuinfo]
			0 < len: length? info
			print to string! info
		]
		;; test when requested longer part of the virtual file
		--assert all [
			not error? info: try [read/part %/proc/cpuinfo len + 1000]
			len == length? info
		]
		;; test when requested just a short part of the virtual file
		--assert all [
			not error? info: try [read/part %/proc/cpuinfo 10]
			10 == length? info
		]
		;; read a POSIX virtual file in chunks using an open port
		--assert all [
			port? port: try [open/read %/proc/cpuinfo]
			bin: make binary! 16000
			while [not empty? tmp: read/part port 1024][append bin tmp]
			equal? bin try [read %/proc/cpuinfo]
			port? try [close port]
			not open? port
		]
]
	--test-- "Reading an empty file"
		--assert all [
			file? write %empty ""
			0 = length? read %empty
			0 = length? read/part %empty 1000
			port? delete %empty
		]

	--test-- "Query empty file name"
	;@@ https://github.com/Oldes/Rebol-issues/issues/2661
		--assert none? query %"" 'type

	--test-- "Closed port does not share state with a port opened later"
		;; The state of a closed port was returned to the pool while the port
		;; still referred to it, so it became the state of the next opened port!
		write %tmp-a.txt "AAAA"
		write %tmp-b.txt "BBBB"
		a: open %tmp-a.txt
		close a
		b: open %tmp-b.txt
		--assert not same? a/state b/state
		--assert not open? a
		--assert open? b
		--assert "AAAA" = read/string a ;; not the content of the other file!
		--assert port? try [close a]    ;; must not close the other port
		--assert open? b
		--assert "BBBB" = read/string b
		close b
		--assert not open? b

	--test-- "Reopen a closed port"
		a: open %tmp-a.txt
		close a
		--assert all [
			port? try [open a]
			open? a
			"AAAA" = read/string a
		]
		close a
		--assert not open? a
		recycle ;; the released state is still referred by the port
		--assert not open? a
		--assert all [
			port? try [open a]
			open? a
			port? try [close a]
		]

	--test-- "Wait on a closed port"
		--assert not error? try [wait [a 0.01]]
		--assert not open? a
		delete %tmp-a.txt
		delete %tmp-b.txt

===end-group===


===start-group=== "Reading with a negative part before the start of a file"
;; READ/PART with a negative length reaching before the start of the file
;; failed without closing the file, which READ had opened itself.
file: %negative-part.bin
write file #{00010203040506070809}

--test-- "a negative part reads back from the position"
	--assert #{020304} = read/seek/part file 5 -3

--test-- "a negative part before the start is out of range"
	--assert all [
		error? e: try [read/seek/part file 2 -5]
		e/id = 'out-of-range
	]

--test-- "the file is closed after the error"
	;; Windows refuses to delete an open file
	--assert not error? try [delete file]
	--assert not exists? file

--test-- "copy with a negative part before the start is out of range"
	write file #{00010203040506070809}
	port: open/read file
	--assert all [
		error? e: try [copy/part port -1]
		e/id = 'out-of-range
	]
	--assert 1 = index? port
	close port

delete file
===end-group===


===start-group=== "Reading a virtual file bigger than one read can return"
;; Posix virtual files report their size as 0, so their real size is
;; counted while reading. When it was bigger than one read can return,
;; the read failed with a no-memory error and READ left the file open.
;; COPY on a port also ignored read errors.
;; Uses /dev/zero, so it runs only on Posix (it reads 2GB of zeros).
if system/platform <> 'Windows [
	--test-- "a part of a virtual file is read"
		--assert #{00000000} = read/part %/dev/zero 4

	--test-- "reading a virtual file bigger than one read is refused"
		--assert all [
			error? e: try [read %/dev/zero]
			e/id = 'size-limit
		]

	--test-- "copy of a virtual file bigger than one read is refused"
		port: open/read %/dev/zero
		--assert all [
			error? e: try [copy port]
			e/id = 'size-limit
		]
		close port
]
===end-group===


===start-group=== "SKIP and AT on a file port past 2GB"
;; SKIP, AT and ATZ on a file port took only 32 bit positions, so they
;; failed with an out-of-range error for positions past 2GB.
;; They take 64 bit positions now, still limited to the file.
file: %skip-at.bin
write file #{00010203040506070809}
port: open/read/seek file

--test-- "skip past 2GB goes to the tail"
	skip port 3000000000
	--assert tail? port
	--assert 11 = index? port

--test-- "skip back past 2GB goes to the head"
	skip port -3000000000
	--assert head? port

--test-- "skip within the file"
	skip port 4
	--assert 5 = index? port
	--assert #{0405} = copy/part port 2

--test-- "at past 2GB goes to the tail"
	at port 5000000000
	--assert tail? port

--test-- "atz past 2GB goes to the tail"
	head port
	atz port 5000000000
	--assert tail? port

--test-- "at 0 goes to the head"
	at port 0
	--assert head? port

close port
delete file
===end-group===


===start-group=== "Writing past the end of a file"
file: %write-seek.bin
if exists? file [delete file]

--test-- "write/seek past the end of a new file"
	write/seek file #{2A} 9
	--assert 10 = size? file
	--assert #{0000000000000000002A} = read file

--test-- "write/seek past the end of an existing file"
	write/seek file #{2B} 14
	--assert 15 = size? file
	--assert #{0000000000000000002A000000002B} = read file

--test-- "write/seek within the file"
	write/seek file #{2C} 0
	--assert #{2C00000000000000002A} = read/part file 10
	--assert 15 = size? file

--test-- "write/seek past the end of an open port"
	port: open/seek file
	write/seek port #{2D} 19
	close port
	--assert 20 = size? file
	--assert #{2B000000002D} = read/seek file 14

--test-- "read/seek past the end reads nothing"
	--assert empty? read/seek file 100

delete file
===end-group===


===start-group=== "Reading a file bigger than one read can return"
file: %read-size-limit.bin
size: 2'855'581'538 ;bytes
write/seek file #{2A} size - 1

--test-- "the file has its size"
	--assert size = size? file

--test-- "reading a file bigger than one read is refused"
	--assert all [
		error? e: try [read file]
		e/id = 'size-limit
	]

--test-- "the file is closed after the refused read"
	;; it can be deleted (Windows refuses to delete an open file) and read again
	--assert error? try [read file]

--test-- "a part of the file is read"
	--assert 10 = length? read/part file 10

--test-- "the end of the file is read"
	--assert #{2A} = read/seek file size - 1

--test-- "a part bigger than one read is refused"
	--assert all [
		error? e: try [read/part file 2147483647]
		e/id = 'size-limit
	]

--test-- "a part of more than 4GB does not wrap"
	;; 4294967306 used to wrap to 10 bytes
	--assert error? try [read/part file 4294967306]

--test-- "copy from an open port is limited too"
	port: open/read file
	--assert error? try [copy port]
	--assert 10 = length? copy/part port 10
	close port

delete file
===end-group===


===start-group=== "SYSTEM"
	--test-- "query system://"
	;@@ https://github.com/Oldes/Rebol-issues/issues/1373
	;; not implemented yet!
		--assert all [error? e: try [query system:// object!]  e/id = 'no-port-action]

	--test-- "event scheme removed"
		--assert none? in system/schemes 'event
		--assert none? in system/ports 'event
		--assert error? try [open [scheme: 'event]]
	--test-- "system/view removed"
		--assert none? in system 'view
	--test-- "system and callback ports still open"
		--assert port? system/ports/system
		--assert port? system/ports/callback
	--test-- "system ports cannot be closed"
		--assert error? try [close system/ports/system]
		--assert error? try [close system/ports/callback]
	--test-- "open of a system port is a no-op"
		--assert same? system/ports/system open system/ports/system
	--test-- "events still processed after the close attempts"
		--assert none? wait 0.01
		;; async callbacks still reach their port
		--assert port? system/ports/callback
===end-group===


===start-group=== "timer scheme"
	--test-- "repeating timer"
		n: 0  e: none
		t: open [scheme: 'timer timeout: repeat: 0.1]
		t/awake: func [event] [n: n + 1  e: event  false]
		wait 0.55
		--assert all [n >= 4  n <= 6]
		--assert event? e
		--assert e/type = 'time
		--assert same? e/port t
	--test-- "close and reopen"
		--assert open? t
		close t
		--assert not open? t
		n: 0  wait 0.3
		--assert n = 0
		open t
		wait 0.35
		--assert n >= 2
		close t
	--test-- "one-shot timer"
		m: 0
		t1: open [scheme: 'timer timeout: 0.1 awake: func [event] [m: m + 1  false]]
		wait 0.4
		--assert m = 1
		--assert not open? t1
	--test-- "time! value"
		m: 0
		t1: open [scheme: 'timer timeout: 0:0:0.1 awake: func [event] [m: m + 1  false]]
		wait 0.25
		--assert m = 1
	--test-- "wait on a timer port"
		t1: open [scheme: 'timer timeout: 0.1] ;; default awake returns true
		--assert same? t1 wait [t1 1]
	--test-- "invalid timer specs"
		--assert error? try [open [scheme: 'timer]]
		--assert error? try [open [scheme: 'timer timeout: -1]]
		--assert error? try [open [scheme: 'timer repeat: "1"]]
	--test-- "unreferenced timer is released by GC"
		n: 0
		t: open [scheme: 'timer repeat: 0.05 awake: func [event] [n: n + 1  false]]
		wait 0.2
		--assert n > 0
		t: none
		n1: n  wait 0.2
		--assert n > n1        ;; still active until GC
		loop 2 [recycle recycle]
		n: 0  wait 0.2
		--assert n = 0         ;; released
	--test-- "kept handle does not keep the timer alive"
		n: 0
		t: open [scheme: 'timer repeat: 0.05 awake: func [event] [n: n + 1  false]]
		h: t/state  t: none
		loop 2 [recycle recycle]
		n: 0  wait 0.2
		--assert n = 0
		h: none

	--test-- "two timers in the same wait"
		a: b: 0  wrong: 0
		t1: open [scheme: 'timer timeout: repeat: 0.1]
		t2: open [scheme: 'timer timeout: repeat: 0.25]
		t1/awake: func [e] [if not same? e/port t1 [++ wrong]  ++ a  false]
		t2/awake: func [e] [if not same? e/port t2 [++ wrong]  ++ b  false]
		wait 1.05
		close t1  close t2
		--assert all [a >= 9  a <= 11]   ;; ~10 ticks of 0.1s
		--assert all [b >= 3  b <= 5]    ;; ~4 ticks of 0.25s
		--assert zero? wrong             ;; each event went to its own port

	--test-- "one-shot and repeating timer in the same wait"
		a: b: 0
		t1: open [scheme: 'timer timeout: 0.2   awake: func [e] [++ a  false]]
		t2: open [scheme: 'timer repeat:  0.1   awake: func [e] [++ b  false]]
		wait 0.55
		--assert a = 1                   ;; one-shot fired exactly once
		--assert not open? t1            ;; ...and disarmed itself
		--assert all [b >= 4  b <= 6]    ;; repeating one kept going
		--assert open? t2
		close t2

	--test-- "closing one timer does not stop the other"
		a: b: 0
		t1: open [scheme: 'timer timeout: repeat: 0.1 awake: func [e] [++ a  false]]
		t2: open [scheme: 'timer timeout: repeat: 0.1 awake: func [e] [++ b  if b = 2 [close t1]  false]]
		wait 0.55
		close t2
		--assert a <= 3                  ;; t1 stopped early (closed from t2's awake)
		--assert all [b >= 4  b <= 6]    ;; t2 kept running

	--test-- "dt measures wait"
		t: dt [wait 0.2]
		--assert all [t >= 0:0:0.19  t < 0:0:0.5]
	--test-- "timer interval matches measured time"
		n: 0
		t: open [scheme: 'timer timeout: repeat: 0.1 awake: func [e] [n: n + 1  false]]
		d: dt [wait 1.05]
		close t
		--assert all [n >= 9  n <= 11]
		--assert all [d >= 0:0:1  d < 0:0:1.5]
===end-group===

===start-group=== "timer precision"
	--test-- "60 fps timer"
		n: 0
		t: open [scheme: 'timer repeat: 1 / 60 awake: func [e] [++ n  false]]
		wait 1
		close t
		--assert all [n >= 58  n <= 61]
	--test-- "60 fps timer in a short wait"
		n: 0
		t: open [scheme: 'timer repeat: 1 / 60 awake: func [e] [++ n  false]]
		loop 4 [wait 0.25]               ;; res < 1000 path
		close t
		--assert all [n >= 57  n <= 61]
	--test-- "late ticks are caught up"
		n: 0  slow: true
		t: open [scheme: 'timer repeat: 0.05 awake: func [e] [
			++ n
			if slow [slow: false  s: stats/timer  until [stats/timer - s > 0:0:0.12]] ;; block ~2 ticks
			false
		]]
		wait 1.01
		close t
		--assert all [n >= 19  n <= 21]  ;; missed ticks were delivered
	--test-- "too late ticks are dropped (resync)"
		n: 0  slow: true
		t: open [scheme: 'timer repeat: 0.05 awake: func [e] [
			++ n
			if slow [slow: false  s: stats/timer  until [stats/timer - s > 0:0:0.5]] ;; block ~10 ticks
			false
		]]
		wait 1.01
		close t
		--assert n < 17                  ;; backlog over 4 ticks was dropped
===end-group===


===start-group=== "Scheme modules imported on first use"
	--test-- "delayed module providing a scheme"
		sys/load-module/delay {Rebol [name: test-lazy-scheme type: module options: [delay]] sys/make-scheme [name: 'test-lazy-scheme title: "Lazy"]}
		--assert block? select system/modules 'test-lazy-scheme
		--assert none? in system/schemes 'test-lazy-scheme
		--assert port? p: make port! test-lazy-scheme://x
		--assert module? select system/modules 'test-lazy-scheme
		--assert "Lazy" = p/scheme/title
	--test-- "module file in the modules directory"
		dir: system/options/modules
		system/options/modules: make-dir %tmp-modules/
		write %tmp-modules/test-lazy-file.reb {Rebol [name: test-lazy-file type: module] sys/make-scheme [name: 'test-lazy-file title: "Lazy file"]}
		--assert port? p: make port! test-lazy-file://x
		--assert "Lazy file" = p/scheme/title
		--assert module? select system/modules 'test-lazy-file
		system/options/modules: dir
		delete %tmp-modules/test-lazy-file.reb
		delete %tmp-modules/
	--test-- "scheme provided by a module with another name"
		;; https scheme is in the http module
		--assert port? p: make port! https://example.com/
		--assert module? select system/modules 'http
		--assert 'https = p/scheme/name
	--test-- "unknown scheme"
		--assert all [error? e: try [make port! test-unknown-scheme://x] e/id = 'no-scheme]
	--test-- "module which does not provide the scheme"
		;; already imported module is not imported again
		--assert all [error? e: try [make port! help://x] e/id = 'no-scheme]

===end-group===


===start-group=== "system/ports/output"
	console-port: system/ports/output

	--test-- "print to string!"
		out: make string! 10
		system/ports/output: out
		print "hi" prin 1 probe [a]
		system/ports/output: console-port
		--assert out = "hi^/1[a]^/"

	--test-- "print to string! - not only ASCII"
		out: make string! 10
		system/ports/output: out
		prin "č"
		system/ports/output: console-port
		--assert out = "č"
		--assert 1 = length? out

	--test-- "print to binary!"
		out: make binary! 10
		system/ports/output: out
		prin "č"
		system/ports/output: console-port
		--assert out = #{C48D}

	--test-- "print to a port"
		sys/make-scheme [
			title: "Output test" name: 'output-test
			actor: [
				open:  func [port][port/data: copy "" port]
				write: func [port data][
					append port/data to string! data
					;; goes to the console, not back into this port
					prin ""
					port
				]
			]
		]
		port: open output-test://
		system/ports/output: port
		print "hi"
		prin 42
		system/ports/output: console-port
		--assert port/data = "hi^/42"

	--test-- "failing port target"
		sys/make-scheme [
			title: "Failing output" name: 'output-fail
			actor: [
				open:  func [port][port]
				write: func [port data][do make error! "boom"]
			]
		]
		system/ports/output: open output-fail://
		--assert error? try [print "x"]
		;; the console is the output again, so the error could be seen
		--assert none? system/ports/output
		system/ports/output: console-port

	--test-- "console port write is not redirected"
		out: make string! 10
		system/ports/output: out
		write console-port ""
		system/ports/output: console-port
		--assert empty? out

	--test-- "unusable target means the console"
		system/ports/output: 42
		--assert unset? print ""   ;; no error
		system/ports/output: console-port

	--test-- "protected string target"
		out: protect copy ""
		system/ports/output: out
		--assert error? try [prin "x"]
		system/ports/output: console-port

	--test-- "REPL output is not redirected"
		;; the line editor writes to the console port directly
		ed: make line-editor! [prompt: ""]
		out: make string! 10
		system/ports/output: out
		ed/result: 1
		ed/on-result                      ;; result, prompt and flush
		ed/show-status 'test "status"
		ed/hide-status
		ed/out LF
		system/ports/output: console-port
		--assert empty? out

	--test-- "ask and input use system/ports/input"
		answers: ["one" "two" "pw" "pw" "y"]
		sys/make-scheme [
			title: "Input test" name: 'input-test
			actor: [
				open:  func [port][port/data: copy "" port]
				read:  func [port][take answers]
				write: func [port data][append port/data data port]
			]
		]
		console-in: system/ports/input
		port: open input-test://
		out: make string! 10
		system/ports/input: port
		system/ports/output: out
		a1: ask "Q? "
		a2: ask/hide "H? "                    ;; not the console: just reads
		a3: ask-password/confirm "P? "
		a4: confirm "Sure? "
		system/ports/input: console-in
		system/ports/output: console-port
		--assert a1 = "one"
		--assert a2 = "two"
		--assert a3 = "pw"
		--assert a4 = true
		--assert port/data = "Q? H? P? Repeat password: Sure? "
		--assert empty? out

	--test-- "input-port reopens the console"
		console-in: system/ports/input
		system/ports/input: none
		port: input-port
		--assert 'console = port/scheme/name
		system/ports/input: console-in

===end-group===

===start-group=== "read-key from system/ports/input"
	console-in: system/ports/input
	keys: [#"a" up #"^C" #"y" #"x"]
	sys/make-scheme [
		title: "Key test" name: 'key-test
		actor: [
			open: func [port][port]
			take: func [port][                ;; one key per call
				system/state/control?: did find [up] first keys
				lib/take keys              ;; `take` here is this actor's own
			]
		]
	]
	--test-- "read-key takes from a custom input port"
		system/ports/input: open key-test://
		k1: read-key
		k2: read-key
		ctrl?: system/state/control?
		system/ports/input: console-in
		system/state/control?: false
		--assert k1 = #"a"
		--assert k2 = 'up
		--assert ctrl?                       ;; as set by the port

	--test-- "wait-key with a custom input port"
		system/ports/input: open key-test://
		k3: wait-key                          ;; CTRL+C means none
		k4: wait-key/only #"x"                ;; #"y" is skipped
		system/ports/input: console-in
		--assert none? k3
		--assert k4 = #"x"
		--assert empty? keys

	--test-- "take on a custom input port"
		append keys #"z"
		port: open key-test://
		--assert #"z" = take port

===end-group===

===start-group=== "rebol-console with a custom input port"
	--test-- "the REPL reads keys from system/ports/input"
		;; runs even when not started from a terminal (no `tty?`)
		keys: [#"1" #" " #"+" #" " #"2" #"^M" #"^C"]   ;; 1 + 2, Enter, CTRL+C ends it
		output: make string! 100
		sys/make-scheme [
			title: "REPL test" name: 'repl-test
			actor: [
				open:  func [port][port]
				take:  func [port][lib/take keys]
				write: func [port data][append output data  port]
			]
		]
		console-in:  system/ports/input
		console-cur: system/console/current
		;; not the root console, so no history is loaded or saved
		system/console/current: context []
		system/ports/input: open repl-test://
		rebol-console
		system/ports/input: console-in
		system/console/current: :console-cur
		--assert empty? keys
		--assert did find output "== "
		--assert did find output "(CTRL+C)"

===end-group===

===start-group=== "terminal-size"
	--test-- "terminal-size of a non-port is the default"
		--assert 80x24 = terminal-size make string! 10
		--assert 80x24 = terminal-size none

	--test-- "terminal-size of a custom port"
		sys/make-scheme [
			title: "Size test" name: 'size-test
			actor: [
				open:  func [port][port]
				query: func [port field /local info][
					info: [window-cols 100 window-rows 30]
					either block? field [               ;; like the console port
						collect [foreach f field [keep select info f]]
					][	select info field ]
				]
			]
		]
		--assert 100x30 = terminal-size open size-test://

	--test-- "terminal-size of a port without query"
		sys/make-scheme [
			title: "No size test" name: 'no-size-test
			actor: [open: func [port][port]]
		]
		--assert 80x24 = terminal-size open no-size-test://

===end-group===

===start-group=== "input/hide with a custom input port"
	--test-- "input/hide turns the echo off and on again"
		echo-log: copy []
		sys/make-scheme [
			title: "Hidden input test" name: 'hide-test
			actor: [
				open:   func [port][port]
				read:   func [port]["secret"]
				write:  func [port data][port]
				modify: func [port field value][repend echo-log [field value] value]
			]
		]
		console-in: system/ports/input
		system/ports/input: open hide-test://
		pass: ask/hide "Password: "
		line: input
		system/ports/input: console-in
		--assert pass = "secret"
		--assert line = "secret"
		--assert echo-log = reduce ['echo false 'echo true]   ;; only for /hide

	--test-- "input/hide with a port without modify"
		sys/make-scheme [
			title: "Hidden input test 2" name: 'hide-test-2
			actor: [
				open: func [port][port]
				read: func [port]["secret"]
				write: func [port data][port]
			]
		]
		system/ports/input: open hide-test-2://
		pass: input/hide
		system/ports/input: console-in
		--assert pass = "secret"

===end-group===

===start-group=== "read-key/all"
	--test-- "read-key/all with a port which supports take/all"
		keys: [#"a" #"b" #"c"]
		writes: 0
		sys/make-scheme [
			title: "Keys test" name: 'keys-test
			actor: [
				open:  func [port][port]
				take:  func [port /all][
					either all [also copy keys clear keys][lib/take keys]
				]
				write: func [port data][writes: writes + 1  port]
			]
		]
		console-in: system/ports/input
		system/ports/input: open keys-test://
		k: read-key/all
		system/ports/input: console-in
		--assert k = [#"a" #"b" #"c"]

	--test-- "read-key/all with a port without take/all"
		keys: [#"a" #"b"]
		system/ports/input: open key-test://   ;; its take has no /all
		k: read-key/all
		system/ports/input: console-in
		--assert k = [#"a"]

	--test-- "the REPL writes pending keys at once"
		keys: [#"1" #" " #"+" #" " #"2" #"^M" #"^C"]   ;; all taken at once
		writes: 0
		console-cur: system/console/current
		system/console/current: context []   ;; not the root console (no history)
		system/ports/input: open keys-test://
		rebol-console
		system/ports/input: console-in
		system/console/current: :console-cur
		--assert empty? keys
		;; key by key it would be a write per key at least
		--assert writes < length? [#"1" #" " #"+" #" " #"2" #"^M" #"^C"]

===end-group===

===start-group=== "REPL reports an interrupted evaluation"
	--test-- "catch/quit returns a halt as an error"
		e: catch/quit [halt]
		--assert error? :e
		--assert e/id = 'halt
		e: catch/quit [quit/return 42]
		--assert e = 42
		system/state/quit?: false

	--test-- "halt shows (interrupted)"
		keys: [#"h" #"a" #"l" #"t" #"^M" #"^C"]
		output: make string! 100
		sys/make-scheme [
			title: "REPL halt test" name: 'repl-halt-test
			actor: [
				open:  func [port][port]
				take:  func [port][lib/take keys]
				write: func [port data][append output data  port]
			]
		]
		console-in:  system/ports/input
		console-cur: system/console/current
		system/console/current: context []   ;; not the root console (no history)
		system/ports/input: open repl-halt-test://
		rebol-console
		system/ports/input: console-in
		system/console/current: :console-cur
		--assert did find output "(interrupted)"
		--assert not find output "[ESC]"

===end-group===

===start-group=== "AT on a seekable port"
	;@@ https://github.com/Oldes/Rebol3/issues/749
	--test-- "at on a file port"
		write %issue-749 "abcdef"
		p: open %issue-749
		--assert 3 = index? skip p 2
		--assert port? at p 3
		--assert 3 = index? at p 3 ;; 1-based, same position as with the SKIP above
		--assert "ab" = to string! copy/part at p 1 2
		--assert "cd" = to string! copy/part at p 3 2
		close p
		delete %issue-749
===end-group===

~~~end-file~~~