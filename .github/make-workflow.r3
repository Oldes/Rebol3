Rebol [
	title:   "Make GitHub workflow"
	purpose: "Generate GitHub action workflows for Siskin based projects"
	usage: {r3 make-workflow.r3 <name>  ;; reads <name>.reb, writes workflows/<name>.yml}
]

make-workflow: function/with [
	"Generate GitHub workflow YAML from a spec block"
	spec [block!]
][
	ctx: make values spec
	out: make string! 8000
	steps: parse-steps ctx/steps

	;-- Header and triggers
	emit-lines [
		"#########################################################"
		"# This file is generated using make-workflow.r3 script! #"
		"#########################################################"
		""
	]
	emit-line ["name: " yaml-str ctx/name]
	emit-line "on:"
	emit-triggers ctx/on
	emit-line ""
	emit-line "  # Allows you to run this workflow manually from the Actions tab"
	emit-line "  workflow_dispatch:"
	emit-line ""
	emit-line "jobs:"

	;-- Jobs
	foreach [host job-spec] ctx/jobs [
		job: make-job host job-spec
		either job/split [
			foreach arch job/arch [
				emit-job job ajoin [host #"-" arch] reduce [arch] steps
			]
		][	emit-job job form host job/arch steps ]
	]
	out
][
	ctx: out: none

	values: object [
		name:   "CI"
		nest:   none                                ;-- default nest file for lib/build steps
		output: none   ;-- build output directory (none: Siskin's default `build/`;
		               ;-- MSVC builds, which don't end there, get `-o build/`)
		on:     [push pull_request [branches: [master]]]
		;; files whose changes don't start push/pull_request runs (used for events
		;; without own `paths` or `paths-ignore`; set to [] to disable)
		ignore: [%**.md %LICENSE* %.gitignore %.gitattributes %.editorconfig]
		jobs:   []
		steps:  []
		action-checkout: "actions/checkout@v5"
		action-upload:   "actions/upload-artifact@v6"
		action-cache:    "actions/cache@v5"
		;; Action refs: `@latest` follows the newest release; an exact version
		;; may be set instead, e.g. "oldes/install-rebol@v3.18.0"
		action-siskin:   "oldes/install-siskin@latest"
		action-rebol:    "oldes/install-rebol@latest"
		;; Code signing (`sign` step), done in a separate job, so the
		;; uploaded artifact is already listed by GitHub when SignPath
		;; looks for it (from the same job it sometimes wasn't found)
		action-sign:     "signpath/github-action-submit-signing-request@v2"
		sign-runs-on:    "ubuntu-latest"
		;; inputs used by every `sign` step; the step's own block adds or overrides
		sign-inputs: [
			api-token:           "${{ secrets.SIGNPATH_API_TOKEN }}"
			organization-id:     "${{ vars.SIGNPATH_ORGANIZATION_ID }}"
			project-slug:        "${{ vars.SIGNPATH_PROJECT_SLUG }}"
			wait-for-completion: true
		]
		;; Test host: 'siskin (Siskin builder, which also contains Rebol/Core)
		;; or 'rebol (only Rebol is installed; for projects without a build)
		host:   'siskin
	]

	;-- Per-OS defaults (job id is used as the OS name unless `os:` is specified)
	os-defaults: #[
		windows: #[
			runs-on: "windows-latest"
			flags:   "--msvc"
			ext:     "exe"
			install: "choco install @PKGS@ --no-progress"
			lib-dir: "${{ env.SISKIN_INSTALL }}\shared\@ARCH@\bin"
			native:  x64         ;-- runner's architecture
		]
		linux: #[
			runs-on: "ubuntu-latest"
			flags:   "--gzip"
			ext:     "gz"
			install: "sudo apt-get update && sudo apt-get install -y @PKGS@"
			lib-dir: "${{ env.SISKIN_INSTALL }}/shared/@ARCH@/lib"
			lib-var: "LD_LIBRARY_PATH"
			native:  x64
		]
		macos: #[
			runs-on: "macos-latest"
			flags:   "--gzip"
			ext:     "gz"
			install: "brew install @PKGS@"
			lib-dir: "${{ env.SISKIN_INSTALL }}/shared/@ARCH@/lib"
			lib-var: "DYLD_LIBRARY_PATH"
			native:  arm64
			host-arch: "aarch64" ;-- arch of the installed Siskin/Rebol host
		]
	]
	;-- Values of the install-siskin/install-rebol action's `arch` input
	siskin-archs: #[x86: "x86" x64: "x86_64" arm64: "aarch64"]
	if-rules: #[
		manual: "github.event_name == 'workflow_dispatch' || github.run_attempt > 1"
	]
	commands:  [install cache lib build test upload sign run uses]
	modifiers: [only skip shell if id env]
	command?:  func [value][
		any [
			all [word? :value find commands value]
			all [path? :value find commands first value]
		]
	]

	;-- Output helpers -----------------------------------------------------
	emit-to: func [buffer [string!] value][
		append append buffer either block? value [ajoin value][value] LF
	]
	emit-line: func [value][emit-to out value]
	emit-lines: func [lines [block!]][foreach line lines [emit-line line]]

	yaml-str: function [
		"Quote a scalar value for YAML only when needed"
		value
	][
		value: form value
		either any [
			empty? value
			find "!&*{}[]|>'^"%@`#,?:-" first value
			find value ": "
			find value " #"
			find " ^-" last value
		][
			value: replace/all copy value #"\" "\\"
			ajoin [#"^"" replace/all value #"^"" {\"} #"^""]
		][	value ]
	]

	emit-triggers: function [triggers [block!]][
		events: clear []
		parse triggers [any [
			set event word! (append events event)
			| set body block! (
				foreach event events [emit-event event body]
				clear events
			)
		]]
		foreach event events [emit-event event []] ;-- events without body
	]

	emit-event: function [event [word!] body [block!]][
		;; changes only in files like README don't start push/pull_request runs
		;; (GitHub doesn't allow `paths` and `paths-ignore` for the same event)
		if all [
			find [push pull_request] event
			not empty? ctx/ignore
			not find body quote paths:
			not find body quote paths-ignore:
		][
			body: append copy body reduce [quote paths-ignore: ctx/ignore]
		]
		emit-line ["  " event #":"]
		foreach [key list] body [
			emit-line ["    " to word! key #":"]
			foreach item to block! list [
				emit-line ["      - " yaml-str item]
			]
		]
	]


	;-- Spec processing ----------------------------------------------------
	make-job: function [
		"Resolve job settings from per-OS defaults and the job spec (not evaluated)"
		host [word!] job-spec [block!]
	][
		os: any [select job-spec quote os: host]
		job: copy any [os-defaults/:os #[]]
		job/os: os
		foreach [key value] job-spec [job/(to word! key): value]
		;; without `arch`, the job is for the runner's native arch only
		job/arch: to block! any [job/arch job/native 'x64]
		if word? job/if-rule [job/if-rule: if-rules/(job/if-rule)]
		job/split: did find [true yes on #(true)] job/split
		job/host: to word! any [job/host ctx/host]
		unless find [siskin rebol] job/host [fail ajoin ["Unknown host: " job/host]]
		job
	]

	check-id: func [id][
		unless any [lit-word? :id  ref? :id][
			fail ajoin ["Step id must be a lit-word or ref (e.g. @name), not: " mold :id]
		]
		:id
	]

	parse-steps: function [
		"Collect steps into blocks: [command refinements args modifiers]"
		spec [block!]
	][
		result: copy []
		while [not tail? spec][
			cmd: first spec
			refs: either path? cmd [
				also next to block! cmd  cmd: first cmd
			][	copy [] ]
			unless command? cmd [fail ajoin ["Unknown workflow step: " mold first spec]]
			spec: next spec
			args: copy []
			mods: copy #[]
			while [not any [tail? spec  command? spec/1]][
				either all [word? spec/1  find modifiers spec/1][
					mods/(spec/1): spec/2
					spec: skip spec 2
				][
					append/only args spec/1
					spec: next spec
				]
			]
			;; ids are written as 'name or @name, so they can't be mixed with keywords
			if cmd = 'cache [check-id first args]
			if mods/id [mods/id: form check-id mods/id]
			if all [mods/env  not block? mods/env][
				fail ajoin ["Step env must be a block of NAME: value pairs, not: " mold mods/env]
			]
			append/only result reduce [cmd refs args mods]
		]
		result
	]

	allowed?: function [
		"Check `only` and `skip` step modifiers"
		mods [map!] names [block!]
	][
		all [
			any [none? mods/only  not empty? intersect to block! mods/only names]
			any [none? mods/skip  empty? intersect to block! mods/skip names]
		]
	]

	;-- Job emitting -------------------------------------------------------
	emit-job: func [
		;; `func` is used, because `function` would collect also set-words
		;; from the step field blocks (`if:`, `run:`...) as locals
		job  [map!]
		id   [string!]
		arch [block!]
		steps [block!]
		/local os vars cache-id body cross siskin step cmd refs args mods archs a rebol?
		       args' fields pkgs title key nest target extra exe scripts script
		       result run shell lib-dir suffix path command one flags dir file
		       names i sign-at upload-at upload-id signed-path sign-inputs
	][
		os: job/os
		vars: make map! 8
		vars/os:   os
		vars/job:  id
		vars/name: ctx/name
		vars/ext:  job/ext
		;; `.gz` when the job's builds are gzipped (e.g. `upload %*.rebx@GZ@`)
		vars/gz:   either all [job/flags  find job/flags "--gzip"][".gz"][""]
		cache-id: none
		body: make string! 2000

		rebol?: job/host = 'rebol
		;; Siskin tests must run on a Siskin of the tested arch, so collect
		;; archs other than the runner's native one used by Siskin tests
		cross: copy []
		foreach step steps [
			if all [
				rebol?
				any [find [lib build cache] step/1  find step/2 'shared]
				allowed? step/4 reduce [os  to word! id]
			][
				fail ajoin ["Step " mold step/1 " requires the Siskin host (job: " id ")"]
			]
			if all [not rebol?  step/1 = 'test  not find step/2 'exe][
				foreach a arch [
					if all [
						job/native <> a
						allowed? step/4 reduce [os  to word! id  to word! ajoin [os #"-" a]]
					][	append cross a ]
				]
			]
		]
		cross: unique cross

		;; `sign` signs the artifact of the last `upload` before it, so find
		;; both; that upload needs an id to pass its artifact-id to the sign job
		sign-at: upload-at: upload-id: none
		names: reduce [os  to word! id  to word! ajoin [os #"-" first arch]]
		repeat i length? steps [
			step: steps/:i
			if all [
				none? sign-at
				find [upload sign] step/1
				allowed? step/4 names
			][
				either step/1 = 'sign [sign-at: i][upload-at: i]
			]
		]
		if all [sign-at  none? upload-at][
			fail ajoin ["Step sign requires a preceding upload (job: " id ")"]
		]

		i: 0
		foreach step steps [
			i: i + 1
			set [cmd refs args mods] step
			;; steps using @ARCH@ and Siskin tests are repeated for each job's architecture
			archs: either any [
				find mold args "@ARCH@"
				all [cmd = 'test  not find refs 'exe  not rebol?]
			][arch][reduce [first arch]]
			foreach a archs [
				vars/arch: a
				siskin: either any [none? job/native  job/native = a][%./siskin][
					join %./siskin- a
				]
				unless allowed? mods reduce [os  to word! id  to word! ajoin [os #"-" a]][continue]
				args': map-each value args [
					either any-string? value [
						as type? value reword/escape form value vars [#"@" #"@"]
					][	value ]
				]
				fields: switch cmd [
					install [
						pkgs: form first find args' block!
						title: either title: find args' string! [first title][pkgs]
						vars/pkgs: pkgs
						compose [
							name: (ajoin ["[INSTALL] " title])
							run:  (reword/escape job/install vars [#"@" #"@"])
						]
					]
					cache [
						cache-id: form first args'
						compose/deep [
							name: (ajoin ["Cache " cache-id " install"])
							id:   (cache-id)
							uses: (ctx/action-cache)
							with: [
								path: "${{ env.SISKIN_INSTALL }}"
								key:  (ajoin [
									either key: find args' string! [first key][cache-id]
									"-${{ runner.os }}-${{ github.job }}-${{ hashFiles('" ctx/nest "') }}"
								])
							]
						]
					]
					lib [
						;; lib "title" [%nest-file] target
						set [title nest target] args'
						unless target [target: nest nest: ctx/nest]
						compose [
							name: (ajoin ["[BUILD] " title])
							if:   (if cache-id [ajoin ["steps." cache-id ".outputs.cache-hit != 'true'"]])
							run:  (ajoin ["./siskin " nest SP target])
						]
					]
					build [
						;; build "title" target [%output-file] ["extra flags"]
						set [title target] args'
						file:  if file?   third  args' [third args']
						extra: if string? last   args' [last args']
						if same? extra title [extra: none]
						flags: ajoin [
							unless find refs 'plain [ajoin [SP job/flags]]
							if extra [ajoin [SP extra]]
						]
						compose [
							name: (ajoin ["[BUILD] " title])
							run:  (ajoin [
								"./siskin " ctx/nest
								;; MSVC builds don't end in Siskin's default `build/`
								;; directory, so these need the output explicitly
								if dir: any [
									ctx/output
									if any [file  find flags "--msvc"][%build/]
								][	ajoin [" -o " dir file] ]
								flags SP target
							])
						]
					]
					test [
						;; test [target] script(s) ["args"]
						exe: if find refs 'exe [take args']
						scripts: to block! take args'
						extra: if string? first args' [ajoin [SP first args']]
						result: copy []
						foreach script scripts [
							run: either exe [
								ajoin ["./" exe " -s " script extra]
							][
								either rebol? [
									ajoin ["./rebol3 " script extra]
								][	ajoin [siskin " --script " script extra] ]
							]
							shell: none
							if find refs 'shared [
								lib-dir: reword/escape job/lib-dir vars [#"@" #"@"]
								either job/lib-var [
									insert run ajoin [job/lib-var #"=" lib-dir SP]
								][
									shell: 'pwsh
									run: ajoin [{$env:PATH = "} lib-dir {;$env:PATH"} LF run]
								]
							]
							append/only result compose [
								name:  (ajoin [
									"[TEST] " any [exe ""] if exe [SP] script extra
									if all [not exe  1 < length? archs][ajoin [" (" a ")"]]
								])
								shell: (shell)
								run:   (run)
							]
						]
						result
					]
					upload [
						;; upload["suffix"] path
						suffix: if find refs 'as [take args']
						path: form first args'
						unless any [find/match path "./" find/match path "/" find/match path "$"][
							insert path any [ctx/output %build/]
						]
						if all [sign-at  i = upload-at][
							mods: copy mods
							unless mods/id [mods/id: "upload-unsigned"]
							upload-id: mods/id
							;; signed files keep their names, only the directory changes
							signed-path: join %./signed/ second split-path to file! path
						]
						compose/deep [
							uses: (ctx/action-upload)
							with: [
								name: (ajoin [ctx/name #"-" if suffix [ajoin [suffix #"-"]] "${{github.run_id}}-" id])
								path: (path)
								;; re-runs keep the run_id, so the name already exists
								overwrite: true
							]
						]
					]
					sign [
						;; sign [inputs]  - emitted later as a separate job
						sign-inputs: either sign-inputs: find args' block! [first sign-inputs][[]]
						none
					]
					uses [
						;; uses "title" "owner/action@ref" [inputs]
						set [title command] args'
						compose/only [
							name: (title)
							uses: (command)
							with: (if block? last args' [last args'])
						]
					]
					run [
						set [title command] args'
						compose [name: (title) run: (command)]
					]
				]
				unless fields [continue]  ;-- `sign` emits nothing into this job
				;; `test` produces a block of steps (one per script)
				either block? first fields [
					foreach one fields [emit-step body one mods]
				][	emit-step body fields mods ]
			]
		]

		if job/comment [
			emit-line ["  #" append/dup copy "" #"-" 70]
			foreach line split job/comment LF [emit-line ["  # " line]]
			emit-line ["  #" append/dup copy "" #"-" 70]
		]
		emit-line ["  " id #":"]
		if job/if-rule [emit-line ["    if: " yaml-str job/if-rule]]
		emit-line ["    runs-on: " job/runs-on]
		if upload-id [
			emit-line "    outputs:"
			emit-line ["      artifact-id: ${{ steps." upload-id ".outputs.artifact-id }}"]
		]
		emit-line "    steps:"
		emit-step out [name: "Checkout repository" uses: (ctx/action-checkout)] none
		if rebol? [
			emit-step out compose/deep/only [
				name: "Install Rebol"
				uses: (ctx/action-rebol)
				with: (if job/host-arch [compose [arch: (job/host-arch)]])
			] none
			append out body
			emit-line ""
			if upload-id [emit-sign-job id sign-inputs signed-path]
			exit
		]
		emit-step out compose/deep/only [
			name: "Install Siskin Builder"
			uses: (ctx/action-siskin)
			with: (if job/host-arch [compose [arch: (job/host-arch)]])
		] none
		foreach a cross [
			emit-step out compose/deep [
				name: (ajoin ["Install Siskin Builder (" a ")"])
				uses: (ctx/action-siskin)
				with: [
					arch: (any [siskin-archs/:a  form a])
					name: (ajoin ["siskin-" a])
				]
			] none
		]
		emit-step out [
			name:  "Set Siskin locations"
			shell: bash
			run: {tee -a "$GITHUB_ENV" <<EOF
SISKIN_TEMP=$RUNNER_TEMP/siskin
SISKIN_INSTALL=$GITHUB_WORKSPACE/deps
REBOL_MODULES_DIR=$GITHUB_WORKSPACE/build
EOF}
		] none
		append out body
		emit-line ""
		if upload-id [emit-sign-job id sign-inputs signed-path]
	]

	emit-sign-job: func [
		"Emit a job signing the artifact uploaded by the job `job-id`"
		job-id [string!] inputs [block!] path [file!]
		/local fields key value pos
	][
		fields: copy ctx/sign-inputs
		foreach [key value] inputs [
			either pos: find/skip fields key 2 [pos/2: value][
				append fields reduce [key value]
			]
		]
		append fields compose [
			github-artifact-id: (ajoin ["${{ needs." job-id ".outputs.artifact-id }}"])
			output-artifact-directory: "./signed"
		]
		emit-line ["  " job-id "-sign:"]
		emit-line ["    needs: " job-id]
		;; signing secrets are not available for pull requests from forks
		emit-line ["    if: " yaml-str "github.event_name != 'pull_request'"]
		emit-line ["    runs-on: " ctx/sign-runs-on]
		emit-line "    steps:"
		emit-step out compose/only [
			name: "Sign with SignPath"
			uses: (ctx/action-sign)
			with: (fields)
		] none
		emit-step out compose/deep [
			uses: (ctx/action-upload)
			with: [
				name: (ajoin [ctx/name "-signed-${{github.run_id}}-" job-id])
				path: (path)
				overwrite: true
			]
		] none
		emit-line ""
	]

	emit-step: func [
		"Emit one step (block of set-word/value pairs; none values are skipped)"
		buffer [string!] fields [block!] mods [map! none!]
		/local pos prefix key value k v line
	][
		;; modifiers replace existing fields or are added after the step's name
		;; (in reverse order, so the result is: name, id, if, shell, env)
		if mods [
			foreach [key value] [env: (mods/env) shell: (mods/shell) if: (mods/if) id: (mods/id)][
				unless value: do value [continue]
				either pos: find fields key [pos/2: value][
					pos: any [find/tail fields quote name:  fields]
					unless head? pos [pos: next pos]
					insert pos reduce [key value]
				]
			]
		]
		;; steps are separated by an empty line
		unless find/match/last buffer "steps:^/" [emit-to buffer ""]
		prefix: "    - "
		foreach [key value] fields [
			if paren? value [value: do value]
			unless value [continue]
			key: mold key
			case [
				block? value [
					emit-to buffer [prefix key]
					foreach [k v] value [emit-to buffer ["        " mold k SP yaml-str v]]
				]
				all [string? value find value LF][
					emit-to buffer [prefix key " |"]
					foreach line split value LF [emit-to buffer ["        " line]]
				]
				all [key = "run:" string? value  find value ": "][
					emit-to buffer [prefix key " |"]
					emit-to buffer ["        " value]
				]
				'else [
					emit-to buffer [prefix key SP either key = "run:" [value][yaml-str value]]
				]
			]
			prefix: "      "
		]
	]
]

if all [
	block? args: system/script/args  ;-- none when the script is only included by DO
	not empty? args
][
	try/with [
		;; accepts a spec name (`main`) or a path to a spec file (also in the OS format);
		;; the result is written into the `workflows/` directory next to the spec file
		file: to-rebol-file first args
		;; relative paths are resolved from the directory where Rebol was started
		;; (the current directory is the script's directory while it runs)
		unless #"/" = first file [file: join system/options/path file]
		unless suffix? file [append file %.reb]
		set [dir name] split-path file
		clear find/last name #"."
		out: rejoin [make-dir dir/workflows #"/" name %.yml]
		write out make-workflow load file
		print ["Generated:" to-local-file clean-path out]
	] :print
]
