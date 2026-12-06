"""Regression checks for stdin buffering on Windows and Linux."""
import json
from pathlib import Path
import subprocess
import sys
import time

binary = str(Path(sys.argv[1]).resolve())
for size in [0, 65535, 65536, 65537, 131072, 524289]:
    value = 'x' * size
    result = subprocess.run([binary, '-Rsc', '.'], input=value.encode(), capture_output=True, timeout=15)
    assert result.returncode == 0, (size, result.returncode, result.stderr)
    assert json.loads(result.stdout) == value, size

value = {'text': '한😀글' * 20000}
result = subprocess.run([binary, '-c', '.'], input=json.dumps(value, ensure_ascii=False).encode(), capture_output=True, timeout=15)
assert result.returncode == 0, (result.returncode, result.stderr)
assert json.loads(result.stdout) == value

process = subprocess.Popen([binary, '-Rsc', '.'], stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
try:
    for chunk in [b'first', b'\nsecond', b'\nlast']:
        process.stdin.write(chunk)
        process.stdin.flush()
        time.sleep(0.03)
    process.stdin.close()
    process.stdin = None
    stdout, stderr = process.communicate(timeout=15)
    assert process.returncode == 0, (process.returncode, stderr)
    assert json.loads(stdout) == 'first\nsecond\nlast'
finally:
    if process.poll() is None:
        process.terminate()
        process.wait(timeout=5)

print('Passed stdin boundary, Unicode JSON and delayed short-read regressions.')

# Keep key semantics in both required native jobs and the Linux merge snapshot.
subprocess.run([sys.executable, "-B", str(Path(__file__).with_name("test-keys.py")), binary], check=True)
subprocess.run([sys.executable, "-B", str(Path(__file__).with_name("test-json-bindings.py")), binary], check=True)

# Exercise simple-path object lookup and full-engine length in both native jobs.
subprocess.run([sys.executable, "-B", str(Path(__file__).with_name("test-object-paths.py")), binary], check=True)
