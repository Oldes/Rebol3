Rebol [
	Title:   "Decimal molding benchmark"
	Purpose: {
		Times molding of decimals (Emit_Decimal), so builds before and after
		a change can be compared.

		Usage:
			r3 bench-mold-dec.r3 --save old.txt      ;; with the old build
			r3 bench-mold-dec.r3 --compare old.txt   ;; with the new build

		Without arguments it only prints the times.
	}
]

args: system/options/args
runs: 100  ;; profile averages over this many runs

;; Data prepared once, outside of the timed code.
random/seed 42
n: 100000
full:    make block! n  loop n [append full (random 1000000.0) - 500000.0]
short:   make block! n  loop n [append short (random 100000) / 100.0]
tiny:    make block! n  loop n [append tiny (random 1.0) * 1e-200]
whole:   make block! n  loop n [append whole to decimal! random 1000000]
percent: make block! n  loop n [append percent to percent! random 1.0]
pairs:   make block! n  loop n [append pairs as-pair random 1000.0 random 1000.0]
vec:     make vector! [decimal! 64 100000]
repeat i n [vec/:i: random 1000.0]
vec32:   make vector! [float32! 100000]
repeat i n [vec32/:i: random 1000.0]

cases: [
	"mold full precision decimals"     [mold full]
	"mold short decimals"              [mold short]
	"mold tiny decimals (e-format)"    [mold tiny]
	"mold whole decimals"              [mold whole]
	"mold percents"                    [mold percent]
	"mold pairs"                       [mold pairs]
	"mold vector! of decimals"         [mold vec]
	"mold vector! of float32"          [mold vec32]
	"mold/all pairs"                   [mold/all pairs]
	"mold/all vector! of float32"      [mold/all vec32]
	"mold/all full precision decimals" [mold/all full]
	"mold/all short decimals"          [mold/all short]
	"form full precision decimals"     [form full]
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
