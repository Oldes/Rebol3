Rebol [
	purpose: "Specification for the Rebol-AOMedia CI workflow"
]

name: "Rebol-AOMedia CI"
nest: %Rebol-AOMedia.nest
on: [
	push [
		branches: [master]
		paths: [%src/** %ci-test.r3 %make-extension.r3 %Rebol-AOMedia.nest]
	]
	pull_request [branches: [master]]
]
jobs: [
	windows [runs-on: windows-2022]
	linux   [runs-on: ubuntu-latest]
	macos   [
		runs-on: macos-latest arch: [x64 arm64] split: true if-rule: manual
		comment: "Build macOS only on manual request^/- it's slow and often not available on Github"
	]
]
steps: [
	install "NASM" [nasm]
	run "Add NASM to PATH" {echo "C:\Program Files\NASM" >> $env:GITHUB_PATH} only windows
	cache  @libaom
	lib    "libaom static library" %cmake-libaom-static-@ARCH@
	build  "Rebol AOMedia extension" %aomedia-@OS@-@ARCH@.rebx
	test   %ci-test.r3
	upload %*.rebx@GZ@
	upload/as "video" %./video.obu
]
