# Mini HPC cluster with Vagrant

One command builds a two-node SLURM cluster on VirtualBox:

| Node | IP | Runs |
| --- | --- | --- |
| head-node | 192.168.56.10 | slurmctld, slurmdbd, MariaDB, NFS server, MUNGE |
| cn1 | 192.168.56.11 | slurmd, NFS client, MUNGE |

SLURM 26.05.6 is built from source on head-node; cn1 installs the same packages
from the shared folder `/shared/pkgs`.

## Requirements

- Windows, macOS or Linux with VirtualBox 7 and a recent Vagrant
- About 5 GB of free RAM and 25 GB of free disk
- Internet access during the first build

## Build the cluster

```bash
git clone https://github.com/KawtharAbuzaid/mini-hpc-cluster.git
cd mini-hpc-cluster
vagrant up
```

The first `vagrant up` takes 20-60 minutes, mostly compiling SLURM. The built
packages are kept in `.cache/pkgs`, so later rebuilds skip the compile.

To use another Ubuntu box (PowerShell example):

```powershell
$env:HPC_BOX = "bento/ubuntu-26.04"; vagrant up
```

## Use the cluster

Admin:

```bash
vagrant ssh head-node
sinfo                       # cn1 should be idle
srun -N1 hostname           # prints cn1
```

Researcher (from any SSH client, for example MobaXterm):

```bash
ssh researcher1@192.168.56.10      # password: hpc-demo-2026
cd /shared/projects/pi
sbatch pi_array.sh                 # Monte Carlo pi job array, runs on cn1
squeue                             # watch it run
python3 summary.py                 # results table
sacct --format=JobID,User%12,Account,JobName,State,Elapsed
```

## Everyday commands

| Task | Command |
| --- | --- |
| Start the cluster | `vagrant up` |
| Shut it down | `vagrant halt` |
| Re-run the setup scripts | `vagrant provision` |
| Rebuild one node from scratch | `vagrant destroy cn1 -f && vagrant up cn1` |
| Check status | `vagrant status` |

## Files

| Path | Purpose |
| --- | --- |
| `Vagrantfile` | Defines both VMs: IPs, CPUs, memory, setup scripts |
| `scripts/common.sh` | Every node: host names, time sync, swap, users with fixed IDs, MUNGE |
| `scripts/head.sh` | head-node: NFS, MUNGE key, SLURM build, MariaDB, slurmdbd, slurmctld, accounting |
| `scripts/compute.sh` | cn1: NFS mount, slurmd, MUNGE key and slurm.conf from head-node |
| `project/pi/` | Demo workload: `pi_mc.py`, `pi_array.sh`, `summary.py` |

## Notes

- This is a lab setup: the researcher password, the database password and the
  MUNGE key shared through `.secrets/` are for learning only. `.secrets/` is
  ignored by git; never commit it.
- Only one cluster can use the IPs 192.168.56.10 and .11 at a time. Power off
  any other VMs on those addresses before `vagrant up`.
- If `srun` reports "Protocol authentication error", the node clocks differ:
  `vagrant ssh cn1 -c "sudo systemctl restart systemd-timesyncd slurmd"`.
