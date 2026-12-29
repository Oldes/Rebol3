Rebol [
	Title:   "Rebol3 HTTP port! test script"
	Author:  "Oldes, Peter W A Wood"
	File: 	 %port-http-test.r3
	Tabs:	 4
	Needs:   quick-test
	type:    private
]

~~~start-file~~~ "port-http"

;; the http module is imported on the first use of its scheme,
;; so it must be imported before changing its settings
import 'http

;system/options/quiet: false
;system/options/log/http: 4

;- local server
;; Minimal local version of the httpbin.org service, so most of the tests do not
;; need a network. It is running in this process: its events are processed while
;; the client is waiting for a response.
httpd: import %../../modules/httpd.reb
system/schemes/httpd/set-verbose 0

example-text: "<!doctype html>^/<html><head>^/<title>Example</title>^/</head></html>^/"

httpbin: func [
	"Processes requests of all methods"
	ctx [object!]
	/local inp out path args header info status n range first-byte last-byte
][
	inp:    ctx/inp
	out:    ctx/out
	path:   form inp/target/file
	args:   inp/target/values
	header: make map! []
	foreach [key value] inp/header [header/:key: form value]
	info: to-json make map! compose [
		method:  (inp/method)
		args:    (make map! args)
		headers: (header)
		data:    (all [find ["POST" "PUT"] inp/method  request-body ctx])
	]
	out/status: 200
	out/header/Content-Type: "application/json"
	parse path [
		"/" end (
			out/header/Content-Type: "text/html; charset=utf-8"
			out/content: "<!DOCTYPE html>^/<html></html>"
		)
		| ["/get" | "/post" | "/put" | "/delete" | "/headers"] end (
			out/content: info
		)
		| "/uuid" end (
			out/content: ajoin ["{^"uuid^": " request-id: request-id + 1 "}"]
		)
		| "/binary" end (
			out/header/Content-Type: "image/gif"
			out/content: #{474946383961}
		)
		| "/response-headers" end (
			foreach [key value] args [out/header/:key: value]
			out/content: "{}"
		)
		| ["/example" | "/no-range"] end (
			out/header/Content-Type: "text/html"
			out/content: to binary! example-text
			;; httpd does not support range requests
			if all [
				path = "/example"
				range: select inp/header 'Range
				parse range ["bytes=" copy first-byte to #"-" skip copy last-byte to end]
			][
				first-byte: to integer! first-byte
				last-byte:  either empty? last-byte [(length? out/content) - 1][to integer! last-byte]
				out/status: 206
				out/header/Content-Range: ajoin ["bytes " first-byte #"-" last-byte #"/" length? out/content]
				out/content: copy/part skip out/content first-byte (last-byte - first-byte + 1)
			]
		)
		| "/redirect/" copy n to end (
			n: to integer! n
			out/status: 302
			out/header/Location: either n > 1 [join "/redirect/" n - 1]["/get"]
		)
		| "/redirect-to" end (
			out/status: to integer! any [select args 'status_code  302]
			out/header/Location: select args 'url
		)
		| "/status/" copy status to end (
			out/status: to integer! status
			out/header/Content-Type: "text/plain"
			case [
				find [301 302 303 305 307] out/status [out/header/Location: "/redirect/1"]
				out/status = 402 [out/content: "Pay me!"]
			]
		)
		| to end (
			out/status: 404
			out/header/Content-Type: "text/plain"
		)
	]
]
request-id: 0
request-body: func [ctx [object!]][
	;; form data are already decoded: [values raw]
	to string! either block? ctx/inp/content [ctx/inp/content/2][ctx/inp/content]
]

start-server: func [port [integer!]][
	serve-http/no-wait compose/deep [
		port: (port)
		actor: [
			On-Get:    func [ctx [object!]][httpbin ctx]
			On-Post:   func [ctx [object!]][httpbin ctx]
			On-Put:    func [ctx [object!]][httpbin ctx]
			On-Delete: func [ctx [object!]][httpbin ctx]
		]
	]
]
server:  start-server 45181
server2: start-server 45182 ;; other origin
local:   func ["URL on the local server" path [string!]][append copy http://127.0.0.1:45181 path]
other:   func ["URL on the other server" path [string!]][append copy http://127.0.0.1:45182 path]

===start-group=== "HTTP scheme - log anonymization"
	anonymize: :system/modules/http/anonymize
	--test-- "anonymize cookies and proxy credentials"
		r: anonymize ajoin [
			"GET / HTTP/1.1^/"
			"Cookie: session=secret123^/"
			"Proxy-Authorization: Basic dXNlcjpwYXNz^/"
			"Host: example.com^/"
		]
		--assert not find r "secret123"
		--assert not find r "dXNlcjpwYXNz"
		--assert did find r "Host: example.com"
===end-group===

===start-group=== "HTTP scheme - decode result"
	decode-result: :system/modules/http/decode-result
	--test-- "multiple Content-Encoding values"
		body: compress compress "hello" 'deflate 'gzip
		res: decode-result reduce [200 object [Content-Encoding: "deflate, gzip" Content-Type: "text/plain"] body]
		--assert "hello" == res/3
	--test-- "unknown Content-Encoding keeps binary"
		res: decode-result reduce [200 object [Content-Encoding: "foo" Content-Type: "text/plain"] #{0102}]
		--assert #{0102} == res/3
===end-group===

===start-group=== "HTTP scheme - chunked decoding"
	check-data: :system/modules/http/check-data
	chunked-feed: function [parts [block!]][
		port: make port! http://localhost/
		conn: object [data: make binary! 64]
		port/state: object [
			state: 'reading-data
			error: none
			connection: conn
			info: object [headers: object [transfer-encoding: "chunked"]]
			awake: func [e][true]
			chunk-size: none
		]
		foreach part parts [
			append conn/data to binary! part
			check-data port
		]
		reduce [port/state/state  port/state/error  to string! port/data]
	]
	--test-- "chunked - whole response"
		--assert ['ready #(none) "Wiki"] = chunked-feed ["4^M^/Wiki^M^/0^M^/^M^/"]
	--test-- "chunked - CRLF not yet received"
		--assert ['ready #(none) "Wiki"] = chunked-feed ["4^M^/Wiki" "^M^/0^M^/^M^/"]
	--test-- "chunked - split between CR and LF"
		--assert ['ready #(none) "Wiki"] = chunked-feed ["4^M^/Wiki^M" "^/0^M^/^M^/"]
	--test-- "chunked - payload split, then CRLF later"
		--assert ['ready #(none) "Wiki"] = chunked-feed ["4^M^/Wi" "ki" "^M^/0^M^/^M^/"]
	--test-- "chunked - two chunks"
		--assert ['ready #(none) "Wikipedia"] = chunked-feed ["4^M^/Wiki^M^/5^M^/pe" "dia^M^/0^M^/^M^/"]

	--test-- "chunked - size line split"
		--assert ['ready #(none) "Wiki"] = chunked-feed ["4" "^M^/Wiki^M^/0^M^/^M^/"]
		--assert ['ready #(none) "0123456789abcdef"] = chunked-feed ["1" "0^M^/0123456789abcdef^M^/0^M^/^M^/"]
	--test-- "chunked - size line CRLF split"
		--assert ['ready #(none) "Wiki"] = chunked-feed ["4^M" "^/Wiki^M^/0^M^/^M^/"]
	--test-- "chunked - chunk extension"
		--assert ['ready #(none) "Wiki"] = chunked-feed ["4;name=value^M^/Wiki^M^/0^M^/^M^/"]
	--test-- "chunked - invalid size line"
		--assert error? second chunked-feed ["xyz^M^/"]

	--test-- "chunked - final CRLF in later read"
		--assert ['ready #(none) "Wiki"] = chunked-feed ["4^M^/Wiki^M^/0^M^/" "^M^/"]
		--assert ['ready #(none) "Wiki"] = chunked-feed ["4^M^/Wiki^M^/0^M^/^M" "^/"]
	--test-- "chunked - trailer in later read"
		--assert ['ready #(none) "Wiki"] = chunked-feed ["4^M^/Wiki^M^/0^M^/X-T: 1^M^/" "^M^/"]
		--assert ['ready #(none) "Wiki"] = chunked-feed ["4^M^/Wiki^M^/0^M^/X-T" ": 1^M^/^M^/"]
===end-group===

===start-group=== "HTTP scheme - remote"
if network-test? "reading from remote servers" [
	--test-- "read HTTP"
		--assert  string? try [read http://google.com]
		;@@ https://github.com/Oldes/Rebol-issues/issues/2441
		--assert string? try [read http://www.rebol.com]
	--test-- "read HTTPS"
		--assert  string? try [read https://www.google.com]
	--test-- "redirect from HTTP to HTTPS"
		--assert string? try [read http://github.com]
	--test-- "read not existing url"
		;@@ https://github.com/Oldes/Rebol-issues/issues/470
		--assert all [
			error? e: try [read http://www.r]
			e/id = 'no-connect
		]
	--test-- "query url"
		;@@ https://github.com/Oldes/Rebol-issues/issues/467
		--assert error? try [query https://www object!]
		--assert object? try [query https://www.google.com object!]
		--assert map?    try [query https://www.google.com map!]
		--assert block?  try [query https://www.google.com block!]
		;@@ https://github.com/Oldes/Rebol-issues/issues/2713
		--assert object? try [query http://google.com object!]
]
===end-group===

===start-group=== "HTTP scheme"
	--test-- "read"
		--assert "<!DOCTYPE html>^/<html></html>" == try [read local "/"]
	--test-- "exists? url"
		;@@ https://github.com/Oldes/Rebol3/issues/14
		;@@ https://github.com/Oldes/Rebol-issues/issues/1613
		--assert 'url = exists? local "/"  ;@@ https://github.com/Oldes/Rebol-issues/issues/612
		--assert not exists? local "/not-exists"
	--test-- "read/part"
		;@@ https://github.com/Oldes/Rebol-issues/issues/2434
		--assert "<!DOCTYPE" = read/part local "/" 9
		--assert #{47494638} = read/binary/part local "/binary" 4
	--test-- "read when nothing is listening"
		;@@ https://github.com/Oldes/Rebol-issues/issues/470
		--assert all [
			error? e: try [read http://127.0.0.1:45189]
			e/id = 'no-connect
			e/arg2 <> 'timeout ;; it was reported after the timeout (15s) on Windows
		]
	--test-- "query url"
		;@@ https://github.com/Oldes/Rebol-issues/issues/467
		--assert object? try [query local "/" object!]
		--assert map?    try [query local "/" map!]
		--assert block?  try [query local "/" block!]
		;@@ https://github.com/Oldes/Rebol-issues/issues/2713
		--assert object? try [query local "/redirect-to?url=/get" object!]

	--test-- "read/seek/part"
		url: local "/example"
		; first results without read/part
		--assert example-text == str: read/string url
		--assert "<!doctype html>" = copy/part str 15
		--assert   "doctype html>" = copy/part skip str 2 13
		; using read/part
		--assert "<!doctype html>" = read/part url 15
		--assert "<!doctype html>" = read/seek/part/string url 0 15
		--assert   "doctype html>" = read/seek/part/string url 2 13
		; when used /seek without /string, than result is always binary!
		--assert #{3C21646F63747970652068746D6C3E} = read/seek/part url 0 15
		--assert     #{646F63747970652068746D6C3E} = read/seek/part url 2 13
	--test-- "read/seek/part when the server ignores ranges"
		;; whole content is received, so it must be cut on the client's side
		url: local "/no-range"
		--assert "<!doctype html>" = read/part url 15
		--assert   "doctype html>" = read/seek/part/string url 2 13
		--assert #{3C21646F63747970652068746D6C3E} = read/seek/part url 0 15
		--assert     #{646F63747970652068746D6C3E} = read/seek/part url 2 13
		--assert (skip to binary! example-text 60) == read/seek url 60
	--test-- "partial read is using a range request"
		--assert all [
			block? res: try [write/all local "/example" [GET [Range: "bytes=2-14"]]]
			res/1 = 206
			"doctype html>" = to string! res/3
		]

	--test-- "read/lines/seek/part"
		url: local "/example"
		--assert ["<!doctype html>" "<html><head>" "<title>Example</title>"] = read/lines/part url 3
		--assert ["<!doctype html>" "<html><head>" "<title>Example</title>"] = read/lines/seek/part url 0 3
		--assert ["<html><head>" "<title>Example</title>"] = read/lines/seek/part url 1 2
		; using /lines with /binary is not allowed
		--assert all [error? e: try [read/lines/binary url] e/id = 'bad-refine]
		--assert all [block? b: try [read/lines/seek url 2] b/1 = "<title>Example</title>"]

	--test-- "read/string/binary"
		--assert all [error? e: try [read/string/binary local "/example"] e/id = 'bad-refines]

	--test-- "invalid status line"
		srv: open tcp://:8124
		srv/awake: func [event /local client][
			if event/type = 'accept [
				client: first event/port
				client/awake: func [event /local p][
					p: event/port
					switch event/type [
						read [
							either find p/data #{0D0A0D0A} [
								write p to binary! "FOO 200 OK^M^/Content-Length: 0^M^/Connection: close^M^/^M^/"
							][	read p ]
						]
						wrote [close p]
					]
					false
				]
				read client
			]
			false
		]
		e: try [read http://127.0.0.1:8124/]
		close srv
		--assert all [
			error? e
			e/id = 'Protocol
			did find/match e/arg1 "Invalid status line"
		]
	--test-- "interim 1xx response followed by final response in one packet"
		srv: open tcp://:8125
		srv/awake: func [event /local client][
			if event/type = 'accept [
				client: first event/port
				client/awake: func [event /local p][
					p: event/port
					switch event/type [
						read [
							either find p/data #{0D0A0D0A} [
								write p to binary! ajoin [
									"HTTP/1.1 100 Continue^M^/^M^/"
									"HTTP/1.1 200 OK^M^/Content-Type: text/plain^M^/"
									"Content-Length: 2^M^/Connection: close^M^/^M^/ok"
								]
							][	read p ]
						]
						wrote [close p]
					]
					false
				]
				read client
			]
			false
		]
		r: try [read http://127.0.0.1:8125/]
		close srv
		--assert r == "ok"

	make-http-request: :system/modules/http/make-http-request
	--test-- "header value with CRLF is rejected"
		--assert all [
			error? e: try [make-http-request [host: "example.com" headers: [X-Test: "a^M^/Evil: 1"]]]
			e/id = 'Protocol
		]
		--assert binary? make-http-request [host: "example.com" headers: [X-Test: "a"]]

	--test-- "repeated read on the same port"
		p: make port! local "/uuid"
		a: try [read p]
		b: try [read p]
		--assert all [string? a  string? b  a <> b]
	--test-- "repeated write on the same port"
		p: make port! local "/uuid"
		a: try [write p [GET]]
		b: try [write p [GET]]
		--assert all [string? a  string? b  a <> b]

	--test-- "Range header not reused by a later read on the same port"
		p: make port! local "/example"
		a: try [read/part p 15]
		b: try [read p]
		--assert a == "<!doctype html>"
		--assert all [string? b  15 < length? b]

	--test-- "relative Location resolved against current path"
		loc: none
		srv: open tcp://:8127
		srv/awake: func [event /local client][
			if event/type = 'accept [
				client: first event/port
				client/awake: func [event /local p req path][
					p: event/port
					switch event/type [
						read [
							req: to string! p/data
							either find req "^M^/^M^/" [
								parse req ["GET " copy path to #" "]
								write p to binary! either path = "/dir/page" [
									ajoin ["HTTP/1.1 302 Found^M^/Location: " loc "^M^/Content-Length: 0^M^/Connection: close^M^/^M^/"]
								][
									ajoin ["HTTP/1.1 200 OK^M^/Content-Type: text/plain^M^/Content-Length: " length? path "^M^/Connection: close^M^/^M^/" path]
								]
							][	read p ]
						]
						wrote [close p]
					]
					false
				]
				read client
			]
			false
		]
		saved: system/options/http-redirects
		system/options/http-redirects: 5
		loc: "other"                 r1: try [read http://127.0.0.1:8127/dir/page]
		loc: "?x=1"                  r2: try [read http://127.0.0.1:8127/dir/page]
		loc: "//127.0.0.1:8127/abs"  r3: try [read http://127.0.0.1:8127/dir/page]
		system/options/http-redirects: saved
		close srv
		--assert r1 == "/dir/other"
		--assert r2 == "/dir/page?x=1"
		--assert r3 == "/abs"

	--test-- "keep-alive redirect with response body"
		close-after?: false
		srv: open tcp://:8128
		srv/awake: func [event /local client][
			if event/type = 'accept [
				client: first event/port
				client/awake: func [event /local p req path][
					p: event/port
					switch event/type [
						read [
							req: to string! p/data
							either find req "^M^/^M^/" [
								parse req ["GET " copy path to #" "]
								clear p/data
								close-after?: path <> "/start"
								write p to binary! either path = "/start" [
									{HTTP/1.1 302 Found^M^/Location: /target^M^/Connection: keep-alive^M^/Content-Length: 5^M^/^M^/moved}
								][
									{HTTP/1.1 200 OK^M^/Content-Type: text/plain^M^/Content-Length: 2^M^/Connection: close^M^/^M^/ok}
								]
							][	read p ]
						]
						wrote [either close-after? [close p][read p]]
					]
					false
				]
				read client
			]
			false
		]
		saved: system/options/http-redirects
		system/options/http-redirects: 5
		r: try [read http://127.0.0.1:8128/start]
		system/options/http-redirects: saved
		close srv
		--assert r == "ok"
===end-group===

===start-group=== "HTTP scheme - Successful responses"
	--test-- "success http"
		foreach status [
			200 ;= OK
			201 ;= Created
			202 ;= Accepted
			203 ;= Non-Authoritative Information
			204 ;= No Content
			205 ;= Reset Content
			206 ;= Partial Content
		][
			--assert all [
				block? res: try [read/all local ajoin ["/status/" status]]
				res/1 = status
			]
		]
		--assert all [
			block? res: try [read/all local "/status/204"]
			none? res/3
		]

	--test-- "query with a space"
		;@@ https://github.com/Oldes/Rebol-issues/issues/2606
		--assert all [ ;= OK
			block? res: try [read/all local "/get?q=Some query&v=[]"]
			res/1 = 200
			map? try [data: decode 'json res/3]
			data/args/q == "Some query"
			data/args/v == "[]"
		]

	--test-- "GET request with Unicode character in query"
		--assert all [
			map? data: try [decode 'json read local "/get?q=hergé"]
			data/args/q == "hergé"
		]
		--assert all [
			map? data: try [decode 'json read http://127.0.0.1:45181/get?q=herg%C3%A9]
			data/args/q == "hergé"
		]
		;; encoded percent char must not be decoded
		--assert all [
			map? data: try [decode 'json read http://127.0.0.1:45181/get?q=herg%25C3%25A9]
			data/args/q == "herg%C3%A9"
		]

	--test-- "charset followed by other content-type parameters"
		--assert string? try [
			read local "/response-headers?Content-Type=text/plain%3B charset=utf-8%3B foo=bar"
		]

	--test-- "header with none value is not sent"
		--assert all [
			block? res: try [write/all local "/headers" [GET [Accept-Encoding: #(none) X-Test: "1"]]]
			res/1 = 200
			map? data: try [decode 'json res/3]
			none? data/headers/Accept-Encoding
			did data/headers/X-Test
		]

	--test-- "PUT and DELETE responses are decoded"
		--assert all [
			block? res: try [write/all local "/put" [PUT "a=1"]]
			res/1 = 200
			string? res/3
		]
		--assert all [
			block? res: try [write/all local "/delete" [DELETE]]
			res/1 = 200
			string? res/3
		]
		
===end-group===

===start-group=== "HTTP scheme - Redirection messages"
	--test-- "too many redirections"
		saved: system/options/http-redirects
		system/options/http-redirects: 2
		e: try [read local "/redirect/3"]
		system/options/http-redirects: saved
		--assert all [error? e  e/id = 'Protocol  e/arg1 = "Too many redirections"]
	--test-- "redirections within limit"
		saved: system/options/http-redirects
		system/options/http-redirects: 3
		r: try [read local "/redirect/3"]
		system/options/http-redirects: saved
		--assert string? r
	--test-- "port closed after sync read with redirect"
		;; redirect to a different origin forces a new connection
		p: make port! local join "/redirect-to?url=" other "/get"
		--assert string? try [read p]
		--assert not open? p

	--test-- "redirect keeps non-default port in Host header"
		srv: open tcp://:8123
		srv/awake: func [event /local client][
			if event/type = 'accept [
				client: first event/port
				client/awake: func [event /local p req host][
					p: event/port
					switch event/type [
						read [
							req: to string! p/data
							either find req "^M^/^M^/" [
								host: none
								parse req [thru "^/Host: " copy host to "^M" to end]
								write p to binary! either find req "GET /echo" [
									ajoin [
										"HTTP/1.1 200 OK^M^/Content-Type: text/plain^M^/"
										"Content-Length: " length? host "^M^/Connection: close^M^/^M^/" host
									]
								][
									{HTTP/1.1 302 Found^M^/Location: http://127.0.0.1:8123/echo^M^/Content-Length: 0^M^/Connection: close^M^/^M^/}
								]
							][	read p ]
						]
						wrote [close p]
					]
					false
				]
				read client
			]
			false
		]
		saved: system/options/http-redirects
		system/options/http-redirects: 5
		r: try [read http://127.0.0.1:8123/]
		system/options/http-redirects: saved
		close srv
		--assert r == "127.0.0.1:8123"

	--test-- "303 redirect changes POST to GET"
		--assert all [
			block? res: try [write/all local "/redirect-to?url=/get&status_code=303" [POST "a=1"]]
			res/1 = 200
			map? data: try [decode 'json res/3]
			data/method == "GET"
		]
	--test-- "302 redirect changes POST to GET"
		--assert all [
			block? res: try [write/all local "/redirect-to?url=/get&status_code=302" [POST "a=1"]]
			res/1 = 200
			map? data: try [decode 'json res/3]
			data/method == "GET"
		]
	--test-- "307 redirect resends POST body"
		--assert all [
			block? res: try [write/all local "/redirect-to?url=/post&status_code=307" [POST "a=1"]]
			res/1 = 200
			map? data: try [decode 'json res/3]
			data/method == "POST"
			data/data == "a=1"
		]
	--test-- "308 redirect resends POST body"
		--assert all [
			block? res: try [write/all local "/redirect-to?url=/post&status_code=308" [POST "a=1"]]
			res/1 = 200
			map? data: try [decode 'json res/3]
			data/method == "POST"
			data/data == "a=1"
		]
	--test-- "redirect http"
		--assert all [ ;= Multiple Choices
			block? res: try [read/all local "/status/300"]
			res/1 = 300
			empty? res/3
		]
		foreach status [
			301 ;= Moved Permanently
			302 ;= Found
			303 ;= See Other
			305 ;= Use Proxy
			307 ;= Temporary Redirect
		][
			--assert all [
				block? res: try [read/all local ajoin ["/status/" status]]
				res/1 = 200
			]
		]
		--assert all [ ;= Not Modified
			block? res: try [read/all local "/status/304"]
			res/1 = 304
			none? res/3
		]
	--test-- "redirect strips credentials on origin change"
		--assert all [
			block? res: try [write/all local join "/redirect-to?url=" other "/headers" [GET [Authorization: "Bearer secret"]]]
			res/1 = 200
			map? data: try [decode 'json res/3]
			none? data/headers/Authorization
		]
	--test-- "redirect keeps credentials on same origin"
		--assert all [
			block? res: try [write/all local "/redirect-to?url=/headers" [GET [Authorization: "Bearer secret"]]]
			res/1 = 200
			map? data: try [decode 'json res/3]
			data/headers/Authorization == "Bearer secret"
		]
===end-group===

===start-group=== "HTTP scheme - Client error responses"
	--test-- "client error http"
		foreach status [
			400 ;= Bad Request
			401 ;= Unauthorized
			402 ;= Payment Required
			403 ;= Forbidden
			404 ;= Not Found
			405 ;= Method Not Allowed
			406 ;= Not Acceptable
			407 ;= Proxy Authentication Required
			408 ;= Request Timeout
			409 ;= Conflict
			410 ;= Gone
			411 ;= Length Required
			412 ;= Precondition Failed
			413 ;= Payload Too Large
			414 ;= URI Too Long
			415 ;= Unsupported Media Type
			416 ;= Range Not Satisfiable
		][
			--assert all [
				block? res: try [read/all local ajoin ["/status/" status]]
				res/1 = status
			]
		]
	--test-- "content of an error response"
		--assert all [
			block? res: try [read/all local "/status/400"]
			empty? res/3
		]
		--assert all [
			block? res: try [read/all local "/status/402"]
			"Pay me!" = to string! res/3
		]
===end-group===


===start-group=== "HTTP scheme - Server error responses"
	--test-- "server error http"
		foreach status [
			500 ;= Internal Server Error
			501 ;= Not Implemented
			502 ;= Bad Gateway
			503 ;= Service Unavailable
			504 ;= Gateway Timeout
			505 ;= HTTP Version Not Supported
			506 ;= Variant Also Negotiates
			507 ;= Insufficient Storage
			508 ;= Loop Detected
			510 ;= Not Extended
			511 ;= Network Authentication Required
		][
			--assert all [
				block? res: try [read/all local ajoin ["/status/" status]]
				res/1 = status
			]
		]
		--assert all [
			block? res: try [read/all local "/status/500"]
			empty? res/3
		]
===end-group===

===start-group=== "HTTP scheme - async"
	;; Raw server, which sends the prepared parts one by one
	;; (with a delay, so the client really gets them separately)
	async-parts: async-close?: async-requests: async-handler: async-client: async-timer: events: none
	async-srv: open tcp://:8129
	async-srv/awake: func [event /local client][
		if event/type = 'accept [
			client: first event/port
			client/awake: func [event /local p][
				p: event/port
				switch event/type [
					read [
						either find p/data #{0D0A0D0A} [
							append async-requests to string! p/data
							clear p/data
							write p to binary! take async-parts
						][	read p ]
					]
					wrote [
						case [
							not empty? async-parts [
								either block? async-parts/1 [
									;; next response on the same connection
									async-parts: first async-parts
									read p
								][
									async-client: p
									async-timer: open [scheme: 'timer timeout: 0.03 awake: func [event][
										write async-client to binary! take async-parts
										false
									]]
								]
							]
							async-close? [close p]
							'else [read p]
						]
					]
					close [close p]
				]
				false
			]
			read client
		]
		false
	]
	async-get: func [
		"Opens a port, which is collecting its events"
		parts [block!]
		/close "Server closes the connection after the last part"
		/on handler [function!] "Used for all events except CONNECT"
		/local port
	][
		async-parts:    parts
		async-close?:   close
		async-requests: copy []
		async-handler:  :handler
		events:         copy []
		port: open http://127.0.0.1:8129/
		port/awake: func [event][
			append events event/type
			case [
				event/type = 'connect [read event/port false]
				:async-handler        [async-handler event]
				'else                 [did find [done close error] event/type]
			]
		]
		port
	]
	head-200: "HTTP/1.1 200 OK^M^/Content-Type: text/plain^M^/"

	--test-- "async - Content-Length"
		p: async-get reduce [ajoin [head-200 "Content-Length: 5^M^/^M^/hello"]]
		--assert port? wait [p 2]           ;; wakes up on the HTTP port
		--assert [connect wrote read done] = events
		--assert 200 = p/state/info/status-code
		--assert "hello" = to string! p/data
		close p
	--test-- "async - Content-Length, more reads"
		p: async-get reduce [ajoin [head-200 "Content-Le"] "ngth: 10^M^/^M^/hel" "lowo" "rld"]
		--assert port? wait [p 2]
		--assert 'done = last events
		--assert 1 = length? find events 'done
		--assert "helloworld" = to string! p/data
		close p
	--test-- "async - empty content"
		p: async-get reduce [ajoin [head-200 "Content-Length: 0^M^/^M^/"]]
		--assert port? wait [p 2]
		--assert [connect wrote read done] = events
		close p
	--test-- "async - chunked"
		p: async-get reduce [
			ajoin [head-200 "Transfer-Encoding: chunked^M^/^M^/"]
			"4^M^/Wiki^M^/" "5^M^/pe" "dia^M" "^/0^M^/" "^M^/"
		]
		--assert port? wait [p 2]
		--assert 'done = last events
		--assert not find events 'error
		--assert "Wikipedia" = to string! p/data
		close p
	--test-- "async - UPDATE in the read event is harmless"
		p: async-get/on reduce [
			ajoin [head-200 "Transfer-Encoding: chunked^M^/^M^/"]
			"4^M^/Wiki^M^/" "5^M^/pe" "dia^M" "^/0^M^/" "^M^/"
		] func [event][
			if event/type = 'read [update event/port]
			did find [done error] event/type
		]
		--assert port? wait [p 2]
		--assert 'done = last events
		--assert "Wikipedia" = to string! p/data
		close p
	--test-- "async - content ended by a closed connection"
		p: async-get/close reduce [ajoin [head-200 "^M^/hel"] "lo"]
		--assert port? wait [p 2]
		--assert did find events 'done
		--assert not find events 'error
		--assert "hello" = to string! p/data
	--test-- "async - error response"
		p: async-get reduce ["HTTP/1.1 404 Not Found^M^/Content-Length: 4^M^/^M^/no" "pe"]
		--assert port? wait [p 2]
		--assert 'done = last events
		--assert 404 = p/state/info/status-code
		--assert "nope" = to string! p/data
		close p
	--test-- "async - next request on the same connection"
		p: async-get reduce [
			ajoin [head-200 "Content-Length: 5^M^/^M^/first"]
			reduce [ajoin [head-200 "Content-Length: 6^M^/^M^/second"]]
		]
		--assert port? wait [p 2]
		--assert "first" = to string! p/data
		read p
		--assert port? wait [p 2]
		--assert "second" = to string! p/data
		--assert [connect wrote read done wrote read done] = events
		--assert 2 = length? async-requests
		close p
	--test-- "async - next request from the done event"
		n: 0
		p: async-get/on reduce [
			ajoin [head-200 "Content-Length: 5^M^/^M^/first"]
			reduce [ajoin [head-200 "Content-Length: 6^M^/^M^/second"]]
		] func [event][
			switch event/type [
				done [
					n: n + 1
					either n = 1 [read event/port false][true]
				]
				error [true]
			]
		]
		--assert port? wait [p 2]
		--assert "second" = to string! p/data
		--assert [connect wrote read done wrote read done] = events
		close p
	--test-- "async - closed from the read event"
		p: async-get/on reduce [ajoin [head-200 "Content-Length: 10^M^/^M^/hello"]] func [event][
			if event/type = 'read [close event/port return true]
			false
		]
		--assert port? wait [p 2]
		--assert [connect wrote read] = events
		--assert not open? p
	--test-- "async - truncated content"
		p: async-get/close reduce [ajoin [head-200 "Content-Length: 10^M^/^M^/hello"]]
		--assert port? try [wait [p 2]]     ;; reported only using the event
		--assert 'error = last events
		--assert not find events 'done
		--assert error? p/state
	--test-- "async - invalid chunk"
		p: async-get reduce [ajoin [head-200 "Transfer-Encoding: chunked^M^/^M^/xyz^M^/"]]
		--assert port? try [wait [p 2]]
		--assert [connect wrote read error] = events
		--assert error? p/state
	--test-- "async - nothing is listening"
		events: copy []
		p: open http://127.0.0.1:8130/
		p/awake: func [event][append events event/type  event/type = 'error]
		--assert port? try [wait [p 5]]
		--assert [error] = events
	--test-- "async - WAIT returns on request from the read event"
		p: async-get/on reduce [ajoin [head-200 "Content-Length: 10^M^/^M^/hello"] "world"] func [event][
			did find [read done error] event/type
		]
		--assert port? wait [p 2]
		--assert [connect wrote read] = events
		--assert port? wait [p 2]
		--assert [connect wrote read read done] = events
		--assert "helloworld" = to string! p/data
		close p
	--test-- "async - POST"
		p: open local "/post"
		p/awake: func [event][
			switch event/type [
				connect [write event/port [POST [Content-Type: "text/plain"] "hello"] false]
				done error [true]
			]
		]
		--assert port? wait [p 2]
		--assert "hello" = select load-json to string! p/data 'data
		close p
	--test-- "async - parallel requests"
		done: 0
		ports: collect [
			loop 5 [
				p: open local "/uuid"
				p/awake: func [event][
					switch event/type [
						connect [read event/port false]
						done    [++ done true]
						error   [true]
					]
				]
				keep p
			]
		]
		while [all [done < 5  wait append copy ports 2]][]
		--assert 5 = done
		--assert 5 = length? unique map-each p ports [to string! p/data]
		foreach p ports [close p]

	close async-srv
===end-group===

===start-group=== "HTTP cookies"
	--test-- "cookie Domain must match host"
		set-cookies "www.cookie-test.example" ["a=1; Domain=evil.example"]
		--assert none? get-cookies "evil.example" "/"
		--assert none? select system/state/cookies ".evil.example"
		set-cookies "www.cookie-test.example" ["b=2; Domain=cookie-test.example"]
		--assert did find get-cookies "www.cookie-test.example" "/" "b=2"
		--assert did find get-cookies "sub.cookie-test.example" "/" "b=2"
		--assert did find get-cookies "cookie-test.example" "/" "b=2"
		--assert none? get-cookies "other-cookie-test.example" "/"

	--test-- "Secure cookie sent only over https"
		set-cookies "secure-test.example" ["s=1; Secure" "p=2"]
		--assert "p=2" == get-cookies "secure-test.example" "/"
		--assert did all [
			c: get-cookies/secure "secure-test.example" "/"
			find c "s=1"
			find c "p=2"
		]

	--test-- "cookie Path matching"
		set-cookies "path-test.example" ["a=1; Path=/docs"]
		--assert "a=1" == get-cookies "path-test.example" "/docs"
		--assert "a=1" == get-cookies "path-test.example" "/docs/web"
		--assert none? get-cookies "path-test.example" "/docsets"
		--assert none? get-cookies "path-test.example" "/"
	--test-- "cookie default Path"
		set-cookies/from "path-test2.example" ["b=2"] "/app/login"
		--assert "b=2" == get-cookies "path-test2.example" "/app/x"
		--assert none? get-cookies "path-test2.example" "/other"
		set-cookies/from "path-test3.example" ["c=3"] "/login"
		--assert "c=3" == get-cookies "path-test3.example" "/anything"

	--test-- "set-cookies with a single string"
		set-cookies "string-test.example" "s=1; Path=/"
		--assert "s=1" == get-cookies "string-test.example" "/"

	--test-- "cookie value with spaces"
		set-cookies "value-test.example" "q=a b; Path=/"
		--assert "q=a b" == get-cookies "value-test.example" "/"
	--test-- "cookie value trimmed, attribute without space after separator"
		set-cookies "value-test2.example" "t= x ;Path=/docs"
		--assert none? get-cookies "value-test2.example" "/"
		--assert "t=x" == get-cookies "value-test2.example" "/docs"

	--test-- "cookie with invalid Expires date"
		set-cookies "expires-test.example" "e=1; Expires=Tue, 31 Feb 2026 10:00:00 GMT"
		set-cookies "expires-test.example" "f=2"
		--assert "e=1; f=2" == get-cookies "expires-test.example" "/"
===end-group===

close server
close server2

~~~end-file~~~