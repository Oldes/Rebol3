REBOL [
	System: "REBOL [R3] Language Interpreter and Run-time Environment"
	Title: "Extension datatypes"
	Rights: {
		Copyright 2012 REBOL Technologies
		REBOL is a trademark of REBOL Technologies
	}
	License: {
		Licensed under the Apache License, Version 2.0
		See: http://www.apache.org/licenses/LICENSE-2.0
	}
	Purpose: {
		Used to build C enums and definitions for extensions.
	}
]

end			0	0
unset		*	null
none		*	null
handle		*	handle

logic 		4	32
integer		*	64
decimal		*	64
percent		*	64
money		8	money

char		10	32
pair		*	64
tuple		*	tuple
time		*	64
date		*	date

word 		16	sym
set-word	*	sym
get-word	*	sym
lit-word	*	sym
refinement	*	sym
issue		*	sym

datatype	22	datatype
typeset		*	typeset

string		24	ser
file		*	ser
email		*	ser
ref			*	ser
url			*	ser
tag			*	ser

block		32	ser
paren		*	ser
path		*	ser
set-path	*	ser
get-path	*	ser
lit-path	*	ser

hash		38	ser
map			*	ser

binary		40	ser
bitset		*	ser
vector		*	vector
image		*	image

object		48	object
module		*	object
port		*	object
error		*	error

struct		54  struct
event       *   event

;; A value of a type which extensions cannot receive (functions, frame!...).
;; Never valid as a type given BY an extension. Kept at 63: RXT codes must
;; fit a 64-bit set.
unsupported	63	null