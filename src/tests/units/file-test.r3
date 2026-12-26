Rebol [
	Title:   "Rebol3 file test script"
	Author:  "Oldes"
	File: 	 %file-test.r3
	Tabs:	 4
	Needs:   quick-test
	type:    private
]

secure [%/ allow]

~~~start-file~~~ "FILE tests"

===start-group=== "cd"
--test-- "cd / cd ~"
	dir: what-dir
	--assert all [
		not error? try [cd /]
		not error? try [cd ~]
	]
	change-dir dir
===end-group===

===start-group=== "concat url/file using path notation"
--test-- "issue-1427"
;@@https://github.com/Oldes/Rebol-issues/issues/1427
	url: http://www.rebol.com page: %/test.html
	--assert url/test  = http://www.rebol.com/test
	--assert url/:page = http://www.rebol.com/test.html
--test-- "issue-2585"
;@@ https://github.com/Oldes/Rebol-issues/issues/2585
	url: http://www/
	dir: %path/
	file: next %a/bc ;== %/bc
	--assert dir/:file = %path/bc
	--assert url/:file = http://www/bc
	file: next file  ;== %bc
	--assert dir/:file = %path/bc
	--assert url/:file = http://www/bc
	file: next file  ;== %c
	--assert dir/:file = %path/c
	--assert url/:file = http://www/c
--test-- "concat with integer"
;@@ https://github.com/Oldes/Rebol-issues/issues/2306
	dir: %path
	--assert dir/1 = %path/1
	--assert #"p" = pick dir 1

===end-group===

===start-group=== "UN/DIRIZE"
	--test-- "dirize"
	--assert %file/ = dirize %file
	--test-- "undirize"
	;@@ https://github.com/Oldes/Rebol-issues/issues/619
	--assert %./file = undirize %./file/
===end-group===


===start-group=== "to-rebol-file"
--test-- "to-rebol-file with invalid volume format"
	if system/platform = 'Windows [
		--assert error? try [to-rebol-file "a:b:c"]
		--assert error? try [to-rebol-file "a\b:c"]
		--assert error? try [to-rebol-file "a:b\c:d"]
		--assert %/c/x = to-rebol-file "c:\\x"
		--assert %/c/  = to-rebol-file "c:\"
	]
===end-group===


===start-group=== "to-local-file"
--test-- "to-local-file with drive letter"
	if system/platform = 'Windows [
		--assert "c:\foo" = to-local-file %c:/foo
		--assert "c:\foo" = to-local-file/full %c:/foo
		--assert "c:\foo" = to-local-file/full %"c:\foo"
		--assert "c:\"    = to-local-file/full %c:/
		--assert "c:\foo" = to-local-file/full %/c/foo
	]
--test-- "file path with colon (Posix)"
	if system/platform <> 'Windows [
		--assert did all [
			make-dir %x:/
			write %x:/test.txt "ok"
			"ok" = read/string %x:/test.txt
			delete %x:/test.txt
			delete %x:/
		]
	]
--test-- "issue-2351"
	;@@ https://github.com/Oldes/Rebol-issues/issues/2351
	f: first read what-dir
	--assert  (to-rebol-file to-local-file/full f) = join what-dir f

	d: what-dir
	cd %/ f: first read %/
	--assert  (to-rebol-file to-local-file/full f) = join what-dir f
	cd d

--test-- "issue-1115"
	;@@ https://github.com/Oldes/Rebol-issues/issues/1115
	either system/platform = 'Windows [
		--assert "\\rodan\shareddocs"  = to-local-file %/rodan/shareddocs
		--assert "\\rodan\shareddocs\" = to-local-file %/rodan/shareddocs/
	][
		--assert "/rodan/shareddocs"  = to-local-file %/rodan/shareddocs
		--assert "/rodan/shareddocs/" = to-local-file %/rodan/shareddocs/
	]
	--assert %/rodan/shareddocs    = to-rebol-file "\\rodan\shareddocs"
	--assert %/rodan/shareddocs/   = to-rebol-file "\\rodan\shareddocs\"

if find [Linux macOS] system/platform [
--test-- "issue-2538"
	;@@ https://github.com/Oldes/Rebol-issues/issues/2538
	cd (mkdir %issue-2538)
	call/shell/wait "touch a:0:0"
	--assert %a%3A0%3A0 == to-rebol-file "a:0:0" 
	--assert %a%3A0%3A0 == f: first read %.
	--assert %a%3A0%3A0 == second split-path query f 'name
	delete f
	cd ..
	delete %issue-2538
]

===end-group===


