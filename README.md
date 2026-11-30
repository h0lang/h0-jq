# h0-jq

**A 43.8 KB zero-dependency, zero-DOM 64-bit SWAR JSON query, minifier & validator written in pure [H0](https://github.com/h0lang/h0) — up to 6.3× faster than `jq 1.7.1` and 51.8× smaller.**

[![h0-jq CI](https://github.com/h0lang/h0-jq/actions/workflows/ci.yml/badge.svg)](https://github.com/h0lang/h0-jq/actions/workflows/ci.yml)
[![Built with H0](https://img.shields.io/badge/built%20with-H0%20Tape-ff4e7f)](https://h0lang.com)
[![License](https://img.shields.io/badge/license-Apache%202.0-blue)](LICENSE)

`h0-jq` never builds a heap-allocated DOM tree. Instead, it combines an in-place **64-bit SWAR string scanner** (scanning 8 bytes per loop iteration) with an **O(1)-memory streaming skip-parser** (`src/h0-jq.h0`, ~6 KB of H0 Tape), compiling with **zero external dependencies** (no LLVM, GCC, libc, or oniguruma) into a single **43.8 KB static Linux ELF64** or **53.0 KB Windows PE** executable.

---

## Measured Benchmarks (6.81 MiB JSON · 30,000 Objects · Debian Linux x86-64)

All 17 equivalence test cases (`tests/test-equiv.sh`) match **`jq 1.7.1` byte-for-byte** (including UTF-8, escaped strings, nested paths, streaming projection, missing keys, and invalid-JSON rejection).

| Workload (6.81 MiB JSON) | **h0-jq** (43.8 KB ELF) | `jq 1.7.1` (2,265 KB) | Node.js v22 (V8) | Python 3.9 (`_json`) |
| --- | ---: | ---: | ---: | ---: |
| **Minify (`-c .`)** | **127.3 ms** *(53.5 MiB/s)* | 648.2 ms *(5.09× slower)* | 643.9 ms *(5.06×)* | 1,120.7 ms *(8.80×)* |
| **Validate (`--validate`)** | **241.6 ms** *(28.2 MiB/s)* | 960.2 ms *(3.97× slower)* | 710.7 ms *(2.94×)* | 550.2 ms *(2.28×)* |
| **Tail key (`.footer.checksum`)** | **160.0 ms** *(42.5 MiB/s)* | 968.6 ms *(6.05× slower)* | 558.5 ms *(3.49×)* | 659.9 ms *(4.12×)* |
| **Indexed lookup (`.items[25000].name`)** | **151.6 ms** *(44.9 MiB/s)* | 954.3 ms *(6.30× slower)* | 557.2 ms *(3.68×)* | 479.7 ms *(3.16×)* |
| **Stream projection (`-r '.items[].name'`, 30k lines)** | **410.8 ms** *(16.6 MiB/s)* | 881.0 ms *(2.14× slower)* | 546.2 ms *(1.33×)* | 690.4 ms *(1.68×)* |
| **Array length (`.items \| length`)** | **176.1 ms** *(38.6 MiB/s)* | 946.6 ms *(5.37× slower)* | 481.0 ms *(2.73×)* | 476.1 ms *(2.70×)* |
| **Cold start (tiny JSON `.ok`)** | **0.90 ms** | 4.18 ms *(4.67× slower)* | 168.49 ms *(188×)* | 146.01 ms *(163×)* |
| **Binary / Runtime Size** | **43.8 KB static** | 2,265 KB *(51.8× larger)* | ~100+ MB | ~50+ MB |

> Reproduce on your own machine with one command: `bash bench/run.sh ./h0-jq jq`

---

## Supported Filters & Flags

```sh
h0-jq [-c] [-r] [--validate] [FILTER] [FILE]
```

- `.` / `-c .` — RFC-8259 in-place 64-bit SWAR minify
- `--validate` — zero-output syntax check (exit 0 valid, exit 2 invalid)
- `.key`, `.a.b.c` — zero-DOM object path traversal (`null` on missing key)
- `.[N]`, `.items[25000].name` — O(1)-memory array indexing
- `.items[]`, `.items[].field` — streaming array projection (64 KiB buffered stdout)
- `-r` — raw unescaped string output (identical to `jq -r`)
- `length` / `.items | length` — array element, object key, or decoded string length
- `keys` / `.meta | keys` — JSON array of object keys
- Reads from `[FILE]` or `stdin` (`-`)

## Build from Source (Zero External Dependencies)

```sh
git clone https://github.com/h0lang/h0.git
git clone https://github.com/h0lang/h0-jq.git
cd h0-jq

# Linux x64 (43.8 KB static ELF64)
../h0/h0 build src/h0-jq.h0 -o h0-jq

# Windows x64 (53.0 KB PE executable)
..\h0\h0.cmd build src\h0-jq.h0 -o h0-jq.exe
```

## Verify & Benchmark Yourself

```sh
bash tests/test-equiv.sh ./h0-jq jq
bash bench/run.sh ./h0-jq jq
```

## License

Apache 2.0 — part of the [Project H0](https://h0lang.com) native ecosystem.
