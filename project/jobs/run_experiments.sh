#!/usr/bin/env bash
# Runs all 40 measured runs, one at a time so they never compete for CPU,
# then builds the reports. Run on ctl as researcher1:
#   bash /shared/project/jobs/run_experiments.sh
set -euo pipefail
cd /shared/project

RUNS=5
workload=results/python_workload/measured
execution=results/python_execution/measured
openmp=results/openmp/measured
mkdir -p "$workload" "$execution" "$openmp"

submit() { sbatch --quiet --wait "$@"; }

for run in $(seq 1 "$RUNS"); do
  echo "=== Round $run of $RUNS ==="

  echo "Experiment 1: workload size"
  for steps in 20000000 100000000; do
    submit jobs/calculate_pi.sbatch "$steps" "$workload/steps-$steps-run-$run.json"
  done

  echo "Experiment 2: direct, srun, sbatch, container"
  steps=100000000
  ssh cn1 "cd /shared/project && python3 src/calculate_pi.py --steps $steps --output $execution/direct-run-$run.json" >/dev/null
  srun --ntasks=1 --cpus-per-task=1 --mem=200M \
    python3 src/calculate_pi.py --steps "$steps" --output "$execution/srun-run-$run.json" >/dev/null
  submit jobs/calculate_pi.sbatch "$steps" "$execution/sbatch-run-$run.json"
  submit jobs/container.sbatch    "$steps" "$execution/container-run-$run.json"

  echo "Experiment 3: OpenMP threads"
  for threads in 1 2; do
    submit --cpus-per-task="$threads" jobs/openmp.sbatch "$openmp/threads-$threads-run-$run.csv"
  done
done

python3 src/build_reports.py