===start-group=== "home directory (~)"
	home: dirize to-rebol-file get-env either system/platform = 'Windows ["USERPROFILE"]["HOME"]
--test-- "to-local-file with ~"
	--assert (to-local-file home) = to-local-file %~
	--assert (to-local-file home) = to-local-file %~/
	--assert (to-local-file home/foo) = to-local-file %~/foo
	--assert "~foo" = to-local-file %~foo  ;; only %~ and %~/ are expanded
	--assert (to-local-file/full join what-dir %~) = to-local-file/full %./~
--test-- "query %~"
	--assert home = query %~ 'name
	--assert 'dir = query %~ 'type
	--assert did exists? %~/
--test-- "change-dir %~"
	dir: what-dir
	change-dir %~
	--assert home = what-dir
	change-dir dir
===end-group===


===start-group=== "invalid paths with colon"
--test-- "colon not used as a volume separator"
	if system/platform = 'Windows [
		--assert all [error? e: try [read   %/c/aaa/c:/]  e/id = 'bad-file-path]
		--assert all [error? e: try [read   %c:/aaa/c:/]  e/id = 'bad-file-path]
		--assert all [error? e: try [read   %/c/aaa/c:x]  e/id = 'bad-file-path]
		--assert all [error? e: try [write  %/c/aaa/c:x ""] e/id = 'bad-file-path]
		--assert all [error? e: try [delete %/c/aaa/c:x]  e/id = 'bad-file-path]
		--assert all [error? e: try [query  %/c/aaa/c:x 'size]  e/id = 'bad-file-path]
	]
===end-group===


===start-group=== "to-real-file"
--test-- "On file"
	write file: %jesterka ""
	full: join what-dir file
	--assert equal? full to-real-file file
	--assert equal? full to-real-file join %./ file
	delete file
--test-- "On file with Unicode chars"
	;@@ https://github.com/Oldes/Rebol-issues/issues/2599
	write file: %jěštěrka ""
	full: join what-dir file
	--assert equal? full to-real-file file
	--assert equal? full to-real-file join %./ file
	delete file
--test-- "On directory"
	;@@ https://github.com/Oldes/Rebol-issues/issues/2600
	--assert equal? what-dir to-real-file %.
	--assert equal? what-dir to-real-file %./
	--assert equal? what-dir to-real-file %./files/../
--test-- "to-real-file of non-existent path"
	--assert none? to-real-file %not-existing-file
	--assert none? to-real-file %not-existing-dir/
	--assert none? to-real-file %not-existing-dir/file
--test-- "to-real-file with symlinks"
	dir: to-real-file make-dir %tmp-real-dir/
	write dir/file.txt "x"
	tgt: to-local-file dir
	if #"\" = last tgt [take/last tgt]
	either system/platform = 'Windows [
		call/shell/wait rejoin [{mklink /J tmp-real-link "} tgt {"}]
	][
		call/shell/wait rejoin [{ln -s "} tgt {" tmp-real-link}]
	]
	--assert dir = to-real-file %tmp-real-link
	--assert dir = to-real-file %tmp-real-link/
	--assert dir/file.txt = to-real-file %tmp-real-link/file.txt
	--assert none? to-real-file %tmp-real-link/missing
	delete dir/file.txt
	delete dir
	--assert none? to-real-file %tmp-real-link   ; dangling link
	call/shell/wait either system/platform = 'Windows [
		"rmdir tmp-real-link"
	][	"rm tmp-real-link" ]
===end-group===



===start-group=== "suffix?"
	--test-- "suffix? file!"
	--assert %.c = suffix? %b.c
	--assert %.c = suffix? %a/b.c

	--test-- "suffix? url!"
	;@@ https://github.com/Oldes/Rebol-issues/issues/2136
	--assert %.c = suffix? http://a/b.c
	--assert %.c = suffix? http://a/b.c?d.e
	--assert %.c = suffix? http://a/b.c#d.e
	--assert %.c = suffix? http://a/b.c?d#e.f
===end-group===

===start-group=== "script?"
	;@@ https://github.com/Oldes/Rebol-issues/issues/1885
	;@@ https://github.com/Oldes/Rebol-issues/issues/654
	--test-- "script? string!"
	--assert #{5245424F4C5B5D2031} = script? {REBOL[] 1}
	--assert #{5245424F4C5B5D2031} = script? {bla^/REBOL[] 1}
===end-group===

===start-group=== "file://"
	--test-- "issue-834"
	;@@ https://github.com/Oldes/Rebol-issues/issues/834
	write %temp.txt #{}
	--assert #{} = read %temp.txt
	--assert #{} = read file://temp.txt
	delete %temp.txt
===end-group===

===start-group=== "WILDCARD"
	--test-- "wildcard *"
		--assert all [
			block? files: wildcard %files/ %*.zip
			empty? find/last/tail files/1 %.zip
		]
		--assert empty? wildcard %files/ %*.something
	--test-- "wildcard ?"
		--assert all [
			block? files: wildcard %files/ %issue-2186-UTF??-BE.txt
			2 = length? files
		]
	--test-- "wildcard *?*"
		--assert all [
			block? files: wildcard %files/ %*2186-UTF??*.txt
			4 = length? files
		]
	--test-- "read wildcard"
	;@@ https://github.com/Oldes/Rebol-issues/issues/2443
		--assert all [
			block? files: try [read %files/issue-2186-*.txt]
			4 = length? files
			to logic! find files %issue-2186-UTF16-LE.txt
		]
		--assert all [
			block? files: try [read %files/issue-2186-UTF??-BE.txt]
			2 = length? files
			to logic! find files %issue-2186-UTF32-BE.txt
		]
		--assert all [
			block? files: try [read %files/*2186-UTF??*.txt]
			4 = length? files
			to logic! find files %issue-2186-UTF16-BE.txt
		]

===end-group===


===start-group=== "ECHO"
	--test-- "echo test"
		echo %echo-result print 1 echo none
		--assert "1^/" = read/string %echo-result

	--test-- "echo failed"
	;@@ https://github.com/Oldes/Rebol-issues/issues/834
		--assert all [error? e: try [echo %not-existing-dir/foo] e/id = 'cannot-open]
===end-group===


===start-group=== "RENAME"
	--test-- "rename replaces an existing target file"
		write %tmp-rename-a.txt "a"
		write %tmp-rename-b.txt "b"
		rename %tmp-rename-a.txt %tmp-rename-b.txt
		--assert not exists? %tmp-rename-a.txt
		--assert "a" == read/string %tmp-rename-b.txt
		delete %tmp-rename-b.txt
===end-group===


===start-group=== "QUERY"
	--test-- "query file dates (some asserts may fail in CI and WSL)"
		write %query-test "test"
		fields: [:modified :created :accessed]
		--assert block? dates1: query %query-test fields
		--assert date? dates1/1
		--assert any [none? dates1/2 date? dates1/2]  ;; no birth time on some FS
		--assert date? dates1/3
		wait 1
		read %query-test
		dates2: query %query-test fields
		--assert dates1/1 = dates2/1
		--assert dates1/2 = dates2/2
		--assert dates1/3 <= dates2/3                 ;; noatime / WSL may not update
		wait 1
		write/append %query-test "!"
		dates3: query %query-test fields
		--assert dates2/1 < dates3/1
		--assert dates2/2 = dates3/2                  ;; fails if created = st_ctime
		--assert dates2/3 <= dates3/3
		delete %query-test
===end-group===

===start-group=== "READ/lines"
	--test-- "read/lines with UTF-8 content"
		write %tmp-read-lines-utf8 "Ψ^/a^/žluť^M^/x"
		lines: read/lines %tmp-read-lines-utf8
		--assert lines = ["Ψ" "a" "žluť" "x"]
		--assert 1 = length? lines/1        ;; LF-terminated line
		--assert "Ψ" = find lines/1 "Ψ"
		--assert 4 = length? lines/3        ;; CRLF-terminated line
		--assert "ť" = find lines/3 #"ť"
		--assert 1 = length? lines/4        ;; unterminated remainder
		delete %tmp-read-lines-utf8
===end-group===


===start-group=== "open/lock"
	f: %tmp-lock-test.txt
	write f "abc"
	--test-- "exclusive lock excludes other locks"
		p1: open/write/lock f
		--assert all [
			error? e: try [open/read/lock f]
			e/id = 'locked
			e/arg1 == f
		]
		--assert all [
			error? e: try [open/write/lock f]
			e/id = 'locked
		]
		close p1
	--test-- "lock is released on close"
		--assert not error? try [p1: open/write/lock f]
		close p1
	--test-- "shared locks coexist, but exclude an exclusive lock"
		p1: open/read/lock f
		--assert not error? try [p2: open/read/lock f]
		--assert error? try [open/write/lock f]
		close p1
		close p2
	--test-- "open/new/lock does not truncate a locked file"
		write f "abc"
		p1: open/read/lock f
		--assert error? try [open/new/write/lock f]
		close p1
		--assert "abc" == read/string f
	--test-- "open/new/lock truncates after locking"
		p1: open/new/write/lock f
		close p1
		--assert 0 == size? f
	delete f
===end-group===

===start-group=== "DIR?/CHECK"
	;@@ https://github.com/Oldes/Rebol3/issues/2790
	--test-- "dir?/check on a not existing directory"
		--assert not dir?/check %this-dir-does-not-exist/
		--assert not dir?/check %this-dir-does-not-exist
		--assert dir? %this-dir-does-not-exist/  ;; without the check
	--test-- "dir?/check on an existing directory"
		--assert dir?/check %files/
		--assert dir?/check %files
		--assert not dir?/check %file-test.r3
	--test-- "make-dir still works"
		--assert not error? try [make-dir %tmp-2790/]
		--assert dir?/check %tmp-2790/
		try [delete %tmp-2790/]
		--assert not dir?/check %tmp-2790/
===end-group===

===start-group=== "File names starting with dots"
	--test-- "to-local-file/full"
		;; %..abc was converted to a.abc
		dir: to-local-file/full %./
		foreach file [%..abc %...abc %.abc %..a %... %.. %a..b %..č] [
			unless file = %.. [
				--assert (join dir to string! file) == to-local-file/full file
			]
		]
	--test-- "write and read"
		make-dir %tmp-dots/
		write %tmp-dots/..abc "two dots"
		--assert [%..abc] == read %tmp-dots/
		--assert "two dots" == read/string %tmp-dots/..abc
		--assert did exists? %tmp-dots/..abc
		delete %tmp-dots/..abc
		--assert [] == read %tmp-dots/
		delete %tmp-dots/
	--test-- "parent directory"
		--assert (to-local-file/full %./) == to-local-file/full %files/../
===end-group===

===start-group=== "QUERY file identity and links"
	--test-- "device and inode"
		write %tmp-id-a "a"
		write %tmp-id-b "b"
		--assert integer? query %tmp-id-a 'device
		--assert integer? query %tmp-id-a 'inode
		--assert (query %tmp-id-a [:device :inode]) == query %tmp-id-a [:device :inode]
		--assert (query %tmp-id-a [:device :inode]) <> query %tmp-id-b [:device :inode]
		--assert (query %tmp-id-a [:device :inode]) == query %./files/../tmp-id-a [:device :inode]
		--assert (query %files [:device :inode]) == query %files/ [:device :inode]
	--test-- "of an opened port"
		p: open/read %tmp-id-a
		--assert (query p 'inode) == query %tmp-id-a 'inode
		--assert none? query p 'link
		close p
	--test-- "not a link"
		--assert none? query %tmp-id-a 'link
		--assert none? query %files/ 'link
		--assert none? query %this-does-not-exist 'link
		--assert none? query %this-does-not-exist/ 'link
		--assert none? query %this-does-not-exist 'inode
	--test-- "all fields"
		o: query %tmp-id-a object!
		--assert o/inode == query %tmp-id-a 'inode
		--assert none? o/link
	if system/platform <> 'Windows [
		--test-- "hard link"
			call/shell/wait "ln -f tmp-id-a tmp-id-hard"
			--assert (query %tmp-id-a [:device :inode]) == query %tmp-id-hard [:device :inode]
			--assert none? query %tmp-id-hard 'link
		--test-- "symbolic link to a file"
			call/shell/wait "ln -sfn tmp-id-a tmp-id-sym"
			--assert %tmp-id-a == query %tmp-id-sym 'link
			--assert 'file == query %tmp-id-sym 'type
			--assert [link: %tmp-id-a type: file] == query %tmp-id-sym [link type]
			--assert (query %tmp-id-a [:device :inode]) == query %tmp-id-sym [:device :inode]
		--test-- "symbolic link to a directory"
			call/shell/wait "ln -sfn files tmp-id-sym-dir"
			--assert %files == query %tmp-id-sym-dir 'link
			--assert %files == query %tmp-id-sym-dir/ 'link
			--assert 'dir == query %tmp-id-sym-dir 'type
		--test-- "symbolic link without a target"
			call/shell/wait "ln -sfn tmp-id-none-č tmp-id-broken"
			--assert %tmp-id-none-č == query %tmp-id-broken 'link
			--assert none? query %tmp-id-broken 'type
			call/shell/wait "ln -sfn tmp-id-loop tmp-id-loop"
			--assert %tmp-id-loop == query %tmp-id-loop 'link
		call/shell/wait "rm -f tmp-id-*"
	]
	try [delete %tmp-id-a]
	try [delete %tmp-id-b]
===end-group===

~~~end-file~~~