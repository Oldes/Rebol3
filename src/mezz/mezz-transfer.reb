Rebol [
	Title:   "Queued HTTP downloads and uploads"
	Name:    transfer
	Type:    module
	Options: [delay]
	Version: 0.1.0
	Needs:   [3.22.21 http] ;; HTTP scheme 0.8.7 or newer (async mode)
	Date:    30-Dec-2026
	File:    %mezz-transfer.reb
	Author:  @Oldes
	Rights:  BSD
	Purpose: {
		Runs several HTTP transfers at once and shows their progress.
	}
	Usage: {
		download http://example.com/a.zip %a.zip
		download http://example.com/b.json none  ;; keeps data in the memory
		upload   http://example.com/files  %c.zip
		foreach job wait-transfers [
			print [job/url job/status any [job/error job/size]]
		]
	}
	Exports: [download upload wait-transfers]
]

max-active: 4            ;; maximum number of transfers running at once
queue:      copy []      ;; jobs not returned by WAIT-TRANSFERS yet

job!: object [
	type:     none       ;; download or upload
	name:     none       ;; used in the progress output (may be changed by user)
	url:      none
	file:     none       ;; target of a download or source of an upload (NONE when in the memory)
	state:    'queued    ;; queued, active, done or failed
	status:   none       ;; HTTP status code
	headers:  none       ;; response headers
	data:     none       ;; response content (NONE when stored to the file)
	error:    none       ;; error! value of the failed transfer
	size:     0          ;; number of transferred content bytes
	total:    none       ;; expected number of bytes (when known)
	time:     none       ;; duration of the transfer
	;-- internal values:
	method:   none
	request:  none       ;; request headers
	content:  none       ;; data to upload
	timeout:  none
	port:     none
	started:  none
]

download: func [
	"Adds a file download to the queue and returns its job (see WAIT-TRANSFERS)"
	url  [url!]
	file [file! none!] "Target file, or NONE to keep the data in the memory (job/data)"
	/with headers [block! map!] "Request headers"
	/timeout time [integer! decimal! time! none!] "Max time without any activity (NONE for the scheme's default)"
	/local job
][
	job: make job! [type: 'download method: 'GET]
	job/url:     url
	job/file:    if file [clean-path file]
	job/request: any [headers []]
	job/timeout: time
	add-job job
]

upload: func [
	"Adds an upload to the queue and returns its job (see WAIT-TRANSFERS)"
	url  [url!]
	data [file! binary!] "Content of the request"
	/with spec [block! map!] "Request headers, or a block with a method and headers: [PUT [...]]"
	/timeout time [integer! decimal! time! none!] "Max time without any activity (NONE for the scheme's default)"
	/local job method headers
][
	either map? spec [headers: spec][
		unless parse any [spec []] [
			opt [set method word!]
			[set headers [block! | map!] | headers: to end]
			end
		][	cause-error 'Script 'invalid-arg reduce [spec] ]
	]
	job: make job! [type: 'upload]
	if file? data [job/file: data: clean-path data]
	job/method:  any [method 'POST]
	job/url:     url
	job/content: data
	job/request: headers
	job/timeout: time
	add-job job
]

wait-transfers: func [
	"Runs queued transfers; returns block of finished jobs (failed ones have JOB/ERROR)"
	/only "Waits just for the given jobs (other ones may be processed too)"
		jobs [object! block!]
	/quiet "Doesn't show the progress"
	/local ports progress
][
	jobs: case [
		not only     [copy queue]
		object? jobs [reduce [jobs]]
		'else        [copy jobs]
	]
	unless quiet [progress: new-progress jobs]
	forever [
		start-jobs
		if progress [show-progress progress]
		ports: clear []
		foreach job queue [if job/state = 'active [append ports job/port]]
		unless any-pending? jobs [break]
		;; Result of the WAIT is not important, because more jobs may be finished at once
		wait append ports 0.2
	]
	remove-each job queue [find/same jobs job]
	jobs
]

;-- Internal functions ------------------------------------------------

add-job: func [job [object!] /local headers][
	;; Always a new map, so later changes in the user's headers have no effect
	headers: make map! 8
	headers/Accept-Encoding: "identity" ;; content is not decoded
	if job/type = 'upload [headers/Content-Type: "application/octet-stream"]
	foreach [name value] job/request [put headers to word! name value]
	job/request: headers
	job/name: to string! second split-path any [job/file job/url]
	append queue job
	start-jobs
	job
]

any-pending?: func [jobs [block!]][
	foreach job jobs [
		if find [queued active] job/state [return true]
	]
	false
]

start-jobs: func [
	"Opens connections of queued jobs up to the limit"
	/local active error
][
	active: 0
	foreach job queue [if job/state = 'active [++ active]]
	foreach job queue [
		if active >= max-active [break]
		if job/state = 'queued [
			job/state: 'active
			job/started: now/precise
			either error? error: try [open-job job none][
				finish-job job error
			][	++ active ]
		]
	]
]

open-job: func [job [object!] /local port][
	port: make port! job/url
	unless find [http https] port/spec/scheme [
		cause-error 'Access 'no-scheme port/spec/scheme
	]
	if job/type = 'download [port/spec/output: job/file]
	if job/timeout [port/spec/timeout: job/timeout]
	port/extra: job
	port/awake: :job-awake
	job/port: port
	open port
]

job-awake: func [event [event!] /local port job state error][
	port: event/port
	job:  port/extra
	if job/state <> 'active [return false] ;; for example CLOSE event of the finished job
	state: port/state
	switch event/type [
		connect [
			if error? error: try [
				either job/type = 'upload [
					write port reduce [job/method job/request job/content]
				][
					port/spec/headers: job/request
					read port
				]
				none
			][
				finish-job job error
				return true
			]
		]
		wrote [
			if job/type = 'upload [
				job/total: state/content-size
				job/size:  state/sent
			]
		]
		read [
			if job/type = 'download [
				job/total: state/info/size
				job/size:  state/received
			]
		]
		done [
			finish-job job none
			return true
		]
		error close [
			finish-job job any [
				if error? state [state]
				if object? state [state/error]
				make error! [type: 'Access id: 'not-connected arg1: job/url]
			]
			return true
		]
	]
	false
]

