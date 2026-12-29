Rebol [
	Title:   "Rebol installer test script"
	Author:  @Oldes
	File:    %installer-test.r3
	Tabs:    4
	Needs:   quick-test
	Type:    private
]

~~~start-file~~~ "Installer"

unless find system/modules 'installer [import %../../modules/installer.reb]
unless module? system/modules/installer [import %../../modules/installer.reb]
installer: system/modules/installer

rejected?: func ["True if the code fails with a given reason" reason [string!] code [block!] /local e][
	did all [error? e: try code  find form e reason]
]

===start-group=== "Selection of a file"
	versions: [
		0.2.0 [
			%a [abi: 2 platform: linux arch: x64 libc: glibc_2.28]
			%b [abi: 2 platform: linux arch: x64 libc: glibc_2.36]
			%c [abi: 2 platform: linux arch: x64 libc: musl]
			%d [abi: 2 platform: linux arch: x64 libc: musl_1.2.4]
			%e [abi: 2 platform: windows arch: x64]
			%s [variant: shared abi: 2 platform: windows arch: x64]
			%t [variant: shared abi: 2 platform: linux arch: x64 libc: glibc_2.38]
		]
		0.1.0 [
			%f [abi: 1 platform: linux arch: x64 libc: glibc_2.28]
			%g [abi: 2 platform: linux arch: x64 libc: glibc_2.17]
		]
	]
	sel: func [a p r l /version ver][
		l: reduce ['version 3.22.0 'extension-abi a 'platform p 'arch r 'libc l]
		r: either version [
			installer/select-file/version/for versions ver l
		][	installer/select-file/for versions l ]
		if r [r/2]
	]
	--test-- "the closest libc version, not newer than the running one"
		--assert %b = sel 2 'linux 'x64 'glibc_2.39
		--assert %b = sel 2 'linux 'x64 'glibc_2.36
		--assert %a = sel 2 'linux 'x64 'glibc_2.35
	--test-- "older version, when the newest one has no usable file"
		--assert %g = sel 2 'linux 'x64 'glibc_2.20
		--assert %f = sel 1 'linux 'x64 'glibc_2.36
		--assert none? sel 2 'linux 'x64 'glibc_2.12
	--test-- "musl is not glibc"
		--assert %d = sel 2 'linux 'x64 'musl_1.2.5
		--assert %c = sel 2 'linux 'x64 'musl
		--assert %c = sel 2 'linux 'x64 'musl_1.2.3 ; file with unknown version may be used
	--test-- "system without libc"
		--assert %e = sel 2 'Windows 'x64 none ; case-insensitive
		--assert none? sel 2 'linux 'x64   none
		--assert none? sel 2 'linux 'arm64 'glibc_2.36
	--test-- "exact version"
		--assert %g = sel/version 2 'linux 'x64 'glibc_2.36 0.1.0
		--assert none? sel/version 1 'linux 'x64 'glibc_2.36 0.2.0
		--assert none? sel/version 2 'linux 'x64 'glibc_2.36 9.9.9
	--test-- "variant"
		win: [version: 3.22.0 extension-abi: 2 platform: windows arch: x64 libc: #(none)]
		--assert %e = second installer/select-file/for versions win
		--assert %s = second installer/select-file/variant/for versions 'shared win
		--assert none? installer/select-file/variant/for versions 'cuda win
		--assert none? installer/select-file/variant/version/for versions 'shared 0.1.0 win
		--assert %b = sel 2 'linux 'x64 'glibc_2.39 ; not the shared one, even with the closest libc
	--test-- "plain module"
		plain: [
			0.9.0 [%mod.reb [needs: 3.23.0]]
			0.8.0 [%mod.reb [needs: 3.20.0]]
			0.7.0 [%mod.reb []]
		]
		host: [version: 3.23.0 extension-abi: 2 platform: windows arch: x64 libc: #(none)]
		--assert 0.9.0 = first installer/select-file/for plain host
		host/version: 3.22.0
		--assert 0.8.0 = first installer/select-file/for plain host
		host/version: 3.10.0
		--assert 0.7.0 = first installer/select-file/for plain host
		--assert none? installer/select-file/version/for plain 0.9.0 host
	--test-- "native extension is preferred to a plain module of the same version"
		both: [1.0.0 [%mod-abi2-windows-x64.rebx [abi: 2 platform: windows arch: x64] %mod.reb []]]
		host/version: 3.22.0
		--assert %mod-abi2-windows-x64.rebx = second installer/select-file/for both host
		host/platform: 'linux
		--assert %mod.reb = second installer/select-file/for both host
===end-group===

if find system/catalog/elliptic-curves 'secp256r1 [
===start-group=== "Installation"
	;; everything is done in a temporary directory
	saved: reduce [system/options/modules installer/repository installer/trusted system/options/log/rebol]
	root:  join clean-path %./ %tmp-installer/
	try [delete-dir root]
	repo:  make-dir/deep join root %repo/
	system/options/modules:   make-dir/deep join root %modules/
	system/options/log/rebol: 0
	installer/repository:     repo

	key:   generate 'secp256r1
	other: generate 'secp256r1
	installer/trusted: reduce [checksum key/public 'sha256 key/public]

	hash: func [data][mold/flat checksum data 'sha256]
	sign: func ["Writes the signed index" body [string!] key [block!] /local h sig][
		h: ecdh/init key/private 'secp256r1
		sig: ecdsa/sign h checksum body 'sha256
		release h
		write repo/index.reb ajoin [
			"Rebol [Title: ^"Test^" Signatures: ["
			hash key/public SP mold/flat sig "]]" body
		]
	]
	abi:  system/build/extension-abi
	arch: system/build/arch
	content: func [version expires][
		ajoin [
			"^/version: " version "^/expires: " expires "^/modules: ["
			"^/test-ext [version: 0.2.0 sha256: " hash ext-index { title: "Test"]}
			"^/test-mod [version: 0.2.0 sha256: " hash mod-index { future: 1]}
			"^/]"
		]
	]
	add-file: func ["Writes the file and returns its index entry" name file data info][
		make-dir/deep join repo name
		write rejoin [repo name file] data
		ajoin [mold file " [length: " length? data " sha256: " hash data SP info "]^/"]
	]
	native-info: ajoin ["abi: " abi " platform: " system/platform " arch: " arch]
	make-mod: func [ver][
		ajoin ["Rebol [Name: test-mod Type: module Version: " ver " Exports: [test-value]]^/test-value: " ver]
	]
	write join make-dir/deep repo/test-ext %/index.reb ext-index: to binary! ajoin [
		"versions: [0.2.0 ["
			add-file %test-ext/0.2.0/ %default.rebx to binary! "content 0.2.0" native-info
			add-file %test-ext/0.2.0/ %shared.rebx  to binary! "shared 0.2.0"  join native-info " variant: shared"
		"] 0.1.0 ["
			add-file %test-ext/0.1.0/ %default.rebx to binary! "content 0.1.0" native-info
		"]]"
	]
	write join make-dir/deep repo/test-mod %/index.reb mod-index: to binary! ajoin [
		"versions: [0.2.0 ["
			add-file %test-mod/0.2.0/ %test-mod.reb to binary! make-mod 0.2.0 ""
		"] 0.1.0 ["
			add-file %test-mod/0.1.0/ %test-mod.reb to binary! make-mod 0.1.0 ""
		"]]"
	]
	mods:    system/options/modules
	file:    join mods %test-ext/0.2.0/default.rebx
	old:     join mods %test-ext/0.1.0/default.rebx
	shared:  join mods %test-ext/0.2.0/shared.rebx
	current: rejoin [mods %test-ext/current-abi abi #"-" lowercase form system/platform #"-" arch]
	sign content 2 1-Jan-2099 key

	--test-- "install the exact version"
		--assert none? installer/locate-module 'test-ext
		--assert old = install/version 'test-ext 0.1.0
		--assert "content 0.1.0" = read/string old
		--assert none? installer/locate-module 'test-ext ; it is not the default one
	--test-- "install the newest version"
		--assert file = install 'test-ext
		--assert "content 0.2.0" = read/string file
		--assert %0.2.0/default.rebx = transcode/one read current
		--assert file = installer/locate-module 'test-ext
		--assert old = install/version 'test-ext 0.1.0
		--assert file = installer/locate-module 'test-ext
	--test-- "install a variant"
		--assert shared = install/variant 'test-ext 'shared
		--assert "shared 0.2.0" = read/string shared
		--assert shared = install/variant/version 'test-ext 'shared 0.2.0
		--assert file = installer/locate-module 'test-ext ; not the default one
		--assert rejected? "(cuda) is not available" [install/variant 'test-ext 'cuda]
		--assert rejected? "(shared) 0.1.0 is not available" [install/variant/version 'test-ext 'shared 0.1.0]
	--test-- "installed file is not downloaded again"
		rename repo/test-ext/0.2.0/default.rebx moved: join repo %test-ext/0.2.0/moved
		--assert file = install 'test-ext
		delete current
		--assert none? installer/locate-module 'test-ext
		--assert file = install 'test-ext
		--assert file = installer/locate-module 'test-ext
		rename moved repo/test-ext/0.2.0/default.rebx
	--test-- "older version is updated"
		write current "%0.1.0/default.rebx"
		--assert old  = installer/locate-module 'test-ext
		--assert file = install 'test-ext
		--assert file = installer/locate-module 'test-ext
	--test-- "modified file is not replaced"
		write file "modified"
		--assert rejected? "was modified" [install 'test-ext]
		--assert "modified" = read/string file
		delete file
		--assert none? installer/locate-module 'test-ext ; the file is missing
		--assert file = install 'test-ext
		--assert "content 0.2.0" = read/string file
	--test-- "install a plain module"
		mod: join mods %test-mod/0.2.0/test-mod.reb
		--assert mod = install 'test-mod
		--assert %0.2.0/test-mod.reb = transcode/one read mods/test-mod/current
		--assert mod = installer/locate-module 'test-mod
		m: install/version 'test-mod 0.1.0
		--assert mod = installer/locate-module 'test-mod
		--assert 0.1.0 = get in import (m) 'test-value
		unload test-mod
		--assert 0.2.0 = get in import (mod) 'test-value
		unload test-mod
	--test-- "native extension has a priority"
		other-current: replace copy current "test-ext" "test-mod"
		write other-current "%0.1.0/test-mod.reb"
		--assert m = installer/locate-module 'test-mod
		install 'test-mod ; there is no native one anymore
		--assert not exists? other-current
		--assert mod = installer/locate-module 'test-mod
	--test-- "index of the module does not match"
		delete cached: mods/test-mod/index.reb
		write repo/test-mod/index.reb append copy mod-index " "
		--assert rejected? "does not match" [install 'test-mod]
		--assert not exists? cached
		write repo/test-mod/index.reb mod-index
		--assert mod = install 'test-mod
		write cached "broken"
		--assert mod = install 'test-mod
		--assert mod-index = read/binary cached
	--test-- "unknown module or version"
		--assert rejected? "not found"     [install 'unknown-ext]
		--assert rejected? "not available" [install/version 'test-ext 9.9.9]
	--test-- "install a block of modules"
		delete file
		delete mod
		--assert [] = install []
		--assert rejected? "not found: unknown-ext" [install [test-ext unknown-ext]]
		--assert not exists? file ; nothing was installed
		--assert (reduce [file mod]) = install [test-ext test-mod test-ext]
		--assert "content 0.2.0" = read/string file
		--assert did exists? mod
		--assert (reduce [mod]) = install [test-mod]
		m: import (install [test-mod])
		--assert all [block? m  1 = length? m  0.2.0 = get in m/1 'test-value]
		unload test-mod
	--test-- "install a block with invalid arguments"
		--assert rejected? "only with a single name" [install/version [test-ext] 0.1.0]
		--assert rejected? "only with a single name" [install/variant [test-ext] 'shared]
		--assert rejected? "only a block of names"   [install [test-ext 0.1.0]]
	--test-- "list-modules"
		;; add an available module and a module, which is part of Rebol
		sign replace content 3 1-Jan-2099 "modules: [" ajoin [
			"modules: [^/test-aaa [version: 1.0.0 sha256: " hash #{00} "]"
			"^/test-bbb [version: 2.0.0 sha256: " hash #{00} "]"
		] key
		repend system/modules ['test-bbb reduce [make object! [version: 1.5.0] []]]
		list: list-modules/data
		--assert [test-aaa test-bbb test-ext test-mod] = extract list 2
		--assert all [
			list/test-aaa/status  = 'available
			list/test-aaa/version = none
			list/test-aaa/latest  = 1.0.0
		]
		--assert all [
			list/test-bbb/status  = 'built-in
			list/test-bbb/version = 1.5.0
			list/test-bbb/latest  = 2.0.0
		]
		--assert all [
			list/test-ext/status  = 'installed
			list/test-ext/version = 0.2.0
			list/test-ext/latest  = 0.2.0
			list/test-ext/title   = "Test"
			list/test-ext/file    = file
		]
		--assert [test-ext test-mod] = extract list-modules/installed/data 2
		--assert [] = list-modules/updates/data
	--test-- "list-modules without modules for other platforms"
		sign replace content 4 1-Jan-2099 "modules: [" ajoin [
			"modules: [^/test-aaa [version: 1.0.0 sha256: " hash #{00}
			" platforms: [other-x64 " lowercase form system/platform #"-" arch "]]"
			"^/test-ccc [version: 1.0.0 sha256: " hash #{00} " platforms: [other-x64]]"
			"^/test-ddd [version: 1.0.0 sha256: " hash #{00} " platforms: []]"
		] key
		--assert [test-aaa test-ext test-mod] = extract list-modules/data 2
	--test-- "list-modules/updates"
		write current "%0.1.0/default.rebx"
		list: list-modules/updates/data
		--assert [test-ext] = extract list 2
		--assert all [
			list/test-ext/status  = 'update
			list/test-ext/version = 0.1.0
			list/test-ext/latest  = 0.2.0
			list/test-ext/file    = old
		]
		install 'test-ext
		--assert [] = list-modules/updates/data
	--test-- "list-modules with files not installed by INSTALL"
		delete current
		--assert 'available = select select list-modules/data 'test-ext 'status
		;; version is recognized by content of the file
		write mods/test-ext-linux-x64.rebx "content 0.1.0"
		write mods/test-unknown.reb "Rebol []"
		list: list-modules/installed/data
		--assert [test-ext test-mod test-unknown] = extract list 2
		--assert all [
			list/test-ext/status  = 'update
			list/test-ext/version = 0.1.0
			list/test-ext/latest  = 0.2.0
			list/test-ext/file    = mods/test-ext-linux-x64.rebx
		]
		--assert all [
			list/test-unknown/status  = 'unknown
			list/test-unknown/version = none
			list/test-unknown/file    = mods/test-unknown.reb
		]
		write mods/test-ext-linux-x64.rebx "modified"
		--assert 'unknown = select select list-modules/data 'test-ext 'status
		install 'test-ext
		--assert 'installed = select select list-modules/data 'test-ext 'status
		delete mods/test-ext-linux-x64.rebx
		delete mods/test-unknown.reb
	--test-- "list-modules when index of a module is not available"
		delete mods/test-ext/index.reb
		rename repo/test-ext/index.reb join repo %test-ext/moved
		list: list-modules/data
		--assert all [
			list/test-ext/status  = 'installed
			list/test-ext/version = 0.2.0
			list/test-ext/latest  = none
		]
		rename repo/test-ext/moved join repo %test-ext/index.reb
		remove/key system/modules 'test-bbb
		delete mods/index.reb
		sign content 2 1-Jan-2099 key
	--test-- "file which does not match the index"
		delete file
		write  repo/test-ext/0.2.0/default.rebx "Content 0.2.0" ; the same length
		--assert rejected? "does not match" [install 'test-ext]
		--assert not exists? file
		write  repo/test-ext/0.2.0/default.rebx "content 0.2.0"
	--test-- "compressed file"
		;; the index has info about the unpacked file
		source: join repo %test-ext/0.2.0/default.rebx
		packed: join source %.gz
		delete source
		data: to binary! "content 0.2.0"
		write packed gz: compress data 'gzip
		saved-index: read/binary index-file: join repo %test-ext/index.reb
		write index-file ext-index: to binary! replace to string! saved-index " abi:" ajoin [" gzip: " length? gz " abi:"]
		sign content 2 1-Jan-2099 key
		delete file
		--assert file = install 'test-ext
		--assert data = read/binary file
		delete file
		write packed data ; unpacked by the server
		--assert file = install 'test-ext
		--assert data = read/binary file
	--test-- "compressed file which does not match the index"
		delete file
		foreach bad reduce [
			compress to binary! "Content 0.2.0" 'gzip     ; the same length
			compress append/dup copy data 0 1000000 'gzip ; much longer than it should be
			copy/part gz 15                               ; not complete
			#{}
		][
			write packed bad
			--assert rejected? "does not match" [install 'test-ext]
			--assert not exists? file
		]
		delete packed
		write source data
		write index-file ext-index: saved-index
		sign content 2 1-Jan-2099 key
		--assert file = install 'test-ext
	--test-- "index with modified content"
		index: read/binary repo/index.reb
		write repo/index.reb replace copy index to binary! "version: 2" to binary! "version: 9"
		--assert rejected? "not signed" [install 'test-ext]
		write repo/index.reb append copy index "x: 1"
		--assert rejected? "not signed" [install 'test-ext]
	--test-- "header of the index is not signed"
		write repo/index.reb replace copy index to binary! "Test" to binary! "Text"
		--assert file = install 'test-ext
	--test-- "index signed by an unknown key"
		sign content 3 1-Jan-2099 other
		--assert rejected? "not signed" [install 'test-ext]
	--test-- "invalid index"
		write repo/index.reb "foo"
		--assert rejected? "not valid" [install 'test-ext]
		write repo/index.reb "Rebol [] version: 3"
		--assert rejected? "not valid" [install 'test-ext]
		sign "^/version: 3" key
		--assert rejected? "invalid content" [install 'test-ext]
		sign "^/version: (quit)" key
		--assert rejected? "invalid content" [install 'test-ext]
	--test-- "older index is refused"
		sign content 1 1-Jan-2099 key
		--assert rejected? "older" [install 'test-ext]
	--test-- "expired index is refused"
		sign content 3 1-Jan-2020 key
		--assert rejected? "expired" [install 'test-ext]
	--test-- "list-modules with an expired index"
		;; the last known valid index is used
		write current "%0.1.0/default.rebx"
		--assert [test-ext test-mod] = extract list: list-modules/data 2
		--assert 'update = list/test-ext/status
		--assert "Test"  = list/test-ext/title
	--test-- "cached index is used when the repository is not available"
		delete repo/index.reb
		delete file
		--assert file = install 'test-ext
	--test-- "no index at all"
		delete join system/options/modules %index.reb
		--assert rejected? "not available" [install 'test-ext]
	--test-- "list-modules without any index"
		write mods/test-local.reb "Rebol []"
		put system/modules 'test-removed none
		list: list-modules/data
		remove/key system/modules 'test-removed
		--assert not find list 'test-removed
		--assert all [
			list/test-ext/status  = 'installed
			list/test-ext/version = 0.2.0
			list/test-ext/latest  = none
		]
		--assert 'unknown = list/test-local/status
		;; modules known by Rebol itself
		--assert 'built-in  = list/quick-test/status ; it is already loaded
		--assert 'available = list/scheduler/status
		--assert [test-ext test-local test-mod] = extract list-modules/installed/data 2
		--assert [] = list-modules/updates/data
		--assert not exists? mods/index.reb
		delete mods/test-local.reb
	--test-- "only keys from Rebol are trusted by default"
		sign content 2 1-Jan-2099 key
		installer/trusted: none
		--assert rejected? "not signed" [install 'test-ext]

	system/options/modules:   saved/1
	installer/repository:     saved/2
	installer/trusted:        saved/3
	system/options/log/rebol: saved/4
	try [delete-dir root]
===end-group===
]

~~~end-file~~~
