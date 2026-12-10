Rebol [
	Title:   "Integer forming benchmark"
	Purpose: {
		Times the code paths using Form_Int_Len / INT_TO_STR, so builds
		before and after a change can be compared.

		Usage:
			r3 bench-mold-int.r3 --save old.txt      ;; with the old build
			r3 bench-mold-int.r3 --compare old.txt   ;; with the new build

		Without arguments it only prints the times.
	}
]

args: system/options/args
runs: 100  ;; profile averages over this many runs

;; Data prepared once, outside of the timed code.
random/seed 42
n: 100000
small:  make block! n  loop n [append small (random 256) - 1]
medium: make block! n  loop n [append medium (random 2000000) - 1000000]
large:  make block! n  loop n [append large (random 9223372036854775807) * pick [1 -1] random 2]
tuples: make block! n  loop n [append tuples to tuple! reduce [random 255 random 255 random 255]]
dates:  make block! n  loop n [append dates 1-Jan-2000 + random 9000]
pairs:  make block! n  loop n [append pairs as-pair random 10000 random 10000]
buf:    make string! 3000000

cases: [
	"mold block of small ints (0-255)"  [mold small]
	"mold block of medium ints"         [mold medium]
	"mold block of 64-bit ints"         [mold large]
	"form block of 64-bit ints"         [form large]
	"append ints to a string"           [clear buf  foreach i medium [append buf i]]
	"to string! each int"               [foreach i large [to string! i]]
	"mold block of tuples"              [mold tuples]
	"mold block of dates"               [mold dates]
	"mold block of pairs"               [mold pairs]
]

print ["Rebol" system/version "-" system/build/date]
print ["each case averaged over" runs "runs, blocks of" n "values^/"]

results: copy []
foreach [name code] cases [
	t: first first profile/times/quiet reduce [code] runs
	repend results [name t]
	print [pad name 36 t]
]

if file: select args "--save" [
	write to-rebol-file file mold/all results
	print ["^/saved to" file]
]

if file: select args "--compare" [
	old: first transcode read to-rebol-file file  ;; not LOAD: a .txt file loads as text
	print "^/                                     old               new               speedup"
	foreach [name t] results [
		if o: select old name [
			printf [37 18 18][name o t round/to o / t 0.01 "x"]
		]
	]
]
