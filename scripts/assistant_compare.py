#!/usr/bin/env python3
"""Puts the assistant's exam to one gateway setting after another, within a budget.

    LLM_API_KEY=… python3 scripts/assistant_compare.py                      # every setting, at most $5
    LLM_API_KEY=… python3 scripts/assistant_compare.py --settings now,race --repeat 3
    LLM_API_KEY=… python3 scripts/assistant_compare.py --settings now,all --sealed
    python3 scripts/assistant_compare.py --list

The key is only handed to the gateway this starts on 127.0.0.1. The small
model is used when SMALL_URL names a running one; the settings that need it
are left out otherwise. Rows of every run stay in build/exam/. Change one
thing at a time: a setting of GATEWAY_TRY stays only when it does more right
than "now" with no more wrong changes, by more than the spread of --repeat.
"""
import argparse
import json
import os
import re
import secrets
import socket
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "test/exam"))
import score  # noqa: E402

HAIKU, SONNET, OPUS = "claude-haiku-5-5", "claude-sonnet-5-6", "claude-opus-5-6"
GATE = {"SMALL_MODE": "gate"}
TRIES = ["tooltext", "strict", "examples", "focus", "effects", "newtools", "manner", "onecall", "race"]
# Name: (environment, how many of the sentences: 1 is all, 3 every third).
SETTINGS = {
    "now": ({"LLM_MODEL": HAIKU, **GATE}, 1),
    "large": ({"LLM_MODEL": HAIKU}, 1),
    "small": ({"LLM_MODEL": HAIKU, "SMALL_MODE": "only"}, 1),
    **{t: ({"LLM_MODEL": HAIKU, **GATE, "GATEWAY_TRY": t}, 1) for t in TRIES},
    "all": ({"LLM_MODEL": HAIKU, **GATE, "GATEWAY_TRY": ",".join(TRIES)}, 1),
    "effort-medium": ({"LLM_MODEL": HAIKU, **GATE, "LLM_EFFORT": "medium"}, 1),
    "effort-high": ({"LLM_MODEL": HAIKU, **GATE, "LLM_EFFORT": "high"}, 1),
    "hard-sonnet": ({"LLM_MODEL": HAIKU, **GATE, "LLM_HARD_MODEL": SONNET}, 1),
    "sonnet": ({"LLM_MODEL": SONNET, **GATE}, 3),
    "opus": ({"LLM_MODEL": OPUS, **GATE}, 3),
}
# How many times the price of HAIKU, for the guess before a run.
DEARER = {"hard-sonnet": 8, "sonnet": 20, "opus": 40, "effort-medium": 2, "effort-high": 4}


def free_port():
    with socket.socket() as s:
        s.bind(("127.0.0.1", 0))
        return s.getsockname()[1]


def start(binary, setting, log):
    port, key = free_port(), secrets.token_hex(8)
    env = {k: v for k, v in os.environ.items() if not re.match(r"(LLM|SMALL|GATEWAY|KB)_", k)}
    env.update({k: os.environ[k] for k in ("LLM_API_KEY", "SMALL_URL", "SMALL_TOOLS") if k in os.environ})
    env.update(setting, LLM_PROVIDER="anthropic", GATEWAY_ADDR=f"127.0.0.1:{port}", GATEWAY_KEY=key)
    if "SMALL_MODE" not in setting:
        env.pop("SMALL_URL", None)
    env.setdefault("LLM_API_KEY", "none")
    p = subprocess.Popen([binary], env=env, stdout=log, stderr=log, cwd=tempfile.gettempdir())
    for _ in range(50):
        try:
            urllib.request.urlopen(f"http://127.0.0.1:{port}/", timeout=1)
        except urllib.error.HTTPError:
            break
        except OSError:
            if p.poll() is not None:
                raise SystemExit(f"the gateway did not start: see {log.name}")
            time.sleep(.1)
    return p, f"http://127.0.0.1:{port}", key


