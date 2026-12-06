# Changelog

## v0.2.5

- Simple object paths now use the last matching decoded key, including escaped spellings of duplicate keys.
- Escaped key comparisons require an exact decoded length and support lookup keys longer than 512 bytes.
- Route `length` through the full engine for unique object-key counts and number, string, array and null semantics.
- Print exactly represented integers below 2^53 in decimal, retaining full-engine length output such as `22000`.
- Add cross-platform stdin/file regressions for object paths, duplicate keys and length.

## 0.2.2

- Preserve stdin across the 64 KiB buffer boundary and repeated buffer growth. Keep the populated prefix and continue after short reads until EOF. This fixes failed or truncated piped input in raw and JSON modes. See [PR #7](https://github.com/h0lang/h0-jq/pull/7).
- Count Unicode codepoints for fast-path string `length`, including nested string queries. For example, the length of `"한😀글"` is 3. Keep `utf8bytelength` as the byte-count operation. See [PR #6](https://github.com/h0lang/h0-jq/pull/6).
- Use checked heap scratch for decoding string lengths and free it on success and failure. This supports strings larger than the former 32 KiB scratch size without allocating input-sized stack memory.
- Add regression coverage for buffer boundaries, delayed pipe writes, Unicode escapes, combining marks, embedded NUL and large strings. Run native CI when a PR review is submitted as well as when the PR changes.
