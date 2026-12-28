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
	Exports: [install]
	Note: {
		Modules are in a repository, which has this structure:

			index.reb                  ;; signed list of modules
			<name>/index.reb           ;; versions and files of the module
			<name>/<version>/<name>.reb
			<name>/<version>/<name>[-<variant>]-abi<N>-<platform>-<arch>[-<libc>].rebx

		A variant is another build of the same extension, which is used only when
		it is explicitly requested (like `shared` build of OpenCV).

		The header of the main index has signatures, which cover the exact bytes
		after the header block. The header itself is not signed, so nothing else
		from it may be used! Keys, which are allowed to sign the index, are part
		of Rebol (system/catalog/public-keys). The main index holds SHA-256 of
		indexes of all modules, and these hold length and SHA-256 of the files.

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
fields: [any [set-word! [string! | integer! | tuple! | word! | binary! | date! | file! | url!]]]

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

get-index: function [
	"Returns the current index of modules, or throws an error"
][
	cache: join system/options/modules %index.reb

	;; The cached index is verified too. It may be expired, but its version
	;; is still used to refuse an older one.
	known: all [
		exists? cache
		attempt [verify-index read/binary cache]
	]

	data: try/with [
		read/binary join repository %index.reb
	][
		sys/log/error 'REBOL ["Index of modules is not available:" as-green repository]
		none
	]

	unless data [
		;; the repository is not available, so use the last known index
		if any [not known expired? known] [
			fail "Index of modules is not available"
		]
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
	write cache data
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

	path:   rejoin [name #"/" ver #"/" file]
	target: join system/options/modules path
	either exists? target [
		unless same-file? read/binary target info [
			;; It may be modified by the user
			fail ajoin ["File was modified, delete it to install the original: " target]
		]
	][
		source: join repository path
		sys/log/info 'REBOL ["Downloading:" as-green source]
		data: read/binary source
		unless same-file? data info [
			fail ajoin ["Downloaded file does not match the signed index: " source]
		]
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
