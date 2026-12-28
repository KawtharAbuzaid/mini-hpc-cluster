#!/bin/bash
# Parallel C program. Choose the thread count with --cpus-per-task (1 or 2 on cn1).
# Usage: sbatch --cpus-per-task=2 jobs/openmp.sbatch [output.csv]
#SBATCH --job-name=pi-openmp
#SBATCH --chdir=/shared/project
#SBATCH --output=logs/%x-%j.out
#SBATCH --ntasks=1
#SBATCH --cpus-per-task=2
#SBATCH --mem=200M
#SBATCH --time=00:10:00
set -euo pipefail

output="${1:-results/demo/openmp-$SLURM_JOB_ID.csv}"
mkdir -p "$(dirname "$output")"

export OMP_NUM_THREADS="$SLURM_CPUS_PER_TASK"
bin/pi_openmp | tee "$output"
