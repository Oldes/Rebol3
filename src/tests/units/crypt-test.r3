Rebol [
	Title:   "Rebol lexer test script"
	Author:  "Oldes"
	File: 	 %lexer-test.r3
	Tabs:	 4
	Needs:   quick-test
	type:    private
]

~~~start-file~~~ "Crypt mezzanine"

===start-group=== "Load-PKIX"

Load-PKIX: :codecs/pkix/decode

--test-- "Textual Encoding of Certificates"
	;@@ https://tools.ietf.org/html/rfc7468#section-5
	;this one also with possible explanatory text
	;@@ https://tools.ietf.org/html/rfc7468#section-5.2
	pkix:
{Subject: CN=Atlantis
Issuer: CN=Atlantis
Validity: from 7/9/2012 3:10:38 AM UTC to 7/9/2013 3:10:37 AM UTC
-----BEGIN CERTIFICATE-----
MIIBmTCCAUegAwIBAgIBKjAJBgUrDgMCHQUAMBMxETAPBgNVBAMTCEF0bGFudGlz
MB4XDTEyMDcwOTAzMTAzOFoXDTEzMDcwOTAzMTAzN1owEzERMA8GA1UEAxMIQXRs
YW50aXMwXDANBgkqhkiG9w0BAQEFAANLADBIAkEAu+BXo+miabDIHHx+yquqzqNh
Ryn/XtkJIIHVcYtHvIX+S1x5ErgMoHehycpoxbErZmVR4GCq1S2diNmRFZCRtQID
AQABo4GJMIGGMAwGA1UdEwEB/wQCMAAwIAYDVR0EAQH/BBYwFDAOMAwGCisGAQQB
gjcCARUDAgeAMB0GA1UdJQQWMBQGCCsGAQUFBwMCBggrBgEFBQcDAzA1BgNVHQEE
LjAsgBA0jOnSSuIHYmnVryHAdywMoRUwEzERMA8GA1UEAxMIQXRsYW50aXOCASow
CQYFKw4DAh0FAANBAKi6HRBaNEL5R0n56nvfclQNaXiDT174uf+lojzA4lhVInc0
ILwpnZ1izL4MlI9eCSHhVQBHEp2uQdXJB+d5Byg=
-----END CERTIFICATE-----}
	--assert block? Load-PKIX pkix
	--assert binary? Load-PKIX/binary pkix

--test-- "Textual Encoding of Certificate Revocation Lists"
	;@@ https://tools.ietf.org/html/rfc7468#section-6
	pkix:
{-----BEGIN X509 CRL-----
MIIB9DCCAV8CAQEwCwYJKoZIhvcNAQEFMIIBCDEXMBUGA1UEChMOVmVyaVNpZ24s
IEluYy4xHzAdBgNVBAsTFlZlcmlTaWduIFRydXN0IE5ldHdvcmsxRjBEBgNVBAsT
PXd3dy52ZXJpc2lnbi5jb20vcmVwb3NpdG9yeS9SUEEgSW5jb3JwLiBieSBSZWYu
LExJQUIuTFREKGMpOTgxHjAcBgNVBAsTFVBlcnNvbmEgTm90IFZhbGlkYXRlZDEm
MCQGA1UECxMdRGlnaXRhbCBJRCBDbGFzcyAxIC0gTmV0c2NhcGUxGDAWBgNVBAMU
D1NpbW9uIEpvc2Vmc3NvbjEiMCAGCSqGSIb3DQEJARYTc2ltb25Aam9zZWZzc29u
Lm9yZxcNMDYxMjI3MDgwMjM0WhcNMDcwMjA3MDgwMjM1WjAjMCECEC4QNwPfRoWd
elUNpllhhTgXDTA2MTIyNzA4MDIzNFowCwYJKoZIhvcNAQEFA4GBAD0zX+J2hkcc
Nbrq1Dn5IKL8nXLgPGcHv1I/le1MNo9t1ohGQxB5HnFUkRPAY82fR6Epor4aHgVy
b+5y+neKN9Kn2mPF4iiun+a4o26CjJ0pArojCL1p8T0yyi9Xxvyc/ezaZ98HiIyP
c3DGMNR+oUmSjKZ0jIhAYmeLxaPHfQwR
-----END X509 CRL-----}
	--assert block? Load-PKIX pkix
	--assert binary? Load-PKIX/binary pkix

