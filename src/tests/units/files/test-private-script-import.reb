Rebol [
	title: "Private script import test"
	type:  private
]

import (module [name: test-private-import exports: [private-import-a private-import-b]][
	private-import-a: 1
	private-import-b: 2
])
import/only test-private-import [private-import-c: private-import-b]
import (module [options: [private] exports: [private-import-d]][
	private-import-d: 4
])

reduce [
	private-import-a
	private-import-b
	private-import-c
	private-import-d
	func [] [import 'test-private-import]
]
