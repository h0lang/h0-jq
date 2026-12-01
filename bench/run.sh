#!/usr/bin/env bash
set -euo pipefail
H0_JQ="${1:-./h0-jq}"
JQ_BIN="${2:-jq}"

LC_ALL=C python3 - "$H0_JQ" "$JQ_BIN" <<'PY'
import os, re, shutil, statistics, subprocess, sys, tempfile, time

H0, JQ = sys.argv[1], sys.argv[2]

MEAS_C = r"""
#define _GNU_SOURCE
#include <stdio.h>
#include <unistd.h>
#include <sys/wait.h>
#include <sys/resource.h>
#include <time.h>
int main(int argc, char **argv) {
    if (argc < 2) return 2;
    struct timespec t0, t1;
    clock_gettime(CLOCK_MONOTONIC, &t0);
    pid_t pid = vfork();
    if (pid == 0) { execvp(argv[1], argv + 1); _exit(127); }
    int st = 0; struct rusage ru;
    wait4(pid, &st, 0, &ru);
    clock_gettime(CLOCK_MONOTONIC, &t1);
    double ms = (t1.tv_sec - t0.tv_sec) * 1000.0 + (t1.tv_nsec - t0.tv_nsec) / 1e6;
    int rc = WIFEXITED(st) ? WEXITSTATUS(st) : 128 + WTERMSIG(st);
    fprintf(stderr, "MEAS_MS=%.3f MEAS_RSS_KB=%ld MEAS_RC=%d\n", ms, ru.ru_maxrss, rc);
    return rc;
}
"""

with tempfile.TemporaryDirectory() as td:
    meas = None
    if shutil.which("gcc"):
        mc, mb = os.path.join(td, "meas.c"), os.path.join(td, "meas")
        open(mc, "w").write(MEAS_C)
        if subprocess.run(["gcc", "-O2", "-s", mc, "-o", mb]).returncode == 0:
            meas = mb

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
    tiny = os.path.join(td, "tiny.json")
    open(tiny, "w").write('{"ok":true}\n')

    sz_mb = os.path.getsize(big) / (1024 * 1024)
    print(f"Dataset: {os.path.getsize(big):,} bytes ({sz_mb:.2f} MiB)")
    print(f"h0-jq binary: {os.path.getsize(H0):,} bytes ({os.path.getsize(H0)/1024:.1f} KB)")

    def run_once(cmd):
        if meas:
            p = subprocess.run([meas] + cmd, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, check=True)
            m = re.search(r"MEAS_MS=([0-9.]+)\s+MEAS_RSS_KB=(\d+)", p.stderr.decode())
            return float(m.group(1)), int(m.group(2))
        t0 = time.perf_counter()
        subprocess.run(cmd, stdout=subprocess.DEVNULL, check=True)
        return (time.perf_counter() - t0) * 1000.0, 0

    def run_bench(cmd, runs=5):
        run_once(cmd)
        ts, rs = [], []
        for _ in range(runs):
            ms, rss = run_once(cmd)
            ts.append(ms); rs.append(rss)
        med = statistics.median(ts)
        return med, sz_mb / (med / 1000.0), int(statistics.median(rs))

    has_node = shutil.which("node") is not None
    has_jq = shutil.which(JQ) is not None

    workloads = [
        ("Validate (--validate)", 5, [
            ("h0-jq", [H0, "--validate", big]),
            *( [("jq", [JQ, "empty", big])] if has_jq else [] ),
            *( [("Node.js", ["node", "-e", "JSON.parse(require('fs').readFileSync(process.argv[1],'utf8'))", big])] if has_node else [] ),
            ("Python 3", ["python3", "-c", "import json,sys;json.load(open(sys.argv[1]))", big]),
        ]),
        ("Minify (-c .)", 5, [
            ("h0-jq", [H0, "-c", ".", big]),
            *( [("jq", [JQ, "-c", ".", big])] if has_jq else [] ),
            *( [("Node.js", ["node", "-e", "const fs=require('fs');process.stdout.write(JSON.stringify(JSON.parse(fs.readFileSync(process.argv[1],'utf8')))+'\\n')", big])] if has_node else [] ),
            ("Python 3", ["python3", "-c", "import json,sys;sys.stdout.write(json.dumps(json.load(open(sys.argv[1])),separators=(',',':'))+'\\n')", big]),
        ]),
        ("Tail Key (.footer.checksum)", 5, [
            ("h0-jq", [H0, "-r", ".footer.checksum", big]),
            *( [("jq", [JQ, "-r", ".footer.checksum", big])] if has_jq else [] ),
            *( [("Node.js", ["node", "-e", "console.log(JSON.parse(require('fs').readFileSync(process.argv[1],'utf8')).footer.checksum)", big])] if has_node else [] ),
            ("Python 3", ["python3", "-c", "import json,sys;print(json.load(open(sys.argv[1]))['footer']['checksum'])", big]),
        ]),
        ("Indexed Lookup (.items[25000].name)", 5, [
            ("h0-jq", [H0, "-r", ".items[25000].name", big]),
            *( [("jq", [JQ, "-r", ".items[25000].name", big])] if has_jq else [] ),
            *( [("Node.js", ["node", "-e", "console.log(JSON.parse(require('fs').readFileSync(process.argv[1],'utf8')).items[25000].name)", big])] if has_node else [] ),
            ("Python 3", ["python3", "-c", "import json,sys;print(json.load(open(sys.argv[1]))['items'][25000]['name'])", big]),
        ]),
        ("Stream Projection (-r .items[].name)", 5, [
            ("h0-jq", [H0, "-r", ".items[].name", big]),
            *( [("jq", [JQ, "-r", ".items[].name", big])] if has_jq else [] ),
            *( [("Node.js", ["node", "-e", "const d=JSON.parse(require('fs').readFileSync(process.argv[1],'utf8'));process.stdout.write(d.items.map(x=>x.name).join('\\n')+'\\n')", big])] if has_node else [] ),
            ("Python 3", ["python3", "-c", "import json,sys;d=json.load(open(sys.argv[1]));sys.stdout.write('\\n'.join(x['name'] for x in d['items'])+'\\n')", big]),
        ]),
        ("Cold Start (tiny .ok)", 11, [
            ("h0-jq", [H0, ".ok", tiny]),
            *( [("jq", [JQ, ".ok", tiny])] if has_jq else [] ),
            *( [("Node.js", ["node", "-e", "console.log(JSON.parse(require('fs').readFileSync(process.argv[1],'utf8')).ok)", tiny])] if has_node else [] ),
            ("Python 3", ["python3", "-c", "import json,sys;print(json.load(open(sys.argv[1]))['ok'])", tiny]),
        ]),
    ]
    for title, runs, impls in workloads:
        print(f"\n=== {title} ===")
        base = None
        for name, cmd in impls:
            med, mbps, rss = run_bench(cmd, runs=runs)
            if base is None: base = med
            rss_s = f" | RSS {rss/1024:5.2f} MB" if rss else ""
            if "Cold" in title:
                print(f"  {name:10s} | {med:7.2f} ms | {med/base:6.1f}x{rss_s}")
            else:
                print(f"  {name:10s} | {med:7.1f} ms | {mbps:6.1f} MiB/s | {med/base:5.2f}x{rss_s}")
PY
