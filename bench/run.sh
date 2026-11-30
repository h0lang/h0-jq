#!/usr/bin/env bash
set -euo pipefail
H0_JQ="${1:-./h0-jq}"
JQ_BIN="${2:-jq}"

python3 - "$H0_JQ" "$JQ_BIN" <<'PY'
import os, statistics, subprocess, sys, tempfile, time

H0, JQ = sys.argv[1], sys.argv[2]
with tempfile.TemporaryDirectory() as td:
    big = os.path.join(td, "bench.json")
    with open(big, "w", encoding="utf-8") as f:
        f.write('{\n  "meta": {"dataset": "h0-jq-bench", "records": 30000, "version": "1.0.0"},\n  "items": [\n')
        for i in range(30000):
            comma = "," if i < 29999 else ""
            f.write(
                f'    {{"id": {i}, "name": "worker-node-{i:05d}", "region": "ap-northeast-2", '
                f'"active": {"true" if i % 2 == 0 else "false"}, "latency_ms": {(i * 37) % 500}, '
                f'"payload": "event-stream-record-payload-data-{i:05d}-abcdefghijklmnopqrstuvwxyz-0123456789", '
                f'"tags": ["prod", "edge", "tier-{i % 4}"]}}{comma}\n'
            )
        f.write('  ],\n  "footer": {"checksum": "sha256:9f86d081884c7d659a2feaa0c55ad015", "ok": true}\n}\n')

    sz_mb = os.path.getsize(big) / (1024 * 1024)
    print(f"Dataset: {os.path.getsize(big):,} bytes ({sz_mb:.2f} MiB)")
    print(f"h0-jq binary: {os.path.getsize(H0):,} bytes ({os.path.getsize(H0)/1024:.1f} KB)")

    def run_bench(cmd, runs=5):
        subprocess.run(cmd, stdout=subprocess.DEVNULL, check=True)
        ts = []
        for _ in range(runs):
            t0 = time.perf_counter()
            subprocess.run(cmd, stdout=subprocess.DEVNULL, check=True)
            ts.append((time.perf_counter() - t0) * 1000.0)
        med = statistics.median(ts)
        return med, sz_mb / (med / 1000.0)

    has_node = subprocess.run(["sh", "-c", "command -v node"], stdout=subprocess.DEVNULL).returncode == 0
    has_jq = subprocess.run(["sh", "-c", f"command -v {JQ}"], stdout=subprocess.DEVNULL).returncode == 0

    workloads = [
        ("Minify (-c .)", [
            ("h0-jq", [H0, "-c", ".", big]),
            *( [("jq", [JQ, "-c", ".", big])] if has_jq else [] ),
            *( [("Node.js", ["node", "-e", "const fs=require('fs');process.stdout.write(JSON.stringify(JSON.parse(fs.readFileSync(process.argv[1],'utf8')))+'\\n')", big])] if has_node else [] ),
            ("Python 3", ["python3", "-c", "import json,sys;sys.stdout.write(json.dumps(json.load(open(sys.argv[1])),separators=(',',':'))+'\\n')", big]),
        ]),
        ("Tail Key (.footer.checksum)", [
            ("h0-jq", [H0, "-r", ".footer.checksum", big]),
            *( [("jq", [JQ, "-r", ".footer.checksum", big])] if has_jq else [] ),
            *( [("Node.js", ["node", "-e", "console.log(JSON.parse(require('fs').readFileSync(process.argv[1],'utf8')).footer.checksum)", big])] if has_node else [] ),
            ("Python 3", ["python3", "-c", "import json,sys;print(json.load(open(sys.argv[1]))['footer']['checksum'])", big]),
        ]),
        ("Indexed Lookup (.items[25000].name)", [
            ("h0-jq", [H0, "-r", ".items[25000].name", big]),
            *( [("jq", [JQ, "-r", ".items[25000].name", big])] if has_jq else [] ),
            *( [("Node.js", ["node", "-e", "console.log(JSON.parse(require('fs').readFileSync(process.argv[1],'utf8')).items[25000].name)", big])] if has_node else [] ),
            ("Python 3", ["python3", "-c", "import json,sys;print(json.load(open(sys.argv[1]))['items'][25000]['name'])", big]),
        ]),
        ("Stream Projection (-r .items[].name)", [
            ("h0-jq", [H0, "-r", ".items[].name", big]),
            *( [("jq", [JQ, "-r", ".items[].name", big])] if has_jq else [] ),
            *( [("Node.js", ["node", "-e", "const d=JSON.parse(require('fs').readFileSync(process.argv[1],'utf8'));process.stdout.write(d.items.map(x=>x.name).join('\\n')+'\\n')", big])] if has_node else [] ),
            ("Python 3", ["python3", "-c", "import json,sys;d=json.load(open(sys.argv[1]));sys.stdout.write('\\n'.join(x['name'] for x in d['items'])+'\\n')", big]),
        ]),
    ]
    for title, impls in workloads:
        print(f"\n=== {title} ===")
        base = None
        for name, cmd in impls:
            med, mbps = run_bench(cmd)
            if base is None: base = med
            print(f"  {name:10s} | {med:7.1f} ms | {mbps:6.1f} MiB/s | {med/base:5.2f}x")
PY
