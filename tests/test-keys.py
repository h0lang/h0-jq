"""Behavioral regressions for keys ordering and fast-path/full-engine routing."""
import argparse
import hashlib
import json
from pathlib import Path
import subprocess
import sys

parser = argparse.ArgumentParser()
parser.add_argument('binary')
parser.add_argument('--report')
args = parser.parse_args()
binary = str(Path(args.binary).resolve())

def encoded(value):
    return json.dumps(value, ensure_ascii=False, separators=(',', ':'))

unicode_object = {'😀': 0, '\U0010ffff': 1, '한': 2, 'é': 3, 'a': 4, '': 5}
escaped = r'{"\u007a":1,"a":2,"\"":3,"\\":4,"\u0000":5}'
cases = [
    ('unsorted object', ['-c', 'keys'], '{"z":1,"a":2}', [['a', 'z']]),
    ('pretty keys', ['keys'], '{"z":1,"a":2}', [['a', 'z']]),
    ('Unicode scalar ordering', ['-c', 'keys'], encoded(unicode_object), [sorted(unicode_object)]),
    ('escaped decoded keys', ['-c', 'keys'], escaped, [sorted(json.loads(escaped))]),
    ('nested object', ['-c', '.payload | keys'], '{"payload":{"z":1,"a":2}}', [['a', 'z']]),
    ('array indices', ['-c', 'keys'], '[4,null,{}]', [[0, 1, 2]]),
    ('empty object', ['-c', 'keys'], '{}', [[]]),
    ('empty array', ['-c', 'keys'], '[]', [[]]),
    ('keys_unsorted insertion order', ['-c', 'keys_unsorted'], '{"z":1,"a":2}', [['z', 'a']]),
    ('sorting does not mutate object', ['-c', '[keys, keys_unsorted]'], '{"z":1,"a":2}', [[['a', 'z'], ['z', 'a']]]),
    ('keys followed by index', ['-c', 'keys | .[0]'], '{"z":1,"a":2}', ['a']),
    ('nested streamed objects', ['-c', '.rows[] | keys'], '{"rows":[{"z":1,"a":2},{"b":1,"a":2}]}', [['a', 'z'], ['a', 'b']]),
]
results = []
for name, flags, text, expected in cases:
    try:
        run = subprocess.run([binary, *flags], input=text.encode('utf-8'), capture_output=True, timeout=15)
        if '-c' in flags:
            actual = [json.loads(line) for line in run.stdout.decode('utf-8').splitlines()]
        else:
            actual = [json.loads(run.stdout)]
        passed = run.returncode == 0 and actual == expected
        result = {'name': name, 'passed': passed, 'returncode': run.returncode,
                  'input_sha256': hashlib.sha256(text.encode('utf-8')).hexdigest(),
                  'stdout_sha256': hashlib.sha256(run.stdout).hexdigest()}
        if not passed:
            result.update(actual=actual, expected=expected, stderr=run.stderr.decode('utf-8', errors='replace'))
        results.append(result)
    except (subprocess.TimeoutExpired, ValueError, UnicodeError) as error:
        results.append({'name': name, 'passed': False, 'error': repr(error)})
proof = {'passed': all(x['passed'] for x in results), 'cases': len(results),
         'passed_cases': sum(x['passed'] for x in results), 'results': results}
if args.report:
    Path(args.report).write_text(json.dumps(proof, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
print(json.dumps(proof, ensure_ascii=True))
if not proof['passed']:
    raise SystemExit(1)
