Rebol [
	purpose: "Specification for the Rebol-EBML CI workflow"
]

name: "Rebol-EBML CI"
host: 'rebol     ;-- no build step: the job installs Rebol instead of Siskin
on: [
	push [
		branches: [master]
		paths: [%ci-test.r3 %ebml.reb %.github/workflows/main.yml]
	]
	pull_request [branches: [master]]
]
jobs: [
	windows []
	linux   []
	macos   []
]
steps: [
	test %ci-test.r3
]
