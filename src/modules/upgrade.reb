Rebol [
	Title:   "Upgrade"
	Name:    upgrade
	Type:    module
	Version: 0.1.0
	Date:    28-Dec-2026
	Author:  @Oldes
	File:    %upgrade.reb
	Home:    https://src.rebol.tech/modules/upgrade.reb
	Purpose: "Updates installed modules and native extensions"
	License: Apache-2.0
	Needs:   [installer]
	Options: [delay]
	Exports: [upgrade]
	Note: {
		Older versions are not deleted. To go back, install the exact version and
		set it in the `current` file in the module's directory.
		Upgrade of Rebol itself is not implemented yet.
	}
	Usage: [
		upgrade                       ;; shows available updates and asks before installing them
		upgrade/only 'easing          ;; just the given module
		upgrade/only [easing sqlite]  ;; just the given modules
		upgrade/yes                   ;; without asking (for scripts)
	]
]

installer: system/modules/installer

;; Without a terminal there is no answer, so nothing is installed then
confirmed?: func ["Asks the user; true only if explicitly confirmed" question [string!]][
	true = confirm question
]

upgrade: function [
	"Shows available updates of installed modules and installs them, if confirmed"
	/only "Just the given modules"
		names [word! block!]
	/yes "Install without asking"
][
	;; Unlike with a list, there must be a valid index to install anything
	installer/get-index
	list: installer/list-modules/installed/data

	if only [
		selected: copy []
		foreach name unique to block! names [
			unless pos: find/skip list name 2 [
				fail ajoin ["Module is not installed: " name]
			]
			append selected copy/part pos 2
		]
		list: selected
	]
	updates: collect [
		foreach [name info] list [
			if info/status = 'update [keep name keep info]
		]
	]
	if empty? updates [
		print either only ["Already up to date."]["All installed modules are up to date."]
		exit
	]
	installer/print-list updates
	print ""
	unless any [yes confirmed? "Install these updates? [y/N] "] [
		print "Nothing was changed."
		exit
	]

	loaded: copy []
	failed: copy []
	foreach [name info] updates [
		loaded?: module? select system/modules name
		;; a problem with one module must not stop the others
		either error? error: try [installer/install name] [
			sys/log/error 'UPGRADE [as-green name error/arg1]
			append failed name
		][
			if loaded? [append loaded name]
		]
	]
	unless empty? failed [
		print ["Not updated:" as-red form failed]
	]
	unless empty? loaded [
		print ["Restart Rebol to use new versions of:" as-green form loaded]
	]
	exit
]
