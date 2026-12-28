Rebol [
	Title:   "Rebol upgrade module test script"
	Author:  @Oldes
	File:    %upgrade-test.r3
	Tabs:    4
	Needs:   quick-test
	Type:    private
]

~~~start-file~~~ "Upgrade"

unless find system/modules 'installer [import %../../modules/installer.reb]
unless module? system/modules/installer [import %../../modules/installer.reb]
installer: system/modules/installer
updater: import %../../modules/upgrade.reb

if find system/catalog/elliptic-curves 'secp256r1 [
===start-group=== "Upgrade of installed modules"
	saved: reduce [
		system/options/modules
		installer/repository
		installer/trusted
		system/options/log/rebol
		get in updater 'confirmed?
	]
	system/options/log/rebol: 0
	root: join what-dir %tmp-upgrade/
	try [delete-dir root]
	repo: make-dir/deep join root %repo/
	mods: make-dir/deep join root %modules/
	system/options/modules: mods
	installer/repository:   repo

	key: ecdh/init none 'secp256r1
	public: ecdh/public key
	installer/trusted: reduce [checksum public 'sha256 public]

	hash: func [data][mold/flat checksum data 'sha256]
	list: copy ""
	foreach name [test-one test-two] [
		versions: copy "versions: ["
		foreach ver [0.2.0 0.1.0] [
			data: to binary! ajoin ["Rebol [Name: " name " Type: module Version: " ver "]"]
			file: rejoin [name %.reb]
			make-dir/deep dir: rejoin [repo name #"/" ver #"/"]
			write join dir file data
			append versions ajoin [ver " [%" file " [length: " length? data " sha256: " hash data "]] "]
		]
		write rejoin [repo name %/index.reb] index: to binary! append versions "]"
		append list ajoin ["^/" name " [version: 0.2.0 sha256: " hash index "]"]
	]
	body: ajoin ["^/version: 1^/expires: 1-Jan-2099^/modules: [" list "^/]"]
	write repo/index.reb ajoin [
		"Rebol [Signatures: [" hash public SP mold/flat ecdsa/sign key checksum body 'sha256 "]]" body
	]
	release key

	outdated: func ["Makes old versions the default ones"][
		foreach name [test-one test-two] [
			installer/install/version name 0.1.0
			write rejoin [mods name %/current] ajoin ["%0.1.0/" name %.reb]
		]
	]
	updates: does [extract installer/list-modules/updates/data 2]
	answer: func [value [logic!]][
		asked: 0
		updater/confirmed?: func [question] compose [asked: asked + 1 (value)]
	]

	--test-- "nothing installed"
		answer true
		upgrade
		--assert asked = 0
		--assert [] = installer/list-modules/installed/data
	--test-- "not confirmed"
		outdated
		answer false
		upgrade
		--assert asked = 1
		--assert [test-one test-two] = updates
	--test-- "confirmed"
		answer true
		upgrade
		--assert asked = 1
		--assert [] = updates
		upgrade
		--assert asked = 1 ; there is nothing to ask for
		--assert did exists? mods/test-one/0.1.0/test-one.reb ; old versions are not deleted
	--test-- "upgrade/only"
		outdated
		upgrade/only 'test-two
		--assert [test-one] = updates
		upgrade/only [test-one test-two]
		--assert [] = updates
		--assert all [
			error? e: try [upgrade/only [test-one unknown]]
			did find form e "not installed: unknown"
		]
	--test-- "upgrade/yes"
		outdated
		answer false
		upgrade/yes
		--assert asked = 0
		--assert [] = updates
	--test-- "failed update does not stop the others"
		outdated
		write mods/test-one/0.2.0/test-one.reb "modified"
		upgrade/yes
		--assert [test-one] = updates
		--assert "modified" = read/string mods/test-one/0.2.0/test-one.reb
	--test-- "not available index"
		delete repo/index.reb
		delete mods/index.reb
		--assert all [
			error? e: try [upgrade/yes]
			did find form e "not available"
		]

	system/options/modules:   saved/1
	installer/repository:     saved/2
	installer/trusted:        saved/3
	system/options/log/rebol: saved/4
	updater/confirmed?:       :saved/5
	try [delete-dir root]
===end-group===
]

~~~end-file~~~