def guess(name, n, cheapest):
    """Dollars a run of n sentences may cost; cheapest is one with HAIKU."""
    return 0 if name == "small" else 1.5 * n * cheapest * DEARER.get(name, 1)


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--settings", default=",".join(SETTINGS))
    p.add_argument("--sealed", action="store_true")
    p.add_argument("--repeat", type=int, default=1)
    p.add_argument("--budget", type=float, default=5)
    p.add_argument("--month", type=int, default=10000, help="sentences a month, for the monthly cost")
    p.add_argument("--backend", default=os.environ.get("BACKEND_DIR", str(ROOT.parent / "backend")))
    p.add_argument("--list", action="store_true")
    a = p.parse_args()
    if a.list:
        for k, (env, every) in SETTINGS.items():
            print(f"{k:14}", " ".join(f"{x}={y}" for x, y in env.items()), "" if every == 1 else f"(every {every}rd sentence)")
        return
    names = a.settings.split(",")
    if unknown := set(names) - set(SETTINGS):
        sys.exit(f"unknown settings: {', '.join(unknown)}")
    if "LLM_API_KEY" not in os.environ and names != ["small"]:
        sys.exit("LLM_API_KEY is not set")
    cases = ROOT / f"test/exam/cases/{'sealed' if a.sealed else 'dev'}.json"
    ids = [c["id"] for c in json.loads(cases.read_text("utf-8"))]
    spent, each, table = 0.0, .004, []
    with tempfile.TemporaryDirectory() as tmp:
        binary = f"{tmp}/gateway"
        subprocess.run(["go", "build", "-o", binary, "./cmd/gateway"], cwd=a.backend, check=True)
        for name in names:
            env, every = SETTINGS[name]
            if "SMALL_MODE" in env and "SMALL_URL" not in os.environ:
                if name == "small":
                    print("small: SMALL_URL is not set, left out")
                    continue
                env = {k: v for k, v in env.items() if k != "SMALL_MODE"}
                print(f"{name}: without the small model, SMALL_URL is not set")
            some = ids[::every]
            runs = []
            for i in range(a.repeat):
                need = guess(name, len(some), each)
                if spent + need > a.budget:
                    print(f"{name}: may cost ${need:.2f}, ${a.budget - spent:.2f} is left: not run")
                    break
                out = ROOT / "build/exam" / f"{name}-{time.strftime('%Y%m%d-%H%M%S')}-{i}"
                out.mkdir(parents=True)
                with open(out / "gateway.txt", "w") as log:
                    gateway, url, key = start(binary, env, log)
                    try:
                        test = {**os.environ, "GATEWAY_URL": url, "GATEWAY_KEY": key, "EXAM_OUT": str(out),
                                "EXAM_CASES": str(cases), "EXAM_ONLY": f"^({'|'.join(map(re.escape, some))})$"}
                        test.pop("LLM_API_KEY", None)
                        with open(out / "log.txt", "w") as said:
                            subprocess.run(["flutter", "test", "--no-pub", "-j", "4", "test/exam/run"], cwd=ROOT,
                                           env=test, stdout=said, stderr=said)
                    finally:
                        gateway.terminate()
                        gateway.wait()
                rows = [json.loads(l) for f in sorted(out.glob("rows-*.jsonl")) for l in f.read_text("utf-8").splitlines()]
                if len(rows) != len(some):
                    sys.exit(f"{name}: {len(rows)} of {len(some)} sentences came back, see {out}/log.txt")
                f = score.figures(rows)
                if f["$ per 1000"] is None:
                    sys.exit(f"{name}: no price is known for its model, add it to test/exam/score.py")
                spent += f["$ per 1000"] * len(rows) / 1000
                if name in ("now", "large"):
                    each = max(.0005, f["$ per 1000"] / 1000)
                if f["error"] > len(rows) / 5 and name != "small":
                    sys.exit(f"{name}: {f['error']} sentences failed, see {out}/gateway.txt")
                runs.append(f)
            if runs:
                table.append((name, runs))
    cols = ["right", "points", "wrongChange", "falseClaim", "missed", "missingQuestion", "needlessQuestion",
            "s median", "s p90", "first change median", "$ per 1000"]
    print("\n| setting | " + " | ".join(cols) + f" | $ a month, {a.month} sentences |\n|" + "---|" * (len(cols) + 2))
    for name, runs in table:
        def cell(c):
            xs = [r[c] for r in runs]
            text = score.show(sum(xs) / len(xs))
            return text if len(set(xs)) == 1 else f"{text} ({score.show(min(xs))}–{score.show(max(xs))})"
        month = sum(r["$ per 1000"] for r in runs) / len(runs) * a.month / 1000
        print(f"| {name} | " + " | ".join(cell(c) for c in cols) + f" | {month:.2f} |")
    print(f"\nspent ${spent:.2f}")


if __name__ == "__main__":
    main()
