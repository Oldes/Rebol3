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

;; it looks that httpbin.org has long response times:/
;; so let's give it more time...
system/schemes/http/spec/timeout: 30
;system/options/quiet: false
;system/options/log/http: 4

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

if network-test? "HTTP scheme" [
===start-group=== "HTTP scheme"
	--test-- "read HTTP"
		--assert  string? try [read http://google.com]
	--test-- "read HTTPS"
		--assert  string? try [read https://www.google.com]
	--test-- "exists? url"
		;@@ https://github.com/Oldes/Rebol3/issues/14
		;@@ https://github.com/Oldes/Rebol-issues/issues/1613
		--assert 'url = exists? http://httpbin.org/  ;@@ https://github.com/Oldes/Rebol-issues/issues/612
		--assert not exists? http://httpbin.org/not-exists
	--test-- "read/part"
		;@@ https://github.com/Oldes/Rebol-issues/issues/2434
		--assert "<!DOCTYPE" = read/part http://httpbin.org/ 9
		--assert #{47494638} = read/binary/part http://www.rebol.com/graphics/reb-logo.gif 4
	--test-- "read not existing url"
		;@@ https://github.com/Oldes/Rebol-issues/issues/470
		--assert all [
			error? e: try [read http://www.r]
			e/id = 'no-connect
		]
		;@@ https://github.com/Oldes/Rebol-issues/issues/2441
		--assert string? try [read http://www.rebol.com]
	--test-- "query url"
		;@@ https://github.com/Oldes/Rebol-issues/issues/467
		--assert error? try [query https://www object!]
		--assert object? query https://www.google.com object!
		--assert map?    query https://www.google.com map!
		--assert block?  query https://www.google.com block!
		;@@ https://github.com/Oldes/Rebol-issues/issues/2713
		--assert object? query http://google.com object!

	--test-- "read/seek/part"
		; first results without read/part
		--assert "<!doctype html>" = copy/part str: read/string http://example.com 15
		--assert "<!doctype html>" = copy/part skip str 0 15
		--assert   "doctype html>" = copy/part skip str 2 13
		; using read/part
		--assert "<!doctype html>" = read/part http://example.com 15
		--assert "<!doctype html>" = read/seek/part/string http://example.com 0 15
		--assert   "doctype html>" = read/seek/part/string http://example.com 2 13
		; when used /seek without /string, than result is always binary!
		--assert #{3C21646F63747970652068746D6C3E} = read/seek/part http://example.com 0 15
		--assert     #{646F63747970652068746D6C3E} = read/seek/part http://example.com 2 13

	--test-- "read/lines/seek/part"
		--assert ["<!doctype html>" "<html><head>" {<meta name="generator" content="REBOL WIP Wiki"/>}] = read/lines/part http://rebol.com 3
		--assert ["<!doctype html>" "<html><head>" {<meta name="generator" content="REBOL WIP Wiki"/>}]  = read/lines/seek/part http://rebol.com 0 3
		--assert ["<html><head>" {<meta name="generator" content="REBOL WIP Wiki"/>}]  = read/lines/seek/part http://rebol.com 1 2
		; using /lines with /binary is not allowed
		--assert all [error? e: try [read/lines/binary http://rebol.com] e/id = 'bad-refine]
		--assert all [block? b: try [read/lines/seek http://rebol.com 2] b/1 = {<meta name="generator" content="REBOL WIP Wiki"/>}]

	--test-- "read/string/binary"
		--assert all [error? e: try [read/string/binary http://example.com] e/id = 'bad-refines]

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
		p: make port! http://httpbin.org/uuid
		a: try [read p]
		b: try [read p]
		--assert all [string? a  string? b  a <> b]
	--test-- "repeated write on the same port"
		p: make port! http://httpbin.org/uuid
		a: try [write p [GET]]
		b: try [write p [GET]]
		--assert all [string? a  string? b  a <> b]

	--test-- "Range header not reused by a later read on the same port"
		p: make port! http://example.com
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
		--assert all [ ;= OK
			block? res: try [read/all http://httpbin.org/status/200]
			res/1 = 200
		]
		--assert all [ ;= Created
			block? res: try [read/all http://httpbin.org/status/201]
			res/1 = 201
		]
		--assert all [ ;= Accepted
			block? res: try [read/all http://httpbin.org/status/202]
			res/1 = 202
		]
		--assert all [ ;= Non-Authoritative Information
			block? res: try [read/all http://httpbin.org/status/203]
			res/1 = 203
		]
		--assert all [ ;= No Content
			block? res: try [read/all http://httpbin.org/status/204]
			res/1 = 204
			none? res/3
		]
		--assert all [ ;= Reset Content
			block? res: try [read/all http://httpbin.org/status/205]
			res/1 = 205
		]
		--assert all [ ;= Partial Content
			block? res: try [read/all http://httpbin.org/status/206]
			res/1 = 206
		]
	--test-- "success https"
		--assert all [ ;= OK
			block? res: try [read/all https://httpbin.org/status/200]
			res/1 = 200
		]
		--assert all [ ;= Created
			block? res: try [read/all https://httpbin.org/status/201]
			res/1 = 201
		]
		--assert all [ ;= Accepted
			block? res: try [read/all https://httpbin.org/status/202]
			res/1 = 202
		]
		--assert all [ ;= Non-Authoritative Information
			block? res: try [read/all https://httpbin.org/status/203]
			res/1 = 203
		]
		--assert all [ ;= No Content
			block? res: try [read/all https://httpbin.org/status/204]
			res/1 = 204
			none? res/3
		]
		--assert all [ ;= Reset Content
			block? res: try [read/all https://httpbin.org/status/205]
			res/1 = 205
		]
		--assert all [ ;= Partial Content
			block? res: try [read/all https://httpbin.org/status/206]
			res/1 = 206
		]

	--test-- "query with a space"
		;@@ https://github.com/Oldes/Rebol-issues/issues/2606
		--assert all [ ;= OK
			block? res: try [read/all append http://httpbin.org/get? "q=Some query&v=[]"]
			res/1 = 200
			map? try [data: decode 'json res/3]
			data/args/q == "Some query"
			data/args/v == "[]"
		]

	--test-- "GET request with Unicode character in query"
		--assert "hergé at DuckDuckGo" = parse read https://duckduckgo.com/?q=hergé [thru "<title>" return copy title to "<"]
		--assert "hergé at DuckDuckGo" = parse read https://duckduckgo.com/?q=herg%25C3%25A9 [thru "<title>" return copy title to "<"]

	--test-- "charset followed by other content-type parameters"
		--assert string? try [
			read append http://httpbin.org/response-headers? "Content-Type=text/plain%3B charset=utf-8%3B foo=bar"
		]

	--test-- "header with none value is not sent"
		--assert all [
			block? res: try [write/all http://httpbin.org/headers [GET [Accept-Encoding: #(none) X-Test: "1"]]]
			res/1 = 200
			map? data: try [decode 'json res/3]
			none? data/headers/Accept-Encoding
			did data/headers/X-Test
		]

	--test-- "PUT and DELETE responses are decoded"
		--assert all [
			block? res: try [write/all http://httpbin.org/put [PUT "a=1"]]
			res/1 = 200
			string? res/3
		]
		--assert all [
			block? res: try [write/all http://httpbin.org/delete [DELETE]]
			res/1 = 200
			string? res/3
		]
		
===end-group===

===start-group=== "HTTP scheme - Redirection messages"
	--test-- "too many redirections"
		saved: system/options/http-redirects
		system/options/http-redirects: 2
		e: try [read http://httpbin.org/redirect/3]
		system/options/http-redirects: saved
		--assert all [error? e  e/id = 'Protocol  e/arg1 = "Too many redirections"]
	--test-- "redirections within limit"
		saved: system/options/http-redirects
		system/options/http-redirects: 3
		r: try [read http://httpbin.org/redirect/3]
		system/options/http-redirects: saved
		--assert string? r
	--test-- "port closed after sync read with redirect"
		;; redirect to a different origin forces a new connection
		p: make port! http://httpbin.org/redirect-to?url=https://httpbin.org/get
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
			block? res: try [write/all http://httpbin.org/redirect-to?url=/get&status_code=303 [POST "a=1"]]
			res/1 = 200
			map? data: try [decode 'json res/3]
			data/method == "GET"
		]
	--test-- "302 redirect changes POST to GET"
		--assert all [
			block? res: try [write/all http://httpbin.org/redirect-to?url=/get&status_code=302 [POST "a=1"]]
			res/1 = 200
			map? data: try [decode 'json res/3]
			data/method == "GET"
		]
	--test-- "307 redirect resends POST body"
		--assert all [
			block? res: try [write/all http://httpbin.org/redirect-to?url=/post&status_code=307 [POST "a=1"]]
			res/1 = 200
			map? data: try [decode 'json res/3]
			data/method == "POST"
			data/data == "a=1"
		]
	--test-- "308 redirect resends POST body"
		--assert all [
			block? res: try [write/all http://httpbin.org/redirect-to?url=/post&status_code=308 [POST "a=1"]]
			res/1 = 200
			map? data: try [decode 'json res/3]
			data/method == "POST"
			data/data == "a=1"
		]
	--test-- "redirect http"
		--assert all [ ;= Multiple Choices
			block? res: try [read/all http://httpbin.org/status/300]
			res/1 = 300
			empty? res/3
		]
		--assert all [ ;= Moved Permanently
			block? res: try [read/all http://httpbin.org/status/301]
			res/1 = 200
		]
		--assert all [ ;= Found
			block? res: try [read/all http://httpbin.org/status/302]
			res/1 = 200
		]
		--assert all [ ;= See Other
			block? res: try [read/all http://httpbin.org/status/303]
			res/1 = 200
		]
		--assert all [ ;= Not Modified
			block? res: try [read/all http://httpbin.org/status/304]
			res/1 = 304
			none? res/3
		]
		--assert all [ ;= Use Proxy
			block? res: try [read/all http://httpbin.org/status/305]
			res/1 = 200
		]
	--test-- "redirect https"
		--assert all [ ;= Multiple Choices
			block? res: try [read/all https://httpbin.org/status/300]
			res/1 = 300
			empty? res/3
		]
		--assert all [ ;= Moved Permanently
			block? res: try [read/all https://httpbin.org/status/301]
			res/1 = 200
		]
		--assert all [ ;= Found
			block? res: try [read/all https://httpbin.org/status/302]
			res/1 = 200
		]
		--assert all [ ;= See Other
			block? res: try [read/all https://httpbin.org/status/303]
			res/1 = 200
		]
		--assert all [ ;= Not Modified
			block? res: try [read/all https://httpbin.org/status/304]
			res/1 = 304
			none? res/3
		]
		--assert all [ ;= Use Proxy
			block? res: try [read/all https://httpbin.org/status/305]
			res/1 = 200
		]
	--test-- "redirect strips credentials on origin change"
		--assert all [
			block? res: try [write/all http://httpbin.org/redirect-to?url=https://httpbin.org/headers [GET [Authorization: "Bearer secret"]]]
			res/1 = 200
			map? data: try [decode 'json res/3]
			none? data/headers/Authorization
		]
	--test-- "redirect keeps credentials on same origin"
		--assert all [
			block? res: try [write/all http://httpbin.org/redirect-to?url=/headers [GET [Authorization: "Bearer secret"]]]
			res/1 = 200
			map? data: try [decode 'json res/3]
			data/headers/Authorization == "Bearer secret"
		]
===end-group===

===start-group=== "HTTP scheme - Client error responses"
	--test-- "client error http"
		--assert all [ ;= Bad Request
			block? res: try [read/all http://httpbin.org/status/400]
			res/1 = 400
			empty? res/3
		]
		--assert all [ ;= Unauthorized
			block? res: try [read/all http://httpbin.org/status/401]
			res/1 = 401
		]
		--assert all [ ;= Payment Required
			block? res: try [read/all http://httpbin.org/status/402]
			res/1 = 402
			"Fuck you, pay me!" = to string! res/3
		]
		--assert all [ ;= Forbidden
			block? res: try [read/all http://httpbin.org/status/403]
			res/1 = 403
		]
		--assert all [ ;= Not Found
			block? res: try [read/all http://httpbin.org/status/404]
			res/1 = 404
		]
		--assert all [ ;= Method Not Allowed
			block? res: try [read/all http://httpbin.org/status/405]
			res/1 = 405
		]
		--assert all [ ;= Not Acceptable
			block? res: try [read/all http://httpbin.org/status/406]
			res/1 = 406
		]
		--assert all [ ;= Proxy Authentication Required
			block? res: try [read/all http://httpbin.org/status/407]
			res/1 = 407
		]
		--assert all [ ;= Request Timeout
			block? res: try [read/all http://httpbin.org/status/408]
			res/1 = 408
		]
		--assert all [ ;= Conflict
			block? res: try [read/all http://httpbin.org/status/409]
			res/1 = 409
		]
		--assert all [ ;= Gone
			block? res: try [read/all http://httpbin.org/status/410]
			res/1 = 410
		]
		--assert all [ ;= Length Required
			block? res: try [read/all http://httpbin.org/status/411]
			res/1 = 411
		]
		--assert all [ ;= Precondition Failed
			block? res: try [read/all http://httpbin.org/status/412]
			res/1 = 412
		]
		--assert all [ ;= Payload Too Large
			block? res: try [read/all http://httpbin.org/status/413]
			res/1 = 413
		]
		--assert all [ ;= URI Too Long
			block? res: try [read/all http://httpbin.org/status/414]
			res/1 = 414
		]
		--assert all [ ;= Unsupported Media Type
			block? res: try [read/all http://httpbin.org/status/415]
			res/1 = 415
		]
		--assert all [ ;= Range Not Satisfiable
			block? res: try [read/all http://httpbin.org/status/416]
			res/1 = 416
		]
	--test-- "client error https"
		--assert all [ ;= Bad Request
			block? res: try [read/all https://httpbin.org/status/400]
			res/1 = 400
			empty? res/3
		]
		--assert all [ ;= Unauthorized
			block? res: try [read/all https://httpbin.org/status/401]
			res/1 = 401
		]
		--assert all [ ;= Payment Required
			block? res: try [read/all https://httpbin.org/status/402]
			res/1 = 402
			"Fuck you, pay me!" = to string! res/3
		]
		--assert all [ ;= Forbidden
			block? res: try [read/all https://httpbin.org/status/403]
			res/1 = 403
		]
		--assert all [ ;= Not Found
			block? res: try [read/all https://httpbin.org/status/404]
			res/1 = 404
		]
		--assert all [ ;= Method Not Allowed
			block? res: try [read/all https://httpbin.org/status/405]
			res/1 = 405
		]
		--assert all [ ;= Not Acceptable
			block? res: try [read/all https://httpbin.org/status/406]
			res/1 = 406
		]
		--assert all [ ;= Proxy Authentication Required
			block? res: try [read/all https://httpbin.org/status/407]
			res/1 = 407
		]
		--assert all [ ;= Request Timeout
			block? res: try [read/all https://httpbin.org/status/408]
			res/1 = 408
		]
		--assert all [ ;= Conflict
			block? res: try [read/all https://httpbin.org/status/409]
			res/1 = 409
		]
		--assert all [ ;= Gone
			block? res: try [read/all https://httpbin.org/status/410]
			res/1 = 410
		]
		--assert all [ ;= Length Required
			block? res: try [read/all https://httpbin.org/status/411]
			res/1 = 411
		]
		--assert all [ ;= Precondition Failed
			block? res: try [read/all https://httpbin.org/status/412]
			res/1 = 412
		]
		--assert all [ ;= Payload Too Large
			block? res: try [read/all https://httpbin.org/status/413]
			res/1 = 413
		]
		--assert all [ ;= URI Too Long
			block? res: try [read/all https://httpbin.org/status/414]
			res/1 = 414
		]
		--assert all [ ;= Unsupported Media Type
			block? res: try [read/all https://httpbin.org/status/415]
			res/1 = 415
		]
		--assert all [ ;= Range Not Satisfiable
			block? res: try [read/all https://httpbin.org/status/416]
			res/1 = 416
		]

===end-group===


===start-group=== "HTTP scheme - Server error responses"
	--test-- "server error http"
		--assert all [ ;= Internal Server Error
			block? res: try [read/all http://httpbin.org/status/500]
			res/1 = 500
			empty? res/3
		]
		--assert all [ ;= Not Implemented
			block? res: try [read/all http://httpbin.org/status/501]
			res/1 = 501
		]
		--assert all [ ;= Bad Gateway
			block? res: try [read/all http://httpbin.org/status/502]
			res/1 = 502
		]
		--assert all [ ;= Service Unavailable
			block? res: try [read/all http://httpbin.org/status/503]
			res/1 = 503
		]
		--assert all [ ;= Gateway Timeout
			block? res: try [read/all http://httpbin.org/status/504]
			res/1 = 504
		]
		--assert all [ ;= HTTP Version Not Supported
			block? res: try [read/all http://httpbin.org/status/505]
			res/1 = 505
		]
		--assert all [ ;= Variant Also Negotiates
			block? res: try [read/all http://httpbin.org/status/506]
			res/1 = 506
		]
		--assert all [ ;= Insufficient Storage
			block? res: try [read/all http://httpbin.org/status/507]
			res/1 = 507
		]
		--assert all [ ;= Loop Detected
			block? res: try [read/all http://httpbin.org/status/508]
			res/1 = 508
		]
		--assert all [ ;= Not Extended
			block? res: try [read/all http://httpbin.org/status/510]
			res/1 = 510
		]
		--assert all [ ;= Network Authentication Required
			block? res: try [read/all http://httpbin.org/status/511]
			res/1 = 511
		]
	--test-- "server error https"
		--assert all [ ;= Internal Server Error
			block? res: try [read/all http://httpbin.org/status/500]
			res/1 = 500
			empty? res/3
		]
		--assert all [ ;= Not Implemented
			block? res: try [read/all http://httpbin.org/status/501]
			res/1 = 501
		]
		--assert all [ ;= Bad Gateway
			block? res: try [read/all http://httpbin.org/status/502]
			res/1 = 502
		]
		--assert all [ ;= Service Unavailable
			block? res: try [read/all http://httpbin.org/status/503]
			res/1 = 503
		]
		--assert all [ ;= Gateway Timeout
			block? res: try [read/all http://httpbin.org/status/504]
			res/1 = 504
		]
		--assert all [ ;= HTTP Version Not Supported
			block? res: try [read/all http://httpbin.org/status/505]
			res/1 = 505
		]
		--assert all [ ;= Variant Also Negotiates
			block? res: try [read/all http://httpbin.org/status/506]
			res/1 = 506
		]
		--assert all [ ;= Insufficient Storage
			block? res: try [read/all http://httpbin.org/status/507]
			res/1 = 507
		]
		--assert all [ ;= Loop Detected
			block? res: try [read/all http://httpbin.org/status/508]
			res/1 = 508
		]
		--assert all [ ;= Not Extended
			block? res: try [read/all http://httpbin.org/status/510]
			res/1 = 510
		]
		--assert all [ ;= Network Authentication Required
			block? res: try [read/all http://httpbin.org/status/511]
			res/1 = 511
		]
===end-group===

] ;; end of tests using a network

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

~~~end-file~~~