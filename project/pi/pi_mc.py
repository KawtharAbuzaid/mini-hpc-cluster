#!/usr/bin/env python3
"""Estimate pi with Monte Carlo sampling (CPU-bound, standard library only)."""
import math, os, random, socket, sys, time

samples = int(sys.argv[1]) if len(sys.argv) > 1 else 1_000_000
out_dir = sys.argv[2] if len(sys.argv) > 2 else "results"
random.seed(42)

start = time.perf_counter()
inside = 0
for _ in range(samples):
    x, y = random.random(), random.random()
    if x * x + y * y <= 1.0:
        inside += 1
elapsed = time.perf_counter() - start

pi_est = 4 * inside / samples
error = abs(pi_est - math.pi)
job = os.environ.get("SLURM_JOB_ID", "local")
task = os.environ.get("SLURM_ARRAY_TASK_ID", "0")

os.makedirs(out_dir, exist_ok=True)
line = f"{samples},{pi_est:.6f},{error:.6f},{elapsed:.3f},{socket.gethostname()},{job}\n"
with open(os.path.join(out_dir, f"result_{job}_{task}.csv"), "w") as f:
    f.write(line)
print(f"samples={samples} pi={pi_est:.6f} error={error:.6f} time={elapsed:.3f}s host={socket.gethostname()}")
