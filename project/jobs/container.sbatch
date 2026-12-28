#!/bin/bash
# The same Python program, run inside an Apptainer container.
# Usage: sbatch jobs/container.sbatch [steps] [output.json]
#SBATCH --job-name=pi-container
#SBATCH --chdir=/shared/project
#SBATCH --output=logs/%x-%j.out
#SBATCH --ntasks=1
#SBATCH --cpus-per-task=1
#SBATCH --mem=400M
#SBATCH --time=00:10:00
set -euo pipefail

steps="${1:-20000000}"
output="${2:-results/demo/container-$SLURM_JOB_ID.json}"

apptainer exec --bind /shared/project --pwd /shared/project containers/python.sif \
  python3 src/calculate_pi.py --steps "$steps" --output "$output"