--test-- "Textual Encoding of PKCS #10 Certification Request Syntax"
	;@@ https://tools.ietf.org/html/rfc7468#section-7
	pkix:
{-----BEGIN CERTIFICATE REQUEST-----
MIIBWDCCAQcCAQAwTjELMAkGA1UEBhMCU0UxJzAlBgNVBAoTHlNpbW9uIEpvc2Vm
c3NvbiBEYXRha29uc3VsdCBBQjEWMBQGA1UEAxMNam9zZWZzc29uLm9yZzBOMBAG
ByqGSM49AgEGBSuBBAAhAzoABLLPSkuXY0l66MbxVJ3Mot5FCFuqQfn6dTs+9/CM
EOlSwVej77tj56kj9R/j9Q+LfysX8FO9I5p3oGIwYAYJKoZIhvcNAQkOMVMwUTAY
BgNVHREEETAPgg1qb3NlZnNzb24ub3JnMAwGA1UdEwEB/wQCMAAwDwYDVR0PAQH/
BAUDAwegADAWBgNVHSUBAf8EDDAKBggrBgEFBQcDATAKBggqhkjOPQQDAgM/ADA8
AhxBvfhxPFfbBbsE1NoFmCUczOFApEuQVUw3ZP69AhwWXk3dgSUsKnuwL5g/ftAY
dEQc8B8jAcnuOrfU
-----END CERTIFICATE REQUEST-----}
	--assert block? Load-PKIX pkix
	--assert binary? Load-PKIX/binary pkix

--test-- "Textual Encoding of PKCS #7 Cryptographic Message Syntax"
	;@@ https://tools.ietf.org/html/rfc7468#section-8
	pkix:
{-----BEGIN PKCS7-----
MIHjBgsqhkiG9w0BCRABF6CB0zCB0AIBADFho18CAQCgGwYJKoZIhvcNAQUMMA4E
CLfrI6dr0gUWAgITiDAjBgsqhkiG9w0BCRADCTAUBggqhkiG9w0DBwQIZpECRWtz
u5kEGDCjerXY8odQ7EEEromZJvAurk/j81IrozBSBgkqhkiG9w0BBwEwMwYLKoZI
hvcNAQkQAw8wJDAUBggqhkiG9w0DBwQI0tCBcU09nxEwDAYIKwYBBQUIAQIFAIAQ
OsYGYUFdAH0RNc1p4VbKEAQUM2Xo8PMHBoYdqEcsbTodlCFAZH4=
-----END PKCS7-----}
	--assert block? Load-PKIX pkix
	--assert binary? Load-PKIX/binary pkix

--test-- "Textual Encoding of Cryptographic Message Syntax"
	;@@ https://tools.ietf.org/html/rfc7468#section-9
	pkix:
{-----BEGIN CMS-----
MIGDBgsqhkiG9w0BCRABCaB0MHICAQAwDQYLKoZIhvcNAQkQAwgwXgYJKoZIhvcN
AQcBoFEET3icc87PK0nNK9ENqSxItVIoSa0o0S/ISczMs1ZIzkgsKk4tsQ0N1nUM
dvb05OXi5XLPLEtViMwvLVLwSE0sKlFIVHAqSk3MBkkBAJv0Fx0=
-----END CMS-----}
	--assert block? Load-PKIX pkix
	--assert binary? Load-PKIX/binary pkix

--test-- "One Asymmetric Key and the Textual Encoding of PKCS #8 Private Key Info"
	;@@ https://tools.ietf.org/html/rfc7468#section-10
	pkix:
{-----BEGIN PRIVATE KEY-----
MIGEAgEAMBAGByqGSM49AgEGBSuBBAAKBG0wawIBAQQgVcB/UNPxalR9zDYAjQIf
jojUDiQuGnSJrFEEzZPT/92hRANCAASc7UJtgnF/abqWM60T3XNJEzBv5ez9TdwK
H0M6xpM2q+53wmsN/eYLdgtjgBd3DBmHtPilCkiFICXyaA8z9LkJ
-----END PRIVATE KEY-----}
	--assert block? Load-PKIX pkix
	--assert binary? Load-PKIX/binary pkix


