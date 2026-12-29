Rebol [
	Title:   "Rebol installer"
	Name:    installer
	Type:    module
	Version: 0.1.0
	Date:    28-Dec-2026
	Author:  @Oldes
	File:    %installer.reb
	Home:    https://src.rebol.tech/modules/installer.reb
	Purpose: "Downloads and verifies modules and native extensions"
	License: Apache-2.0
	Options: [delay]
	Exports: [install list-modules]
	Note: {
		Modules are in a repository, which has this structure:

			index.reb                  ;; signed list of modules
			<name>/index.reb           ;; versions and files of the module
			<name>/<version>/<name>.reb
			<name>/<version>/<name>[-<variant>]-abi<N>-<platform>-<arch>[-<libc>].rebx[.gz]

		A variant is another build of the same extension, which is used only when
		it is explicitly requested (like `shared` build of OpenCV).

		The header of the main index has signatures, which cover the exact bytes
		after the header block. The header itself is not signed, so nothing else
		from it may be used! Keys, which are allowed to sign the index, are part
		of Rebol (system/catalog/public-keys). The main index holds SHA-256 of
		indexes of all modules, and these hold length and SHA-256 of the files.

		Native extensions may be compressed in the repository. The index has names,
		lengths and SHA-256 of the unpacked files, as these are installed.

		Installed files are in the modules directory, using the same structure.
		So there may be more versions, and the last verified indexes are used,
		when the repository is not available. Older main index is never accepted.

		The version, which is used by IMPORT with just a name, is in the file:

			<name>/current                              ;; plain module
			<name>/current-abi<N>-<platform>-<arch>     ;; native extension

		Its content is a file relative to the module's directory.
	}
	Usage: [
		install 'github                          ;; the newest usable version
		install [github json]                    ;; more modules at once
		import (install [github json])           ;; install and import these
		import (install/version 'matrix 0.1.0)   ;; the exact version
		import (install/variant 'opencv 'shared) ;; other than the default build
		list-modules                             ;; installed and available modules
		list-modules/updates                     ;; only those with a newer version
	]
]

;- Configuration                                                                

repository: https://rebol.tech/modules/ ; may be also a local directory
trusted:    none                           ; none = system/catalog/public-keys

;- Index of modules                                                             

split-index: function [
	"Returns [header body] of the index (body as binary), or none"
	data [binary!]
	/local word header
][
	all [
		set [word data] transcode/next data
		word = 'Rebol
		set [header data] transcode/next data
		block? header
		reduce [header data]
	]
]

;; Unknown fields are accepted, so these may be added in the future
fields: [any [set-word! [string! | integer! | tuple! | word! | binary! | date! | file! | url! | block!]]]

index-rule: [
	quote version: integer!
	quote expires: date!
	quote modules: into [
		any [word! into [
			quote version: tuple!
			quote sha256: binary!
			fields
		]]
	]
	fields
]

module-rule: [
	quote versions: into [
		any [tuple! into [
			any [file! into [
				quote length: integer!
				quote sha256: binary!
				fields
			]]
		]]
	]
	fields
]

verify-index: function [
	"Returns content of a signed index as a block, or throws an error"
	data [binary!]
	/local header body
][
	unless all [
		parts: attempt [split-index data]
		set [header body] parts
		block? signatures: select header 'signatures
	][
		fail "Index of modules is not valid"
	]
	unless either trusted [
		sys/verify-signature/keys body signatures trusted
	][	sys/verify-signature body signatures ][
		fail "Index of modules is not signed by a trusted key"
	]
	;; Only the signed data are decoded (and never evaluated)
	unless all [
		block? index: attempt [transcode body]
		parse index index-rule
	][
		fail "Index of modules has invalid content"
	]
	index
]

expired?: func [
	"Returns true if the index is too old to be used"
	index [block!]
][
	index/expires < now/date
]

cached-index: function [
	"Returns the last known index (verified, but it may be expired), or none"
][
	all [
		exists? cache: join system/options/modules %index.reb
		attempt [verify-index read/binary cache]
	]
]

get-index: function [
	"Returns the current index of modules, or throws an error"
][
	;; It may be expired, but its version is still used to refuse an older one.
	known: cached-index

	unless data: attempt [read/binary join repository %index.reb][
		if any [not known expired? known] [
			fail ajoin ["Index of modules is not available: " repository]
		]
		sys/log/error 'REBOL ["Index of modules is not available, using the last known one:" as-green repository]
		return known
	]

	index: verify-index data
	if expired? index [
		fail ajoin ["Index of modules expired on " index/expires]
	]
	if known [
		if index/version < known/version [
			fail ajoin [
				"Index of modules is older than the known one ("
				index/version " < " known/version ")"
			]
		]
		if index/version = known/version [return index]
	]
	make-dir/deep system/options/modules
	write join system/options/modules %index.reb data
	index
]

get-versions: function [
	"Returns all versions and files of a module, or throws an error"
	name [word!]
	info [block!] "Info about the module from the main index"
][
	valid?: func [data][info/sha256 = checksum data 'sha256]
	cache: rejoin [system/options/modules name %/index.reb]
	unless all [
		exists? cache
		valid? data: read/binary cache
	][
		data: read/binary source: rejoin [repository name %/index.reb]
		unless valid? data [
			;; It may be also just updated and one of these files is still cached somewhere
			fail ajoin ["Index of the module does not match the signed one: " source]
		]
		make-dir/deep first split-path cache
		write cache data
	]
	unless parse index: transcode data module-rule [
		fail ajoin ["Index of the module has invalid content: " cache]
	]
	index/versions
]

;- Selection of a file                                                          

libc-info: function [
	"Returns [family version] of libc like: glibc_2.36 (version may be none)"
	libc [word! none!]
][
	if libc [
		parts: split form libc #"_"
		reduce [
			to word! parts/1
			attempt [to tuple! parts/2]
		]
	]
]

host-libc: function [
	"Returns the C library of the running system (like: glibc_2.36), or none"
][
	;; There is no way to get version of musl from the running system,
	;; so the version known from the build is used instead.
	libc: system/host/libc
	either all [
		libc = 'musl
		word? system/build/libc
		find/match form system/build/libc "musl"
	][	system/build/libc ][ libc ]
]

libc-usable?: func [
	"Returns true if a file, which needs given libc, may be used with the other one"
	need [block! none!] "Result of LIBC-INFO; none = libc does not matter"
	have [block! none!]
][
	did any [
		none? need
		all [
			have
			need/1 = have/1 ; must be the same family
			any [
				none? need/2 ; the version is not known (always with musl)
				all [have/2 need/2 <= have/2] ; not newer than the running one
			]
		]
	]
]

select-file: function [
	"Returns [version file info] of the best file for this system, or none"
	versions [block!] "Files of a module: [version [file info ...] ...]"
	/version "Only this version (default: the newest one with a usable file)"
		exact [tuple!]
	/variant "Other than the default build"
		kind [word!]
	/for "Select for another system (default: the running one)"
		host [block!] "Values of: version extension-abi platform arch libc"
][
	unless for [
		host: reduce [
			'version       system/version
			'extension-abi system/build/extension-abi
			'platform      system/platform
			'arch          system/build/arch
			'libc          host-libc
		]
	]
	have: libc-info select host 'libc

	foreach [ver files] versions [ ; sorted from the newest one
		if any [not version ver = exact] [
			best: best-libc: none
			foreach [file info] files [
				need: libc-info select info 'libc
				if all [
					kind = select info 'variant ; (none = the default build)
					any [none? v: select info 'needs     v <= select host 'version]
					;; plain modules do not have the following values
					any [none? v: select info 'abi       v = select host 'extension-abi]
					any [none? v: select info 'platform  v = select host 'platform] ; (case-insensitive)
					any [none? v: select info 'arch      v = select host 'arch]
					libc-usable? need have
					any [
						not best
						all [need need/2 any [not best-libc need/2 > best-libc]] ; the closest libc
					]
				][
					best: reduce [ver file info]
					best-libc: all [need need/2]
				]
			]
			if best [return best]
		]
	]
	none
]

;- Installation                                                                 

same-file?: func [
	"Returns true if the data are exactly those from the index"
	data [binary!]
	info [block!]
][
	did all [
		info/length = length? data
		info/sha256 = checksum data 'sha256
	]
]

download-file: function [
	"Returns verified (and unpacked) content of a file from the repository, or throws an error"
	path [file!]  "Relative to the repository"
	info [block!] "Info about the file from the index"
][
	source: join repository path
	if select info 'gzip [append source %.gz]
	sys/log/info 'REBOL ["Downloading:" as-green source]
	data: read/binary source
	;; Some servers may provide compressed files already unpacked (using Content-Encoding)
	if all [
		select info 'gzip
		find/match data #{1F8B}
	][
		;; Never unpack more than what is in the index
		data: attempt [decompress/size data 'gzip info/length]
	]
	unless all [data same-file? data info] [
		fail ajoin ["Downloaded file does not match the signed index: " source]
	]
	data
]

current-file: func [
	"Returns a file, which holds the location of the module's default version"
	name    [word!]
	native? [logic!] "Native extensions have own file for each ABI, platform and architecture"
][
	rejoin [
		system/options/modules name %/current
		either native? [ajoin [
			"-abi" system/build/extension-abi
			#"-" lowercase form system/platform
			#"-" system/build/arch
		]][""]
	]
]

locate-module: function [
	"Returns file of the installed default version of the module, or none"
	name [word!]
][
	foreach native? [#(true) #(false)] [
		if all [
			exists? current: current-file name native?
			file? file: attempt [transcode/one read/binary current]
			exists? file: rejoin [first split-path current file]
		][
			return file
		]
	]
	none
]

find-module: function [
	"Returns [name version file info], or [name url] when not in the index; throws an error if not available"
	index   [block!] "Verified main index"
	name    [word!]
	version [tuple! none!]
	variant [word!  none!]
][
	unless info: select index/modules name [
		;; Not in the repository (yet). It is safe to use the old location only
		;; because it is known from the verified index, that it is not there.
		if all [not version not variant url? url: select system/modules name] [
			return reduce [name url]
		]
		fail ajoin ["Module not found: " name]
	]
	versions: get-versions name info
	unless best: apply :select-file [versions did version version did variant variant][
		fail ajoin [
			"Module " name
			if variant [ajoin [" (" variant ")"]]
			if version [ajoin [SP version]]
			" is not available for Rebol " system/version SP
			system/platform #"-" system/build/arch
			if libc: host-libc [ajoin [#"-" libc]]
			" (ABI " system/build/extension-abi ")"
		]
	]
	head insert best name
]

store-module: function [
	"Downloads and verifies the module's file, if not already installed; returns the local file"
	found    [block!] "Result of FIND-MODULE"
	default? [logic!] "Make it the version, which is used by IMPORT with just a name"
	/local name ver file info
][
	set [name ver file info] found

	if url? ver [
		sys/log/info 'REBOL ["Module is not in the signed index, using:" ver]
		unless target: sys/download-extension name ver [
			fail ajoin ["Module was not downloaded: " name]
		]
		return target
	]

	path:   to file! ajoin [name #"/" ver #"/" file]
	target: join system/options/modules path
	either exists? target [
		unless same-file? read/binary target info [
			;; It may be modified by the user
			fail ajoin ["File was modified, delete it to install the original: " target]
		]
	][
		data: download-file path info
		make-dir/deep first split-path target
		write target data
		sys/log/info 'REBOL ["Installed:" as-green target]
	]

	if default? [
		native?: %.rebx = suffix? file
		write current-file name native? mold to file! ajoin [ver #"/" file]
		;; native extension has a priority, so it must not be there with a newer plain module
		unless native? [delete current-file name true]
	]
	target
]

install: function [
	"Installs modules or native extensions; returns the file, or a block of files"
	name [word! block!] "Name, or a block of names (nothing is installed, if any of them is not available)"
	/version {Install the exact version, without making it the default one,
		which is used by IMPORT with just a name. Only with a single name.}
		ver [tuple!]
	/variant {Install other than the default build. It is never the default one.
		Only with a single name.}
		kind [word!]
][
	names: unique to block! name
	if block? name [
		if any [version variant] [
			fail "INSTALL/version and /variant may be used only with a single name"
		]
		unless parse names [any word!] [
			fail ajoin ["INSTALL accepts only a block of names: " mold name]
		]
	]
	index: get-index
	;; Everything must be found first, before anything is installed
	found: map-each name names [
		find-module index name ver kind
	]
	files: map-each item found [
		store-module item not any [version variant]
	]
	either block? name [files][first files]
]

;- List of modules                                                              

known-version: function [
	"Returns version of a file with exactly the same content, or none"
	versions [block!] "Files of a module: [version [file info ...] ...]"
	data     [binary!]
][
	foreach [ver files] versions [
		foreach [file info] files [
			if same-file? data info [return ver]
		]
	]
	none
]

loaded-version: function [
	"Returns version of a module, which is part of Rebol or already loaded"
	module [module! block!] "Delayed module is a block with a header"
][
	any [
		either module? module [
			query module 'version
		][	attempt [select module/1 'version] ]
		0.0.0
	]
]

local-files: function [
	"Returns [name file ...] of modules, which are directly in the modules directory"
	index [block!] "Verified main index"
][
	known?: func [name][
		did all [
			name: attempt [to word! name]
			any [select index/modules name  select system/modules name]
		]
	]
	result: copy []
	unless exists? dir: system/options/modules [return result]
	foreach file sort read dir [
		if any [
			file = %index.reb
			not find [%.reb %.rebx] suffix? file
		][ continue ]
		;; The name may have an info about the build, like: easing-linux-x64.rebx
		name: base: to string! head clear find/last copy file #"."
		until [
			any [
				known? name
				not pos: find/last name #"-"
				(name: copy/part name pos  false)
			]
		]
		unless known? name [name: base]
		if name: attempt [to word! name] [
			repend result [name join dir file]
		]
	]
	result
]

list-modules: function [
	{Prints installed and available modules. When the current index is not available,
	the last known one is used, or just what is known without it.}
	/installed "Only the installed ones"
	/updates   "Only the installed ones, which have a newer version"
	/data {Returns a block instead of printing: [name info ...], where the info is a map with:
		status:  update, installed, built-in, available, or unknown (other local file)
		version: installed version (if known)
		latest:  the newest version (usable on this system, when installed)
		title:   short description (if known)
		file:    installed file}
][
	index: try/with [get-index] func [error][
		;; Nothing is going to be installed, so even an expired index may be used here
		known: cached-index
		sys/log/error 'REBOL [
			error/arg1
			either known ["(using the last known one)"]["(updates cannot be detected)"]
		]
		any [known [modules: []]]
	]
	dir:    system/options/modules
	result: copy []
	platform: to word! ajoin [system/platform #"-" system/build/arch] ; like: linux-x64

	latest-usable: func [name versions /local best][
		all [versions best: select-file versions best/1]
	]
	get-files: func [name /local info][
		all [
			info: select index/modules name
			;; one unavailable index must not break the whole list
			try/with [get-versions name info][
				sys/log/error 'REBOL ["Index of the module is not available:" as-green name]
				none
			]
		]
	]
	add: func [name version latest file][
		repend result [name make map! reduce [
			'status  case [
				not version                      ['unknown]
				all [latest latest > version]    ['update]
				'else                            ['installed]
			]
			'version version
			'latest  latest
			'title   all [info: select index/modules name select info 'title]
			'file    file
		]]
	]

	;; Modules with own directory
	if exists? dir [
		foreach name sort read dir [
			if all [
				#"/" = last name
				name: attempt [to word! to string! head remove back tail name]
				file: locate-module name
				version: attempt [to tuple! to string! head remove back tail last split-path first split-path file]
			][
				add name version latest-usable name get-files name file
			]
		]
	]
	;; Files, which were not installed by INSTALL (their versions are recognized by the content)
	foreach [name file] local-files index [
		unless find/skip result name 2 [
			versions: get-files name
			add name
				all [versions known-version versions read/binary file]
				latest-usable name versions
				file
		]
	]
	;; The others from the repository
	unless any [installed updates] [
		foreach [name info] index/modules [
			if find/skip result name 2 [continue]
			module: select system/modules name
			built-in?: did any [module? :module block? :module]
			;; Native extensions without any build for this system are not listed
			if all [
				not built-in?
				block? platforms: select info 'platforms
				not find platforms platform
			][ continue ]
			repend result [name make map! reduce [
				'status  pick [built-in available] built-in?
				'version if built-in? [loaded-version :module]
				'latest  info/version
				'title   select info 'title
				'file    none
			]]
		]
		;; There is no index, so use at least modules known by Rebol itself
		if empty? index/modules [
			foreach [name module] system/modules [
				;; Modules without a name are registered using their file
				if any [not word? name  find/skip result name 2] [continue]
				built-in?: did any [module? :module block? :module]
				;; It may be also none, when the module was removed using: system/modules/name: none
				unless any [built-in? url? :module] [continue]
				repend result [name make map! reduce [
					'status  pick [built-in available] built-in?
					'version if built-in? [loaded-version :module]
					'latest  none
					'title   if built-in? [
						attempt [either module? :module [query module 'title][select module/1 'title]]
					]
					'file    none
				]]
			]
		]
	]
	if updates [
		result: collect [
			foreach [name info] result [
				if info/status = 'update [keep name keep info]
			]
		]
	]
	sort/skip result 2
	if data [return result]

	either all [updates empty? result] [
		print "No updates found."
		exit
	][	print-list result ]
]

print-list: function [
	"Prints result of LIST-MODULES"
	list [block!]
][
	if empty? list [
		print "No modules found."
		exit
	]
	width: 0
	foreach [name info] list [width: max width length? form name]
	foreach [status title] [
		update    "Updates available"
		installed "Installed"
		unknown   "Other local files"
		built-in  "Part of Rebol"
		available "Available"
	][
		first?: true
		foreach [name info] list [
			if status <> info/status [continue]
			if first? [
				print ajoin [LF as-yellow title #":"]
				first?: false
			]
			version: form any [info/version info/latest ""]
			switch status [
				update  [version: ajoin [version " -> " info/latest]]
				unknown [version: ""]
			]
			print trim/tail ajoin [
				"  " as-green pad form name width
				"  " pad version either status = 'update [20][10]
				"  " any [
					if status = 'unknown [last split-path info/file]
					info/title
					""
				]
			]
		]
	]
	exit
]
