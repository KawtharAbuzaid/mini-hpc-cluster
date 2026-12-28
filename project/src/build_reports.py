import csv
import json
import math
import statistics
from collections import defaultdict
from pathlib import Path

BASE = Path("/shared/project")
RESULTS = BASE / "results"
REPORTS = BASE / "reports"

rows = []


def check_files(directory, expected):
    actual = {
        p.name for p in directory.iterdir()
        if p.is_file()
    }

    if actual != expected:
        raise ValueError(
            f"{directory}\n"
            f"Missing: {sorted(expected - actual)}\n"
            f"Unexpected: {sorted(actual - expected)}"
        )


def add_result(experiment, method, steps, threads, run, path, data):
    elapsed = float(data["elapsed_seconds"])
    pi = float(data["pi"])

    if int(data["steps"]) != steps:
        raise ValueError(f"Wrong workload: {path}")

    if not math.isfinite(elapsed) or elapsed <= 0:
        raise ValueError(f"Invalid runtime: {path}")

    if not math.isfinite(pi) or abs(pi - math.pi) > 1e-8:
        raise ValueError(f"Unexpected pi estimate: {path}")

    if experiment == "openmp":
        if int(data["threads"]) != threads:
            raise ValueError(f"Wrong thread count: {path}")
        hostname = ""
    else:
        hostname = data["hostname"]
        if hostname != "cn1":
            raise ValueError(f"Unexpected hostname: {path}")

    rows.append({
        "experiment": experiment,
        "method": method,
        "steps": steps,
        "threads": threads,
        "run": run,
        "hostname": hostname,
        "pi": pi,
        "calculation_seconds": elapsed,
        "source": str(path.relative_to(BASE)),
    })


# Experiment 1: workload sizes.
directory = RESULTS / "python_workload" / "measured"

expected = {
    f"steps-{steps}-run-{run}.json"
    for steps in (20_000_000, 100_000_000)
    for run in range(1, 6)
}

check_files(directory, expected)

for steps in (20_000_000, 100_000_000):
    for run in range(1, 6):
        path = directory / f"steps-{steps}-run-{run}.json"
        add_result(
            "python_workload", "sbatch", steps, 1, run,
            path, json.loads(path.read_text())
        )


# Experiment 2: execution methods.
directory = RESULTS / "python_execution" / "measured"
methods = ("direct", "srun", "sbatch", "container")

expected = {
    f"{method}-run-{run}.json"
    for method in methods
    for run in range(1, 6)
}

check_files(directory, expected)

for method in methods:
    for run in range(1, 6):
        path = directory / f"{method}-run-{run}.json"
        add_result(
            "python_execution", method, 100_000_000, 1, run,
            path, json.loads(path.read_text())
        )


# Experiment 3: OpenMP threads.
directory = RESULTS / "openmp" / "measured"

expected = {
    f"threads-{threads}-run-{run}.csv"
    for threads in (1, 2)
    for run in range(1, 6)
}

check_files(directory, expected)

for threads in (1, 2):
    for run in range(1, 6):
        path = directory / f"threads-{threads}-run-{run}.csv"

        with path.open(newline="") as file:
            records = list(csv.DictReader(file))

        if len(records) != 1:
            raise ValueError(f"Expected one result row: {path}")

        add_result(
            "openmp", "openmp", 5_000_000_000, threads, run,
            path, records[0]
        )


# Write reports only after all input results pass validation.
REPORTS.mkdir(parents=True, exist_ok=True)
raw_directory = REPORTS / "raw"
raw_directory.mkdir(exist_ok=True)

raw_columns = [
    "experiment", "method", "steps", "threads", "run",
    "hostname", "pi", "calculation_seconds", "source"
]

summary_columns = [
    "method", "steps", "threads", "runs",
    "median_seconds", "mean_seconds",
    "min_seconds", "max_seconds", "stdev_seconds",
    "speedup_vs_one_thread"
]

for experiment in ("python_workload", "python_execution", "openmp"):
    selected = [
        row for row in rows
        if row["experiment"] == experiment
    ]

    raw_path = raw_directory / f"{experiment}_runs.csv"

    with raw_path.open("w", newline="") as file:
        writer = csv.DictWriter(file, fieldnames=raw_columns)
        writer.writeheader()
        writer.writerows(selected)

    groups = defaultdict(list)

    for row in selected:
        key = (row["method"], row["steps"], row["threads"])
        groups[key].append(row["calculation_seconds"])

    baseline = None
    if experiment == "openmp":
        baseline = statistics.median(
            groups[("openmp", 5_000_000_000, 1)]
        )

    summary_path = REPORTS / f"{experiment}_summary.csv"

    with summary_path.open("w", newline="") as file:
        writer = csv.DictWriter(file, fieldnames=summary_columns)
        writer.writeheader()

        print(f"\n{experiment}")
        print("Method | Steps | Threads | Runs | Median seconds")

        for (method, steps, threads), times in sorted(groups.items()):
            median = statistics.median(times)

            writer.writerow({
                "method": method,
                "steps": steps,
                "threads": threads,
                "runs": len(times),
                "median_seconds": f"{median:.6f}",
                "mean_seconds": f"{statistics.mean(times):.6f}",
                "min_seconds": f"{min(times):.6f}",
                "max_seconds": f"{max(times):.6f}",
                "stdev_seconds": f"{statistics.stdev(times):.6f}",
                "speedup_vs_one_thread": (
                    f"{baseline / median:.3f}"
                    if baseline is not None else ""
                ),
            })

            print(
                f"{method} | {steps:,} | {threads} | "
                f"{len(times)} | {median:.6f}"
            )

print(f"\nValidated {len(rows)} measured results.")
print(f"Reports saved in: {REPORTS}")
