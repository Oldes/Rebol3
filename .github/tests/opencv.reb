Rebol [
	purpose: "Specification for the Rebol-OpenCV CI workflow"
]

name: "Rebol-OpenCV CI"
nest: %Rebol-OpenCV.nest
on: [
	push         [branches: [master] paths: [%src/** %test.r3 %Rebol-OpenCV.nest]]
	pull_request [branches: [master]]
]
jobs: [
	windows [
		runs-on: windows-2022
		;; OpenCV installs Windows DLLs into its own <arch>/vc17/ subfolders
		lib-dir: "${{ env.SISKIN_INSTALL }}\shared\@ARCH@\@ARCH@\vc17\bin"
	]
	linux [runs-on: ubuntu-latest]
	macos [
		runs-on: macos-latest arch: [x64 arm64] split: true if-rule: manual
		comment: "Build macOS only on manual request^/- it's slow and often not available on Github"
	]
]
steps: [
	cache  @opencv "opencv-5.0.0"
	lib    "OpenCV static libraries" %cmake-opencv-static-@ARCH@
	build  "Rebol OpenCV static extension" %opencv-static-@OS@-@ARCH@.rebx
	test   %test.r3
	lib    "OpenCV shared libraries" %cmake-opencv-shared-@ARCH@
	build/plain "Rebol OpenCV shared extension (using clang)" %opencv-shared-@OS@-@ARCH@.rebx only windows
	build  "Rebol OpenCV shared extension" %opencv-shared-@OS@-@ARCH@.rebx skip windows
	test/shared %test.r3 "--shared"
	upload %*.rebx@GZ@
]
