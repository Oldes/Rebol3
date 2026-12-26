Rebol [
	Title:   "Rebol3 DH test script"
	Author:  "Oldes, Peter W A Wood"
	File: 	 %dh-test.r3
	Tabs:	 4
	Needs:   quick-test
	type:    private
]

~~~start-file~~~ "DH"

===start-group=== "Diffie-Hellman key exchange"

--test-- "DH keys generation"

	p: #{
851F602DAF916C8518FAEDEA6474704DFC3843456824EBF814ADDEB7D1D0352B
D99A652ACDC1BFB77BF74CF0F7351B0B4E1EE1AEF41C58547B76C82A2C58EAAC
CBED85C457B0B60EC6C4FD1112F79CC3E5A0422D820446F6193747318561BF67
C79E915C3277361FBFA587C6DC06FEDE0B7E57FEC0B68F96B3AD651D54264357
0152F91D8F2E22B889B9BEBF7555580C73C062F4FBE1B0F8635387FD2D023292
263BFA7B09A5B80D765539E436FCFC0B5CDCF9CBD75CFFC578E69E3D500635B2
9A4CF92C310C2580A431C146C224E82FAFA36230241B51A953A26DE02E59D341
382C4472FE30A281E1A81FCC8D42F95D7AAC3995370DA5A596076F913AA523D3}
	g: #{02}

	;- Boban and Alice both have G and P values and generates DH keys...

	--assert handle? k-Alice: dh-init g p
	--assert "#(handle! dhm)" = mold k-Alice
	
	--assert handle? k-Boban: dh-init g p
	--assert "#(handle! dhm)" = mold k-Boban

--test-- "DH public key exportation"	

	;- They create their public keys...

	--assert binary? pub-Alice: dh/public k-Alice
	--assert binary? pub-Boban: dh/public k-Boban

	;- and exchange it somehow...

--test-- "DH secret computation"

	;- Now use these to compute shared secret...

	--assert binary? secret-Alice: dh/secret k-Alice pub-Boban
	--assert binary? secret-Boban: dh/secret k-Boban pub-Alice

	;- These keys should be same on both sides

	--assert secret-Alice = secret-Boban

	;- This secret can be used in symmetric encryption algorithms like AES

--test-- "DH refinements"
	;- exactly one of /public or /secret must be used
	--assert error? try [dh k-Boban]
	--assert error? try [dh/public/secret k-Boban pub-Alice]

--test-- "DH secret with short or invalid peer's key"
	;- peer's key shorter than P is valid (here G itself, so the secret is G^X = own public key)
	--assert (dh/public k-Alice) = dh/secret k-Alice #{02}
	;- empty peer's key is invalid (0 is out of range)
	--assert none? dh/secret k-Alice #{}

--test-- "DH keys release"

	;- Once done with the exchange, the DH key must be released!

	--assert true? release k-Alice
	--assert none? dh/public k-Alice
	
	--assert binary? secret-Boban-2: dh/secret k-Boban pub-Alice
	--assert secret-Boban = secret-Boban-2
	--assert true? release k-Boban
	
	;- once released, the secret and public will be unavailable

	--assert none? dh/secret k-Boban pub-Alice
	--assert none? dh/public k-Boban


===end-group===




===start-group=== "Elliptic-curve Diffie-Hellman key exchange"

