"""Adds up the rows of one or more runs of the assistant's exam.

    python3 test/exam/score.py RUN_DIR [RUN_DIR...] [--say]

--say prints every sentence that was not right, with the reason.
"""
import json
import statistics as st
import sys
from collections import Counter, defaultdict
from pathlib import Path

WORTH = {"right": 1, "needlessQuestion": 0, "missed": -.25, "error": 0,
         "missingQuestion": -1, "falseClaim": -2, "wrongChange": -3}
# US dollars per million tokens: input, cache read, cache write (5 min),
# output. platform.claude.com/docs/en/about-claude/pricing, read 2026-12-31.
PRICES = {"claude-haiku-5-5": (.10, .01, .125, .50), "claude-sonnet-5-6": (2, .10, 2.5, 10),
          "claude-sonnet-5-5": (2, .10, 2.5, 10), "claude-opus-5-6": (4, .20, 5, 20),
          "small": (0, 0, 0, 0)}


def cost(row):
    total = 0
    for u in row.get("usage", []):
        p = PRICES.get(u["model"])
        if p is None:
            return None
        total += (u["in"] * p[0] + u["cached"] * p[1] + u["written"] * p[2] + u["out"] * p[3]) / 1e6
    return total


def pct(xs, q):
    xs = sorted(xs)
    return xs[min(len(xs) - 1, round(q * (len(xs) - 1)))] if xs else float("nan")


def figures(rows):
    n = len(rows)
    v = Counter(r["verdict"] for r in rows)
    secs = [r["seconds"] for r in rows]
    first = [r["first_change"] for r in rows if "first_change" in r]
    costs = [cost(r) for r in rows]
    out = {"right": v["right"] / n, "points": sum(WORTH[k] * c for k, c in v.items()) / n}
    out.update({k: v[k] for k in WORTH if k != "right"})
    out["wrong language"] = sum(not r["language_right"] for r in rows)
    out["s median"], out["s p90"] = pct(secs, .5), pct(secs, .9)
    out["first change median"], out["first change p90"] = pct(first, .5), pct(first, .9)
    out["$ per 1000"] = None if None in costs else 1000 * sum(costs) / n
    return out


def show(x):
    return "-" if x is None else f"{x:.3f}" if isinstance(x, float) else str(x)


def main():
    dirs = [a for a in sys.argv[1:] if not a.startswith("--")]
    runs = [[json.loads(l) for f in sorted(Path(d).glob("rows-*.jsonl")) for l in f.read_text().splitlines()]
            for d in dirs]
    if not all(runs):
        sys.exit("no rows: did the exam run?")
    all_figures = [figures(r) for r in runs]
    print(f"{len(runs)} run(s) of {', '.join(str(len(r)) for r in runs)} cases")
    for k in all_figures[0]:
        xs = [f[k] for f in all_figures]
        if len(xs) == 1 or None in xs:
            print(f"  {k:22} {show(xs[0])}")
        else:
            print(f"  {k:22} {show(float(st.mean(xs)))}   ({show(min(xs))} to {show(max(xs))})")
    for title, keys in (("language", lambda r: [r["lang"]]), ("tag", lambda r: r["tags"])):
        by = defaultdict(list)
        for run in runs:
            for r in run:
                for k in keys(r):
                    by[k].append(r)
        print(f"by {title}: right / wrong change / false claim / of")
        for k, rows in sorted(by.items()):
            c = Counter(r["verdict"] for r in rows)
            print(f"  {k:12} {c['right']:4} {c['wrongChange']:4} {c['falseClaim']:4} {len(rows):4}")
    if len(runs) > 1 and "id" in runs[0][0]:
        seen = defaultdict(set)
        for run in runs:
            for r in run:
                seen[r["id"]].add(r["verdict"])
        print("changes between runs:", ", ".join(k for k, v in seen.items() if len(v) > 1) or "none")
    if "--say" in sys.argv:
        for r in runs[0]:
            if r["verdict"] != "right" and "say" in r:
                print(f"{r['verdict']:17}{r['id']}: {' | '.join(r['say'])}\n"
                      f"{'':17}did {r['calls'] or 'nothing'}; said {r['reply']!r}\n{'':17}{r['why'][:260]}")


if __name__ == "__main__":
    main()
