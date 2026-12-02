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

printf '{"a":1}\n{"a":2}\n{"a":3}\n' > "$tmp/ndjson.json"
printf 'hello\nworld\nfoo\n' > "$tmp/lines.txt"

check_eq() {
  local label="$1"; shift
  local h0_out jq_out h0_rc=0 jq_rc=0
  h0_out=$("$H0_JQ" "$@" 2>&1) || h0_rc=$?
  jq_out=$("$JQ_BIN" "$@" 2>&1) || jq_rc=$?
  if [ "$h0_out" != "$jq_out" ] || [ "$h0_rc" != "$jq_rc" ]; then
    echo "FAIL [$label] (rc: h0=$h0_rc jq=$jq_rc):" >&2
    echo "  h0-jq: $h0_out" >&2
    echo "  jq   : $jq_out" >&2
    exit 1
  fi
  echo "  [PASS] $label"
}

# --- Tier-1 Fast Path + Core Formatting ---
check_eq "pretty default" "." "$tmp/sample.json"
check_eq "compact minify" -c "." "$tmp/sample.json"
check_eq "sort keys -cS" -cS "." "$tmp/sample.json"
check_eq "indent 4" --indent 4 ".meta" "$tmp/sample.json"
check_eq "tab indent" --tab ".meta" "$tmp/sample.json"
check_eq "nested string" -c ".meta.ver" "$tmp/sample.json"
check_eq "raw nested string" -r ".meta.ver" "$tmp/sample.json"
check_eq "utf8 string" -c ".meta.lang" "$tmp/sample.json"
check_eq "raw utf8 string" -r ".meta.lang" "$tmp/sample.json"
check_eq "escaped string" -c ".items[1].name" "$tmp/sample.json"
check_eq "raw escaped string" -r ".items[1].name" "$tmp/sample.json"
check_eq "korean item" -r ".items[2].name" "$tmp/sample.json"
check_eq "stream ids" -c ".items[].id" "$tmp/sample.json"
check_eq "raw stream names" -r ".items[].name" "$tmp/sample.json"
check_eq "join output -j" -j ".items[].id" "$tmp/sample.json"
check_eq "array length" -c ".items | length" "$tmp/sample.json"
check_eq "object length" -c ".meta | length" "$tmp/sample.json"
printf '%s\n' '"한😀글"' > "$tmp/unicode-string.json"
printf '%s\n' '"\uD55C\uD83D\uDE00\uAE00"' > "$tmp/escaped-unicode-string.json"
printf '%s\n' '{"text":"é한😀e\u0301\u0000"}' > "$tmp/unicode-object.json"
check_eq "unicode fast string length" -c 'length' "$tmp/unicode-string.json"
check_eq "escaped unicode fast string length" -c 'length' "$tmp/escaped-unicode-string.json"
check_eq "unicode nested fast length" -c '.text | length' "$tmp/unicode-object.json"
check_eq "unicode full engine length and byte length" -c '[length, utf8bytelength]' "$tmp/unicode-string.json"
{
  printf '"'
  for ((unicode_i=0; unicode_i<11000; unicode_i++)); do printf '한😀'; done
  printf '"\n'
} > "$tmp/long-unicode-string.json"
check_eq "long unicode fast string length" -c 'length' "$tmp/long-unicode-string.json"
{
  printf '"한😀'
  head -c 12582912 /dev/zero | tr '\000' x
  printf '"\n'
} > "$tmp/large-string.json"
check_eq "large string length beyond stack size" -c 'length' "$tmp/large-string.json"
check_eq "missing key" -c ".meta.missing" "$tmp/sample.json"
check_eq "oob index" -c ".items[99]" "$tmp/sample.json"

# --- Pipes, Select, Map, Constructors, Interpolation ---
check_eq "pipe + map + select" -c '.items | map(select(.score > 80) | .name)' "$tmp/sample.json"
check_eq "obj construct + shorthand" -c '.items | map({name, hi: (.score >= 90)})' "$tmp/sample.json"
check_eq "string interpolation" -r '.items[] | "\(.id):\(.score + 1)"' "$tmp/sample.json"

