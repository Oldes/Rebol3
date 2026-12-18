Rebol [
	purpose: "Specification for the basic Rebol CI workflow"
]

name:   "Rebol CI"
nest:   %make/rebol3.nest
output: %./
on: [
	push pull_request [
		branches: [master]
		paths: [%make/** %src/** "!src/tests/**" %.github/workflows/main.yml]
	]
]
jobs: [
	windows [runs-on: windows-latest arch: [x86 x64]]
	linux   [runs-on: ubuntu-latest  arch: [x64]]
	macos   [runs-on: macos-latest   arch: [x64 arm64] if-rule: manual]
]
steps: [
	install "For serial port test" [socat] only linux
;	lib   "Blend2D static library @ARCH@" %make/blend2d.nest %cmake-blend2d-@ARCH@
	build "Rebol/Bulk @ARCH@" %rebol3-bulk-@OS@-@ARCH@ "--arch @ARCH@"
	test/exe %rebol3-bulk-@OS@-@ARCH@ [
		%./src/tests/run-tests.r3
	;	%./src/tests/test-extension-sqlite.r3
	] ;skip [windows-x86 macos-arm64]
	upload %rebol3-*.@EXT@
]
