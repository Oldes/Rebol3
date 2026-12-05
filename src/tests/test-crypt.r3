Rebol [
	Title:    "Test crypt port"
	Date:     4-Dec-2026
	Author:   "Oldes"
	File:     %test-crypt.r3
	Version:  1.2.0
	Requires: 3.22.20
]

;- Keys are derived just once (PBKDF2 is slow on purpose): 32 bytes for the
;- ciphers (each uses as many as it needs) and 32 bytes for the HMAC.
my-secret: context [
	keys:    pbkdf2 "my not much secret password" #{2F9A0C1E7B5D43A6} 10000 64 'sha256
	enc-key: copy/part keys 32
	mac-key: copy skip keys 32
	keys:    none
]
;- opens a crypt port for the cipher with a key and IV of accepted lengths
;- (arguments must not be named like the spec fields: `direction: :direction`
;-  inside the spec would read the spec's own default)
open-crypt: function [cipher [word!] dir [word!] vector [binary!]] [
	port: open [scheme: 'crypt algorithm: :cipher direction: :dir]
	modify port 'key copy/part my-secret/enc-key query port 'key-size
	;; a 12 byte IV when the cipher accepts it (GCM, CCM, ChaCha20), else the
	;; nearest accepted length (16 for CBC, 8 for DES, none for ECB).
	;; (CCM's IV length limits the message: 13 bytes allow only 64kB, 12 bytes 16MB)
	n: max query port 'iv-min min 12 query port 'iv-max
	modify port 'init-vector copy/part vector n
	port
]
;- using just simple wrapper functions for [en/de]cryption
encrypt: function [data cipher [word!]] [
	binary/write vector: copy #{} [random-bytes 16]
	bytes: length? data
	check: checksum/with data 'sha256 my-secret/mac-key
	output: make binary! 64 + bytes
	binary/write output [UI32 :bytes :check :vector]
	if bytes > 0 [
		port: open-crypt cipher 'encrypt vector
		write port data
		; here could be more writes, for example for showing a progress...
		update port ; finish the stream... adds padding or the tag
		append output read port ; resolve encrypted data
		close port
	]
	output
]
decrypt: function [data cipher [word!]] [
	binary/read data [
		bytes:        UI32     ; real data size (encrypted may be padded or have a tag)
		expected-sum: BYTES 32 ; HMAC-SHA256 of the data
		vector:       BYTES 16 ; random initial vector used for encryption
		pos:          INDEX
	]
	output: either bytes > 0 [
		port: open-crypt cipher 'decrypt vector
		write port at data :pos ; decrypt the rest of data (skipping the header)
		; here could be more writes, for example for showing a progress...
		set/any 'output try [read update port] ; an AEAD cipher checks the tag here
		close port
		if error? :output [return none]  ; authentication failed
		output
	][	copy #{} ]              ; there were no data
	;; remove the padding
	clear skip output bytes
	real-sum: checksum/with output 'sha256 my-secret/mac-key
	either real-sum = expected-sum [output][none]
]

original: read system/options/boot
fails: 0
print ["Encrypting and decrypting" length? original "bytes"]
foreach cipher system/catalog/ciphers [
	prin pad cipher 19
	t1: dt [encrypted: encrypt original  :cipher]
	t2: dt [decrypted: decrypt encrypted :cipher]
	prin [pad t1 16 pad t2 16]
	print either decrypted [as-green " OK"][++ fails as-red " FAILED!"]
]

;if system/options/script [ask "DONE"]
quit/return fails