finish-job: func [
	"Stores result of the transfer"
	job   [object!]
	error [error! none!]
	/local port state
][
	if all [port: job/port  object? state: port/state][
		job/status:  state/info/status-code
		job/headers: state/info/headers
		job/data:    port/data
		if all [job/type = 'download not error][job/total: job/size: state/received]
	]
	if all [not error  any [none? job/status  job/status < 200  job/status >= 300]][
		error: make error! [
			type: 'Access
			id:   'protocol
			arg1: any [
				select system/catalog/http-status-codes job/status
				"Unknown error response"
			]
		]
	]
	job/error: error
	job/state: pick [failed done] error? error
	job/time:  difference now/precise job/started
	job/port:  job/content: none
	if port [try [close port]]
	job
]

;-- Progress ----------------------------------------------------------

progress!: object [
	jobs:     none       ;; all watched jobs
	started:  none
	reported: none       ;; finished jobs which were already printed
	line:     none       ;; the last status line
]

new-progress: func [jobs [block!] /local progress][
	progress: make progress! []
	progress/jobs:     jobs
	progress/started:  now/precise
	progress/reported: copy []
	progress
]

form-size: func ["Formats a byte count" n [number!]][
	case [
		n < 1024     [ajoin [to integer! n " B"]]
		n < 1048576  [ajoin [round/to n / 1024 0.1 " kB"]]
		'else        [ajoin [round/to n / 1048576 0.1 " MB"]]
	]
]

show-progress: func [
	"Prints finished jobs and redraws the bottom status line"
	progress [object!]
	/local line size total time names width
][
	size: 0  total: 0  names: copy ""
	foreach job progress/jobs [
		switch job/state [
			queued [total: none] ;; not known yet
			active [
				append append names SP job/name
				;; total is not known when there is any active job without it
				total: all [total  job/total  total + job/total]
			]
			done failed [
				if total [total: total + job/size]
				unless find/same progress/reported job [
					append progress/reported job
					print ajoin [
						"^M^[[K[" length? progress/reported #"/" length? progress/jobs "] "
						either job/error [as-red job/name][as-yellow job/name]
						SP form-size job/size SP
						either job/error [as-red error-text job][as-gray round/to job/time 0:0:0.1]
					]
					progress/line: none
				]
			]
		]
		size: size + job/size
	]
	either any-pending? progress/jobs [
		time: to decimal! difference now/precise progress/started
		line: ajoin [
			#"[" length? progress/reported #"/" length? progress/jobs "] "
			form-size size
			if all [total total > size][ajoin [" of " form-size total]]
			if time > 0.5 [ajoin [", " form-size size / time "/s"]]
			#":" names
		]
		width: any [attempt [first query system/ports/output [:window-cols]] 80]
		clear skip line max 20 width - 1
		if line <> progress/line [
			prin ajoin ["^M^[[K" progress/line: line]
		]
	][	prin "^M^[[K" ]
]

error-text: func ["Short description of the job's error" job [object!] /local text][
	either all [job/status  job/error/id = 'protocol][
		ajoin [job/status SP job/error/arg1]
	][
		text: form job/error
		clear find text "** Where:"
		trim/lines text
		if find/match text "** " [remove/part text 3]
		text
	]
]
