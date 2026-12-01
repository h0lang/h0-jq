# h0-jq

**A 43.8 KB zero-dependency, zero-DOM 64-bit SWAR JSON query, minifier & validator written in pure [H0](https://github.com/h0lang/h0) — up to 6.0× faster than `jq 1.7.1`, 6×–13× lower peak RAM, and 51.8× smaller.**

[![h0-jq CI](https://github.com/h0lang/h0-jq/actions/workflows/ci.yml/badge.svg)](https://github.com/h0lang/h0-jq/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/h0lang/h0-jq?label=release)](https://github.com/h0lang/h0-jq/releases/latest)
[![Built with H0](https://img.shields.io/badge/built%20with-H0%20Tape-ff4e7f)](https://h0lang.com)
[![License](https://img.shields.io/badge/license-Apache%202.0-blue)](LICENSE)

`h0-jq` never builds a heap-allocated DOM tree. Instead, it combines an in-place **64-bit SWAR string scanner** (scanning 8 bytes per loop iteration for both `--validate` and `-c .`) with an **O(1)-memory streaming skip-parser** (`src/h0-jq.h0`, ~6 KB of H0 Tape), compiling with **zero external dependencies** (no LLVM, GCC, libc, or oniguruma) into a single **43.8 KB static Linux ELF64** or **53.0 KB Windows PE** executable.

> Prebuilt Linux x64 and Windows x64 binaries are attached to [GitHub Releases](https://github.com/h0lang/h0-jq/releases/latest).

---

## Measured Benchmarks (6.81 MiB JSON · 30,000 Objects · Debian Linux x86-64)

All 17 equivalence test cases (`tests/test-equiv.sh`) match **`jq 1.7.1` byte-for-byte** (UTF-8, escaped strings, nested paths, streaming projection, missing keys, and invalid-JSON rejection). Wall time (median of 7 runs; 15 for cold start) and true peak memory (`ru_maxrss`) are measured through a tiny C `vfork`+`wait4` harness so the parent runtime never inflates child RSS.

| Workload (6.81 MiB JSON) | **h0-jq** (`43.8 KB` ELF) | `jq 1.7.1` (`2,265 KB`) | Node.js v22 (V8) | Python 3.9 (`_json`) |
| --- | ---: | ---: | ---: | ---: |
| **Validate (`--validate`)** | **78.7 ms** *(86.5 MiB/s · **6.89 MB**)* | 198.1 ms *(2.52× · 40.6 MB)* | 120.0 ms *(1.53× · 62.9 MB)* | 134.5 ms *(1.71× · 43.9 MB)* |
| **Minify (`-c .`)** | **253.2 ms** *(26.9 MiB/s · **6.89 MB**)* | 1,514.8 ms *(5.98× · 42.4 MB)* | 804.3 ms *(3.18× · 90.7 MB)* | 1,144.3 ms *(4.52× · 51.4 MB)* |
| **Tail key (`.footer.checksum`)** | **162.2 ms** *(42.0 MiB/s · **6.93 MB**)* | 960.7 ms *(5.92× · 40.6 MB)* | 557.0 ms *(3.43× · 64.3 MB)* | 555.8 ms *(3.43× · 43.9 MB)* |
| **Indexed lookup (`.items[25000].name`)** | **159.2 ms** *(42.8 MiB/s · **6.93 MB**)* | 876.0 ms *(5.50× · 40.6 MB)* | 547.2 ms *(3.44× · 64.3 MB)* | 548.7 ms *(3.45× · 43.9 MB)* |
| **Array length (`.items \| length`)** | **161.9 ms** *(42.1 MiB/s · **6.93 MB**)* | 886.1 ms *(5.47× · 40.6 MB)* | 566.5 ms *(3.50× · 64.8 MB)* | 492.7 ms *(3.04× · 43.8 MB)* |
| **Stream projection (`-r '.items[].name'`)** | **412.9 ms** *(16.5 MiB/s · **6.93 MB**)* | 1,261.6 ms *(3.06× · 40.6 MB)* | 635.1 ms *(1.54× · 69.9 MB)* | 649.9 ms *(1.57× · 44.0 MB)* |
| **Cold start (tiny JSON `.ok`)** | **0.23 ms** *(**560 KB** RSS)* | 2.96 ms *(12.9× · 2.11 MB)* | 164.90 ms *(717× · 43.1 MB)* | 91.38 ms *(397× · 8.39 MB)* |
| **Binary / Runtime Size** | **43.8 KB static** | 2,265 KB *(51.8× larger)* | ~100+ MB | ~50+ MB |

> Notice the peak RSS on the 6.81 MiB input file: `h0-jq` uses **6.89 MB** (within ~80 KB of the raw input buffer itself), whereas DOM-based engines allocate **40.6–90.7 MB** (5.9×–13.2× more RAM).
>
> Reproduce on your own machine with one command: `bash bench/run.sh ./h0-jq jq`

---

## Supported Filters & Flags

```sh
h0-jq [-c] [-r] [--validate] [FILTER] [FILE]
```

- `.` / `-c .` — RFC-8259 in-place 64-bit SWAR minify
- `--validate` — zero-output 64-bit SWAR syntax check (exit 0 valid, exit 2 invalid)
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
