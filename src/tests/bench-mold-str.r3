Rebol [
	Title:   "String molding benchmark"
	Purpose: {
		Times molding of strings (Sniff_String / Mold_String_Series), so builds
		before and after a change can be compared.

		Usage:
			r3 bench-mold-str.r3 --save old.txt      ;; with the old build
			r3 bench-mold-str.r3 --compare old.txt   ;; with the new build

		Without arguments it only prints the times.
	}
]

args: system/options/args
runs: 100  ;; profile averages over this many runs

;; Data prepared once, outside of the timed code.
random/seed 42
words: ["alpha" "beta" "gamma" "delta" "rebol" "string" "value" "mold"]
make-text: func [size [integer!] extra [block!] /local s w][
	s: make string! size
	;; counted here: LENGTH? on a growing UTF-8 string would count it each time
	while [size > 0][
		append s w: pick words random length? words
		append s either 1 = random 8 [pick extra random length? extra][#" "]
		size: size - 1 - length? w
	]
	s
]
n: 10000
short-ascii:   make block! n  loop n [append short-ascii make-text 20 [" "]]
short-unicode: make block! n  loop n [append short-unicode make-text 20 ["é" "€" "😀"]]
long-ascii:    make-text 1000000 [" " "^/" "{" "}"]
long-unicode:  make-text 1000000 ["é" "€" "😀" "^/"]
long-escapes:  make-text 1000000 ["^-" "^^" "^(1E)" "^(80)" "^/"]

cases: [
	"mold block of short ASCII strings"    [mold short-ascii]
	"mold block of short UTF-8 strings"    [mold short-unicode]
	"mold 1MB ASCII string"                [mold long-ascii]
	"mold 1MB UTF-8 string"                [mold long-unicode]
	"mold 1MB string with escapes"         [mold long-escapes]
	"mold/part 1MB string"                 [mold/part long-ascii 500000]
]

print ["Rebol" system/version "-" system/build/date]
print ["each case averaged over" runs "runs^/"]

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
