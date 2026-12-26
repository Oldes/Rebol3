Rebol [
	purpose: "Tests for make-workflow.r3 (run from the tests directory)"
]

;-- minimal standalone harness
failed: passed: 0
===start-group===: func [title][print ["^/===" title]]
===end-group===: does []
--test--: func [title][print ["  --test--" title]]
--assert: func [test][
	either true == test [passed: passed + 1][failed: failed + 1  print "    FAILED!"]
]

do %../make-workflow.r3
gen: func [spec [block!]][make-workflow spec]

===start-group=== "Generated workflows match expected output"
	foreach name [rebol opencv aomedia ebml][
		--test-- name
		--assert equal? gen load rejoin [%./ name %.reb]  read/string rejoin [%expected/ name %.yml]
	]
===end-group===

===start-group=== "Triggers"
	--test-- "paths-ignore by default"
		yml: gen [on: [push pull_request [branches: [main]]] jobs: [linux []]]
		--assert 2 = length? collect [parse yml [any [thru "    paths-ignore:^/      - ^"**.md^"^/      - LICENSE*^/" (keep 1)]]]
		--assert did find yml "      - .gitattributes^/      - .editorconfig^/"
	--test-- "not with own paths or paths-ignore"
		yml: gen [on: [push [paths: [%src/**]] pull_request [paths-ignore: [%docs/**]]] jobs: [linux []]]
		--assert not find yml "**.md"
		--assert did find yml "    paths-ignore:^/      - docs/**^/"
	--test-- "event without body"
		yml: gen [on: [push] jobs: [linux []]]
		--assert did find yml "  push:^/    paths-ignore:^/"
	--test-- "custom and disabled ignore"
		yml: gen [ignore: [%README.md] jobs: [linux []]]
		--assert did find yml "    paths-ignore:^/      - README.md^/  pull_request:"
		yml: gen [ignore: [] jobs: [linux []]]
		--assert not find yml "paths-ignore"
===end-group===

===start-group=== "YAML quoting"
	yml: gen [
		on: [push [paths: [%src/** "!src/tests/**" "**.js" "a: b" {"q" \}]]]
		jobs: [linux []]
		steps: [run "[BUILD] x" "echo"]
	]
	--test-- "plain"   --assert did find yml "      - src/**^/"
	--test-- "!"       --assert did find yml {      - "!src/tests/**"^/}
	--test-- "*"       --assert did find yml {      - "**.js"^/}
	--test-- "colon"   --assert did find yml {      - "a: b"^/}
	--test-- "escape"  --assert did find yml {      - "\"q\" \\"^/}
	--test-- "[...]"   --assert did find yml {- name: "[BUILD] x"^/}
===end-group===

===start-group=== "Step options"
	base: [
		name: "T" nest: %t.nest
		on: [push [branches: [master]]]
		jobs: [
			windows [arch: [x86 x64]]
			linux   []
			macos   [arch: [x64 arm64] split: true]
		]
	]
	--test-- "only/skip"
		yml: gen append copy base [steps: [
			run "A" "echo a" only linux
			run "B" "echo b" skip [linux macos-x64]
		]]
		--assert 1 = length? collect [parse yml [any [thru "echo a" (keep 1)]]]
		--assert 2 = length? collect [parse yml [any [thru "echo b" (keep 1)]]]
		--assert did find yml "macos-arm64:^/"
	--test-- "@ARCH@ repeats step for each job's arch"
		yml: gen append copy base [steps: [lib "L @ARCH@" %cmake-l-@ARCH@  only windows]]
		--assert did find yml "run: ./siskin t.nest cmake-l-x86^/"
		--assert did find yml "run: ./siskin t.nest cmake-l-x64^/"
	--test-- "custom nest for lib"
		yml: gen append copy base [steps: [lib "L" %other.nest %cmake-l  only linux]]
		--assert did find yml "run: ./siskin other.nest cmake-l^/"
	--test-- "lib after cache is conditional"
		yml: gen append copy base [steps: [cache @foo  lib "L" %cmake-l]]
		--assert did find yml "if: steps.foo.outputs.cache-hit != 'true'^/"
	--test-- "build flags"
		yml: gen append copy base [steps: [
			build "B" %b-@OS@-@ARCH@.rebx "--x"  only linux
			build/plain "P" %p.rebx              only linux
		]]
		--assert did find yml "run: ./siskin t.nest --gzip --x b-linux-x64.rebx^/"
		--assert did find yml "run: ./siskin t.nest p.rebx^/"
	--test-- "build output"
		yml: gen append copy base [output: %out/ steps: [build "B" %b.rebx only linux]]
		--assert did find yml "run: ./siskin t.nest -o out/ --gzip b.rebx^/"
	--test-- "MSVC build output"
		yml: gen append copy base [steps: [
			build "B" %b.rebx only windows
			build/plain "C" %c.rebx only windows
		]]
		--assert did find yml "run: ./siskin t.nest -o build/ --msvc b.rebx^/"
		--assert did find yml "run: ./siskin t.nest c.rebx^/"
		yml: gen append copy base [output: %out/ steps: [build "B" %b.rebx only windows]]
		--assert did find yml "run: ./siskin t.nest -o out/ --msvc b.rebx^/"
	--test-- "build output file"
		yml: gen append copy base [steps: [
			build "B" %b-@ARCH@ %b-@OS@-@ARCH@.rebx only linux
			build "C" %c-@ARCH@ %c-@OS@-@ARCH@.rebx "--x" only windows
			build "D" %d.rebx "--y" only linux
		]]
		--assert did find yml "run: ./siskin t.nest -o build/b-linux-x64.rebx --gzip b-x64^/"
		--assert did find yml "run: ./siskin t.nest -o build/c-windows-x86.rebx --msvc --x c-x86^/"
		--assert did find yml "run: ./siskin t.nest --gzip --y d.rebx^/"
		yml: gen append copy base [output: %out/ steps: [build "B" %b %b.rebx only linux]]
		--assert did find yml "run: ./siskin t.nest -o out/b.rebx --gzip b^/"
	--test-- "@GZ@ follows the job's --gzip flag"
		yml: gen append copy base [steps: [upload %*.rebx@GZ@]]
		--assert did find yml "path: build/*.rebx^/"
		--assert did find yml "path: build/*.rebx.gz^/"
		--assert 1 = length? collect [parse yml [any [thru "path: build/*.rebx^/" (keep 1)]]]
		yml: gen [jobs: [linux [flags: "--x"] windows [flags: "--msvc --gzip"]] steps: [upload %*.rebx@GZ@]]
		--assert did find find yml "  linux:" "path: build/*.rebx^/"
		--assert did find find yml "  windows:" "path: build/*.rebx.gz^/"
	--test-- "upload without output"
		yml: gen append copy base [steps: [upload %*.rebx*]]
		--assert did find yml "path: build/*.rebx*^/"
	--test-- "x64 Siskin only in x64 macOS job with Siskin tests"
		yml: gen append copy base [steps: [test %t.r3]]
		--assert 1 = length? collect [parse yml [any [thru "name: siskin-x64" (keep 1)]]]
		--assert did find yml "run: ./siskin-x64 --script t.r3^/"
		yml: gen append copy base [steps: [test/exe %t [%a.r3]]]
		--assert not find yml "siskin-x64"
	--test-- "x86 Siskin for x86 tests"
		yml: gen append copy base [steps: [test %t.r3 only windows]]
		--assert did find yml "name: siskin-x86^/"
		--assert did find yml "        arch: x86^/"
		--assert did find yml "- name: ^"[TEST] t.r3 (x86)^"^/      run: ./siskin-x86 --script t.r3^/"
		--assert did find yml "- name: ^"[TEST] t.r3 (x64)^"^/      run: ./siskin --script t.r3^/"
	--test-- "no x86 Siskin when x86 tests are skipped"
		yml: gen append copy base [steps: [test %t.r3 only windows skip windows-x86]]
		--assert not find yml "siskin-x86"
		--assert not find yml "(x86)"
	--test-- "test with more scripts"
		yml: gen append copy base [steps: [test [%a.r3 %b.r3] "-v" only linux]]
		--assert did find yml "run: ./siskin --script a.r3 -v^/"
		--assert did find yml "run: ./siskin --script b.r3 -v^/"
	--test-- "shared test on Linux and macOS"
		yml: gen append copy base [steps: [test/shared %t.r3 "--shared" skip windows]]
		--assert did find yml "run: LD_LIBRARY_PATH=${{ env.SISKIN_INSTALL }}/shared/x64/lib ./siskin --script t.r3 --shared^/"
		--assert did find yml "run: DYLD_LIBRARY_PATH=${{ env.SISKIN_INSTALL }}/shared/arm64/lib ./siskin --script t.r3 --shared^/"
	--test-- "shared test on Windows uses pwsh"
		yml: gen append copy base [steps: [test/shared %t.r3 only windows]]
		--assert did find yml "shell: pwsh^/"
		--assert did find yml {$env:PATH = "${{ env.SISKIN_INSTALL }}\shared\x86\bin;$env:PATH"}
	--test-- "upload paths"
		yml: gen append copy base [output: %./ steps: [upload %a-*.@EXT@  upload/as "v" %./v.obu  only linux]]
		--assert did find yml "path: ./a-*.exe^/"
		--assert did find yml "name: T-v-${{github.run_id}}-linux^/"
		--assert did find yml "path: ./v.obu^/"
	--test-- "uses"
		yml: gen append copy base [steps: [
			uses "Sign" "some/action@v2" [token: "${{ secrets.T }}" wait: true dir: "./signed"] only linux
			uses "Plain" "some/other@v1" only linux
		]]
		--assert did find yml {- name: Sign^/      uses: some/action@v2^/      with:^/        token: ${{ secrets.T }}^/        wait: true^/        dir: ./signed^/}
		--assert did find yml {- name: Plain^/      uses: some/other@v1^/^/}
	--test-- "id and if modifiers"
		yml: gen append copy base [steps: [
			upload %a.rebx id @up only linux
			run "R" "echo" if "always()" id 'r only linux
			cache @foo id @bar only linux
		]]
		--assert did find yml {- id: up^/      uses: actions/upload-artifact@v6^/}
		--assert did find yml {- name: R^/      id: r^/      if: always()^/      run: echo^/}
		--assert did find yml {- name: Cache foo install^/      id: bar^/}
	--test-- "env modifier"
		yml: gen append copy base [steps: [
			test %t.r3 env [A: "${{ secrets.A }}" B: "b"] only linux
			run "R" "echo" if "always()" env [C: "c"] only linux
		]]
		--assert did find yml {- name: "[TEST] t.r3"^/      env:^/        A: ${{ secrets.A }}^/        B: b^/      run: ./siskin --script t.r3^/}
		--assert did find yml {- name: R^/      if: always()^/      env:^/        C: c^/      run: echo^/}
		--assert error? try [gen append copy base [steps: [run "R" "echo" env "x"]]]
	--test-- "ids must be lit-words or refs"
		--assert string? gen append copy base [steps: [cache 'foo run "R" "echo" id 'r]]
		--assert error? try [gen append copy base [steps: [cache foo]]]
		--assert error? try [gen append copy base [steps: [run "R" "echo" id r]]]
		--assert error? try [gen append copy base [steps: [cache "foo"]]]
	--test-- "id named like a keyword"
		yml: gen append copy base [steps: [cache @test  run "R" "echo" id @skip only linux]]
		--assert did find yml "id: test^/"
		--assert did find yml "id: skip^/"
	--test-- "no trailing whitespace"
		--assert not find gen load %opencv.reb " ^/"
	--test-- "unknown step"
		--assert error? try [gen append copy base [steps: [foo]]]
===end-group===

===start-group=== "Test host"
	spec: [
		name: "T"
		jobs: [linux [] macos [host: rebol arch: [x64 arm64]]]
		steps: [test %t.r3]
	]
	--test-- "Siskin host by default"
		yml: gen spec
		--assert did find yml "run: ./siskin --script t.r3^/"
		--assert did find yml "name: Set Siskin locations"
	--test-- "native arch by default"
		yml: gen [name: "T" jobs: [macos [] windows []] steps: [test %t.r3  build "B" %b-@OS@-@ARCH@]]
		--assert not find yml "siskin-x64"
		--assert did find yml "run: ./siskin --script t.r3^/"
		--assert did find yml " b-macos-arm64^/"
		--assert did find yml " b-windows-x64^/"
		yml: gen [name: "T" jobs: [macos [arch: x64]] steps: [test %t.r3]]
		--assert did find yml "run: ./siskin-x64 --script t.r3^/"
	--test-- "Rebol host per job"
		yml: find gen spec "  macos:"
		--assert did find yml "uses: oldes/install-rebol@latest^/"
		--assert did find yml "- name: ^"[TEST] t.r3^"^/      run: ./rebol3 t.r3^/"
		--assert not find yml "siskin"
		--assert not find yml "(x64)"
	--test-- "arm64 Rebol host on macOS"
		--assert did find yml "uses: oldes/install-rebol@latest^/      with:^/        arch: aarch64^/"
		yml: gen spec
		--assert not find copy/part find yml "  linux:" find yml "  macos:" "arch: aarch64"
	--test-- "Rebol host for all jobs"
		yml: gen append copy spec [host: 'rebol]
		--assert 2 = length? collect [parse yml [any [thru "./rebol3 t.r3" (keep 1)]]]
		--assert not find yml "siskin"
	--test-- "exact Rebol version"
		yml: gen append copy spec [host: 'rebol action-rebol: "oldes/install-rebol@v3.18.0"]
		--assert did find yml "uses: oldes/install-rebol@v3.18.0^/"
	--test-- "Siskin steps need Siskin host"
		--assert error? try [gen [host: 'rebol jobs: [linux []] steps: [build "B" %b]]]
		--assert error? try [gen [host: 'rebol jobs: [linux []] steps: [test/shared %t.r3]]]
		--assert string? gen [jobs: [linux [] macos [host: rebol]] steps: [build "B" %b only linux]]
	--test-- "unknown host"
		--assert error? try [gen [host: 'foo jobs: [linux []]]]
===end-group===

===start-group=== "Sign"
	sbase: [name: "T" nest: %t.nest on: [push]]
	sgen: func [spec][gen append copy/deep sbase spec]
	--test-- "no sign: no sign job, no outputs, no default id"
		yml: sgen [jobs: [windows []] steps: [upload/as "unsigned" %*.rebx id 'up  upload %*.rebx*]]
		--assert not find yml "-sign:"
		--assert not find yml "outputs:"
		--assert not find yml "upload-unsigned"
		--assert did find yml "- id: up^/"
	--test-- "default upload id and job output"
		yml: sgen [jobs: [windows []] steps: [
			upload %*.rebx
			sign [project-slug: other signing-policy-slug: release]
		]]
		--assert did find yml "- id: upload-unsigned"
		--assert did find yml "    outputs:^/      artifact-id: ${{ steps.upload-unsigned.outputs.artifact-id }}^/"
		--assert did find yml "  windows-sign:^/    needs: windows^/"
		--assert did find yml "github-artifact-id: ${{ needs.windows.outputs.artifact-id }}"
		--assert did find yml "path: ./signed/*.rebx^/"
	--test-- "sign inputs override defaults"
		--assert did find yml "project-slug: other^/"
		--assert did find yml "signing-policy-slug: release^/"
		--assert not find yml "vars.SIGNPATH_PROJECT_SLUG"
		--assert did find yml "api-token: ${{ secrets.SIGNPATH_API_TOKEN }}^/"
	--test-- "upload with own id"
		yml: sgen [jobs: [windows []] steps: [upload %*.rebx id @up  sign []]]
		--assert did find yml "artifact-id: ${{ steps.up.outputs.artifact-id }}"
		--assert not find yml "upload-unsigned"
	--test-- "split jobs get own sign jobs; defaults stay unchanged"
		yml: sgen [jobs: [windows [arch: [x64 x86] split: yes]] steps: [upload %*.rebx  sign [project-slug: other]]]
		--assert did find yml "  windows-x64-sign:^/    needs: windows-x64^/"
		--assert did find yml "  windows-x86-sign:^/    needs: windows-x86^/"
		--assert 3 = length? split yml "github-artifact-id:"
		yml: sgen [jobs: [windows []] steps: [upload %*.rebx  sign []]]
		--assert did find yml "project-slug: ${{ vars.SIGNPATH_PROJECT_SLUG }}^/"
	--test-- "only the last upload before sign is signed"
		yml: sgen [jobs: [windows []] steps: [
			upload/as "a" %*.txt
			upload/as "b" %*.rebx
			sign []
			upload/as "c" %*.zip
		]]
		--assert did find yml "- id: upload-unsigned^/      uses: actions/upload-artifact@v6^/      with:^/        name: T-b-"
		--assert 2 = length? split yml "id: upload-unsigned"
	--test-- "sign limited by only"
		yml: sgen [jobs: [windows [] linux []] steps: [upload %*.rebx  sign [] only windows]]
		--assert not find yml "linux-sign:"
		--assert 2 = length? split yml "outputs:"
	--test-- "sign job settings"
		yml: sgen [sign-runs-on: "windows-latest" jobs: [windows []] steps: [upload %*.rebx  sign []]]
		--assert did find yml "    if: github.event_name != 'pull_request'^/    runs-on: windows-latest^/"
		--assert did find yml "uses: signpath/github-action-submit-signing-request@v2^/"
		--assert did find yml "name: T-signed-${{github.run_id}}-windows^/"
	--test-- "uploads overwrite (re-runs keep the run_id)"
		yml: sgen [jobs: [windows []] steps: [upload/as "x" %*.txt  upload %*.rebx  sign []]]
		--assert 4 = length? split yml "overwrite: true"
		--assert did find yml "        path: ./signed/*.rebx^/        overwrite: true^/"
	--test-- "sign without upload fails"
		--assert error? try [sgen [jobs: [windows []] steps: [sign []]]]
	--test-- "Rebol host"
		yml: sgen [host: 'rebol jobs: [linux []] steps: [upload %*.r3  sign []]]
		--assert did find yml "  linux-sign:^/"
===end-group===

===start-group=== "Command line"
	r3:     to-local-file system/options/boot
	script: to-local-file clean-path %../make-workflow.r3
	here:   what-dir
	run: func [dir arg /local out][
		out: copy ""
		call/shell/wait/output ajoin [
			"cd " to-local-file dir " && " r3 " -s " script SP arg
		] out
		out
	]
	expected: read/string %expected/opencv.yml
	--test-- "spec name"
		delete-dir %workflows/
		--assert did find run here "opencv" "Generated:"
		--assert expected = read/string %workflows/opencv.yml
	--test-- "relative path with suffix (from the start directory)"
		delete-dir %workflows/
		--assert did find run here/.. "tests/opencv.reb" "Generated:"
		--assert expected = read/string %workflows/opencv.yml
	--test-- "absolute path in OS format"
		delete-dir %workflows/
		--assert did find run %/ to-local-file clean-path %opencv.reb "Generated:"
		--assert expected = read/string %workflows/opencv.yml
	--test-- "missing spec"
		--assert did find run here "missing" "cannot open"
	delete-dir %workflows/
===end-group===

print ["^/Passed:" passed "Failed:" failed]
if failed > 0 [quit/return 1]
