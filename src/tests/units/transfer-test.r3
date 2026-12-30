Rebol [
	Title:   "Rebol3 transfer (download/upload) test script"
	Author:  @Oldes
	File:    %transfer-test.r3
	Tabs:    4
	Needs:   [quick-test transfer]
]

~~~start-file~~~ "transfer"

===start-group=== "download and upload"
	;; raw server responding by the requested path; counts parallel requests
	running: peak: served: 0
	requests: copy []
	blob: make binary! 200000
	repeat i 50000 [binary/write tail blob [UI32 :i]]
	reply: func [port code [integer!] content /headers extra][
		++ served
		write port join to binary! ajoin [
			"HTTP/1.1 " code " Test^M^/" any [extra ""] "Content-Length: " length? content "^M^/^M^/"
		] content
	]
	srv: open tcp://:8134
	srv/awake: func [event /local client][
		if event/type = 'accept [
			client: first event/port
			client/extra: make binary! 1000
			client/awake: func [event /local p pos head len path][
				p: event/port
				switch event/type [
					read [
						append p/extra p/data
						clear p/data
						unless pos: find/tail p/extra #{0D0A0D0A} [read p return false]
						head: to string! copy/part p/extra pos
						len: 0
						parse head [thru "Content-Length: " copy len to CRLF to end]
						if (length? pos) < to integer! len [read p return false]
						append requests reduce [head copy pos]
						clear p/extra
						++ running
						peak: max peak running
						path: second split head SP
						switch/default path [
							"/hello"   [reply p 200 #{68656C6C6F}]
							"/blob"    [reply p 200 blob]
							"/missing" [reply p 404 #{6E6F}]
							"/move"    [reply/headers p 302 #{} "Location: /hello^M^/"]
							"/echo"    [reply p 201 last requests]
							"/slow"    [wait 0.05 reply p 200 #{736C6F77}]
							"/stall"   []
							"/cut"     [write p to binary! "HTTP/1.1 200 OK^M^/Content-Length: 10^M^/^M^/hello"]
						][	reply p 500 #{} ]
						if path = "/cut" [p/extra: none]
						-- running
					]
					wrote [either p/extra [read p][close p]]
					close [close p]
				]
				false
			]
			read client
		]
		false
	]
	host: http://127.0.0.1:8134
	dir: %tmp-transfer/
	make-dir dir

	--test-- "download to a file"
		job: download host/hello dir/hello.txt
		--assert object? job
		--assert did find [queued active] job/state
		jobs: wait-transfers/quiet
		--assert all [block? jobs  1 = length? jobs  same? job first jobs]
		--assert job/state = 'done
		--assert none? job/error
		--assert job/status = 200
		--assert job/size = 5
		--assert job/total = 5
		--assert none? job/data
		--assert time? job/time
		--assert "hello" = read/string dir/hello.txt
		--assert [] = wait-transfers/quiet ;; the queue is empty now
	--test-- "download to the memory"
		job: download host/blob none
		wait-transfers/quiet
		--assert job/data = blob
		--assert job/size = length? blob
		--assert none? job/file
	--test-- "download after a redirect"
		job: download host/move dir/moved.txt
		wait-transfers/quiet
		--assert job/state = 'done
		--assert "hello" = read/string dir/moved.txt
	--test-- "download with headers"
		headers: #[X-Test: "first"]
		clear requests
		job: download/with host/hello none headers
		headers/X-Test: "changed later"
		wait-transfers/quiet
		--assert did find requests/1 "X-Test: first^M^/"
		job: download/with host/hello none [X-Test: "block"]
		wait-transfers/quiet
		--assert did find requests/3 "X-Test: block^M^/"
	--test-- "failed jobs don't stop others"
		bad:     download host/missing dir/missing.txt
		cut:     download host/cut dir/cut.txt
		refused: download http://127.0.0.1:8135/ none
		scheme:  download ftp://127.0.0.1/file none
		nofile:  upload host/echo dir/not-existing-file
		nodir:   download host/hello dir/not-existing-dir/file
		good:    download host/hello none
		jobs: wait-transfers/quiet
		--assert 7 = length? jobs
		foreach job copy/part jobs 6 [
			--assert job/state = 'failed
			--assert error? job/error
		]
		--assert bad/status = 404
		--assert bad/error/arg1 = "Not Found"
		--assert "no" = to string! bad/data
		--assert not exists? dir/missing.txt
		--assert not exists? dir/cut.txt
		--assert nofile/error/id = 'cannot-open
		--assert good/state = 'done
		--assert "hello" = to string! good/data
	--test-- "timeout"
		saved: system/schemes/http/spec/timeout
		system/schemes/http/spec/timeout: 0.5
		job: download host/stall none
		wait-transfers/quiet
		system/schemes/http/spec/timeout: saved
		--assert job/state = 'failed
		--assert job/error/arg2 = 'timeout
		;; own timeout of the job
		job1: download/timeout host/stall none 0.5
		job2: upload/timeout host/stall #{01} 0:0:0.5
		wait-transfers/quiet
		--assert job1/error/arg2 = 'timeout
		--assert job2/error/arg2 = 'timeout
		--assert job2/time < 0:0:3
	--test-- "limited number of active jobs"
		jobs: collect [loop 10 [keep download host/slow none]]
		active: 0
		foreach job jobs [if job/state = 'active [++ active]]
		--assert active = 4
		--assert jobs/10/state = 'queued
		result: wait-transfers/quiet
		--assert 10 = length? result
		foreach job result [--assert "slow" = to string! job/data]
	--test-- "upload file and binary"
		write dir/up.bin blob
		clear requests
		job1: upload host/echo dir/up.bin
		wait-transfers/quiet
		--assert job1/state = 'done
		--assert job1/status = 201
		--assert job1/size = length? blob
		--assert job1/data = blob  ;; content of the response
		--assert did find/match requests/1 "POST /echo "
		--assert did find requests/1 "Content-Type: application/octet-stream^M^/"
		clear requests
		job2: upload/with host/echo #{0102} [PUT [Content-Type: "x/y" X-Test: "yes"]]
		job3: upload/with host/echo #{03}   [X-Test: "no method"]
		wait-transfers/quiet
		--assert job2/data = #{0102}
		--assert job3/data = #{03}
		foreach [head body] requests [
			either body = #{0102} [
				--assert did find/match head "PUT "
				--assert did find head "Content-Type: x/y^M^/"
				--assert did find head "X-Test: yes^M^/"
			][
				--assert did find/match head "POST "
				--assert did find head "X-Test: no method^M^/"
			]
		]
		--assert error? try [upload/with host/echo #{03} [PUT 1]]
		--assert [] = wait-transfers/quiet
	--test-- "wait only for given jobs"
		job1: download host/hello none
		job2: download host/slow none
		--assert (reduce [job1]) = wait-transfers/only/quiet job1
		--assert job1/state = 'done
		rest: wait-transfers/quiet
		--assert all [1 = length? rest  same? job2 first rest]
		--assert job2/state = 'done
	--test-- "relative file and changed directory"
		cd :dir
		job: download host/hello %relative.txt
		cd %..
		wait-transfers/quiet
		--assert "hello" = read/string dir/relative.txt

	close srv
	delete-dir dir
===end-group===

~~~end-file~~~
