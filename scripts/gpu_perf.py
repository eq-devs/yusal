#!/usr/bin/env python3
"""Reads the trace scripts/gpu_perf.sh recorded: for each scenario, how long
the GPU worked per frame for the bench app, and how many of its cycles."""
import bisect
import csv
import glob
import io
import os
import re
import shutil
import subprocess
import sys

out = sys.argv[1]
shell = shutil.which("trace_processor_shell") or next(iter(glob.glob(
    os.path.expanduser("~/.local/share/perfetto/prebuilts/trace_processor_shell*"))), None)
if shell is None:
    sys.exit("trace_processor_shell is needed: https://perfetto.dev/docs/analysis/trace-processor")


def query(sql):
    r = subprocess.run([shell, "-Q", sql, out + "/trace"],
                       capture_output=True, text=True, check=True)
    return list(csv.DictReader(io.StringIO(r.stdout)))


uid = query("select uid from package_list where package_name='com.yusal.app.bench'")[0]["uid"]
# An event comes as its period ends; its own clock is not the trace's.
work = [(int(r["ts"]) - int(r["d"]), int(r["ts"]), int(r["a"])) for r in query(f"""
select ts, extract_arg(arg_set_id,'end_time_ns') - extract_arg(arg_set_id,'start_time_ns') d,
  extract_arg(arg_set_id,'total_active_duration_ns') a
from ftrace_event where name='gpu_work_period' and extract_arg(arg_set_id,'uid')={uid} order by ts""")]
freq = [(int(r["ts"]), int(r["f"])) for r in query("""
select ts, extract_arg(arg_set_id,'state') f from ftrace_event
where name='gpu_frequency' and extract_arg(arg_set_id,'state')>0 order by ts""")]
times = [t for t, _ in freq]
# From the log's clock to the trace's, which also runs while the phone sleeps.
asleep = int(query("""
select max(case when clock_name='BOOTTIME' then clock_value end)
  - max(case when clock_name='MONOTONIC' then clock_value end) d
from clock_snapshot where snapshot_id=0""")[0]["d"])
logs = []
for line in open(out + "/log.txt"):
    if m := re.match(r"\s*(\d+)\.(\d{9}) .*?: (BENCH .*)", line):
        logs.append({"ts": int(m[1]) * 10**9 + int(m[2]) + asleep, "msg": m[3]})


def cycles(s, e, active):
    """The active time of a period at the mean speed the GPU ran it at."""
    i = max(0, bisect.bisect_right(times, s) - 1)
    total = 0
    at = s
    while at < e and i < len(freq):
        end = min(e, freq[i + 1][0] if i + 1 < len(freq) else e)
        total += max(0, end - at) * freq[i][1]
        at = max(at, end)
        i += 1
    return active * (total / max(1, e - s)) * 1e3 / 1e9  # kHz to cycles


frames = {m[1]: int(m[2]) for m in
          (re.match(r"BENCH cpu (.*): frames (\d+)", l["msg"]) for l in logs) if m}
print(f"{'scenario':<28}{'fps':>6}{'gpu ms':>9}{'Mcycles':>9}{'MHz':>6}")
begun = {}
for l in logs:
    if m := re.match(r"BENCH begin (.*)", l["msg"]):
        begun[m[1]] = int(l["ts"])
    elif m := re.match(r"BENCH end (.*)", l["msg"]):
        name = m[1]
        s, e = begun[name], int(l["ts"])
        inside = [w for w in work if w[0] >= s and w[1] <= e]
        if not inside or name not in frames:
            print(f"{name:<28} no data")
            continue
        seconds = (inside[-1][1] - inside[0][0]) / 1e9
        fps = frames[name] / ((e - s) / 1e9)
        drawn = fps * seconds
        active = sum(w[2] for w in inside)
        c = sum(cycles(*w) for w in inside)
        print(f"{name:<28}{fps:>6.0f}{active / 1e6 / drawn:>9.2f}"
              f"{c / 1e6 / drawn:>9.2f}{c / active * 1e3:>6.0f}")
