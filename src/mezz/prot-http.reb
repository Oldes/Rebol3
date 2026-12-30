REBOL [
	System: "REBOL [R3] Language Interpreter and Run-time Environment"
	Title: "Rebol3 HTTP protocol scheme"
	Name: http
	Type: module
	Options: [delay]
	Rights: {
		Copyright 2012 REBOL Technologies
		Copyright 2012-2026 Rebol Open Source Contributors
		REBOL is a trademark of REBOL Technologies
	}
	License: {
		Licensed under the Apache License, Version 2.0
		See: http://www.apache.org/licenses/LICENSE-2.0
	}
	Version: 0.8.7
	Needs: 3.22.21 ;; because using the timer scheme
	Date: 30-Dec-2026
	File: %prot-http.r3
	Purpose: {
		This program defines the HTTP protocol scheme for REBOL 3.
	}
	Author: ["Gabriele Santilli" "Richard Smolak" "Oldes"]
	;;History: [
	;;	0.1.1 22-Jun-2007 "Gabriele Santilli" "Version used in R3-Alpha"
	;;	0.1.4 26-Nov-2012 "Richard Smolak"    "Version from Atronix's fork"
	;;  ...
	;;  https://github.com/Oldes/Rebol3/commits/master/src/mezz/prot-http.reb
	;;]
	exports: [set-cookies get-cookies]
]

;; No traces by default... The module is delayed, so don't overwrite user's possible settings.
unless system/options/log/http [system/options/log/http: 0]
unless system/options/log/cookies [system/options/log/cookies: 0]

