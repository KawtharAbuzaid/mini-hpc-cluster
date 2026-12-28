#!/bin/bash
#SBATCH --job-name=pi_mc
#SBATCH --account=research
#SBATCH --partition=test
#SBATCH --ntasks=1
#SBATCH --cpus-per-task=1
#SBATCH --mem=200M
#SBATCH --array=0-3
#SBATCH --output=logs/pi_%A_%a.out

SIZES=(100000 1000000 5000000 10000000)
N=${SIZES[$SLURM_ARRAY_TASK_ID]}
echo "Task $SLURM_ARRAY_TASK_ID on $(hostname): $N samples"
python3 pi_mc.py "$N" results