--test-- "Textual Encoding of PKCS #8 Encrypted Private Key Info"
	;@@ https://tools.ietf.org/html/rfc7468#section-11
	pkix:
{-----BEGIN ENCRYPTED PRIVATE KEY-----
MIHNMEAGCSqGSIb3DQEFDTAzMBsGCSqGSIb3DQEFDDAOBAghhICA6T/51QICCAAw
FAYIKoZIhvcNAwcECBCxDgvI59i9BIGIY3CAqlMNBgaSI5QiiWVNJ3IpfLnEiEsW
Z0JIoHyRmKK/+cr9QPLnzxImm0TR9s4JrG3CilzTWvb0jIvbG3hu0zyFPraoMkap
8eRzWsIvC5SVel+CSjoS2mVS87cyjlD+txrmrXOVYDE+eTgMLbrLmsWh3QkCTRtF
QC7k0NNzUHTV9yGDwfqMbw==
-----END ENCRYPTED PRIVATE KEY-----}
	--assert block? Load-PKIX pkix
	--assert binary? Load-PKIX/binary pkix


--test-- "Textual Encoding of Attribute Certificates"
	;@@ https://tools.ietf.org/html/rfc7468#section-12
	pkix:
{-----BEGIN ATTRIBUTE CERTIFICATE-----
MIICKzCCAZQCAQEwgZeggZQwgYmkgYYwgYMxCzAJBgNVBAYTAlVTMREwDwYDVQQI
DAhOZXcgWW9yazEUMBIGA1UEBwwLU3RvbnkgQnJvb2sxDzANBgNVBAoMBkNTRTU5
MjE6MDgGA1UEAwwxU2NvdHQgU3RhbGxlci9lbWFpbEFkZHJlc3M9c3N0YWxsZXJA
aWMuc3VueXNiLmVkdQIGARWrgUUSoIGMMIGJpIGGMIGDMQswCQYDVQQGEwJVUzER
MA8GA1UECAwITmV3IFlvcmsxFDASBgNVBAcMC1N0b255IEJyb29rMQ8wDQYDVQQK
DAZDU0U1OTIxOjA4BgNVBAMMMVNjb3R0IFN0YWxsZXIvZW1haWxBZGRyZXNzPXNz
dGFsbGVyQGljLnN1bnlzYi5lZHUwDQYJKoZIhvcNAQEFBQACBgEVq4FFSjAiGA8z
OTA3MDIwMTA1MDAwMFoYDzM5MTEwMTMxMDUwMDAwWjArMCkGA1UYSDEiMCCGHmh0
dHA6Ly9pZGVyYXNobi5vcmcvaW5kZXguaHRtbDANBgkqhkiG9w0BAQUFAAOBgQAV
M9axFPXXozEFcer06bj9MCBBCQLtAM7ZXcZjcxyva7xCBDmtZXPYUluHf5OcWPJz
5XPus/xS9wBgtlM3fldIKNyNO8RsMp6Ocx+PGlICc7zpZiGmCYLl64lAEGPO/bsw
Smluak1aZIttePeTAHeJJs8izNJ5aR3Wcd3A5gLztQ==
-----END ATTRIBUTE CERTIFICATE-----}
	--assert block? Load-PKIX pkix
	--assert binary? Load-PKIX/binary pkix


;-- SSH public keys (not real PKIX, but can be handled)
;@@ https://tools.ietf.org/html/rfc4716#section-3.6

--test-- "SSH-public-key-1"	
	pkix:
{---- BEGIN SSH2 PUBLIC KEY ----
Comment: "1024-bit RSA, converted from OpenSSH by me@example.com"
x-command: /home/me/bin/lock-in-guest.sh
AAAAB3NzaC1yc2EAAAABIwAAAIEA1on8gxCGJJWSRT4uOrR13mUaUk0hRf4RzxSZ1zRb
YYFw8pfGesIFoEuVth4HKyF8k1y4mRUnYHP1XNMNMJl1JcEArC2asV8sHf6zSPVffozZ
5TT4SfsUu/iKy9lUcCfXzwre4WWZSXXcPff+EHtWshahu3WzBdnGxm5Xoi89zcE=
---- END SSH2 PUBLIC KEY ----}

	--assert block? Load-PKIX pkix
	--assert binary? Load-PKIX/binary pkix
	--assert "#(handle! rsa)" = mold key: decode 'ssh-key pkix
	release key ; don't wait on GC, release it now

