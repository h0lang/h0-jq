"""Reject incomplete JSON option values before evaluating the filter."""
import json
from pathlib import Path
import subprocess
import sys
import tempfile


binary = str(Path(sys.argv[1]).resolve())
checks = 0


def run(args, expected=None, *, invalid=False):
    global checks
    result = subprocess.run([binary, *args], input=b'', capture_output=True, timeout=10)
    if invalid:
        if result.returncode != 2 or result.stdout or not result.stderr:
            raise AssertionError((args, result.returncode, result.stdout, result.stderr))
    elif (result.returncode != 0 or result.stderr or
          json.dumps(json.loads(result.stdout), sort_keys=True) != json.dumps(expected, sort_keys=True)):
        raise AssertionError((args, result.returncode, result.stdout, result.stderr))
    checks += 1


for value in [None, False, True, 0, -3.5, '한😀글', [1, None], {'nested': [False, 'x']}]:
    encoded = json.dumps(value, ensure_ascii=False)
    run(['-nc', '--argjson', 'x', ' \t' + encoded + '\r\n', '$x'], value)

for encoded in ['', ' \t\r\n', '1 2', 'true false', 'null []', '"first" "second"',
                '{} garbage', '[1] trailing', '{"unfinished":', '1x', 'truefalse']:
    run(['-nc', '--argjson', 'x', encoded, '$x'], invalid=True)

with tempfile.TemporaryDirectory(prefix='h0-jq-json-bindings-', dir=Path.cwd()) as temporary:
    path = Path(temporary) / 'values.json'
    for content, expected in [('', []), (' \t\r\n', []),
                              ('1\nfalse\nnull\n{"text":"한😀글"}\n', [1, False, None, {'text': '한😀글'}])]:
        path.write_bytes(content.encode('utf-8'))
        run(['-nc', '--slurpfile', 'x', str(path), '$x'], expected)
    for content in ['{"unfinished":', '1\n{"unfinished":', 'null\n[1,]', 'true\ngarbage']:
        path.write_bytes(content.encode('utf-8'))
        run(['-nc', '--slurpfile', 'x', str(path), '$x'], invalid=True)

print(f'Passed {checks} JSON option binding regressions.')