# --- Operators, Precedence, Logic, Indexing & Slicing ---
check_eq "arithmetic + precedence" -n '1 + 2 * 3, (1 + 2) * 3, 10 - 3 - 2, 17 % 5, -4 + 9'
check_eq "str/arr/obj operators" -nc '"ab" + "cd", "ha" * 3, [1,2] + [3], [1,2,3,2] - [2], {a:1,b:2} + {b:9,c:3}, {a:{x:1,y:2}} * {a:{y:9,z:3}}'
check_eq "comparisons & logic" -nc '1 < 2, 2 <= 2, 3 == 3, 3 != 4, true and false, false or true, (true | not), null // 42, false // 7, 0 // 9'
check_eq "neg index & array slice" -nc '[10,20,30,40] | .[-1], .[1:3], .[:2], .[2:], .[-2:]'
check_eq "utf8 string slice & len" -nc '"가나다라마" | .[1:4], length, utf8bytelength'

# --- Control Flow, Variables, Reduce, Foreach, Def ---
check_eq "if/elif/else + range" -nc '[range(4)] | map(if . == 0 then "z" elif . == 1 then "o" else "m" end)'
check_eq "try/catch & optional ?" -nc 'try error("boom") catch "caught:" + ., (.a.b.c? // "ok")'
check_eq "as var + reduce" -nc '10 as $x | [1,2,3] | reduce .[] as $i ($x; . + $i)'
check_eq "foreach 3-arg" -nc '[foreach [1,2,3][] as $x (0; . + $x; . * 10)]'
check_eq "def + recursion" -nc 'def double: . * 2; def fact: if . <= 1 then 1 else . * ((. - 1) | fact) end; (5 | double), (6 | fact)'
check_eq "def with filter params" -nc 'def apply2(f): f | f; 3 | apply2(. + 10)'

# --- Assignments, Updates, Path Operations ---
check_eq "assign/update/del" -nc '{a:1,b:2} | (.a = 9), (.b |= . * 10), (.a += 5), del(.a)'
check_eq "path/getpath/setpath" -nc '{a:{b:[10,20]}} | path(.a.b[]), getpath(["a","b",1]), setpath(["a","b",1]; 99)'
check_eq "paths & paths(pred)" -nc '{a:[1,2],b:{c:3}} | [paths], [paths(numbers)]'

# --- Collections & Builtins ---
check_eq "sort/unique/reverse/min/max/add" -nc '[3,1,2,1] | sort, unique, reverse, min, max, add'
check_eq "sort_by" -c '.items | sort_by(.score) | map(.name)' "$tmp/sample.json"
check_eq "group_by + unique_by" -nc '[{k:1,v:"a"},{k:2,v:"b"},{k:1,v:"c"}] | group_by(.k), unique_by(.k)'
check_eq "min_by + max_by" -nc '[{k:3},{k:1},{k:2}] | min_by(.k), max_by(.k)'
check_eq "flatten & depth" -nc '[[1,[2,3]],4] | flatten, flatten(1)'
check_eq "transpose" -nc '[[1,2],[3,4],[5,6]] | transpose'
check_eq "to_entries/from_entries" -nc '{a:1,b:2} | to_entries | map(.value += 10) | from_entries'
check_eq "with_entries" -nc '{a:1,b:2} | with_entries(.value *= 2)'
check_eq "has/contains/inside" -nc '{a:1,b:2} | has("a"), has("c"), contains({a:1}), ({a:1} | inside({a:1,b:2}))'
check_eq "any/all/first/last/limit" -nc '[1,2,3,4] | any(. > 3), all(. > 0), first, last, [limit(2; .[])]'
check_eq "range 2 & 3 args" -nc '[range(2;5)], [range(0;10;3)], [range(5;0;-2)]'
check_eq "while + until" -nc '[1 | while(. < 16; . * 2)], (1 | until(. >= 100; . * 3))'
check_eq "recurse & .." -nc '[({a:[1,2]} | .. | numbers)], [1 | recurse(if . < 8 then . * 2 else empty end)]'
check_eq "walk" -nc '{a:1,b:[2,3]} | walk(if type == "number" then . * 10 else . end)'
check_eq "type selectors" -nc '[1,"a",true,null,[],{}] | map(numbers), map(strings), map(booleans), map(nulls), map(arrays), map(objects), map(scalars), map(iterables), map(values)'

