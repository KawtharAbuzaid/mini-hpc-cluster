#!/usr/bin/env python3
"""Summarize Monte Carlo pi results into a table."""
import glob, sys

rows = []
for path in glob.glob("results/result_*.csv"):
    with open(path) as f:
        s, pi, err, t, host, job = f.read().strip().split(",")
        rows.append((int(s), float(pi), float(err), float(t), host, job))

if not rows:
    sys.exit("No results found in results/")

rows.sort()
print(f"{'Samples':>12} {'Pi estimate':>12} {'Error':>10} {'Time (s)':>9} {'Samples/s':>12}  Host")
print("-" * 70)
for s, pi, err, t, host, job in rows:
    rate = s / t if t > 0 else 0
    print(f"{s:>12,} {pi:>12.6f} {err:>10.6f} {t:>9.3f} {rate:>12,.0f}  {host}")
print("-" * 70)
print(f"Runs: {len(rows)} | Total CPU time: {sum(r[3] for r in rows):.2f} s")