sync-op: func [port body /local header state][
	;; a port closed by a previous sync operation (or left with an error) must be reopened
	if any [error? port/state  all [object? port/state  port/state/state = 'closing]][port/state: none]
	unless port/state [open port port/state/close?: yes]
	state: port/state
	state/awake: :read-sync-awake
	;print ["sync-op" mold/flat body]
	do body
	;? state/state
	if state/state = 'ready [do-request port]
	;NOTE: We'll wait in a WHILE loop so the timeout cannot occur during 'reading-data state.
	;The timeout should be triggered only when the response from other side exceeds the timeout value.
	;--Richard
	while [not find [ready close] state/state][
		;print ["HTTP sync-op loop.. state:" state/state "open?" open? state/connection]
		if all [state/state = 'closing not open? state/connection][
			; server already closed connection
			state/state: 'ready
			break
		]
		unless port? wait [state/connection port/spec/timeout][
			throw-http-error port make error! [
				type: 'Access
				id:   'no-connect
				arg1:  port/spec/ref
				arg2: 'timeout
			]
			exit
		]
		
		if all [
			state/info/status-code ;; NONE when the request is not completely sent yet
			state/info/status-code >= 300
			state/info/status-code < 400
			find port/state/info/headers 'location
		][
			state/state: 'redirect
		]
		switch state/state [
			inited [
				if not open? state/connection [
					throw-http-error port ["Internal " state/connection/spec/ref " connection closed"]
					exit
				]
			]
			reading-data [
				;? state/connection
				read state/connection
			]
			redirect [
				either port/spec/redirect? [
					do-redirect port port/state/info/headers/location
					state: port/state
					state/awake: :read-sync-awake
				][	state/state: 'ready ]
			]
		]
	]
	if state/error [
		throw-http-error port state/error
		exit
	]

	body: copy port

	log-info 'HTTP ["Done reading:^[[22m" length? body "bytes"]

	header: copy port/state/info/headers

	if all [state/close? open? port][
		log-debug 'HTTP ["Closing port for:^[[m" port/spec/ref]
		close port
	]

	reduce [port/state/info/status-code header body]
]

read-sync-awake: func [event [event!] /local error state][
	log-trace 'HTTP ["Read-sync-awake:" event/type]
	state: event/port/state
	switch/default event/type [
		connect ready [
			do-request event/port
			false
		]
		done [
			true
		]
		close [
			true
		]
		error [
			if all [
				state
				state/state <> 'closing
			][
				log-trace 'HTTP ["Closing (sync-awake):^[[1m" event/port/spec/ref]
				close event/port
			]
			if error? event/port/state [do event/port/state]
			true
		]
	][
		false
	]
]
http-awake: func [event /local port http-port state awake async? woken? res][
	port: event/port
	http-port: port/parent

	state: http-port/state
	if async?: any-function? :http-port/awake [state/awake: :http-port/awake]
	awake: :state/awake
	state/idle: 0 ;; there is some activity on the connection

	;? awake

	log-trace 'HTTP ["Awake:^[[1m" event/type "^[[22mstate:^[[1m" state/state]

	res: switch/default event/type [
		read [
			res: awake make event! [type: 'read port: http-port]
			;; the port may be closed by the awake function
			unless state/state = 'closing [
				woken?: res
				res: check-response http-port
				;; Request more data only when the received ones are processed, because
				;; the READ may store new data into the same buffer immediately.
				;; (In the sync mode, SYNC-OP is reading when the result is TRUE)
				if all [
					any [async? not res]
					not state/error
					find [reading-headers reading-data] state/state
				][
					read port
					res: false ;; not complete yet
				]
				if async? [
					res: any [woken? res]
					;; the connection is not usable after a protocol error
					if all [state/error state/state <> 'closing][try [close http-port]]
				]
			]
			res
		]
		wrote [
			state/sent: state/sent + state/sending
			state/sending: 0
			awake make event! [type: 'wrote port: http-port]
			case [
				state/state = 'closing [false] ;; closed by the awake function
				error? res: try [send-content http-port][
					res: throw-http-error http-port res
					if async? [try [close http-port]]
					res
				]
				;; Awake from the WAIT in the sync mode to prevent timeout when sending big data.
				res [not async?]
				'else [
					state/state: 'reading-headers
					read port
					false
				]
			]
		]
		lookup [
			open port false
		]
		connect [
			state/state: 'ready
			either all [async? state/redirects > 0][
				;; send the redirected request without asking the user again
				either error? res: try [do-request http-port][
					;; for example when the file with a content does not exist anymore
					res: throw-http-error http-port res
					try [close http-port]
					res
				][	false ]
			][
				stop-timeout state ;; now it is up to the user, when the request is sent
				awake make event! [type: 'connect port: http-port]
			]
		]
		close
		error [
			res: switch state/state [
				ready [
					awake make event! [type: 'close port: http-port]
				]
				inited [
					throw-http-error http-port any [
						http-port/state/error
						all [object? state/connection/state state/connection/state/error]
						make error! [
							type: 'Access
							id:   'no-connect
							arg1: http-port/spec/ref
						]
					]
				]
				doing-request reading-headers [
					throw-http-error http-port any [
						all [object? state/connection/state state/connection/state/error]
						"Server closed connection"
					]
				]
				reading-data [
					either any [
						integer? state/info/headers/content-length
						state/info/headers/transfer-encoding = "chunked"
					][
						throw-http-error http-port "Server closed connection"
					][
						;set state to CLOSE so the WAIT loop in 'sync-op can be interrupted --Richard
						state/state: 'ready
						if redirect-async http-port [return false] ;; the old connection is already replaced
						stop-timeout state
						finish-output http-port
						any [
							state/error ;; failed redirect is already reported
							awake make event! [type: 'done  port: http-port]
							awake make event! [type: 'close port: http-port]
						]
					]
				]
			]
			try [
				; check if there is some error from inner (connection) layer
				state/error: state/connection/state/error
			]
			log-trace 'HTTP ["Closing:^[[1m" http-port/spec/ref]
			;; in the async mode, the error was already reported using the event
			either async? [try [close http-port]][close http-port]
			res
		]
	][true]
	if all [async? res][wake-http-port http-port]
	;print ["http-awake res:" mold res]
	res
]

wake-http-port: func [
	"WAIT knows only about the inner port of an event, so wake up the HTTP port too"
	http-port [port!]
	/local waked
][
	waked: system/ports/system/data
	unless find waked http-port [append waked http-port]
]

;- Timeout in the async mode (the sync mode is using a timeout of the WAIT)
;; Counts time without any activity on the connection. Using one-shot timer restarted
;; after each event (a repeated one would catch up missed events), so time when
;; the program is busy (not waiting) is not counted.
start-timeout: func [
	port [port!]
	/local state
][
	state: port/state
	state/idle: 0
	unless state/timer [
		state/timer: make port! [scheme: 'timer timeout: 0.25]
		state/timer/parent: port
		state/timer/awake: :timeout-awake
		open state/timer
	]
]
stop-timeout: func [state [object!]][
	if port? state/timer [
		close state/timer
		state/timer: none
	]
]
timeout-awake: func [event [event!] /local timer port state timeout res][
	timer: event/port
	port:  timer/parent
	state: port/state
	unless all [
		object? state
		same? timer state/timer
		any-function? :port/awake
	][
		;; not needed anymore or not in the async mode
		close timer
		if all [object? state  same? timer state/timer][state/timer: none]
		return false
	]
	state/idle: state/idle + timer/spec/timeout
	timeout: port/spec/timeout ;; seconds or time!, NONE or zero when not limited
	if any [
		none? timeout
		0 = timeout: to decimal! timeout
		state/idle < timeout
	][
		open timer ;; restart
		return false
	]

	state/awake: :port/awake
	res: throw-http-error port make error! [
		type: 'Access
		id:   'no-connect
		arg1:  port/spec/ref
		arg2: 'timeout
	]
	try [close port]
	if res [wake-http-port port]
	res
]

throw-http-error: func [
	http-port  [port!]
	error [error! string! block!]
][
	log-trace 'HTTP ["Throwing error:^[[m" error]
	unless error? error [
		error: make error! [
			type: 'Access
			id:   'Protocol
			arg1: either block? error [ajoin error][error]
		]
	]
	either object? http-port/state [
		http-port/state/error: error
		http-port/state/awake make event! [type: 'error port: http-port]
	][  do error ]
]

escape-query: function/with [
;;	"Escapes all chars which are not allowed in the HTTP query part (if not yet escaped)"
	query [any-string!]
][
	parse query [some [
		some allowed
		| #"%" 2 hex-digits ;; already escaped
		| change #" " #"+" 
		| change set c: skip (
			c: enbase to binary! c 16
			while [not tail? c][c: skip insert c #"%" 2]
			head c
		)
	]]
	query
][
	allowed: charset [#"a"-#"z" #"A"-#"Z" #"0"-#"9" "-~!@*/|\;,._()[]{}+=?~&"]
]

make-http-request: func [
	"Create an HTTP request (returns binary!)"
	spec [block! object!] "Request specification from an opened port"
	/local method path target query headers content request cookies-to-send req-path
][
	method:  any [select spec 'method 'GET]
	path:    any [select spec 'path    %/]
	target:       select spec 'target
	query:        select spec 'query
	headers: any [select spec 'headers []]
	content:      select spec 'content

	request: ajoin [
		uppercase form :method SP
		enhex/uri :path
	]
	if :target [append request enhex/uri :target]
	if :query  [append append request #"?" escape-query :query]

	req-path: ajoin [path :target]
	if cookies-to-send: either 'https = select spec 'scheme [
		get-cookies/secure spec/host req-path
	][	get-cookies spec/host req-path ][
		put headers 'Cookie cookies-to-send
	]

	append request " HTTP/1.1^M^/"
	
	foreach [word string] :headers [
		;; headers set to none are not sent (allows removing default headers)
		if :string [
			string: form :string
			;; prevent header injection / request splitting
			unless parse string [any not-crlf-chars end] [
				cause-error 'Access 'Protocol ajoin ["Invalid character in header: " :word]
			]
			append request ajoin [form :word #":" SP string CRLF]
		]
	]

	if :content [
		if map? :content [
			content: to-json content
			unless find headers 'Content-Type [
				append request "Content-Type: application/json^M^/" 
			]
		]
		append request ajoin [
			"Content-Length: "
			either file? :content [
				size? content ;; content of the file is sent later (by SEND-CONTENT)
			][	length? content: to binary! :content ]
			CRLF
		]
	]
	log-info 'HTTP ["Request:^[[22m" anonymize mold request]

	append request CRLF
	request: to binary! request
	if all [content not file? content] [append request content]
	request
]

do-request: func [
	"Perform an HTTP request"
	port [port!]
	/local spec info state request size input
][
	spec:  port/spec
	state: port/state
	info:  state/info

	close-input state
	if file? spec/content [
		;; do it first, so there is no change in the state if the file cannot be opened
		spec/content: clean-path spec/content
		if 'file <> exists? spec/content [cause-error 'Access 'cannot-open spec/content]
		input: open/read spec/content
	]

	spec/headers: make system/schemes/http/headers to block! spec/headers

	;; Use 'identity' encoding in HEAD request (otherwise, the content-length may be none).
	if spec/method == 'HEAD [spec/headers/Accept-Encoding: "identity"]

	unless spec/headers/host [
		spec/headers/host: either find [80 443] spec/port [
			; default http/https scheme port ids
			form spec/host
		][	; custom port id
			ajoin [spec/host #":" spec/port]
		]
	]
	;; there is no content decoding when it is stored directly to a file
	if all [
		spec/output
		spec/headers/Accept-Encoding == system/schemes/http/headers/Accept-Encoding
	][	spec/headers/Accept-Encoding: "identity" ]

	port/state/state: 'doing-request
	port/state/received: 0
	info/headers: info/response-line: info/status-code: port/data:
	info/size: info/modified: info/name: none

	request: make-http-request :spec
	size: -1 + index? find/tail request crlf2bin ;; size of the header

	;; Only the first part of the content is sent together with the header
	state/sent: 0
	either input [
		state/input: input
		state/content-size: size? spec/content
		append request read/part input min upload-chunk state/content-size
	][
		state/content-size: (length? request) - size
		if state/content-size > upload-chunk [
			state/input: skip request size + upload-chunk
			request: copy/part request size + upload-chunk
		]
	]
	state/sending: (length? request) - size

	if any-function? :port/awake [start-timeout port]
	write state/connection request
]

;- Sending large content in parts
upload-chunk: 0#10000 ;; 64kB

send-content: func [
	"Sends next part of the content; returns FALSE when everything is already sent"
	port [port!]
	/local state data size
][
	state: port/state
	size: min upload-chunk state/content-size - state/sent
	if size <= 0 [
		close-input state
		return false
	]
	either port? state/input [
		data: read/part state/input size
		if empty? data [
			;; Content-Length was already sent, so it is not possible to finish the request
			cause-error 'Access 'read-error reduce [port/spec/content "file is shorter than expected"]
		]
	][
		data: copy/part state/input size
		state/input: skip state/input size
	]
	state/sending: length? data
	write state/connection data
	true
]
close-input: func [
	"Releases source of the content"
	state [object!]
][
	if port? state/input [try [close state/input]]
	state/input: none
]
parse-write-dialect: func [port block /local spec][
	spec: port/spec
	parse block [
		[set block word! (spec/method: block) | (spec/method: 'POST)]
		opt [set block [file! | url!] (spec/path: block)]
		[set block [block! | map!] (spec/headers: block) | (spec/headers: [])]
		[set block [any-string! | binary! | map!] (spec/content: block) | (spec/content: none)]
	]
]

put system/catalog 'http-status-codes http-status-codes: #[
	200 "OK"
	201 "Created"
	202 "Accepted"
	203 "Non-Authoritative Information"
	204 "No Content"
	205 "Reset Content"
	206 "Partial Content"

	300 "Multiple Choices"
	301 "Moved Permanently"
	302 "Found"
	303 "See Other"
	304 "Not Modified"
	305 "Use Proxy"
	307 "Temporary Redirect"
	308 "Permanent Redirect"

	400 "Bad Request"
	401 "Unauthorized"
	402 "Payment Required"
	403 "Forbidden"
	404 "Not Found"
	405 "Method Not Allowed"
	406 "Not Acceptable"
	407 "Proxy Authentication Required"
	408 "Request Timeout"
	409 "Conflict"
	410 "Gone"
	411 "Length Required"
	412 "Precondition Failed"
	413 "Payload Too Large"
	414 "URI Too Long"
	415 "Unsupported Media Type"
	416 "Range Not Satisfiable"
	417 "Expectation Failed"
	418 "I am a teapot"
	426 "Upgrade Required"
	428 "Precondition Required"
	429 "Too Many Requests"
	431 "Request Header Fields Too Large"
	451 "Unavailable For Legal Reasons"

	500 "Internal Server Error"
	501 "Not Implemented"
	502 "Bad Gateway"
	503 "Service Unavailable"
	504 "Gateway Timeout"
	505 "HTTP Version Not Supported"
	506 "Variant Also Negotiates"
	507 "Insufficient Storage"
	508 "Loop Detected"
	510 "Not Extended"
	511 "Network Authentication Required"
]
redirect-async: func [
	"Follows a redirection in the async mode; returns TRUE when a new request was started"
	port [port!]
	/local state location
][
	state: port/state
	did all [
		any-function? :port/awake ;; in the sync mode, it is handled by SYNC-OP
		port/spec/redirect?
		state/info/status-code >= 300
		state/info/status-code < 400
		location: select state/info/headers 'location
		(
			if error? location: try [do-redirect port location][throw-http-error port location]
			none? state/error
		)
	]
]

;- Storing content directly to a file (when there is `output` in the port's spec)
start-output: func [
	"Opens the output file"
	port [port!]
][
	;; using a full path, because current directory may be changed before the transfer ends
	port/state/output: open/new/write clean-path port/spec/output
]
write-output: func [
	"Moves the received data to the output file"
	port [port!]
	data [binary!] "Modified (written data are removed)"
	size [integer!]
	/local state
][
	state: port/state
	if 0 < size: min size length? data [
		write state/output take/part data size
		state/received: state/received + size
	]
]
finish-output: func [
	"Closes the completed output file"
	port [port!]
][
	if port/state/output [
		close port/state/output
		port/state/output: port/data: none
	]
]
cancel-output: func [
	"Removes the incomplete output file"
	state [object!]
	/local file
][
	if state/output [
		file: state/output/spec/ref
		try [close state/output]
		state/output: none
		try [delete file]
	]
]

response-done: func [
	"Notify that the complete response was received"
	port [port!]
	/local state
][
	state: port/state
	if redirect-async port [return false]
	stop-timeout state
	finish-output port
	any [
		state/error ;; failed redirect is already reported
		state/awake make event! [type: 'done port: port]
		all [
			state/state = 'ready ;; not closed or used for a new request
			state/awake make event! [type: 'ready port: port]
		]
	]
]
check-response: func [port /local conn res headers d1 d2 line info state awake spec date code cookies][
	state:   port/state
	spec:    port/spec
	conn:    state/connection
	info:    state/info
	headers: info/headers
	line:    info/response-line
	awake:  :state/awake
	
	if all [
		not headers
		any [
			all [
				d1: find conn/data crlfbin
				d2: find/tail d1 crlf2bin
				;log-trace 'HTTP "server using standard content separator of #{0D0A0D0A}"
			]
			all [
				d1: find conn/data #{0A}
				d2: find/tail d1 #{0A0A}
				log-trace 'HTTP "Server using malformed line separator of #{0A0A}"
			]
		]
	][
		info/response-line: line: to string! copy/part conn/data d1
		log-info 'HTTP line
		;probe to-string copy/part d1 d2
		info/headers: headers: construct/with d1 http-response-headers
		log-info 'HTTP ["Headers:^[[22m" mold body-of headers]
		info/name: spec/ref
		if state/error: try [
			; make sure that values bellow are valid
			if headers/content-length [info/size: headers/content-length: to integer! headers/content-length]
			none ; no error
		][
			return awake make event! [type: 'error port: port]
		]
		if cookies: select headers 'set-cookie [
			set-cookies/from port/spec/host cookies ajoin [spec/path spec/target]
		]
		if date: any [
			;@@ https://github.com/Oldes/Rebol-issues/issues/2496
			select headers 'last-modified
			select headers 'date
		][
			; allow invalid date, but ignore it on error
			try [info/modified: to-date/utc date]
		]
		remove/part conn/data d2
		state/state: 'reading-data
	]
	unless headers [return false] ;; needs more data
	res: false
	unless info/status-code [
		either parse line [
			"HTTP/1." [#"0" | #"1"] some #" " copy code: 3 digits to end
		][
			info/status-code: to integer! code
		][
			return throw-http-error port ["Invalid status line: " mold line]
		]
	]
	code: info/status-code

	log-trace 'HTTP ["Check-response code:" code "means:" select http-status-codes code]

	case [
		code < 200 [ ;= Information responses
			info/headers: info/response-line: info/status-code: port/data: none
			state/state: 'reading-headers
			;; the final response may already be buffered after the interim one
			unless empty? conn/data [res: check-response port]
		]
		find [204 304] code [ ;= No Content | Not Modified
			state/state: 'ready
			res: response-done port
		]
		'else [
			
			if code = 404 [info/type: none] ; not exists!

			either spec/method = 'HEAD [
				state/state: 'ready
				res: response-done port
			][
				either all [spec/output code < 300][
					if error? res: try [
						unless state/output [start-output port]
						check-data port
					][
						;; the output file cannot be opened or written
						return throw-http-error port res
					]
				][	res: check-data port ]
				if state/state = 'ready [res: response-done port]
			]
		]

	]
	res
]

check-result: func[ result [block!] all [logic! none!]][
	either all [
		result ;= [status-code headers content]
	][
		if any [result/1 >= 400 result/1 == 300] [
			do make error! [
				type: 'Access
				id:   'Protocol
				arg1: any [select http-status-codes result/1 "Unknown error response"]
			]
		]
		result/3
	]
]


crlfbin:  #{0D0A}
crlf2bin: #{0D0A0D0A}
not-crlf-chars: complement charset "^M^/"

http-response-headers: construct [
	Content-Length:
	Content-Encoding:
	Transfer-Encoding:
	Last-Modified:
]

do-redirect: func [port [port!] new-uri [url! string! file!] /local spec state headers temp same-origin? code base q][
	spec: port/spec
	state: port/state
	port/data: none

	log-info 'HTTP ["Redirect to:^[[m" mold new-uri]

	state/redirects: state/redirects + 1
	if state/redirects > system/options/http-redirects [
		return throw-http-error port {Too many redirections}
	]

	;; current request path, used to resolve relative references
	base: ajoin [spec/path spec/target]
	spec/query: spec/target: none ; old parts not used in redirection!

	;; RFC 9110 15.4: 303 (and 301/302 after POST) switch the method to GET without a body
	code: state/info/status-code
	if any [
		all [code = 303  spec/method <> 'HEAD]
		all [find [301 302] code  spec/method = 'POST]
	][
		spec/method: 'GET
		spec/content: none
		spec/headers: to map! spec/headers
		foreach name [Content-Type Content-Length Content-Encoding][
			remove/key spec/headers name
		]
	]

	;; protocol-relative reference (//host/path)
	if find/match new-uri "//" [new-uri: ajoin [spec/scheme #":" new-uri]]

	;; If decoding of the new uri fails, then it must be just change of the path
	either temp: decode-url new-uri [
		new-uri: temp
	][
		;; RFC 3986 5.2: resolve a relative reference against the current path
		new-uri: to string! new-uri
		if q: find new-uri #"?" [
			spec/query: copy next q
			new-uri: copy/part new-uri q
		]
		case [
			empty? new-uri [new-uri: base]
			#"/" <> first new-uri [
				new-uri: ajoin [copy/part base find/last/tail base #"/" new-uri]
			]
		]
		spec/path: new-uri: as file! new-uri
		;; If it's redirection under same url, we can reuse the opened connection
		if all [
			"keep-alive" = select state/info/headers 'Connection
			open? state/connection
		][
			do-request port
			return true
		]
		new-uri: decode-url as url! ajoin [
			spec/scheme "://" spec/host #":" spec/port new-uri
			if spec/query [ajoin [#"?" spec/query]]
		]
	]

	unless select new-uri 'port [
		switch new-uri/scheme [
			'https [append new-uri [port: 443]]
			'http  [append new-uri [port: 80 ]]
		]
	]
	same-origin?: all [
		spec/scheme = new-uri/scheme
		spec/host = new-uri/host
		spec/port = new-uri/port
	]
	new-uri: construct/with new-uri port/scheme/spec
	new-uri/method:  spec/method
	new-uri/timeout: spec/timeout
	new-uri/output:  spec/output
	new-uri/content: spec/content  ;; 307/308 must resend the body (already none after 303 handling)
	new-uri/ref: as url! ajoin either find [#(none) 80 443] new-uri/port [
		[new-uri/scheme "://" new-uri/host new-uri/path]
	][	[new-uri/scheme "://" new-uri/host #":" new-uri/port new-uri/path]]

	unless find [http https] new-uri/scheme [
		return throw-http-error port {Redirect to a protocol different from HTTP or HTTPS not supported}
	]

	; store original request headers
	headers: make map! spec/headers
	; Host must be recomputed for the new target (including a non-default port)
	remove/key headers 'Host

	; Do not forward origin credentials to another origin
	unless same-origin? [
		foreach name [
			Authorization
			Proxy-Authorization
			Cookie
			Cookie2
			Origin
			Referer
		][
			remove/key headers name
		]
	]
	; we need to reset tcp connection here before doing a redirect
	; (and must not receive any events from it anymore)
	stop-timeout state
	close-input state
	state/connection/awake: state/connection/parent: none
	close state/connection
	port/spec: new-uri
	port/state: none
	open port
	; keep the redirection counter and close request across connections
	port/state/redirects: state/redirects
	port/state/close?:    state/close?
	; restore original request headers
	port/spec/headers: headers
	port
]

check-data: func [port /local headers res data available out chunk-size pos trailer state conn n][
	state: port/state
	headers: state/info/headers
	conn: state/connection
	res: false

	log-debug 'HTTP ["Check-data; bytes:^[[m" length? conn/data]

	case [
		headers/transfer-encoding = "chunked" [
			data: conn/data ;- data from lower layer (TLS or TCP)
			available: length? data

			log-debug 'HTTP ["Chunked data: " state/chunk-size "av:" available]

			unless port/data [ port/data: make binary! 32000 ]
			out: port/data 

			if state/chunk-size [
				;- rests from previous unfinished chunk
				either state/chunk-size + 2 <= available [
					;; we have enough data to end the chunk (including its CRLF)
					append out take/part data state/chunk-size
					state/chunk-size: none
					if crlfbin <> take/part data 2 [
						return throw-http-error port "Missing CRLF after chunk end!"
					]
				][
					;; consume only the payload; the CRLF may still be pending
					n: min available state/chunk-size
					append out take/part data n
					state/chunk-size: state/chunk-size - n
				]
			]
			if all [none? state/chunk-size  not empty? data][
				until [
					either parse data [
						copy chunk-size some hex-digits
						opt [#";" to crlfbin] ;; ignore chunk extensions
						crlfbin pos: to end
					][
						chunk-size: transcode/one ajoin ["0#" to string! :chunk-size]
						if all [
							chunk-size = 0
							not parse pos [crlfbin to end | to crlf2bin to end]
						][
							break ;; last chunk's trailer not complete yet; keep its size line and wait
						]
						remove/part data pos
						available: length? data
						log-debug 'HTTP ["Chunk-size:^[[m" chunk-size " ^[[36mavailable:^[[m " available]
						either chunk-size = 0 [
							if parse data [
								crlfbin (trailer: "") to end | copy trailer to crlf2bin to end
							][
								trailer: construct trailer
								append headers body-of trailer
								state/state: 'ready
								clear head conn/data
							]
							true ; end of loop
						][
							either chunk-size + 2 <= available [
								append out take/part data :chunk-size
								if crlfbin <> take/part data 2 [
									return throw-http-error port "Missing CRLF after chunk end!"
								]
								empty? data
							][
								;; unfinished chunk (or its CRLF not received yet)
								n: min available chunk-size
								append out take/part data n
								state/chunk-size: chunk-size - n
								true ; end of loop
							]
						]
					][
						;; an incomplete size line just waits for more data
						if find data crlfbin [
							return throw-http-error port "Invalid chunk data!"
						]
						true ; end of loop
					]
				]
			]
			either state/output [
				write-output port out length? out
			][	state/received: length? out ]

			unless state/state = 'ready [
				;Awake from the WAIT loop to prevent timeout when reading big data. --Richard
				res: true
			]
		]
		integer? headers/content-length [
			if state/output [
				write-output port conn/data headers/content-length - state/received
				if state/received >= headers/content-length [state/state: 'ready]
				return state/state <> 'ready ;; TRUE when needs more data
			]
			state/received: min length? conn/data headers/content-length
			if headers/content-length <= length? conn/data [
				state/state: 'ready
				;; the connection may be reused, so remove the used data from its buffer
				port/data: take/part conn/data headers/content-length
				return false ;; CHECK-RESPONSE sends the DONE event
			]
			;Awake from the WAIT loop to prevent timeout when reading big data. --Richard
			res: true
		]
		state/output [
			write-output port conn/data length? conn/data
			res: true
		]
		true [
			port/data: conn/data
			state/received: length? conn/data
			;Awake from the WAIT loop to prevent timeout when reading big data. --Richard
			;On other response than OK read all data asynchronously (assuming the data are small). --Richard
			res: state/info/status-code < 300
		]
	]
	res
]

decode-result: function/with [
	result [block!] {[header body]}
][
	if string? encoding: select result/2 'Content-Encoding [
		;; multiple encodings are listed in the order applied, so decode in reverse
		foreach enc reverse split encoding #"," [
			unless enc: attempt [to word! trim enc] [continue]
			if enc = 'identity [continue]
			either find system/catalog/compressions enc [
				try/with [
					result/3: decompress result/3 enc
				][
					log-info 'HTTP ["Failed to decode data using:^[[22m" enc]
					return result
				]
				log-info 'HTTP ["Extracted using:^[[22m" enc "^[[1mto:^[[22m" length? result/3 "bytes"]
			][
				log-info 'HTTP ["Unknown Content-Encoding:^[[m" enc]
				return result
			]
		]
	]
	if all [
		content-type: select result/2 'Content-Type
		any [
			; consider content to be a text if charset specification is included
			parse content-type [
				to #";" thru "charset=" [
					  #"^"" copy code-page: to #"^"" to end ; Facebook is using this!
					| copy code-page: some charset-char to end
				]
			]
			; or when it is without charset, but of type text/*
			parse content-type [["text/" | "application/json"] to end]
		]
	][
		either all [code-page code-page != "utf-8"] [
			log-info 'HTTP ["Trying to decode from code-page:^[[m" code-page]
			; using also deline to normalize possible CRLF to LF
			try [result/3: deline iconv result/3 code-page]
		][
			result/3: attempt [to string! result/3]
		]
	]
	result
][	charset-char: complement charset {;" ^-} ]

anonymize: func[
	;; remove identifying information from data
	data [string!]
] bind [
	parse data [
		any [
			thru LF [
				  ["Authorization:" | "Proxy-Authorization:"] some SP some uri
				| ["Cookie:" | "X-Token:" | "X-Auth-Token:" | "X-goog-api-key:"]
			] some SP 0 4 uri change to LF "****"
			| skip
		]
	]
	data
] system/catalog/bitsets

hex-digits: system/catalog/bitsets/hex-digits
	digits: system/catalog/bitsets/numeric

sys/make-scheme [
	name: 'http
	title: "HyperText Transport Protocol v1.1"
	spec: make system/standard/port-spec-net [
		path: %/
		method: 'GET
		headers: []
		content: none
		timeout: 15
		redirect?: on
		output: none ;; optional file where to store content of a successful response
	]
	info: make system/standard/file-info [
		response-line:
		status-code:
		headers: none
	]
	actor: [
		read: func [
			port [port!]
			/part {Partial read a given number of units (source relative)}
				length [integer!]
			/seek {Read from a specific position (source relative)}
				index  [integer!] "zero-based!"
			/string {Convert UTF and line terminators to standard text string}
			/binary {Preserves contents exactly}
			/lines  {Convert to block of strings (implies /string)}
			/all    {Read may include additional information}
			/local result
		][
			log-trace 'HTTP "READ"
			if lines [
				if binary [cause-error 'Script 'bad-refine /binary ]
				seek: part: none
			]
			if lib/all [string binary] [cause-error 'Script 'bad-refines none]

			;; a port closed by a previous sync operation (or left with an error) must be reopened
			if any [error? port/state  lib/all [object? port/state  port/state/state = 'closing]][port/state: none]
			unless port/state [open port port/state/close?: yes]

			either lib/all [any [part seek] not string] [
				either seek [ binary: true assert [index >= 0]][ index: 0 ]
				length: either part [ assert [length > 0] length + index][ none ]
				put port/spec/headers quote Range: ajoin ["bytes=" index #"-" any [lib/all [length length - 1] ""]]
			][
				;; don't reuse a Range header from a previous partial read on this port
				if select port/spec/headers 'Range [put port/spec/headers quote Range: none]
			]

			either any-function? :port/awake [
				unless open? port [cause-error 'Access 'not-open port/spec/ref]
				if port/state/state <> 'ready [throw-http-error port "Port not ready"]
				port/state/awake: :port/awake
				port/state/redirects: 0
				do-request port
			][
				result: sync-op port []
				either binary [
					if result/1 <> 206 [ ;= Partial
						case/all [
							seek  [result/3: skip result/3 index  if part [length: length - index]]
							part  [clear skip result/3 length]
						]
					]
				][
					decode-result result
					case/all [
						string [ attempt [result/3:  to string! result/3]]
						lines  [ attempt [result/3: split-lines result/3]]
						index  [ result/3: skip result/3 index ]
						length [ clear skip result/3 length]
					]
				]
				check-result result :all
			]
		]
		write: func [
			port [port!]
			value {Data to write (non-binary converts to UTF-8)}
		;	/part {Partial write a given number of units}
		;		length [number!]
		;	/seek {Write at a specific position}
		;		index [number!]
		;	/append {Write data at end of file}
		;	/allow  {Specifies protection attributes}
		;		access [block!]
		;	/lines  {Write each value in a block as a separate line}
			/binary {Preserves contents exactly}
			/all    {Response may include additional information (source relative)}
			/local result
		][
			;@@ NOTE: `all` is redefined!
			log-trace 'HTTP "WRITE"
			;?? port
			case [
				binary? value [
					value: reduce [[Content-Type: "application/octet-stream"] value]
				]
				map? value [
					value: reduce [[Content-Type: "application/json; charset=utf-8"] encode 'JSON value]
				]
				file? value [
					value: reduce [[Content-Type: "application/octet-stream"] value]
				]
				not block? value [
					value: reduce [[Content-Type: "application/x-www-form-urlencoded; charset=utf-8"] form value]
				]
			]

			either any-function? :port/awake [
				unless open? port [cause-error 'Access 'not-open port/spec/ref]
				if port/state/state <> 'ready [throw-http-error port "Port not ready"]
				port/state/awake: :port/awake
				port/state/redirects: 0
				parse-write-dialect port value
				do-request port
			][
				result: sync-op port [parse-write-dialect port value]
				if lib/all [
					not binary
					port/spec/method <> 'HEAD
				] [decode-result result]
				check-result result :all
			]
		]
		update: func[
			port [port!]
		][
			;; in the async mode, more data are requested automatically
			unless any-function? :port/awake [read port/state/connection]
		]
		open: func [
			port [port!]
			/local conn spec
		][
			log-trace 'HTTP ["OPEN, state:" port/state]
			if port/state [return port]
			if none? port/spec/host [throw-http-error port "Missing host address"]
			unless integer? system/options/http-redirects [system/options/http-redirects: 0]
			port/state: object [
				state: 'inited
				connection:
				error: none
				close?: no
				binary?: no
				info: make port/scheme/info [type: 'url]
				awake: :port/awake
				redirects: 0
				chunk-size: none
				timer: none ;; used for a timeout in the async mode
				idle: 0     ;; seconds without any activity
				output: none ;; opened output file
				received: 0  ;; number of received content bytes
				input: none  ;; rest of the content to send (binary or an opened file)
				content-size: 0 ;; total number of content bytes to send
				sending: 0   ;; number of content bytes being sent
				sent: 0      ;; number of already sent content bytes
			]
			spec: port/spec
			port/state/connection: conn: make port! compose [
				scheme: (to lit-word! either spec/scheme = 'http ['tcp]['tls])
				host: spec/host
				port: spec/port
				ref: as url! ajoin [scheme "://" host #":" port]
			]
			
			conn/awake: :http-awake
			conn/parent: port
			log-info 'HTTP ["Opening connection:^[[22m" conn/spec/ref]
			start-timeout port ;; includes DNS lookup, connecting and TLS handshake
			open conn

			port
		]
		open?: func [
			port [port!]
		][
			all [object? port/state  open? port/state/connection  true]
		]
		close: func [
			port [port!]
		][
			log-trace 'HTTP "CLOSE"
			if object? port/state [
				stop-timeout port/state
				cancel-output port/state
				close-input port/state
				port/state/state: 'closing
				close port/state/connection
				port/state/connection/awake: none
				; release state and if there was error, keep it there
				if error? port/state/error [
					port/state: port/state/error
				]
			]
			if error? port/state [do port/state]
			port
		]
		copy: func [
			port [port!]
		][
			either all [port/spec/method = 'HEAD port/state][
				reduce bind [name size date] port/state/info
			][
				if port/data [copy port/data]
			]
		]
		query: func [
			port [port!]
			field [word! block! none! datatype!]
			/mode ;@@ deprecated!
			/local error state result
		][
			if none? field [ return words-of system/schemes/http/info]
			if none? state: port/state [
				open port ;there is port opening in sync-op, but it would also close the port later and so clear the state
				try/with [sync-op port [parse-write-dialect port [HEAD]]][
					log-error 'HTTP system/state/last-error
				]
				state: port/state
				close port
			]
			either all [
				state
				state/info/status-code
			][
				case [
					word? field [
						select state/info field
					]
					block? field [
						result: make block! length? field
						foreach word field [
							if any-word? word [
								if set-word? word [ append result word ]
								append result state/info/(to word! word)
							]
						]
						result
					]
					field = #(object!) [ state/info ]
					field = #(map!)   [to map! state/info ]
					field = #(block!) [to block! state/info ]
				]
			][	none ]
		]
		length?: func [
			port [port!]
		][
			case [
				all [port/data not port/spec/output][length? port/data]
				object? port/state [port/state/received]
				'else [0]
			]
		]
	]
	; default request header values...
	headers: context [
		Host: none
		Accept: "*/*"
		Accept-charset: "utf-8"
		Accept-Encoding: "gzip,deflate"
		User-Agent: ajoin ["rebol/" system/version " (" system/platform "; " system/build/arch #")"]
		;@@ One can set above value for example to: "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/73.0.3683.103 Safari/537.36"
		;@@ And so pretend that request is coming from Chrome on Windows10
	]
	if find system/catalog/compressions 'br [
		append headers/Accept-Encoding ",br"
	]
]

sys/make-scheme/with [
	name: 'https
	title: "Secure HyperText Transport Protocol v1.1"
	spec: make spec [
		port: 443
	]
] 'http


;-- Cookies support --
with cookies-rules: context [
	; US-ASCII characters excluding CTLs, whitespace DQUOTE, comma, semicolon, and backslash:
	cookie-octet: make bitset! #{000000005FF7FFEFFFFFFFF7FFFFFFFE}
	cookie-octet-sp: make bitset! #{00400000DFF7FFEFFFFFFFF7FFFFFFFE} ; includes SPACE
	; any CHAR except CTLs or separators:
	value-char: complement charset ";"
	token-char: complement charset [{()<>@,;:\"/[]?={} ^-} 0 - 31 127]
	domain-char: charset [#"a"-#"z" #"A"-#"Z" ".-"]
	path-char: complement charset [0 - 31 #";"]
	digit: system/catalog/bitsets/numeric

	=cookie-value: [#"^"" any cookie-octet-sp #"^"" | any cookie-octet]
	=cookie-name:  [some token-char]

	;https://datatracker.ietf.org/doc/html/rfc2616#section-3.3.1
	=month: ["Jan"|"Feb"|"Mar"|"Apr"|"May"|"Jun"|"Jul"|"Aug"|"Sep"|"Oct"|"Nov"|"Dec"]
	=wkday: ["Mon"|"Tue"|"Wed"|"Thu"|"Fri"|"Sat"|"Sun"]
	=itime: [2 digit #":" 2 digit #":" 2 digit]
	;; The rule automatically fixes common non-compliant dates:
	=date:  [2 digit [SP | change #"-" #" "]  =month [SP | change #"-" #" "] 4 digit]
	=rfc1123-date: [=wkday ", " =date SP =itime SP "GMT"]
	unless cookies-data: select system/state 'cookies [
		cookies-data: make map! []
		extend system/state 'cookies :cookies-data
	]
][
	set-cookies: function [
		"Processes `Set-Cookie` headers and stores cookies according to RFC 6265."
		"Cookies are stored in `system/state/cookies` map."
		host [string!] "Current host (used when the cookie doesn't set its domain)"
		data [string! block!] "Either a string or block containing `Set-Cookie` lines."
		/from "Request path (used to compute the default cookie path)"
			request-path [string! file!]
	][
		timestamp: to integer! now/utc
		;; RFC 6265 5.1.4: default-path is the request path up to (not including) its last slash
		default-path: either all [
			request-path
			#"/" = first request-path
			pos: find/last request-path #"/"
			1 < index? pos
		][	to string! copy/part request-path pos ][ "/" ]

		foreach line either string? data [reduce [data]][data] [
			Expires: domain: path: max-age: none
			attr: parse line [
				copy c-name:  =cookie-name #"="
				[
					#"^"" copy c-value: any cookie-octet-sp #"^"" any SP ahead [#";" | end]
					| copy c-value: any value-char (trim c-value)
				]
				collect any [#";" any SP [
					"Expires=" copy Expires: =rfc1123-date |
					"Domain="  copy Domain: any domain-char |
					"Path="    copy Path:   any path-char |
					"Max-Age=" copy Max-Age: some digit |
					"Secure"   keep ('Secure) |
					"HttpOnly" keep ('HttpOnly) |
					keep some path-char
				]]
			]
			;print [Domain Path Expires mold head attr]
			;; The Expires attribute indicates the maximum lifetime of the cookie
			;; (an unparsable date is ignored, so the cookie becomes a session cookie)
			if Expires [Expires: attempt [to integer! to-date Expires]]
			;; the Max-Age attribute has precedence and controls the expiration date of the cookie!
			if Max-Age [Expires: timestamp + to integer! Max-Age]
			unless Expires [Expires: timestamp + 3600 append attr 'not-persistent]
			;; RFC 6265 5.2.4: use default-path when Path is missing or doesn't start with a slash
			if any [none? Path  #"/" != first Path][Path: copy default-path]

			;; https://datatracker.ietf.org/doc/html/rfc6265#section-4.1.2.3
			either Domain [
				;; If the value of the Domain attribute is "example.com", the user
				;; agent will include the cookie in the Cookie header to example.com,
				;; www.example.com, and www.corp.example.com
				if #"." != Domain/1 [insert Domain #"."]
				;; RFC 6265 5.3 step 6: ignore cookie if Domain doesn't domain-match the host
				dot-host: ajoin [#"." host]
				unless all [
					pos: find/last dot-host Domain
					tail? skip pos length? Domain
				][
					log-info 'COOKIES ["IGNORED" c-name "for domain" Domain "from host" host]
					continue
				]
			][
				;; When domain is not specified, use host name without the leading dot!
				;; So when host was: "example.com", cookie must be available only to this
				;; exact domain. Not for "www.example.com"!
				Domain: copy host
			]
			if empty? attr [attr: none]
			
			set?: false
			dcooks: head cookies-data/:Domain: any [cookies-data/:Domain copy []]
			while [not tail? dcooks] [
				if all [
					dcooks/3 == c-name
					dcooks/2 == Path
				][	;; cookie with this name and path already exists
					either Expires <= timestamp [
						;; cookie is expired, so remove it
						remove/part dcooks 5
						log-info 'COOKIES ["DEL" domain path c-name]
					][
						;; update the cookie
						dcooks/1: Expires
						dcooks/4: c-value
						dcooks/5: attr
						;; and skip to the next one
						log-info 'COOKIES ["UPD" Expires Path c-name "=>" c-value]
					]
					set?: true
					break
				]
				either dcooks/1 <= timestamp [
					log-info 'COOKIES ["DEL" domain dcooks/2 dcooks/3]
					remove/part dcooks 5
				][	dcooks: skip dcooks 5 ]
			]
			
			unless set? [
				log-info 'COOKIES ["SET" domain Path c-name "=>" c-value]
				repend dcooks [Expires Path c-name c-value attr]
				new-line skip dcooks -5 true
			]
			dcooks: head dcooks
		]
		() ;= no return
	]
	get-cookies: function/with [
		"Retrieves and formats valid cookies for HTTP requests."
		host [string!] "The host for which cookies are being retrieved."
		path [string! file!] "The path for which cookies are being retrieved."
		/secure "Include cookies with the Secure attribute (for HTTPS requests)"
		return: [string! "Cookies formated into a single string suitable for HTTP requests."]
	][
		clear values
		secure?: secure
		req-path: to string! path
		timestamp: to integer! now/utc
		domain: ajoin ["." host]
		;; collect values for subdomains
		while [ all [domain temp: find next domain #"."] ][
			get-host-cookies domain
			domain: temp
		]
		;; collect "host-only" cookies
		get-host-cookies host
		if empty? values [return none]
		foreach [key value] values [
			append str ajoin [key #"=" value "; "]
		]
		clear skip tail str -2
		also copy str  clear str
	][
		values: make map! []
		str: make string! 500
		timestamp: domain: secure?: req-path: none
		;; RFC 6265 5.1.4 (case-sensitive)
		path-match?: func [cookie-path [string!] request-path [string!]][
			to logic! all [
				find/match/case request-path cookie-path
				any [
					cookie-path == request-path
					#"/" = last cookie-path
					#"/" = pick request-path 1 + length? cookie-path
				]
			]
		]
		get-host-cookies: func[domain /local data Expires Path Name Value attr][
			if block? data: cookies-data/:domain [
				while [not tail? data][
					set [Expires: Path: Name: Value: attr:] data
					either Expires >= timestamp [
						unless any [
							all [not secure?  block? attr  find attr 'Secure]
							not path-match? any [Path "/"] req-path
						][
							values/:Name: Value
						]
						data: skip data 5
					][
						log-info 'COOKIES ["DEL" domain path name]
						remove/part data 5
					]
				]
			]
			values
		]
	]
]