--test-- "SSH-public-key-2"	
	pkix:
{---- BEGIN SSH2 PUBLIC KEY ----
Comment: This is my public key for use on \
servers which I don't like.
AAAAB3NzaC1kc3MAAACBAPY8ZOHY2yFSJA6XYC9HRwNHxaehvx5wOJ0rzZdzoSOXxbET
W6ToHv8D1UJ/z+zHo9Fiko5XybZnDIaBDHtblQ+Yp7StxyltHnXF1YLfKD1G4T6JYrdH
YI14Om1eg9e4NnCRleaqoZPF3UGfZia6bXrGTQf3gJq2e7Yisk/gF+1VAAAAFQDb8D5c
vwHWTZDPfX0D2s9Rd7NBvQAAAIEAlN92+Bb7D4KLYk3IwRbXblwXdkPggA4pfdtW9vGf
J0/RHd+NjB4eo1D+0dix6tXwYGN7PKS5R/FXPNwxHPapcj9uL1Jn2AWQ2dsknf+i/FAA
vioUPkmdMc0zuWoSOEsSNhVDtX3WdvVcGcBq9cetzrtOKWOocJmJ80qadxTRHtUAAACB
AN7CY+KKv1gHpRzFwdQm7HK9bb1LAo2KwaoXnadFgeptNBQeSXG1vO+JsvphVMBJc9HS
n24VYtYtsMu74qXviYjziVucWKjjKEb11juqnF0GDlB3VVmxHLmxnAz643WK42Z7dLM5
sY29ouezv4Xz2PuMch5VGPP+CDqzCM4loWgV
---- END SSH2 PUBLIC KEY ----}

	--assert block? Load-PKIX pkix
	--assert binary? Load-PKIX/binary pkix
	--assert none? try [decode 'ssh-key pkix] ;- because it contains unsupported ssh-dss

--test-- "SSH-public-key-3"	
	pkix:
{---- BEGIN SSH2 PUBLIC KEY ----
Comment: DSA Public Key for use with MyIsp
AAAAB3NzaC1kc3MAAACBAPY8ZOHY2yFSJA6XYC9HRwNHxaehvx5wOJ0rzZdzoSOXxbET
W6ToHv8D1UJ/z+zHo9Fiko5XybZnDIaBDHtblQ+Yp7StxyltHnXF1YLfKD1G4T6JYrdH
YI14Om1eg9e4NnCRleaqoZPF3UGfZia6bXrGTQf3gJq2e7Yisk/gF+1VAAAAFQDb8D5c
vwHWTZDPfX0D2s9Rd7NBvQAAAIEAlN92+Bb7D4KLYk3IwRbXblwXdkPggA4pfdtW9vGf
J0/RHd+NjB4eo1D+0dix6tXwYGN7PKS5R/FXPNwxHPapcj9uL1Jn2AWQ2dsknf+i/FAA
vioUPkmdMc0zuWoSOEsSNhVDtX3WdvVcGcBq9cetzrtOKWOocJmJ80qadxTRHtUAAACB
AN7CY+KKv1gHpRzFwdQm7HK9bb1LAo2KwaoXnadFgeptNBQeSXG1vO+JsvphVMBJc9HS
n24VYtYtsMu74qXviYjziVucWKjjKEb11juqnF0GDlB3VVmxHLmxnAz643WK42Z7dLM5
sY29ouezv4Xz2PuMch5VGPP+CDqzCM4loWgV
---- END SSH2 PUBLIC KEY ----}
	--assert block? Load-PKIX pkix
	--assert binary? Load-PKIX/binary pkix

;-- Using codecs

--test-- "Load PKIX data from file using PKIX codec"

	--assert block? pkix: load %files/dhparam2048.pem
	--assert "DH PARAMETERS" = pkix/label
	--assert binary? pkix/binary


===end-group===

===start-group=== "UTC-time codec"

--test-- "Basic UTC-time decoding"
	;@@ http://luca.ntop.org/Teaching/Appunti/asn1.html#5.17
	
	--assert "9-Jul-2012/3:10:38" = mold decode 'utc-time "120709031038Z"
	--assert "9-Jul-2012/3:10:38" = mold decode 'utc-time #{3132303730393033313033385A}
	--assert "9-Jul-2012/3:10" = mold decode 'utc-time "1207090310Z"
	--assert "9-Jul-2012/3:10+2:00" = mold decode 'utc-time "1207090310+0200"

--test-- "utc-time codec with /generalized"
	--assert 2050-01-01/0:00 = system/codecs/utc-time/decode/generalized copy "20500101000000Z"
	--assert 1999-12-31/23:59:59 = system/codecs/utc-time/decode/generalized copy #{31393939313233313233353935395A}
	--assert 2026-10-27/15:41:54.5 = system/codecs/utc-time/decode/generalized copy "20261027154154.5Z"

--test-- "utc-time codec century (RFC 5280)"
	--assert 1998-06-01/12:00 = system/codecs/utc-time/decode copy "980601120000Z"
	--assert 1950-01-01/0:00  = system/codecs/utc-time/decode copy "500101000000Z"
	--assert 2049-12-31/23:59:59 = system/codecs/utc-time/decode copy "491231235959Z"
	--assert 2026-10-27/16:52:47 = system/codecs/utc-time/decode copy #{3236313032373136353234375A}

===end-group===


===start-group=== "SSH-key codec"
--test-- "Init RSA key from file"
	--assert handle? try [key: decode 'ssh-key read %files/rebol-public.ppk]
	release key ; don't wait on GC, release it now

--test-- "Init public DH params from file"
	--assert all [
		handle? key: load %files/dhparam2048.key
		'dhm = query key 'type
		release key ; release it now (don't wait on GC)
	]
===end-group===

===start-group=== "PPK codec"
--test-- "Init RSA key from PPK file"
	--assert all [
		handle? try [key: load %files/rebol-private-no-pass.ppk]
		release key ; don't wait on GC, release it now
	]

--test-- "Init RSA key from encrypted PPK file"
	--assert all [
		handle? try [key: codecs/ppk/decode/password %files/rebol-private.ppk "Rebol"]
		release key ; don't wait on GC, release it now
	]

--test-- "Init public RSA key from SSH2 PPK file"
	--assert all [
		handle? try [key: load %files/rebol-public.ppk]
		release key ; don't wait on GC, release it now
	]
===end-group===


===start-group=== "random/secure"
;@@ https://github.com/Oldes/Rebol3/issues/2935
	--test-- "random/secure is not affected by random/seed (integer)"
		random/seed 1 a: random/secure 1000000000
		random/seed 1 b: random/secure 1000000000
		--assert a <> b
	--test-- "random/secure is not affected by random/seed (decimal)"
		random/seed 1 a: random/secure 1.0
		random/seed 1 b: random/secure 1.0
		--assert a <> b
	--test-- "random/secure is not affected by random/seed (string)"
		random/seed 1 a: random/secure "abcdefghijklmnopqrstuvwxyz"
		random/seed 1 b: random/secure "abcdefghijklmnopqrstuvwxyz"
		--assert a <> b
	--test-- "random/secure does not advance the seeded PRNG"
		random/seed 1 a: random 1000000000
		random/seed 1 random/secure 100 b: random 1000000000
		--assert a = b
	--test-- "random/seed is still reproducible"
		random/seed 1 a: random 255
		random/seed 1 b: random 255
		--assert a = b
===end-group===

===start-group=== "random-bytes"
	--test-- "random-bytes length"
		--assert binary? b: random-bytes 32
		--assert 32 = length? b
		--assert 1 = length? random-bytes 1
		--assert 100000 = length? random-bytes 100000
	--test-- "random-bytes zero or negative length"
		--assert empty? random-bytes 0
		--assert all [error? e: try [random-bytes -1] e/id = 'out-of-range]
	--test-- "random-bytes are different every time"
		--assert (random-bytes 32) <> (random-bytes 32)
	--test-- "random-bytes is not affected by random/seed"
		random/seed 1 a: random-bytes 16
		random/seed 1 b: random-bytes 16
		--assert a <> b
	--test-- "random-bytes does not advance the seeded PRNG"
		random/seed 1 a: random 1000000000
		random/seed 1 random-bytes 100 b: random 1000000000
		--assert a = b
	--test-- "random-bytes uses all byte values"
		;; each of 256 values appears in 64KiB (a false failure has probability ~1e-109)
		seen: make bitset! 256
		foreach byte random-bytes 65536 [seen/:byte: true]
		--assert seen = make bitset! [0 - 255]
===end-group===


===start-group=== "Password-Based Key Derivation Function 2"
--test-- "pbkdf2 native: RFC 6070 / sha256 vectors"
	--assert #{0c60c80f961f0e71f3a9b524af6012062fe037a6} = pbkdf2 "password" "salt" 1 20 'sha1
	--assert #{4b007901b765489abead49d926f721d065a429c1} = pbkdf2 "password" "salt" 4096 20 'sha1
	--assert #{3d2eec4fe41c849b80c8d83662c0e44a8b291a964cf2f07038} = pbkdf2 "passwordPASSWORDpassword" "saltSALTsaltSALTsaltSALTsaltSALTsalt" 4096 25 'sha1
	--assert #{c5e478d59288c841aa530db6845c4c8d962893a001ce4e11a4963873aa98134a} = pbkdf2 "password" "salt" 4096 32 'sha256
	--assert #{ae4d0c95af6b46d32d0adff928f06dd02a303f8ef3c251dfd6e2d85a95474c43830651afcb5c862f} = pbkdf2 "password" "salt" 2 40 'sha256

--test-- "pbkdf2 RFC6070 sha1"
	--assert #{4b007901 b765489a bead49d9 26f721d0 65a429c1}
		== pbkdf2 "password" "salt" 4096 20 'sha1
	--assert #{3d2eec4f e41c849b 80c8d836 62c0e44a 8b291a96 4cf2f070 38}
		== pbkdf2 "passwordPASSWORDpassword" "saltSALTsaltSALTsaltSALTsaltSALTsalt" 4096 25 'sha1
--test-- "pbkdf2 truncated digests"
	--assert #{d3bcf320 fd918908 eafcaa46 0faf40e2 01f6508d 4e6f3d9c 1c0abd30 dae0}
		== pbkdf2 "password" "salt" 1000 30 'sha224
	--assert #{39d8a4fc 9cb39479 fb78c58b f9f16f7f 9f31f208 d4506933 b0b7480c 2d4767df 65ee38cd af3096ad c7c6d395 9a86072a 9346}
		== pbkdf2 append/dup copy "" #"x" 200 "salt" 1000 50 'sha384
--test-- "pbkdf2 multi-block output"
	--assert #{632c2812 e46d4604 102ba761 8e9d6d7d 2f8128f6 266b4a03 264d2a04 60b7dcb3 88b3b113 1f741bcb eb02541c 8c2e97bd 8bed62ab 6425542e 45512b73 12f440eb c6}
		== pbkdf2 "password" "salt" 1000 65 'sha256
	--assert #{def3e2b5 89c4e398 c92a4a88 01376122 92e18e24 ca7b2b90 ee63593c e9ce27af fee3fcf2 ff69e52e 5b757614 1cb79b50 dfb087cc d6e10a91 f9dc6c8c 45e9ba88 9f7bba08 e8159b23 30aeda67 6f5d1587 cf0981e2 6ac740ed 4134128b 41c37fe5 53d9845d 085dfb5a 3e130bfd 713ade43 f2ec6333 fa34e779 5bccd8aa 559ecda3 7d}
		== pbkdf2 append/dup copy "" #"x" 200 "salt" 1000 129 'sha512
--test-- "pbkdf2 long and empty password"
	--assert #{7a376e3c 42d7a023 046642e9 868ba805 fe08a73c 53e2c489 a4a06279 d921a43e}
		== pbkdf2 append/dup copy "" #"x" 65 "salt" 1000 32 'sha256
	--assert #{f7ce0b65 3d2d72a4 108cf5ab e912ffdd 777616db bb27a70e 8204f3ae 2d0f6fad}
		== pbkdf2 "" "" 1 32 'sha256

--test-- "pbkdf2 native: bad arguments"
	--assert error? try [pbkdf2 "p" "s" 0 32 'sha256]
	--assert error? try [pbkdf2 "p" "s" 1  0 'sha256]
	--assert error? try [pbkdf2 "p" "s" 1 32 'md5]
	--assert error? try [pbkdf2 "p" "s" 1 32 'nonsense]
===end-group===


===start-group=== "GENERATE"
	--test-- "generate RSA"
	either error? key: try [generate/size 'rsa 1024] [
		--assert key/id = 'feature-na ; a build without RSA or prime generation
	][
		--assert [n: e: d: p: q:] = extract key 2
		set [n e d p q] extract/index key 2 2
		--assert 128 = length? n
		--assert #{010001} = e
		--assert all [64 = length? p  64 = length? q]
		;; the parts make a handle, with no new function needed
		priv: rsa-init/private n e d p q
		pub:  rsa-init n e
		--assert handle? priv
		--assert handle? pub
		sig: rsa/sign priv "hello"
		--assert rsa/verify pub "hello" sig
		--assert not rsa/verify pub "hello!" sig
		--assert #{0102} = rsa/decrypt priv rsa/encrypt pub #{0102}
		;; another key every time
		--assert n <> second generate/size 'rsa 1024
		--assert 256 = length? second generate 'rsa ; 2048 bits by default
	]
	--test-- "generate RSA - invalid size"
		--assert error? try [generate/size 'rsa 512]
		--assert error? try [generate/size 'rsa 1025]
		--assert error? try [generate/size 'rsa 8192]

	--test-- "generate EC keys of all curves"
	foreach curve system/catalog/elliptic-curves [
		key: generate curve
		--assert [private: public:] = extract key 2
		;; a handle made from the private key has the generated public key
		--assert all [
			handle? h: ecdh/init key/2 curve
			key/4 = ecdh/public h
			curve = ecdh/curve h
		]
	]
	--test-- "ECDH and ECDSA with generated keys"
	if find system/catalog/elliptic-curves 'secp256r1 [
		a: generate 'secp256r1
		b: generate 'secp256r1
		ha: ecdh/init a/2 'secp256r1
		hb: ecdh/init b/2 'secp256r1
		--assert (ecdh/secret ha b/4) = (ecdh/secret hb a/4)
		hash: checksum "message" 'sha256
		sig: ecdsa/sign ha hash
		--assert ecdsa/verify/curve a/4 hash sig 'secp256r1  ; the public key alone
		--assert not ecdsa/verify/curve b/4 hash sig 'secp256r1
	]
	if find system/catalog/elliptic-curves 'curve25519 [
		a: generate 'curve25519
		b: generate 'curve25519
		--assert (ecdh/secret ecdh/init a/2 'curve25519 b/4)
		       = (ecdh/secret ecdh/init b/2 'curve25519 a/4)
	]
	--test-- "generate - invalid use"
		--assert error? try [generate 'foo]
		--assert error? try [generate/size 'secp256r1 256] ; the curve sets the size
		--assert error? try [ecdh #{0102}]                 ; a private key only with /init
		--assert error? try [ecdh/init #{} 'secp256r1]
===end-group===

===start-group=== "ECDSA deterministic signatures (RFC 6979)"
	if find system/catalog/elliptic-curves 'secp256r1 [
		;@@ https://www.rfc-editor.org/rfc/rfc6979#appendix-A.2.5
		priv: #{C9AFA9D845BA75166B5C215767B1D6934E50C3DB36E89B127B8A622B120F6721}
		pub:  #{0460FED4BA255A9D31C961EB74C6356D68C049B8923B61FA6CE669622E60F29FB67903FE1008B8BC99A41AE9E95628BC64F2F1B20C2D7E9F5177A3C294D4462299}
		h: ecdh/init priv 'secp256r1
		--test-- "ECDSA public key of the RFC 6979 test key"
			--assert pub = ecdh/public h
		--test-- "ECDSA signature is the same every time"
			hash: checksum "message" 'sha256
			--assert (ecdsa/sign h hash) = (ecdsa/sign h hash)
		--test-- "ECDSA RFC 6979 P-256/SHA-256 vectors"
			--assert #{3046022100EFD48B2AACB6A8FD1140DD9CD45E81D69D2C877B56AAF991C34D0EA84EAF3716022100F7CB1C942D657C41D436C7A1B6E29F65F3E900DBB9AFF4064DC4AB2F843ACDA8}
				== ecdsa/sign h checksum "sample" 'sha256
			--assert #{3045022100F1ABB023518351CD71D881567B1EA663ED3EFCF6C5132B354F28D3B0B7D383670220019F4113742A2B14BD25926B49C649155F267E60D3814B4C0CC84250E46F0083}
				== ecdsa/sign h checksum "test" 'sha256
			--assert ecdsa/verify/curve pub checksum "sample" 'sha256 ecdsa/sign h checksum "sample" 'sha256 'secp256r1
		release h
	]
===end-group===

===start-group=== "ECDSA hash length"
	if find system/catalog/elliptic-curves 'secp256r1 [
		key: generate 'secp256r1
		h: ecdh/init key/2 'secp256r1
		--test-- "ECDSA accepts digests up to the curve size"
			sig: ecdsa/sign h hash: checksum "message" 'sha256
			--assert binary? sig
			--assert ecdsa/verify/curve key/4 hash sig 'secp256r1
			--assert ecdsa/verify h hash sig
			sig: ecdsa/sign h hash: checksum "message" 'sha224 ; shorter is fine
			--assert ecdsa/verify/curve key/4 hash sig 'secp256r1
		--test-- "ECDSA accepts digests longer than the curve size"
			;; only the leftmost 32 bytes are used
			--assert binary? ecdsa/sign h hash: checksum "message" 'sha384
			--assert ecdsa/verify h hash ecdsa/sign h hash
			--assert binary? ecdsa/sign h hash: checksum "message" 'sha512
			--assert ecdsa/verify h hash ecdsa/sign h hash
		--test-- "ECDSA rejects input longer than 64 bytes"
			;; previously only the first 32 bytes were signed
			msg: to binary! "this message is much longer than 32 bytes, so it must be hashed first"
			--assert all [error? e: try [ecdsa/sign h msg] e/id = 'invalid-arg]
			--assert all [error? e: try [ecdsa/verify h msg sig] e/id = 'invalid-arg]
			--assert all [error? e: try [ecdsa/verify/curve key/4 msg sig 'secp256r1] e/id = 'invalid-arg]
		--test-- "ECDSA rejects an empty hash"
			--assert all [error? e: try [ecdsa/sign h #{}] e/id = 'invalid-arg]
			--assert all [error? e: try [ecdsa/verify/curve key/4 #{} sig 'secp256r1] e/id = 'invalid-arg]
		release h
	]
	if find system/catalog/elliptic-curves 'secp384r1 [
		--test-- "ECDSA secp384r1 digest sizes"
			key: generate 'secp384r1
			h: ecdh/init key/2 'secp384r1
			sig: ecdsa/sign h hash: checksum "message" 'sha384
			--assert ecdsa/verify/curve key/4 hash sig 'secp384r1
			sig: ecdsa/sign h hash: checksum "message" 'sha512 ;; longer than the curve size
			--assert ecdsa/verify/curve key/4 hash sig 'secp384r1
			release h
	]
	if find system/catalog/elliptic-curves 'secp521r1 [
		--test-- "ECDSA secp521r1 accepts SHA-512"
			key: generate 'secp521r1
			h: ecdh/init key/2 'secp521r1
			sig: ecdsa/sign h hash: checksum "message" 'sha512
			--assert ecdsa/verify/curve key/4 hash sig 'secp521r1
			release h
	]
===end-group===

===start-group=== "verify-signature"
	--test-- "system/catalog/public-keys"
		--assert block? keys: system/catalog/public-keys
		--assert protected? keys
		--assert all [error? e: try [append keys #{00}] e/id = 'protected]
		--assert all [error? e: try [system/catalog/public-keys: []] e/id = 'locked-word]
		;; each key has its valid identifier
		--assert parse keys [any [set id binary! set key binary! if (id = checksum key 'sha256)]]
	either not find system/catalog/elliptic-curves 'secp256r1 [
		--test-- "verify-signature without ECDSA"
			--assert error? try [sys/verify-signature #{00} []]
	][
		sign: func [data key /local h sig][
			h: ecdh/init key/private 'secp256r1
			sig: ecdsa/sign h checksum data 'sha256
			release h
			reduce [checksum key/public 'sha256 sig]
		]
		data:  to binary! "some data"
		k1:    generate 'secp256r1
		k2:    generate 'secp256r1
		keys1: reduce [checksum k1/public 'sha256 k1/public]
		keys2: reduce [checksum k2/public 'sha256 k2/public]
		sig1:  sign data k1
		sig2:  sign data k2
		--test-- "verify-signature with a trusted key"
			--assert true = sys/verify-signature/keys data sig1 keys1
			--assert true = sys/verify-signature/keys data sig2 join keys1 keys2
			--assert true = sys/verify-signature/keys data join sig2 sig1 keys1 ; one trusted is enough
		--test-- "verify-signature with modified data"
			--assert false = sys/verify-signature/keys join data #{00} sig1 keys1
			--assert false = sys/verify-signature/keys #{} sig1 keys1
		--test-- "verify-signature with an unknown key"
			--assert false = sys/verify-signature/keys data sig2 keys1
			--assert false = sys/verify-signature/keys data sig1 []
			--assert false = sys/verify-signature data sig1 ; none of the real keys
		--test-- "verify-signature with a signature of another key"
			--assert false = sys/verify-signature/keys data reduce [sig1/1 sig2/2] keys1
		--test-- "verify-signature with invalid signatures"
			--assert false = sys/verify-signature/keys data [] keys1
			--assert false = sys/verify-signature/keys data reduce [sig1/1] keys1
			--assert false = sys/verify-signature/keys data reduce [sig1/1 #{}] keys1
			--assert false = sys/verify-signature/keys data reduce [sig1/1 "x" 1 2] keys1
	]
===end-group===

~~~end-file~~~