# make-workflow.r3

Generates GitHub Actions workflow files for [Siskin](https://github.com/Oldes/Siskin)
based projects (Rebol itself and its extensions) from a short Rebol spec.

```sh
r3 make-workflow.r3 main                 ;; reads ./main.reb, writes ./workflows/main.yml
r3 make-workflow.r3 path/to/opencv.reb   ;; writes path/to/workflows/opencv.yml
r3 make-workflow.r3 C:\Users\oldes\Downloads\make-workflow\tests\opencv.reb
```

The argument is a spec name or a path to a spec file (also in the OS format; `.reb` is
added when there is no suffix). Relative paths are resolved from the current directory.
The result is written into the `workflows/` directory next to the spec file, which is
created when missing. When run from the `.github` directory, `main` produces
`.github/workflows/main.yml`.
When included using `do %make-workflow.r3`, it only defines the `make-workflow` function:

```rebol
yaml: make-workflow load %main.reb
```

## Spec overview

```rebol
Rebol [purpose: "Rebol-OpenCV CI workflow"]

name: "Rebol-OpenCV CI"
nest: %Rebol-OpenCV.nest
on: [
	push         [branches: [master] paths: [%src/** %test.r3 %Rebol-OpenCV.nest]]
	pull_request [branches: [master]]
]
jobs: [
	windows [runs-on: windows-2022]
	linux   []
	macos   [arch: [x64 arm64] split: true if-rule: manual]
]
steps: [
	cache  @opencv "opencv-5.0.0"
	lib    "OpenCV static libraries" %cmake-opencv-static-@ARCH@
	build  "Rebol OpenCV static extension" %opencv-static-@OS@-@ARCH@.rebx
	test   %test.r3
	upload %*.rebx*
]
```

The top level of the spec is evaluated (it is a normal object spec). The `on`, `jobs`
and `steps` blocks are dialects and are **not** evaluated.

| Key               | Default                            | Description                                  |
|-------------------|------------------------------------|----------------------------------------------|
| `name`            | `"CI"`                             | Workflow name; also used in artifact names   |
| `nest`            | `none`                             | Nest file used by `lib`, `build` and `cache` |
| `output`          | `none`                             | Output directory for `build` and `upload` (none: Siskin's default `build/`) |
| `on`              | `[push pull_request [branches: [master]]]` | Triggers                             |
| `ignore`          | `[%**.md %LICENSE* %.gitignore %.gitattributes %.editorconfig]` | Files whose changes don't trigger push/pull_request runs |
| `jobs`            | `[]`                               | Jobs (see below)                             |
| `steps`           | `[]`                               | Steps shared by all jobs (see below)         |
| `action-checkout` | `"actions/checkout@v5"`            |                                              |
| `action-upload`   | `"actions/upload-artifact@v6"`     |                                              |
| `action-cache`    | `"actions/cache@v5"`               |                                              |
| `host`            | `'siskin`                          | Test host: `'siskin` or `'rebol` (see below) |
| `action-siskin`   | `"oldes/install-siskin@latest"`    | `@latest` or an exact version, e.g. `@v0.23.6` |
| `action-rebol`    | `"oldes/install-rebol@latest"`     | `@latest` or an exact version, e.g. `@v3.18.0` |
| `action-sign`     | `"signpath/github-action-submit-signing-request@v2"` | Action used by `sign` |
| `sign-runs-on`    | `"ubuntu-latest"`                  | Runner of the sign jobs |
| `sign-inputs`     | SignPath `api-token`, `organization-id`, `project-slug` (from secrets/vars), `wait-for-completion: true` | Inputs of every `sign` step |

## Triggers (`on`)

An event name is followed by a block of settings. Several event names before one
block share it. An event without a block is emitted without settings.

```rebol
on: [
	push pull_request [
		branches: [master]
		paths: [%make/** %src/** "!src/tests/**"]
	]
]
```

Each setting is emitted as a YAML list. Values are quoted automatically when YAML
requires it (for example `"!src/tests/**"` or `"**.js"`).
`workflow_dispatch` (manual run) is always added.

A `push` or `pull_request` event without its own `paths` or `paths-ignore` gets
`paths-ignore` with the `ignore` files, so editing only README (or other Markdown files,
the license, Git or editor settings) does not start a run. GitHub does not allow both `paths` and
`paths-ignore` for one event; an event with `paths` runs only for the listed paths anyway.
Set `ignore: []` to disable it.

## Jobs

```rebol
jobs: [
	<job-id> [<setting>: <value> ...]
]
```

The job id is also the OS name (`windows`, `linux` or `macos`) unless `os:` is given.
Settings are not evaluated, so words stay words (`runs-on: windows-2022`).

| Setting       | Description |
|---------------|-------------|
| `os`          | OS when the job id is not an OS name |
| `runs-on`     | Runner image |
| `arch`        | Word or block of architectures (default: `native`, so `arm64` on macOS) |
| `split`       | `true` creates one job per arch, named `<job-id>-<arch>` |
| `host`        | Test host of the job (overrides the top-level `host`) |
| `if-rule`     | Job condition string, or `manual` (only on manual dispatch or re-run) |
| `comment`     | Text emitted as a comment banner above the job (`^/` for more lines) |
| `flags`       | Siskin flags used by `build` |
| `ext`         | Value of `@EXT@` |
| `install`     | Install command template (`@PKGS@` is replaced by the packages) |
| `lib-dir`     | Library directory used by `test/shared` |
| `lib-var`     | Library path variable used by `test/shared` (`PATH` with pwsh when none) |
| `native`      | Runner's architecture (Siskin tests of other archs use `siskin-<arch>`) |
| `host-arch`   | `arch` input for the install-siskin or install-rebol action |

Per-OS defaults:

| Setting   | windows | linux | macos |
|-----------|---------|-------|-------|
| `runs-on` | `windows-latest` | `ubuntu-latest` | `macos-latest` |
| `flags`   | `--msvc` | `--gzip` | `--gzip` |
| `ext`     | `exe` | `gz` | `gz` |
| `install` | `choco install @PKGS@ --no-progress` | `sudo apt-get update && sudo apt-get install -y @PKGS@` | `brew install @PKGS@` |
| `lib-dir` | `${{ env.SISKIN_INSTALL }}\shared\@ARCH@\bin` | `${{ env.SISKIN_INSTALL }}/shared/@ARCH@/lib` | `${{ env.SISKIN_INSTALL }}/shared/@ARCH@/lib` |
| `lib-var` | | `LD_LIBRARY_PATH` | `DYLD_LIBRARY_PATH` |
| `native`  | `x64` | `x64` | `arm64` |
| `host-arch`   | | | `aarch64` |

## Test host

With the default `'siskin` host, every job starts with these steps: *Checkout repository*,
*Install Siskin Builder* and *Set Siskin locations* (`SISKIN_TEMP`, `SISKIN_INSTALL`,
`REBOL_MODULES_DIR`). Siskin contains Rebol/Core, so `test` runs scripts with it
(`./siskin --script`). That is also the way to test with a not yet released Rebol version
used to build Siskin.

Projects without a build step (pure Rebol modules) may use the `'rebol` host instead. The
job then starts with *Checkout repository* and *Install Rebol* only, and `test` runs
`./rebol3 <script>`. The `lib`, `build`, `cache` and `test/shared` steps require the
Siskin host. The host may also be set per job, so both hosts can be used in one workflow.

```rebol
name: "Rebol-EBML CI"
host: 'rebol
on: [
	push [branches: [master] paths: [%ci-test.r3 %ebml.reb %.github/workflows/main.yml]]
	pull_request [branches: [master]]
]
jobs: [windows [] linux [] macos []]
steps: [test %ci-test.r3]
```

## Steps

The `steps` block is used for every job. Steps are emitted in order, separated by an
empty line.

### Variables

String and file arguments may contain these variables:

| Variable | Value |
|----------|-------|
| `@OS@`   | Job's OS (`windows`, `linux`, `macos`) |
| `@ARCH@` | Architecture (`x86`, `x64`, `arm64`...) |
| `@EXT@`  | Job's `ext` |
| `@GZ@`   | `.gz` when the job's `flags` contain `--gzip`, else empty (e.g. `upload %*.rebx@GZ@`) |
| `@JOB@`  | Job id |
| `@NAME@` | Workflow name |

A step that uses `@ARCH@` is repeated for each architecture of the job (in a split job
there is just one). Other steps are emitted once.

Values containing `@` must be written as `file!` or `string!`. A word like
`cmake-lib-@ARCH@` is not valid Rebol syntax (it is read as an invalid email).

### Commands

| Step | Emits |
|------|-------|
| `install ["title"] [pkgs]` | The OS-specific install command |
| `cache @id ["key-prefix"]` | `actions/cache` of `SISKIN_INSTALL`, keyed by the prefix (default `id`), OS, job and hash of the nest file |
| `lib "title" [%nest] target` | `./siskin <nest> <target>`. After a `cache` step it runs only on a cache miss |
| `build "title" target [%file] ["flags"]` | `./siskin <nest> [-o <output>[file]] <job flags> [flags] <target>` (`-o` when `output` or `file` is set; MSVC builds get `-o build/`, as they don't end there by default) |
| `build/plain "title" target [%file] ["flags"]` | Same as `build`, without the job's default flags |
| `test script ["args"]` | `./siskin --script <script> [args]` (`./rebol3 <script> [args]` with the Rebol host) |
| `test/exe target script ["args"]` | `./<target> -s <script> [args]` (runs a built executable) |
| `test/shared script ["args"]` | Same as `test`, with `lib-dir` added to the library path |
| `upload path` | `actions/upload-artifact` named `<name>-${{github.run_id}}-<job>` |
| `upload/as "suffix" path` | Same, named `<name>-<suffix>-${{github.run_id}}-<job>` |
| `run "title" "command"` | A custom command (a multi-line string becomes a YAML block) |
| `uses "title" "owner/action@ref" [inputs]` | Any other action; the optional block gives its `with:` inputs |
| `sign [inputs]` | Signs the artifact of the last `upload` before it with SignPath, in a separate job (see below) |

The optional `%file` names the build result, so one OS-agnostic nest target can produce
OS specific files: `build "Extension @ARCH@" %brotli-@ARCH@ %brotli-@OS@-@ARCH@.rebx` gives
`-o build/brotli-windows-x64.rebx ... brotli-x64`.

A `test` script may also be a block of scripts; one step is emitted for each of them.

Every upload has `overwrite: true`: re-running a job keeps the run's `run_id`, so the
artifact name already exists and the upload would otherwise fail.

An `upload` path is relative to `output` (or `build/` when not set)
unless it starts with `./`, `/` or `$`.

With the Siskin host, a test (`test`, `test/shared`) is repeated for each arch of the job and must run
on a Siskin of the tested arch. For an arch other than the runner's `native` one
(x86 on Windows, x64 on an arm64 macOS runner), the job also installs Siskin for
that arch as `siskin-<arch>` (install-siskin `arch`: `x86`, `x86_64`, `aarch64`)
and the test runs with it. Archs excluded by `only`/`skip` install nothing.
In a job with more archs, the arch is added to the test name: `[TEST] test.r3 (x86)`.

### Signing

`sign` adds a job `<job>-sign` that runs after the job (`needs:`), signs the artifact of
the last `upload` before the `sign` step and uploads the result as
`<name>-signed-${{github.run_id}}-<job>`. Signing runs in its own job, because SignPath
sometimes didn't find an artifact uploaded in the same job.

- The signed upload gets the id `upload-unsigned` unless it has its own `id`, and the job
  passes its `artifact-id` to the sign job as an output.
- The step's block adds inputs to `sign-inputs` or overrides them, e.g.
  `sign [signing-policy-slug: "test-signing" artifact-configuration-slug: "windows-rebx"]`.
- The sign job runs only for events other than `pull_request` (signing secrets are not
  available to pull requests from forks).
- `sign` without a preceding `upload` in the job is an error.

```rebol
upload/as "unsigned" %*.rebx only windows
sign [
	signing-policy-slug:         "test-signing"
	artifact-configuration-slug: "windows-rebx"
] only windows
```

### Modifiers

Any step may be followed by these modifiers:

| Modifier | Description |
|----------|-------------|
| `only names` | Emit only for the given names |
| `skip names` | Do not emit for the given names |
| `shell word` | Step's shell (for example `bash` or `pwsh`) |
| `if "condition"` | Step's condition |
| `id @name` | Step's id, so later steps can use its outputs (`${{ steps.<name>.outputs... }}`) |
| `env [NAME: "value" ...]` | Step's environment variables, e.g. `env [TOKEN: "${{ secrets.TOKEN }}"]` |

Step ids (of `cache` and the `id` modifier) are written as a `ref!` (`@brotli`) or a
`lit-word!` (`'brotli`), so they can't be confused with the dialect's keywords; a plain word
is an error.

`names` is a word or a block of words matched against the OS (`linux`), the job id
(`macos-x64`) and OS with arch (`windows-x86`).

```rebol
install "For serial port test" [socat] only linux
test/exe %rebol3-bulk-@OS@-@ARCH@ %./src/tests/run-tests.r3 skip [windows-x86 macos-arm64]
run "Add NASM to PATH" {echo "C:\Program Files\NASM" >> $env:GITHUB_PATH} only windows
build/plain "Shared extension (clang)" %opencv-shared-@OS@-@ARCH@.rebx only windows
upload/as "unsigned" %*.rebx only windows id @upload-unsigned
uses "Sign with SignPath" "signpath/github-action-submit-signing-request@v2" [
	github-artifact-id: "${{ steps.upload-unsigned.outputs.artifact-id }}"
	output-artifact-directory: "./signed"
] only windows if "github.event_name != 'pull_request'"
```

## Examples and tests

`tests/` contains specs for Rebol (`rebol.reb`), Rebol-OpenCV (`opencv.reb`),
Rebol-AOMedia (`aomedia.reb`) and Rebol-EBML (`ebml.reb`), with the expected output
in `tests/expected/`.

```sh
cd tests && r3 -s test-make-workflow.r3
```
