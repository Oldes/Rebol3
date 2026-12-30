# HTTP transfers

Rebol can run several HTTP downloads and uploads at once. There are two ways to use it:

- the `transfer` module with a queue, progress output and simple results (recommended),
- an async HTTP port with your own `awake` function, when you need full control.

Both work with `http://` and `https://` URLs.

## Transfer module

```rebol
import 'transfer

download http://example.com/a.zip %a.zip
download http://example.com/b.zip %b.zip
upload   http://example.com/files %c.zip

foreach job wait-transfers [
	print [job/name any [job/error job/size]]
]
```

`download` and `upload` add a job to a queue and return immediately. At most 4 jobs run at
once; others start as soon as a running one finishes. The transfers progress only while the
program waits, so call `wait-transfers` to finish them.

### `download url file`

| Argument or refinement | Description |
|------------------------|-------------|
| `url`                  | `http` or `https` URL |
| `file`                 | Target file, or `none` to keep the content in memory (`job/data`) |
| `/with headers`        | Request headers (block or map) |
| `/timeout time`        | Max time without any activity (seconds or `time!`) of this job |

```rebol
job: download/with http://example.com/data.json none [Accept: "application/json"]
```

- Content is written to the file as it arrives, so large files don't use much memory.
- The file is created only when the server responds with success. An existing file is then
  replaced. The directory must exist.
- An incomplete file is deleted when the transfer fails.

### `upload url data`

| Argument or refinement | Description |
|------------------------|-------------|
| `url`                  | `http` or `https` URL |
| `data`                 | A file to send, or a binary |
| `/with spec`           | Request headers, or a block with a method and headers |
| `/timeout time`        | Max time without any activity (seconds or `time!`) of this job |

The content is sent as the request body using `POST`, with the `application/octet-stream`
type. Use `/with` to change that:

```rebol
upload/with http://example.com/files %notes.txt [Content-Type: "text/plain"]
upload/with http://example.com/files/1 #{CAFE} [PUT [X-Version: "2"]]
```

A file is read in parts while it is being sent. The response of the server is in `job/data`.

Header blocks are not evaluated. Use `compose` or a map for computed values:

```rebol
upload/with http://example.com/files %a.zip compose [Authorization: (token)]
```

### `wait-transfers`

Runs the queue until all jobs are finished, returns them as a block in the order they were
added, and removes them from the queue.

| Refinement    | Description |
|---------------|-------------|
| `/only jobs`  | Waits only for the given job or block of jobs. Other jobs may be processed too, but stay in the queue |
| `/quiet`      | Doesn't show the progress |

The queue is shared by the whole program. A module which uses it should wait for its own
jobs using `/only`.

### Jobs

| Field     | Description |
|-----------|-------------|
| `type`    | `download` or `upload` |
| `name`    | Name used in the progress. By default the last part of the file or URL; it can be changed |
| `url`     | Requested URL |
| `file`    | Full path of the file, or `none` when using memory |
| `state`   | `queued`, `active`, `done` or `failed` |
| `status`  | HTTP status code, or `none` when there was no response |
| `headers` | Response headers |
| `data`    | Response content (binary), or `none` when it was stored to a file |
| `error`   | `error!` value of a failed job, otherwise `none` |
| `size`    | Number of transferred bytes |
| `total`   | Expected number of bytes, or `none` when not known |
| `time`    | Duration of the transfer |

Other fields are internal.

### Errors

A failed transfer doesn't throw an error and doesn't stop other jobs. Its `state` is
`failed` and the reason is in `error`. Every response with a status other than 2xx is a
failure too; its content is available in `data`.

```rebol
foreach job wait-transfers [
	if job/error [
		print ["Failed:" job/url]
		print either job/status [
			["Server responded:" job/status]
		][	job/error ]
	]
]
```

### Progress

Finished jobs are printed one per line, and the last line shows the current state:

```
[1/3] a.zip 19.1 MB 0:00:01
[2/3] b.zip 14 B 404 Not Found
[2/3] 77.6 MB of 120.4 MB, 73.9 MB/s: c.zip
```

The progress doesn't depend on `system/options/quiet`, because Rebol sets it for every
script. Use `/quiet` to hide it.

### Settings

```rebol
system/schemes/http/spec/timeout:  30      ;; max seconds without any activity (default 15)
system/schemes/https/spec/timeout: 30      ;; ... HTTPS has its own setting
system/modules/transfer/max-active: 8      ;; max number of jobs running at once (default 4)
```

## Async HTTP port

An HTTP port is asynchronous when it has an `awake` function. The function receives events
and returns `true` to wake up from `wait`.

```rebol
import 'http

port: open http://example.com/data.json
port/awake: func [event /local p][
	p: event/port
	switch event/type [
		connect [read p false]
		done    [print to string! p/data  close p true]
		error   [print p/state/error      true]
	]
]
wait port
```

Without the `awake` function, `read` and `write` work synchronously as usual.

### Events

| Event     | When | Typical action |
|-----------|------|----------------|
| `connect` | The connection is ready | `read` or `write` the port |
| `wrote`   | A part of the request was sent | Show progress of an upload |
| `read`    | A part of the response was received | Show progress of a download |
| `done`    | The response is complete | Use `port/data`, or start a next request |
| `error`   | The transfer failed; the port is closed | See `port/state/error` |

- Redirects are followed automatically. `connect` is reported only once.
- There is no need to `read` again to receive the rest of a response.
- It is possible to `close` the port from any event to cancel the transfer.
- After `done`, use `read` or `write` again to send a next request on the same connection.
- `wait` accepts more ports, but returns only one of them, even when more of them finish at
  once. Count finished requests in the `awake` function instead.
- Compressed content is not decoded in the async mode. Set the `Accept-Encoding` header to
  `"identity"` when needed.

### Port spec

These fields may be set after `open`, for example `port/spec/timeout: 5`.

| Field       | Default | Description |
|-------------|---------|-------------|
| `timeout`   | `15`    | Max time without any activity (seconds or `time!`). `none` or `0` means no limit |
| `redirect?` | `true`  | `false` reports a redirect as a normal response |
| `output`    | `none`  | File where to store content of a successful response |
| `headers`   | `[]`    | Request headers used by `read` |

### Port state

| Field                    | Description |
|--------------------------|-------------|
| `state/info/status-code` | HTTP status code |
| `state/info/headers`     | Response headers |
| `state/info/size`        | Size of the response content, or `none` when not known |
| `state/received`         | Number of received content bytes. In the `read` event without the data which just arrived |
| `state/content-size`     | Size of the content to send |
| `state/sent`             | Number of content bytes passed to the system |

A response with an error status (like 404) is reported using `done`, so check the status
code. In the `error` event, the reason is in `port/state/error`. The port is then closed and
`port/state` holds the error value; closing such a port again raises that error.

### Sending content

`write` accepts the same dialect as in the sync mode. The content may also be a file:

```rebol
import 'http

port: open http://example.com/files
port/awake: func [event /local p][
	p: event/port
	switch event/type [
		connect [write p [POST [Content-Type: "application/zip"] %a.zip] false]
		wrote   [print [p/state/sent "of" p/state/content-size] false]
		done    [close p true]
		error   [print p/state/error true]
	]
]
wait port
```

Content larger than 64 kB is sent in parts, with a `wrote` event after each of them. A file
works in the sync mode too:

```rebol
write http://example.com/files %a.zip
```

## Limits

- When a server rejects an upload early and closes the connection, the result is usually a
  write error instead of the server's response.
- Progress of an upload may be ahead of the server, because the operating system buffers
  the data.
- Interrupted downloads can't be resumed.