foreach ecurve system/catalog/elliptic-curves [
	--test-- rejoin ["ECDH (" ecurve ") keys usage"]

		;- Boban and Alice both init key with same curve
		--assert handle? k-Alice: ecdh/init none ecurve
		--assert handle? k-Boban: ecdh/init none ecurve
		--assert ecurve = ecdh/curve k-Alice
		--assert ecurve = ecdh/curve k-Boban
		;- ... exports and exchange public parts of it
		--assert binary? pub-Alice: ecdh/public k-Alice
		--assert binary? pub-Boban: ecdh/public k-Boban
		;- ... and use them to compute shared secret.
		--assert binary? secret-Alice: ecdh/secret k-Alice pub-Boban
		--assert binary? secret-Boban: ecdh/secret k-Boban pub-Alice
		;- These keys should be same on both sides
		--assert secret-Alice = secret-Boban
		;- Once done with the exchange, the ECDH key must be released!
		--assert true? release k-Alice
		--assert none? ecdh/public k-Alice

		;- re-initialization...
		;- /init always makes a new key, so its result must be used...
		--assert handle? new-Alice: ecdh/init k-Alice ecurve
		;- ...while the released key stays unusable.
		--assert none? ecdh/public k-Alice
		k-Alice: new-Alice
		--assert binary? pub-Alice: ecdh/public k-Alice
		--assert binary? secret-Alice: ecdh/secret k-Alice pub-Boban
		--assert binary? secret-Boban: ecdh/secret k-Boban pub-Alice
		--assert secret-Alice = secret-Boban
		; It is safe not to release (it would be done on GC), but it's better to do it
		--assert true? release k-Alice
		--assert true? release k-Boban

	--test-- rejoin ["ECDSA (" ecurve ") signing"]

		;- Alice generates her key-pair
		k-Alice: ecdh/init none ecurve
		;- exports her public key (before signing!)
		pub-Alice: ecdh/public k-Alice
		;- wants to sign some data:
		data: {Ladies and Gentlemen of the class of '99: If I could offer you only one tip for the future, sunscreen would be it.}
		;- computes its hash:
		hash: checksum data 'sha256
		;- and use ECDSA to sign it using her private key
		signature: ecdsa/sign k-Alice hash
		if find [curve25519 curve448] ecurve [
			; these curves are not for signing
			--assert none? signature
			continue
		]
		--assert binary? signature
		; signature is encoded as ASN1
		--assert block? try [decode 'der signature]
		;- can verify if it really works:
		--assert ecdsa/verify k-Alice hash signature

		;- signing must not regenerate the key pair
		--assert pub-Alice = ecdh/public k-Alice

		;- than Alice may send the data with signature, used curve and public key to Boban
		;- Boban can verify, that the data are really from Alice
		--assert ecdsa/verify/curve pub-Alice hash signature ecurve
		;- but the signature is not valid for any other key
		k-Other: ecdh/init none ecurve
		--assert false = ecdsa/verify k-Other hash signature
		release k-Other
		;- invalid signatures are reported as FALSE
		--assert false = ecdsa/verify k-Alice checksum "other" 'sha256 signature
		--assert false = ecdsa/verify k-Alice hash join signature #{00} ;; trailing data
		--assert false = ecdsa/verify k-Alice hash #{0102}              ;; not ASN1
		--assert false = ecdsa/verify k-Alice hash #{}
		;- /sign and /verify cannot be used together
		--assert error? try [ecdsa/sign/verify k-Alice hash signature]
		;- raw public key cannot be used for signing
		--assert error? try [ecdsa/sign/curve pub-Alice hash ecurve]

		;@@ https://github.com/Oldes/Rebol-issues/issues/2642
		--assert all [
			binary? sig: ecdsa k-Alice hash ;; /sign is the default action
			signature = sig                 ;; deterministic (RFC 6979): same key and hash, same signature
			ecdsa/verify k-Alice hash sig
		]
		;- a different hash must give a different signature
		--assert signature != ecdsa/sign k-Alice checksum "other" 'sha256

]

--test-- "ECDH init with invalid curve"
	--assert error? try [ecdh/init none 'foo]
	--assert error? try [ecdh/init none 'sha256]

===end-group===


===start-group=== "ECDSA digest length"

--test-- "ECDSA with a digest longer than the curve size"
	k-Alice: ecdh/init none 'secp256r1
	pub-Alice: ecdh/public k-Alice
	foreach method [sha384 sha512] [
		hash: checksum "message" method
		--assert binary? signature: ecdsa/sign k-Alice hash
		--assert ecdsa/verify k-Alice hash signature
		--assert ecdsa/verify/curve pub-Alice hash signature 'secp256r1
		;- only the leftmost 32 bytes are used with this curve
		--assert ecdsa/verify k-Alice copy/part hash 32 signature
		--assert false = ecdsa/verify k-Alice checksum "other" method signature
	]

--test-- "ECDSA with an invalid digest length"
	hash: checksum "message" 'sha256
	signature: ecdsa/sign k-Alice hash
	long: append/dup copy #{} 0 65
	--assert error? try [ecdsa/sign k-Alice long]
	--assert error? try [ecdsa/sign k-Alice #{}]
	--assert error? try [ecdsa/verify k-Alice long signature]
	--assert error? try [ecdsa/verify k-Alice #{} signature]
	--assert error? try [ecdsa/verify/curve pub-Alice long signature 'secp256r1]
	--assert true? release k-Alice

===end-group===


~~~end-file~~~