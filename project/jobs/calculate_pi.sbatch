#!/bin/bash
# Usage: sbatch jobs/calculate_pi.sbatch [steps] [output.json]
#SBATCH --job-name=pi-python
#SBATCH --chdir=/shared/project
#SBATCH --output=logs/%x-%j.out
#SBATCH --ntasks=1
#SBATCH --cpus-per-task=1
#SBATCH --mem=200M
#SBATCH --time=00:10:00
set -euo pipefail

steps="${1:-20000000}"
output="${2:-results/demo/python-$SLURM_JOB_ID.json}"

python3 src/calculate_pi.py --steps "$steps" --output "$output"
