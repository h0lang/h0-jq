#!/usr/bin/env bash
set -euo pipefail
H0_JQ="${1:-./h0-jq}"
JQ_BIN="${2:-jq}"

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

cat > "$tmp/sample.json" <<'EOF'
{
  "meta": {
    "ver": "1.0",
    "lang": "한국어",
    "ok": true,
    "count": 3
  },
  "items": [
    {"id": 1, "name": "alpha", "score": 98, "tags": ["a", "b"]},
    {"id": 2, "name": "beta \"quoted\" \\ slash", "score": 77, "tags": ["c"]},
    {"id": 3, "name": "한글 테스트", "score": 100, "tags": []}
  ]
}
EOF

check_eq() {
  local label="$1"; shift
  local h0_out jq_out
  h0_out=$("$H0_JQ" "$@" "$tmp/sample.json")
  jq_out=$("$JQ_BIN" -c "$@" "$tmp/sample.json")
  if [ "$h0_out" != "$jq_out" ]; then
    echo "FAIL [$label]:" >&2
    echo "  h0-jq: $h0_out" >&2
    echo "  jq   : $jq_out" >&2
    exit 1
  fi
  echo "  [PASS] $label"
}

check_eq "minify" -c "."
check_eq "nested string" ".meta.ver"
check_eq "raw nested string" -r ".meta.ver"
check_eq "utf8 string" ".meta.lang"
check_eq "raw utf8 string" -r ".meta.lang"
check_eq "escaped string" ".items[1].name"
check_eq "raw escaped string" -r ".items[1].name"
check_eq "korean item" -r ".items[2].name"
check_eq "stream ids" ".items[].id"
check_eq "raw stream names" -r ".items[].name"
check_eq "array length" ".items | length"
check_eq "object length" ".meta | length"
check_eq "missing key" ".meta.missing"
check_eq "oob index" ".items[99]"

# Stdin piping test
if [ "$(printf '{"a":{"b":42}}' | "$H0_JQ" '.a.b')" != "42" ]; then
  echo "FAIL [stdin pipe]" >&2; exit 1
fi
echo "  [PASS] stdin pipe"

# Validate valid & invalid JSON
"$H0_JQ" --validate "$tmp/sample.json"
echo "  [PASS] --validate valid"

printf '{"bad": [1, 2,]}' > "$tmp/bad.json"
if "$H0_JQ" --validate "$tmp/bad.json" 2>/dev/null; then
  echo "FAIL [--validate should reject trailing comma]" >&2; exit 1
fi
echo "  [PASS] --validate rejects invalid JSON"

echo "ALL h0-jq EQUIVALENCE TESTS PASSED!"
