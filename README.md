# h0-jq

**A 340 KB zero-dependency full `jq` engine + zero-DOM 64-bit SWAR fast path written in pure [H0](https://github.com/h0lang/h0) — 6.7× smaller than `jq 1.7.1`, zero LLVM/GCC/libc/Oniguruma, and up to 6.0× faster on SWAR workloads.**

[![h0-jq CI](https://github.com/h0lang/h0-jq/actions/workflows/ci.yml/badge.svg)](https://github.com/h0lang/h0-jq/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/h0lang/h0-jq?label=release)](https://github.com/h0lang/h0-jq/releases/latest)
[![Built with H0](https://img.shields.io/badge/built%20with-H0%20Tape-ff4e7f)](https://h0lang.com)
[![License](https://img.shields.io/badge/license-Apache%202.0-blue)](LICENSE)

`h0-jq v0.2.0` combines a **two-tier hybrid architecture** in a single **340 KB static Linux PIE** (or **337 KB hardened Windows PE64**) executable with zero external dependencies:

1. **Tier-1 Zero-DOM 64-bit SWAR Fast Path:** In-place 64-bit SWAR scanner for `--validate`, `-c .`, and simple read-only path queries — up to **6.0× faster than `jq 1.7.1`** at **6.89 MB peak RSS** on a 6.81 MiB JSON file.
2. **Tier-2 Full `jq` Language Engine:** Demand-paged 64 MiB value arena, full recursive-descent `jq` AST parser, multi-output streaming evaluator, lexical closures & recursive `def`, path/update engine, 75+ standard builtins, 9 formatters (`@text`..`@base64d`), and a pure-H0 regex engine (no Oniguruma!) — verified against **`jq 1.7.1` across 73 byte-for-byte equivalence tests**.

> Prebuilt Linux x64 Static PIE and Windows x64 High-Entropy ASLR binaries are attached to [GitHub Releases](https://github.com/h0lang/h0-jq/releases/latest).

---

## Full `jq` Language Coverage (`v0.2.0`)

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
- `src/jq-parse.h0` — Full `jq` lexer & recursive-descent AST parser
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

Before opening a pull request, use the compiler revision pinned in [CI](.github/workflows/ci.yml) to reproduce the build. Linux CI runs the jq equivalence suite and benchmark smoke test. Windows CI builds and runs the native functional checks. The [merge snapshot workflow](.github/workflows/ai-snapshot-ci.yml) runs these checks against the exact proposed merge commit.

## License

Apache 2.0 — part of the [Project H0](https://h0lang.com) native ecosystem.
