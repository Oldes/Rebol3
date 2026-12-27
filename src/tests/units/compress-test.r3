Rebol [
	Title:   "Rebol compress/decompress test script"
	Author:  "Oldes"
	File: 	 %compress-test.r3
	Tabs:	 4
	Needs:   quick-test
	type:    private
]

~~~start-file~~~ "Compress/Decompress"

data: "test test test"
text: {Lorem ipsum dolor sit amet, consectetur adipisici elit, sed eiusmod tempor incidunt ut labore et dolore magna aliqua. Ut enim ad minim veniam, quis nostrud exercitation ullamco laboris nisi ut aliquid ex ea commodi consequat. Quis aute iure reprehenderit in voluptate velit esse cillum dolore eu fugiat nulla pariatur. Excepteur sint obcaecat cupiditat non proident, sunt in culpa qui officia deserunt mollit anim id est laborum.}

===start-group=== "ZLIB compression / decompression"

	--test-- "basic compress/decompress"
		--assert    "" = to string! decompress compress ""   'zlib 'zlib
		--assert  data = to string! decompress compress data 'zlib 'zlib

	--test-- "basic compress/decompress while specifing level of compression"
		--assert (compress/level ""   'zlib 0) = #{7801010000FFFF00000001}
		--assert (compress/level data 'zlib 0) = #{7801010E00F1FF746573742074657374207465737429390581}
		--assert  text = to string! decompress compress/level text 'zlib 0 'zlib
		--assert  text = to string! decompress compress/level text 'zlib 1 'zlib
		--assert  text = to string! decompress compress/level text 'zlib 2 'zlib
		--assert  text = to string! decompress compress/level text 'zlib 3 'zlib
		--assert  text = to string! decompress compress/level text 'zlib 4 'zlib
		--assert  text = to string! decompress compress/level text 'zlib 5 'zlib
		--assert  text = to string! decompress compress/level text 'zlib 6 'zlib
		--assert  text = to string! decompress compress/level text 'zlib 7 'zlib
		--assert  text = to string! decompress compress/level text 'zlib 8 'zlib
		--assert  text = to string! decompress compress/level text 'zlib 9 'zlib

	--test-- "basic decompression with specified uncompressed size"
;;	Since version 3.20.7, the size must be the real size of the original data,
;;	so the following test is no longer possible.
;;		bin: compress data 'zlib
;;		--assert  #{74657374} = decompress/size bin 'zlib
;;	Instead using the real size:
		len: 4 ;; the original size
		bin: compress copy/part data len 'zlib
		--assert  #{74657374} = decompress/size bin 'zlib len


	--test-- "compression when input is limited"
		--assert  #{74657374} = decompress compress/part      data   'zlib  4 'zlib
		--assert  #{74657374} = decompress compress/part skip data 5 'zlib  4 'zlib
		--assert  #{74657374} = decompress compress/part tail data   'zlib -4 'zlib

	--test-- "decompress when not at head"
		--assert data = to string! decompress next join #{00} compress data 'zlib 'zlib

===end-group===

===start-group=== "DEFLATE compression / decompression"

	--test-- "basic compress/decompress"
		--assert    "" = to string! decompress compress  ""  'deflate 'deflate
		--assert  data = to string! decompress compress data 'deflate 'deflate

	--test-- "basic compress/decompress while specifing level of compression"
		--assert (compress/level ""   'deflate 0) = #{010000FFFF}
		--assert (compress/level data 'deflate 0) = #{010E00F1FF7465737420746573742074657374}
		--assert  text = to string! decompress compress/level text 'deflate 0 'deflate
		--assert  text = to string! decompress compress/level text 'deflate 1 'deflate
		--assert  text = to string! decompress compress/level text 'deflate 2 'deflate
		--assert  text = to string! decompress compress/level text 'deflate 3 'deflate
		--assert  text = to string! decompress compress/level text 'deflate 4 'deflate
		--assert  text = to string! decompress compress/level text 'deflate 5 'deflate
		--assert  text = to string! decompress compress/level text 'deflate 6 'deflate
		--assert  text = to string! decompress compress/level text 'deflate 7 'deflate
		--assert  text = to string! decompress compress/level text 'deflate 8 'deflate
		--assert  text = to string! decompress compress/level text 'deflate 9 'deflate

	--test-- "basic decompression with specified uncompressed size"
;;	Since version 3.20.7, the size must be the real size of the original data,
;;	so the following test is no longer possible.
;;		bin: compress data 'deflate
;;		--assert  #{74657374} = decompress/size bin 'deflate 4
;;	Instead using the real size:
		len: 4 ;; the original size
		bin: compress copy/part data len 'deflate
		--assert  #{74657374} = decompress/size bin 'deflate len

	--test-- "compression when input is limited"
		--assert  #{74657374} = decompress compress/part      data   'deflate  4 'deflate
		--assert  #{74657374} = decompress compress/part skip data 5 'deflate  4 'deflate
		--assert  #{74657374} = decompress compress/part tail data   'deflate -4 'deflate

	--test-- "decompress when not at head"
		--assert data = to string! decompress next join #{00} compress data 'deflate 'deflate

===end-group===

===start-group=== "GZIP compression / decompression"

	--test-- "GZIP compress/decompress"
		--assert  data = to string! decompress compress data 'gzip 'gzip

	--test-- "GZIP decompress when not at head"
		--assert data = to string! decompress next join #{00} compress data 'gzip 'gzip

	--test-- "GZIP compress/decompress while specifing level of compression"
		--assert (skip compress/level  ""  'gzip 0 10) =
			#{010000FFFF0000000000000000}
		--assert (skip compress/level data 'gzip 0 10) =
			#{010E00F1FF7465737420746573742074657374026A5B230E000000}
		--assert  text = to string! decompress compress/level text 'gzip 0 'gzip
		--assert  text = to string! decompress compress/level text 'gzip 1 'gzip
		--assert  text = to string! decompress compress/level text 'gzip 2 'gzip
		--assert  text = to string! decompress compress/level text 'gzip 3 'gzip
		--assert  text = to string! decompress compress/level text 'gzip 4 'gzip
		--assert  text = to string! decompress compress/level text 'gzip 5 'gzip
		--assert  text = to string! decompress compress/level text 'gzip 6 'gzip
		--assert  text = to string! decompress compress/level text 'gzip 7 'gzip
		--assert  text = to string! decompress compress/level text 'gzip 8 'gzip
		--assert  text = to string! decompress compress/level text 'gzip 9 'gzip

	--test-- "GZIP decompression with specified uncompressed size"
;;	Since version 3.20.7, the size must be the real size of the original data,
;;	so the following test is no longer possible.
;;		bin: compress data 'deflate
;;		--assert  #{74657374} = decompress/size bin 'deflate 4
;;	Instead using the real size:
		bin: compress copy/part data 4 'gzip
		--assert  #{74657374} = decompress/size bin 'gzip 4

	--test-- "GZIP compression when input is limited"
		--assert  #{74657374} = decompress compress/part      data   'gzip  4 'gzip
		--assert  #{74657374} = decompress compress/part skip data 5 'gzip  4 'gzip
		--assert  #{74657374} = decompress compress/part tail data   'gzip -4 'gzip

	--test-- "GZIP codec"
		--assert  binary? alice: load %files/alice29.txt.gz
		--assert  #{37A087D23C8709E97AA45ECE662FAF3D07006A58} = checksum alice 'sha1
		--assert  file? save %files/tmp.gz alice
		--assert  binary? alice: load %files/tmp.gz
		--assert  #{37A087D23C8709E97AA45ECE662FAF3D07006A58} = checksum alice 'sha1
		delete %files/tmp.gz
		
	--test-- "decompress of data with high compression ratio (buffer resizing)"
		bin: append/dup copy #{} 0 1000000
		--assert bin = decompress compress bin 'deflate 'deflate
		--assert bin = decompress compress bin 'zlib 'zlib
		--assert bin = decompress compress bin 'gzip 'gzip
		bin: #{41}
		--assert bin = decompress compress bin 'zlib 'zlib

	--test-- "reused deflate decompressor works after a failure"
		--assert error? try [decompress #{0102030405} 'zlib]
		--assert #{41} = decompress compress #{41} 'zlib 'zlib
		--assert error? try [decompress #{0102030405} 'gzip]
		--assert #{41} = decompress compress #{41} 'gzip 'gzip
===end-group===


===start-group=== "LZ4 compression / decompression"
	--test-- "LZ4 compress/decompress"
	either error? e: try [compress "test" 'lz4][
		;-- LZ4 compression is not available in current build
		--assert  'invalid-arg = e/id
	][
		--assert  data = to string! decompress compress data 'lz4 'lz4
		--assert  text = to string! decompress compress text 'lz4 'lz4
		--assert  #{} = decompress compress #{} 'lz4 'lz4

		--test-- "LZ4 decompress well compressed data (output buffer must grow)"
			bin: append/dup copy #{} #{0102030405} 1000
			--assert  bin = decompress compress bin 'lz4 'lz4
			bin: append/dup copy #{} #{00} 100000
			--assert  bin = decompress compress bin 'lz4 'lz4

		--test-- "LZ4 compress/decompress while specifing level of compression"
			--assert  text = to string! decompress compress/level text 'lz4 0  'lz4
			--assert  text = to string! decompress compress/level text 'lz4 1  'lz4
			--assert  text = to string! decompress compress/level text 'lz4 3  'lz4
			--assert  text = to string! decompress compress/level text 'lz4 6  'lz4
			--assert  text = to string! decompress compress/level text 'lz4 9  'lz4
			--assert  text = to string! decompress compress/level text 'lz4 12 'lz4
			--assert  text = to string! decompress compress/level text 'lz4 99 'lz4 ;- clipped to max

		--test-- "LZ4 decompression with specified uncompressed size"
			bin: compress data 'lz4
			--assert  #{74657374} = decompress/size bin 'lz4 4
			--assert  data = to string! decompress/size bin 'lz4 length? data

		--test-- "LZ4 compression when input is limited"
			--assert  #{74657374} = decompress compress/part      data   'lz4  4 'lz4
			--assert  #{74657374} = decompress compress/part skip data 5 'lz4  4 'lz4
			--assert  #{74657374} = decompress compress/part tail data   'lz4 -4 'lz4

		--test-- "LZ4 decompress when not at head"
			--assert  data = to string! decompress next join #{00} compress data 'lz4 'lz4

		--test-- "LZ4 decompress invalid data"
			--assert  error? try [decompress #{FF00FF00FF} 'lz4]
	]
===end-group===

===start-group=== "Brotli compression / decompression"
	--test-- "Brotli compress/decompress"
	if find system/catalog/compressions 'br [
		--assert  data = to string! decompress compress data 'br 'br
		--assert  text = to string! decompress compress text 'br 'br
		--assert  #{} = decompress compress #{} 'br 'br

		--test-- "Brotli decompress well compressed data (output buffer must grow)"
			bin: append/dup copy #{} #{0102030405} 1000
			--assert  bin = decompress compress bin 'br 'br

		--test-- "Brotli repeated use (encoder/decoder state is released)"
			loop 3 [--assert  text = to string! decompress compress text 'br 'br]

		--test-- "Brotli compress/decompress while specifing level of compression"
			--assert (compress/level "" 'br 0) =
			#{3B}
			--assert (compress/level data 'br 0) =
			#{8B0680746573742074657374207465737403}
			--assert  text = to string! decompress compress/level text 'br 0 'br
			--assert  text = to string! decompress compress/level text 'br 1 'br
			--assert  text = to string! decompress compress/level text 'br 2 'br
			--assert  text = to string! decompress compress/level text 'br 3 'br
			--assert  text = to string! decompress compress/level text 'br 4 'br
			--assert  text = to string! decompress compress/level text 'br 5 'br
			--assert  text = to string! decompress compress/level text 'br 6 'br
			--assert  text = to string! decompress compress/level text 'br 7 'br
			--assert  text = to string! decompress compress/level text 'br 8 'br
			--assert  text = to string! decompress compress/level text 'br 9 'br
			--assert  text = to string! decompress compress/level text 'br 10 'br
			--assert  text = to string! decompress compress/level text 'br 11 'br

		--test-- "Brotli decompression with specified uncompressed size"
			bin: compress data 'br
			--assert  #{74657374} = decompress/size bin 'br 4

		--test-- "Brotli compression when input is limited"
			--assert  #{74657374} = decompress compress/part      data   'br  4 'br
			--assert  #{74657374} = decompress compress/part skip data 5 'br  4 'br
			--assert  #{74657374} = decompress compress/part tail data   'br -4 'br

		--test-- "Brotli decompress when not at head"
			--assert data = to string! decompress next join #{00} compress data 'br 'br

		--test-- "Brotli decompress invalid data"
			--assert  error? try [decompress #{FF00FF00FF} 'br]
	]
===end-group===

===start-group=== "LZAV compression / decompression"
	--test-- "LZAV compress/decompress"
	either error? e: try [compress "test" 'lzav][
		;-- LZAV compression is not available in current build
		--assert  'invalid-arg = e/id
	][
		;; LZAV requires the exact uncompressed size
		bin: compress data 'lzav
		--assert  data = to string! decompress/size bin 'lzav length? data
		--assert  error? try [decompress bin 'lzav]
		bin: to binary! text
		--assert  bin = decompress/size compress bin 'lzav 'lzav length? bin

		--test-- "LZAV compression when input is limited"
			--assert  #{74657374} = decompress/size compress/part      data   'lzav  4 'lzav 4
			--assert  #{74657374} = decompress/size compress/part skip data 5 'lzav  4 'lzav 4
			--assert  #{74657374} = decompress/size compress/part tail data   'lzav -4 'lzav 4

		--test-- "LZAV decompress when not at head"
			--assert  data = to string! decompress/size next join #{00} compress data 'lzav 'lzav length? data
	]
===end-group===

===start-group=== "LZMA compression / decompression"
	--test-- "LZMA compress/decompress"
	either error? e: try [compress "test" 'lzma][
		;-- LZMA compression is not available in current build
		--assert  'invalid-arg = e/id
	][	
		--assert  data = to string! decompress compress data 'lzma 'lzma

		--test-- "LZMA compress/decompress while specifing level of compression"
			--assert (compress/level "" 'lzma 0) =
			#{5D00400000000000000000000000}
			--assert (compress/level data 'lzma 0) =
			#{5D00400000003A194ACE1CFB1CD99000000E000000}
			--assert  text = to string! decompress compress/level text 'lzma 0 'lzma
			--assert  text = to string! decompress compress/level text 'lzma 1 'lzma
			--assert  text = to string! decompress compress/level text 'lzma 2 'lzma
			--assert  text = to string! decompress compress/level text 'lzma 3 'lzma
			--assert  text = to string! decompress compress/level text 'lzma 4 'lzma
			--assert  text = to string! decompress compress/level text 'lzma 5 'lzma
			--assert  text = to string! decompress compress/level text 'lzma 6 'lzma
			--assert  text = to string! decompress compress/level text 'lzma 7 'lzma
			--assert  text = to string! decompress compress/level text 'lzma 8 'lzma
			--assert  text = to string! decompress compress/level text 'lzma 9 'lzma

		--test-- "LZMA decompression with specified uncompressed size"
			bin: compress data 'lzma
			--assert  #{74657374} = decompress/size bin 'lzma 4

		--test-- "LZMA compression when input is limited"
			--assert  #{74657374} = decompress compress/part      data   'lzma  4 'lzma
			--assert  #{74657374} = decompress compress/part skip data 5 'lzma  4 'lzma
			--assert  #{74657374} = decompress compress/part tail data   'lzma -4 'lzma

		--test-- "LZMA decompress when not at head"
			--assert data = to string! decompress next join #{00} compress data 'lzma 'lzma
	]
===end-group===

===start-group=== "LZW compression / decompression"
	--test-- "LZW compress/decompress"
	either error? e: try [compress "test" 'lzw][
		;-- LZW compression is not available in current build
		--assert  'invalid-arg = e/id
	][	
		--assert  data = to string! decompress compress data 'lzw 'lzw

		--test-- "LZW compress/decompress while specifing level of compression"
			--assert (compress/level "" 'lzw 0) =
			#{00FF01}
			--assert (compress/level data 'lzw 0) =
			#{007465737420FDFAFBE347F71F}
			--assert  text = to string! decompress compress/level text 'lzw 0 'lzw
			--assert  text = to string! decompress compress/level text 'lzw 1 'lzw
			--assert  text = to string! decompress compress/level text 'lzw 2 'lzw
			--assert  text = to string! decompress compress/level text 'lzw 3 'lzw
			--assert  text = to string! decompress compress/level text 'lzw 4 'lzw
			--assert  text = to string! decompress compress/level text 'lzw 5 'lzw
			--assert  text = to string! decompress compress/level text 'lzw 6 'lzw
			--assert  text = to string! decompress compress/level text 'lzw 7 'lzw
			--assert  text = to string! decompress compress/level text 'lzw 8 'lzw
			--assert  text = to string! decompress compress/level text 'lzw 9 'lzw

		--test-- "LZW decompression with specified uncompressed size"
			bin: compress data 'lzw
			--assert  #{74657374} = decompress/size bin 'lzw 4

		--test-- "LZW compression when input is limited"
			--assert  #{74657374} = decompress compress/part      data   'lzw  4 'lzw
			--assert  #{74657374} = decompress compress/part skip data 5 'lzw  4 'lzw
			--assert  #{74657374} = decompress compress/part tail data   'lzw -4 'lzw

		--test-- "LZW decompress when not at head"
			--assert data = to string! decompress next join #{00} compress data 'lzw 'lzw
	]
===end-group===

===start-group=== "LZ4 compression / decompression"
	--test-- "LZ4 compress/decompress"
	either error? e: try [compress "test" 'lz4][
		;-- LZ4 compression is not available in current build
		--assert  'invalid-arg = e/id
	][
		--assert  data = to string! decompress compress data 'lz4 'lz4
		--assert  text = to string! decompress compress text 'lz4 'lz4
		--assert  #{} = decompress compress #{} 'lz4 'lz4

		--test-- "LZ4 decompress well compressed data (output buffer must grow)"
			bin: append/dup copy #{} #{0102030405} 1000
			--assert  bin = decompress compress bin 'lz4 'lz4
			bin: append/dup copy #{} #{00} 100000
			--assert  bin = decompress compress bin 'lz4 'lz4

		--test-- "LZ4 compress/decompress while specifing level of compression"
			--assert  text = to string! decompress compress/level text 'lz4 0  'lz4
			--assert  text = to string! decompress compress/level text 'lz4 1  'lz4
			--assert  text = to string! decompress compress/level text 'lz4 3  'lz4
			--assert  text = to string! decompress compress/level text 'lz4 6  'lz4
			--assert  text = to string! decompress compress/level text 'lz4 9  'lz4
			--assert  text = to string! decompress compress/level text 'lz4 12 'lz4
			--assert  text = to string! decompress compress/level text 'lz4 99 'lz4 ;- clipped to max

		--test-- "LZ4 decompression with specified uncompressed size"
			bin: compress data 'lz4
			--assert  #{74657374} = decompress/size bin 'lz4 4
			--assert  data = to string! decompress/size bin 'lz4 length? data

		--test-- "LZ4 compression when input is limited"
			--assert  #{74657374} = decompress compress/part      data   'lz4  4 'lz4
			--assert  #{74657374} = decompress compress/part skip data 5 'lz4  4 'lz4
			--assert  #{74657374} = decompress compress/part tail data   'lz4 -4 'lz4

		--test-- "LZ4 decompress when not at head"
			--assert  data = to string! decompress next join #{00} compress data 'lz4 'lz4

		--test-- "LZ4 decompress invalid data"
			--assert  error? try [decompress #{FF00FF00FF} 'lz4]
	]
===end-group===

===start-group=== "LZAV compression / decompression"
	--test-- "LZAV compress/decompress"
	either error? e: try [compress "test" 'lzav][
		;-- LZAV compression is not available in current build
		--assert  'invalid-arg = e/id
	][
		;; LZAV requires the exact uncompressed size
		bin: compress data 'lzav
		--assert  data = to string! decompress/size bin 'lzav length? data
		--assert  error? try [decompress bin 'lzav]
		bin: to binary! text
		--assert  bin = decompress/size compress bin 'lzav 'lzav length? bin

		--test-- "LZAV compression when input is limited"
			--assert  #{74657374} = decompress/size compress/part      data   'lzav  4 'lzav 4
			--assert  #{74657374} = decompress/size compress/part skip data 5 'lzav  4 'lzav 4
			--assert  #{74657374} = decompress/size compress/part tail data   'lzav -4 'lzav 4

		--test-- "LZAV decompress when not at head"
			--assert  data = to string! decompress/size next join #{00} compress data 'lzav 'lzav length? data
	]
===end-group===

===start-group=== "CRUSH compression / decompression"
	--test-- "CRUSH compress/decompress"
	either error? e: try [compress "test" 'crush][
		;-- CRUSH compression is not available in current build
		--assert  'invalid-arg = e/id
	][	
		--assert  data = to string! decompress compress data 'crush 'crush

		--test-- "CRUSH compress/decompress while specifing level of compression"
			--assert (compress/level ""   'crush 0) = #{00000000}
			--assert (compress/level data 'crush 0) = #{0E000000E894994307A40201}
			--assert  text = to string! decompress compress/level text 'crush 0 'crush
			--assert  text = to string! decompress compress/level text 'crush 1 'crush
			--assert  text = to string! decompress compress/level text 'crush 2 'crush

		--test-- "CRUSH decompression with specified uncompressed size"
			bin: compress data 'crush
			--assert  #{74657374} = decompress/size bin 'crush 4

		--test-- "CRUSH decompression with size inside of a match"
			bin: compress "1 1 1 1 1 1 1 1" 'crush
			--assert  #{3120312031} = decompress/size bin 'crush 5
			;; there must be a terminator, not the rest of the match
			--assert  [1 1 1] = transcode decompress/size bin 'crush 5
			;; long match used to overwrite following series
			bin: compress append/dup copy #{} #{41} 9000 'crush
			parts: make block! 100
			loop 100 [append parts decompress/size bin 'crush 8]
			--assert 100 = length? parts
			--assert [] = remove-each part parts [part == #{4141414141414141}]

		--test-- "CRUSH decompression of malformed data"
			;; first 4 bytes are the uncompressed size (little-endian)
			foreach bin [
				#{FFFFFFFF00}   ;; used to crash the interpreter
				#{FFFFFF7F00}
				#{0010000000}   ;; possible size, but not enough data
				#{01000000}     ;; no data at all
			][
				--assert all [error? e: try [decompress bin 'crush] e/id = 'bad-press]
			]
			bin: compress data 'crush
			loop (length? bin) - 4 [
				take/last bin
				--assert all [error? e: try [decompress bin 'crush] e/id = 'bad-press]
			]
			;; but truncated data are good enough for a partial output
			bin: compress "123456789ABCDEFGH" 'crush
			--assert #{31323334} = decompress/size copy/part bin 10 'crush 4
			;; the best possible compression ratio must be accepted
			bin: append/dup make binary! 1000000 #{00} 1000000
			--assert bin = decompress compress bin 'crush 'crush
		--test-- "CRUSH decompression of an empty input"
			--assert #{} = decompress #{00000000} 'crush
			
		--test-- "CRUSH compression when input is limited"
			--assert  #{74657374} = decompress compress/part      data   'crush  4 'crush
			--assert  #{74657374} = decompress compress/part skip data 5 'crush  4 'crush
			--assert  #{74657374} = decompress compress/part tail data   'crush -4 'crush

		--test-- "CRUSH decompress when not at head"
			--assert data = to string! decompress next join #{00} compress data 'crush 'crush

		--test-- "CRUSH with bad compression ratio"
			; CRUSH algorithm does not work well if there is no repeatable pattern
			; These asserts also validates, that there is no memory coruption as internal extension is used
			--assert #{0400000062C8984103} = compress "1234" 'crush
			--assert #{0800000062C89841A3868D1B38} = compress "12345678" 'crush
			--assert #{0D00000062C89841A3868D1B38720411328408} = compress "123456789ABCD" 'crush
			--assert #{1100000062C89841A3868D1B387204113284481123479000} = compress "123456789ABCDEFGH" 'crush
			--assert #{1500000062C89841A3868D1B38720411328448112347902451B28409} = compress "123456789ABCDEFGHIJKL" 'crush
	]
===end-group===

===start-group=== "ENCLOAK/DECLOAK"
	--test-- "issue-48"
	;@@ https://github.com/Oldes/Rebol-issues/issues/48
	          a: #{789C4B040000620062}
	--assert (b: encloak a "a")       = #{2CD6F679DCDC44E141}
	--assert (c: decloak b "a")       = #{789C4B040000620062}
	--assert (d: decompress c 'zlib)  = #{61}

===end-group===

if all [native? :filter native? :unfilter][
===start-group=== "PNG Pre-compression"
	bin: #{01020304050102030405}
	--test-- "FILTER 2"
		--assert #{0101030105FC02010401} = filter bin 2 'sub
		--assert #{0102020202FDFD020202} = filter bin 2 'up
		--assert #{0102030204FD00020302} = filter bin 2 'average
		--assert #{0101020102FCFD020201} = filter bin 2 'paeth
	--test-- "FILTER 5"
		--assert #{01010101010101010101} = filter bin 5 'sub
		--assert #{01020304050000000000} = filter bin 5 'up
		--assert #{01020203030101010101} = filter bin 5 'average
		--assert #{01010101010000000000} = filter bin 5 'paeth
	--test-- "FILTER 10"
		--assert #{0101010101FC01010101} = filter bin 10 'sub
		--assert #{01020304050102030405} = filter bin 10 'up
		--assert #{0102020303FF02020303} = filter bin 10 'average
		--assert #{0101010101FC01010101} = filter bin 10 'paeth
	--test-- "UNFILTER/AS 2"
		--assert bin = unfilter/as #{0101030105FC02010401} 2 'sub
		--assert bin = unfilter/as #{0102020202FDFD020202} 2 'up
		--assert bin = unfilter/as #{0102030204FD00020302} 2 'average
		--assert bin = unfilter/as #{0101020102FCFD020201} 2 'paeth
	--test-- "UNFILTER/AS 5"
		--assert bin = unfilter/as #{01010101010101010101} 5 'sub
		--assert bin = unfilter/as #{01020304050000000000} 5 'up
		--assert bin = unfilter/as #{01020203030101010101} 5 'average
		--assert bin = unfilter/as #{01010101010000000000} 5 'paeth
	--test-- "UNFILTER/AS 10"
		--assert bin = unfilter/as #{0101010101FC01010101} 10 'sub
		--assert bin = unfilter/as #{01020304050102030405} 10 'up
		--assert bin = unfilter/as #{0102020303FF02020303} 10 'average
		--assert bin = unfilter/as #{0101010101FC01010101} 10 'paeth
	--test-- "UNFILTER 2"
		--assert bin = unfilter #{01 0101 01 0301 01 05FC 01 0201 01 0401} 2
		--assert bin = unfilter #{02 0102 02 0202 02 02FD 02 FD02 02 0202} 2
		--assert bin = unfilter #{03 0102 03 0302 03 04FD 03 0002 03 0302} 2
		--assert bin = unfilter #{04 0101 04 0201 04 02FC 04 FD02 04 0201} 2
	--test-- "UNFILTER 5"
		--assert bin = unfilter #{01 0101010101 01 0101010101} 5
		--assert bin = unfilter #{02 0102030405 02 0000000000} 5
		--assert bin = unfilter #{03 0102020303 03 0101010101} 5
		--assert bin = unfilter #{04 0101010101 04 0000000000} 5
	--test-- "UNFILTER 10"
		--assert bin = unfilter #{01 0101010101FC01010101} 10
		--assert bin = unfilter #{02 01020304050102030405} 10
		--assert bin = unfilter #{03 0102020303FF02020303} 10
		--assert bin = unfilter #{04 0101010101FC01010101} 10

	bin: #{010203FF010203FF 020304FF030405FF}
	--test-- "FILTER/SKIP"
		--assert #{010203FF00000000020304FF01010100} = b1: filter/skip bin 8 'sub 4
		--assert #{010203FF010203FF0101010002020200} = b2: filter/skip bin 8 'up 4
		--assert #{010203FF010102800202038002020200} = b3: filter/skip bin 8 'average 4
		--assert #{010203FF000000000101010001010100} = b4: filter/skip bin 8 'paeth 4
	--test-- "FILTER/AS/SKIP"
		--assert bin = unfilter/as/skip :b1 8 'sub 4
		--assert bin = unfilter/as/skip :b2 8 'up 4
		--assert bin = unfilter/as/skip :b3 8 'average 4 
		--assert bin = unfilter/as/skip :b4 8 'paeth 4

	--test-- "UNFILTER with None rows"
		--assert #{010203 040506} = unfilter #{00 010203  00 040506} 3
		;; None row followed by Up row (04+01 05+02 06+03)
		--assert #{010203 050709} = unfilter #{00 010203  02 040506} 3
	--test-- "UNFILTER/as with None type"
		--assert #{010203 040506} = unfilter/as #{010203 040506} 3 0
	--test-- "UNFILTER with None type"
		--assert #{010203 040506} = filter #{010203 040506} 3 0
	--test-- "FILTER/UNFILTER with 'none"
		--assert #{010203 040506} = filter #{010203 040506} 3 'none
		--assert #{010203 040506} = unfilter/as #{010203 040506} 3 'none
===end-group===
]

~~~end-file~~~