# --- Strings, Math, Regex, Formats ---
check_eq "case/split/join/trimstr" -nc '"Hello" | ascii_downcase, ascii_upcase, ("a,b,c" | split(",") | join("-")), ("pre_ok" | ltrimstr("pre_")), ("ok_suf" | rtrimstr("_suf"))'
check_eq "startswith/endswith" -nc '"foobar" | startswith("foo"), endswith("bar"), startswith("baz")'
check_eq "indices/index/rindex" -nc '"banana" | indices("an"), index("an"), rindex("an")'
check_eq "explode/implode" -nc '"ABC" | explode, (explode | implode)'
check_eq "tojson/fromjson/tonumber" -nc '{"a":1} | tojson | fromjson, ("42.5" | tonumber)'
check_eq "math builtins" -nc '3.7 | floor, ceil, round, trunc, (-5 | abs), (9 | sqrt), pow(2; 10)'
check_eq "regex test/sub/gsub/scan" -nc '"foo123bar456" | test("[0-9]+"), sub("[0-9]+"; "X"), gsub("[0-9]+"; "X"), [scan("[0-9]+")]'
check_eq "regex flags/splits/match" -nc '"AbC123def" | test("abc"; "i"), [splits("[0-9]+")], (match("[0-9]+") | {offset, length, string})'
check_eq "formats html/uri/csv/b64" -nr '("<a&b>" | @html), ("a b" | @uri), ([1,"a\"b",true] | @csv), ("hello" | @base64), ("aGVsbG8=" | @base64d)'
check_eq "formats sh/tsv" -nr '("it'\''s ok" | @sh), ([1,"a",null,true] | @tsv)'

# --- Streams, Slurp, Raw Input, Args, Exit Status ---
check_eq "ndjson stream" -c '.a * 10' "$tmp/ndjson.json"
check_eq "slurp -s" -sc 'map(.a) | add' "$tmp/ndjson.json"
check_eq "raw input -R" -Rc 'ascii_upcase' "$tmp/lines.txt"
check_eq "raw slurp -Rs" -Rsc 'length' "$tmp/lines.txt"
check_eq "arg & argjson" -nc --arg who h0 --argjson n 7 '{who: $who, dbl: ($n * 2)}'
check_eq "slurpfile & rawfile" -nc --slurpfile d "$tmp/ndjson.json" --rawfile t "$tmp/lines.txt" '{cnt: ($d | length), rawlen: ($t | length)}'
check_eq "exit status -e true" -ne '1 == 1'
check_eq "exit status -e false" -ne '1 == 2'
check_eq "exit status -e empty" -ne 'empty'

# Stdin piping test
if [ "$(printf '{"a":{"b":42}}' | "$H0_JQ" -c '.a.b')" != "42" ]; then
  echo "FAIL [stdin pipe]" >&2; exit 1
fi
echo "  [PASS] stdin pipe"
python3 "$(dirname "$0")/test-stdin.py" "$H0_JQ"

# Raw slurp reads stdin once, including when it appears between file inputs.
raw_stdin=$(cat "$tmp/lines.txt" | "$H0_JQ" -Rsc '.')
expected_stdin=$(cat "$tmp/lines.txt" | "$JQ_BIN" -Rsc '.')
if [ "$raw_stdin" != "$expected_stdin" ]; then
  echo "FAIL [raw slurp from stdin]" >&2; exit 1
fi
echo "  [PASS] raw slurp from stdin"

printf 'before\n' > "$tmp/before.txt"
printf 'after' > "$tmp/after.txt"
raw_mixed=$(cat "$tmp/lines.txt" | "$H0_JQ" -Rsc '.' "$tmp/before.txt" - "$tmp/after.txt")
expected_mixed=$(cat "$tmp/lines.txt" | "$JQ_BIN" -Rsc '.' "$tmp/before.txt" - "$tmp/after.txt")
if [ "$raw_mixed" != "$expected_mixed" ]; then
  echo "FAIL [raw slurp from files and stdin]" >&2; exit 1
fi
echo "  [PASS] raw slurp from files and stdin"

check_eq "raw slurp empty stdin" -Rsc '.' </dev/null

# Validate valid & invalid JSON
"$H0_JQ" --validate "$tmp/sample.json"
echo "  [PASS] --validate valid"

printf '{"bad": [1, 2,]}' > "$tmp/bad.json"
if "$H0_JQ" --validate "$tmp/bad.json" 2>/dev/null; then
  echo "FAIL [--validate should reject trailing comma]" >&2; exit 1
fi
echo "  [PASS] --validate rejects invalid JSON"

echo "All h0-jq equivalence tests passed."
