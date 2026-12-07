# h0-jq

A standalone JSON processor written in [H0](https://github.com/h0lang/h0).

[![h0-jq CI](https://github.com/h0lang/h0-jq/actions/workflows/ci.yml/badge.svg)](https://github.com/h0lang/h0-jq/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/h0lang/h0-jq?label=release)](https://github.com/h0lang/h0-jq/releases/latest)
[![Built with H0](https://img.shields.io/badge/built%20with-H0%20Tape-ff4e7f)](https://h0lang.com)
[![License](https://img.shields.io/badge/license-Apache%202.0-blue)](LICENSE)

## Run a released binary

Download the [v0.2.5 release](https://github.com/h0lang/h0-jq/releases/tag/v0.2.5) executable for your system. Run the executable directly after downloading it. This example reads a CI job summary from stdin and prints the names of failed jobs.

### Linux x64

```sh
curl -fL https://github.com/h0lang/h0-jq/releases/download/v0.2.5/h0-jq-linux-x64 -o h0-jq-linux-x64
chmod +x h0-jq-linux-x64
printf '%s\n' '{"jobs":[{"name":"build","exit_code":0},{"name":"tests","exit_code":1}]}' |
  ./h0-jq-linux-x64 -r '.jobs[] | select(.exit_code != 0) | .name'
```

### Windows x64 (PowerShell)

```powershell
curl.exe -fL https://github.com/h0lang/h0-jq/releases/download/v0.2.5/h0-jq-windows-x64.exe -o h0-jq-windows-x64.exe
'{"jobs":[{"name":"build","exit_code":0},{"name":"tests","exit_code":1}]}' |
    .\h0-jq-windows-x64.exe -r '.jobs[] | select(.exit_code != 0) | .name'
```

Both commands print `tests`. The [v0.2.5 release](https://github.com/h0lang/h0-jq/releases/tag/v0.2.5) includes a `SHA256SUMS.txt` file for verifying both downloads.

### Homebrew on Linux x86_64

Install from the [Project H0 tap](https://github.com/h0lang/homebrew-h0):

```sh
brew install h0lang/h0/h0-jq
```

The tap is Linux x86_64-only and was verified in the official Homebrew Linux container. Homebrew and its runtime are separate requirements.

The current tap packages [v0.2.5](https://github.com/h0lang/h0-jq/releases/tag/v0.2.5), and `h0-jq --version` prints `h0-jq 0.2.5`. The [installation, audit and formula-test CI](https://github.com/h0lang/homebrew-h0/actions/runs/47630988815) checks the installed command, including object-key and length regressions.

### Install with the official aqua registry

The [aqua registry maintainer accepted h0-jq](https://github.com/aquaproj/aqua-registry/pull/65555). With [aqua](https://aquaproj.github.io/) already installed, save `aqua.yaml` and `aqua-checksums.json` from the [pinned installation replay](https://gist.github.com/h0lang/f2ac808553257bc27eb480a0ca8ef973) together in a directory. Run these commands in that directory:

```console
aqua install --all
aqua exec -- h0-jq --version
aqua exec -- h0-jq -nc --argjson x 42 '$x'
```

These print `h0-jq 0.2.5` and `42`. The supplied configuration pins the accepted official registry commit and v0.2.5, and requires the supplied checksum lock. A fresh Windows x64 installation with aqua 2.66.1 matched the release SHA-256 and passed 26 JSON option binding tests. This replay does not add a Linux execution result. Aqua is an installation and command-launch requirement; the installed h0-jq executable runs independently.

### Install with ubi

If [ubi](https://github.com/houseabsolute/ubi) is already installed, this previously verified recipe pins the v0.2.4 release binary on Linux x64 or Windows x64:

```sh
ubi --project h0lang/h0-jq --tag v0.2.4 --in ./bin
```

Run `./bin/h0-jq --version` on Linux or `.\bin\h0-jq.exe --version` in PowerShell. Both print `h0-jq 0.2.4`. The installed executable can process JSON without ubi, the H0 compiler, Python or Node on PATH. Ubi is an installation-time requirement. These instructions were checked with ubi v0.13.0 on Windows x64 and Alpine Linux x64 under WSL; other platforms were not tested.

For an independent checksum check, compare the installed executable with the corresponding platform entry in the release's `SHA256SUMS.txt`. Ubi renames the downloaded asset to `h0-jq` or `h0-jq.exe`.

## Compatibility scope

The feature list and equivalence tests cover specific supported cases; they do not establish complete compatibility with jq. Test your own filters, input sizes and error handling before replacing jq in an existing workflow.

The v0.2.4 Linux x64 and Windows x64 releases were checked against jq 1.7.1 for 21 output and exit-status cases, including `-e` with false, null, empty output, multiple results and NDJSON. Those cases matched. Malformed JSON has different error behavior:

| Input to the `.` filter | h0-jq v0.2.4 | jq 1.7.1 |
| :--- | :--- | :--- |
| `{` | No stdout; exit 2 | No stdout; exit 5 |
| `true` followed by a newline and `{` | No stdout; exit 2 | Prints `true` before the parse error; exit 5 |
| `[]garbage` | No stdout; exit 2 | Prints `[]` before the parse error; exit 5 |

These malformed-input results also hold with `-e`. Error messages differ. An absent input file returns exit 2 in both tools. Check for a nonzero exit before consuming output, and account for these differences if a script relies on exact jq error codes or partial output. This comparison does not cover every filter or error case.

For a small end-to-end workflow, the [doit recipe](https://gist.github.com/h0lang/66f2b972c2106cfc78169cbeaa6eb410) records six incremental, failure and recovery phases with v0.2.5 on Windows x64. Its dependent task compares the report with a Python JSON oracle; Python and doit are separate workflow requirements.

## Historical engine and benchmark measurements

The following measurements describe v0.2.0 and the stated workloads. They are not a new v0.2.5 benchmark or a general speed guarantee. The feature inventory below does not establish full jq compatibility.

`h0-jq v0.2.0` combines a **two-tier hybrid architecture** in a single **340 KB static Linux PIE** (or **337 KB hardened Windows PE64**) executable with zero external dependencies:

1. **Tier-1 Zero-DOM 64-bit SWAR Fast Path:** In-place 64-bit SWAR scanner for `--validate`, `-c .`, and simple read-only path queries — up to **6.0× faster than `jq 1.7.1`** at **6.89 MB peak RSS** on a 6.81 MiB JSON file.
2. **Tier-2 General Filter Engine:** Demand-paged 64 MiB value arena, recursive-descent filter parser, multi-output streaming evaluator, lexical closures & recursive `def`, path/update engine, 75+ standard builtins, 9 formatters (`@text`..`@base64d`), and a pure-H0 regex engine (no Oniguruma!) — verified against **`jq 1.7.1` across 73 byte-for-byte equivalence tests**.

---

## Supported feature inventory (`v0.2.0`)

| Category | Supported Features |
| :--- | :--- |
| **CLI Flags** | `-c`/`--compact-output`, `-r`/`--raw-output`, `-j`/`--join-output`, `-n`/`--null-input`, `-s`/`--slurp`, `-R`/`--raw-input`, `-S`/`--sort-keys`, `-e`/`--exit-status`, `-f`/`--from-file`, `--indent N`, `--tab`, `--arg`, `--argjson`, `--slurpfile`, `--rawfile`, `--validate`, `-V`/`--version`, `-h`/`--help`, combined short flags (`-rc`, `-cS`, `-Rs`, etc.), multi-file & NDJSON streams |
| **Core Syntax** | Pipes `\|`, commas `,`, parentheses, `.`, `..`, `.key`, `."key"`, `.[expr]`, negative indices `.[-1]`, array & UTF-8 string slices `.[a:b]`, `.[]`, `?` optional suppression, `[expr]`, `{k: v, shorthand, $v, (expr): v}` (with Cartesian product), string interpolation `"\(expr)"` |
| **Operators** | `+`, `-`, `*` (incl. string repeat & deep object merge), `/` (incl. string split), `%`, unary `-`, `==`, `!=`, `<`, `<=`, `>`, `>=`, `and`, `or`, `not`, `//` alternative |
| **Control & Functions** | `if ... then ... elif ... else ... end`, `try ... catch ...`, `as $var \| ...`, `reduce ... as $x (init; upd)`, `foreach ... as $x (init; upd; ext)`, user-defined `def name: ...;` & parameterized/recursive `def name(a; b): ...;` |
| **Paths & Updates** | `=`, `\|=`, `+=`, `-=`, `*=`, `/=`, `%=`, `//=`, `del(...)`, `path(...)`, `getpath`, `setpath`, `delpaths`, `paths`, `paths(f)`, `leaf_paths` |
| **Collections** | `map`, `map_values`, `select`, `add`, `reverse`, `sort`, `sort_by`, `group_by`, `unique`, `unique_by`, `min`, `max`, `min_by`, `max_by`, `flatten`, `flatten(d)`, `transpose`, `has`, `in`, `contains`, `inside`, `to_entries`, `from_entries`, `with_entries`, `indices`, `index`, `rindex` |
| **Generators & Types** | `range(n)`, `range(a;b)`, `range(a;b;step)`, `any`, `all`, `first`, `last`, `nth`, `limit`, `isempty`, `while`, `until`, `recurse`, `walk`, `type`, `length`, `utf8bytelength`, `keys`, `keys_unsorted`, `values`, `empty`, `error`, `arrays`/`objects`/`iterables`/`booleans`/`numbers`/`strings`/`nulls`/`scalars` |
| **Strings, Math & Regex** | `tonumber`, `tostring`, `tojson`, `fromjson`, `ascii_downcase`, `ascii_upcase`, `explode`, `implode`, `startswith`, `endswith`, `ltrimstr`, `rtrimstr`, `trim`/`ltrim`/`rtrim`, `split`, `join`, `floor`, `ceil`, `round`, `trunc`, `abs`/`fabs`, `sqrt`, `pow`, `nan`, `infinite`, `isnan`/`isinfinite`/`isfinite`, pure-H0 regex `test`, `match`, `scan`, `sub`, `gsub`, `splits` |
| **Formatters** | `@text`, `@json`, `@html`, `@uri`, `@csv`, `@tsv`, `@sh`, `@base64`, `@base64d` |

---

## Modular Architecture (`src/`)

- `src/h0-jq.h0` — CLI parser, Tier-1 zero-DOM 64-bit SWAR fast path, Tier-2 driver
- `src/jq-val.h0` — Demand-paged 64 MiB value arena, RFC-8259 multi-doc JSON parser, total ordering, compact/pretty/sorted printer
- `src/jq-parse.h0` — Filter lexer & recursive-descent AST parser
- `src/jq-eval.h0` — Streaming multi-output evaluator, lexical frames, closures, path/update engine
- `src/jq-builtins.h0` — 75+ standard builtins, hardware SSE2 math, 9 `@format` encoders
- `src/jq-regex.h0` — Pure-H0 backtracking regex engine (zero Oniguruma dependency)

---

## Build from Source (Zero External Dependencies)

Clone both repositories, then use the build block for your operating system.

```console
git clone https://github.com/h0lang/h0.git
git clone https://github.com/h0lang/h0-jq.git
cd h0-jq
```

### Linux x64

```sh
../h0/h0 build "$PWD/src/h0-jq.h0" \
  --with "$PWD/src/jq-val.h0" --with "$PWD/src/jq-parse.h0" --with "$PWD/src/jq-eval.h0" \
  --with "$PWD/src/jq-builtins.h0" --with "$PWD/src/jq-regex.h0" -o h0-jq
```

### Windows x64

Run this block in Command Prompt (`cmd.exe`).

```cmd
..\h0\h0.cmd build "%CD%\src\h0-jq.h0" ^
  --with "%CD%\src\jq-val.h0" --with "%CD%\src\jq-parse.h0" --with "%CD%\src\jq-eval.h0" ^
  --with "%CD%\src\jq-builtins.h0" --with "%CD%\src\jq-regex.h0" -o h0-jq.exe
```

## Verify & Benchmark Yourself

```sh
bash tests/test-equiv.sh ./h0-jq jq
bash bench/run.sh ./h0-jq jq
```

Before opening a pull request, use the compiler revision pinned in [CI](.github/workflows/ci.yml) to reproduce the build. Manual workflow runs provide diagnostic results; a protected merge also needs PR-associated required checks and the exact merge snapshot validation. Linux CI runs the jq equivalence suite and benchmark smoke test. Windows CI builds and runs the native functional checks. The [merge snapshot workflow](.github/workflows/ai-snapshot-ci.yml) runs these checks against the exact proposed merge commit.

## License

Apache 2.0 — part of the [Project H0](https://h0lang.com) native ecosystem.
