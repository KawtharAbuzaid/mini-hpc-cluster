# 💻 Mini HPC Cluster

![SLURM](https://img.shields.io/badge/SLURM-26.05.6-1f6feb)
![Ubuntu](https://img.shields.io/badge/Ubuntu-24.04-E95420?logo=ubuntu&logoColor=white)
![Vagrant](https://img.shields.io/badge/Vagrant-VirtualBox-1868F2?logo=vagrant&logoColor=white)
![Python](https://img.shields.io/badge/Python-3-3776AB?logo=python&logoColor=white)
![OpenMP](https://img.shields.io/badge/C-OpenMP-A8B9CC?logo=c&logoColor=white)
![Apptainer](https://img.shields.io/badge/Apptainer-1.6.1-2C7BB6)

A two-node SLURM cluster that runs on one laptop. `vagrant up` builds it: a controller, a compute node, shared storage, job accounting, and a small project that calculates pi in several ways and compares the run times.

Built as the final project of an HPC internship: *Build a Mini HPC Service*.

## 📑 Contents

[Summary](#-summary) · [Architecture](#-architecture) · [Tech stack](#-tech-stack) · [Requirements](#-requirements) · [Getting started](#-getting-started) · [Using the cluster](#-using-the-cluster) · [Experiments](#-experiments) · [Results](#-results) · [Project structure](#-project-structure) · [Managing the VMs](#-managing-the-vms) · [Troubleshooting](#-troubleshooting) · [Security](#-security)

## 📌 Summary

A small research team needs a place to submit jobs, monitor them and collect the results. On this cluster, a researcher can:

- log in to the controller over SSH
- submit batch jobs and open interactive sessions through SLURM
- run Python, parallel C (OpenMP) and containerized programs
- find the output in a shared folder that both nodes see
- turn the measured run times into CSV reports with one script

## 🧱 Architecture

```mermaid
flowchart TB
    user["Researcher's laptop"]
    subgraph net["Private network 192.168.56.0/24"]
        subgraph ctl["ctl - controller - 192.168.56.10"]
            slurmctld["slurmctld: schedules jobs"]
            slurmdbd["slurmdbd: job accounting"]
            db[("MariaDB")]
            nfs[("NFS server: /shared/project")]
        end
        subgraph cn1["cn1 - compute node - 192.168.56.11"]
            slurmd["slurmd: starts jobs"]
            jobs["Python, OpenMP and Apptainer jobs"]
        end
    end
    user -->|SSH| ctl
    slurmctld -->|sends jobs| slurmd
    slurmd --> jobs
    slurmctld --> slurmdbd
    slurmdbd --> db
    jobs -->|results over NFS| nfs
```

| Node | Role | Runs | CPUs | Memory |
| --- | --- | --- | --- | --- |
| `ctl` | Controller and login node | slurmctld, slurmdbd, MariaDB, NFS server, MUNGE | 2 | 3 GB |
| `cn1` | Compute node, where every job runs | slurmd, NFS client, MUNGE, Apptainer | 2 | 2 GB |

**What happens when you submit a job:** `sbatch` hands the script to `slurmctld` on `ctl`. When the cores and memory you asked for are free, `slurmctld` sends the job to `slurmd` on `cn1`. The job writes its results to `/shared/project`, so you can read them from `ctl` straight away. `slurmdbd` keeps a record of the job in MariaDB.

## 🧰 Tech stack

| Tool | What it does here |
| --- | --- |
| VirtualBox and Vagrant | Create and set up the two virtual machines |
| Ubuntu 24.04 | Operating system on both nodes |
| SLURM 26.05.6 | Schedules and runs jobs, built from source |
| MUNGE | Proves to each node that a message came from the other |
| MariaDB and slurmdbd | Store the job history shown by `sacct` |
| NFS | Shares `/shared/project` from `ctl` to `cn1` |
| cgroups | Keep each job inside the cores and memory it asked for |
| Python 3 | Pi calculation and the report script |
| C and OpenMP | Parallel version of the calculation |
| Apptainer | Runs the Python version in a container |

## ✅ Requirements

| | You need |
| --- | --- |
| Computer | 64-bit Intel or AMD processor with virtualization turned on in the BIOS/UEFI (Apple Silicon is not supported) |
| Memory | 8 GB minimum, with about 5 GB free for the VMs |
| Disk | About 25 GB free |
| Software | [VirtualBox 7](https://www.virtualbox.org/wiki/Downloads), [Vagrant](https://developer.hashicorp.com/vagrant/install) and [Git](https://git-scm.com/downloads) |
| Internet | For the first build |

## 🚀 Getting started

Run these commands in PowerShell on Windows, or in a terminal on Linux or macOS.

**1. Check that the tools are installed**

```bash
vagrant --version
git --version
```

**2. Download the project**

```bash
git clone https://github.com/KawtharAbuzaid/mini-hpc-cluster.git
cd mini-hpc-cluster
```

**3. Build the cluster**

```bash
vagrant up
```

The first build takes roughly 20 to 60 minutes, because SLURM is compiled from source. The packages are kept in `.cache/`, so later builds skip that step.

> [!NOTE]
> The cluster uses 192.168.56.10 and 192.168.56.11. Shut down any other VM on those addresses first.

**4. Check that everything works**

```bash
vagrant ssh ctl -c "sudo bash /vagrant/scripts/verify.sh"
```

Every line should say `PASS`, ending with `Cluster is ready.` If not, see [Troubleshooting](#-troubleshooting).

**5. Log in as a researcher**

```bash
ssh researcher1@192.168.56.10
```

The password is `hpc-demo-2026`. There is also a `researcher2` with the same password.

**6. Submit your first job**

```bash
cd /shared/project
sbatch jobs/calculate_pi.sbatch
squeue
```

When the job disappears from `squeue`, it is done. Read its result:

```bash
cat logs/pi-python-*.out
```

## 🧪 Using the cluster

Run these on `ctl` as `researcher1`, from `/shared/project`.

### Submit jobs

| Job | Command |
| --- | --- |
| Python | `sbatch jobs/calculate_pi.sbatch 100000000` |
| OpenMP, 2 threads | `sbatch --cpus-per-task=2 jobs/openmp.sbatch` |
| Container | `sbatch jobs/container.sbatch 100000000` |
| Interactive shell on `cn1` | `srun --mem=200M --pty bash` |

The number is how many steps to calculate. Type `exit` to leave the interactive shell and free the node.

> [!TIP]
> Always ask for memory with `--mem`. Without it, SLURM gives the job all of `cn1`'s memory and other jobs have to wait.

### Monitor jobs

| To see | Command |
| --- | --- |
| Whether `cn1` is available | `sinfo` |
| Waiting and running jobs | `squeue` |
| Details of one job | `scontrol show job <job-id>` |
| Finished jobs | `sacct -X --format=JobID,JobName,State,Elapsed,NodeList` |
| Stop a job | `scancel <job-id>` |

### Find the output

| Folder in `/shared/project` | Contents |
| --- | --- |
| `logs/` | What each job printed, named `<job-name>-<job-id>.out` |
| `results/demo/` | Result files from jobs you submit yourself |
| `results/<experiment>/measured/` | Result files from the full experiments |
| `reports/` | Summary tables |

## 📊 Experiments

All programs calculate pi with the midpoint rule: they split the area under 4 / (1 + x²) between 0 and 1 into thin strips and add them up. More steps mean more work for the CPU.

| # | Question | What is compared | Steps |
| --- | --- | --- | --- |
| 1 | How does run time grow with the workload? | Two workload sizes, Python | 20 million and 100 million |
| 2 | Do SLURM or a container slow the calculation down? | Direct on `cn1`, `srun`, `sbatch`, container | 100 million |
| 3 | How much faster are two threads than one? | OpenMP with 1 and 2 threads | 5 billion |

Each case runs 5 times, 40 runs in total. Run them all and build the reports with:

```bash
bash /shared/project/jobs/run_experiments.sh
```

The runs go one at a time so they don't compete for the CPU. Allow 10 to 20 minutes. Then [`build_reports.py`](project/src/build_reports.py) checks that all 40 files are there and correct before it writes:

- `reports/python_workload_summary.csv`
- `reports/python_execution_summary.csv`
- `reports/openmp_summary.csv`
- `reports/raw/`, with every single run

Times cover the calculation only. They leave out queue time and container start-up. In experiment 2, the container uses its own Python build, so a small difference can come from Python and not from the container.

## 📈 Results

<!-- TODO: fill in from reports/*_summary.csv, then delete this comment. -->

Median of 5 runs.

| Experiment | Case | Median seconds |
| --- | --- | --- |
| Workload | 20 million steps | _to be added_ |
| Workload | 100 million steps | _to be added_ |
| Execution | Direct | _to be added_ |
| Execution | `srun` | _to be added_ |
| Execution | `sbatch` | _to be added_ |
| Execution | Container | _to be added_ |
| OpenMP | 1 thread | _to be added_ |
| OpenMP | 2 threads | _to be added_ |

## 📂 Project structure

```text
mini-hpc-cluster/
├── Vagrantfile                  Defines both VMs: addresses, CPUs, memory
├── configs/
│   ├── slurm.conf               Main SLURM configuration, used by both nodes
│   ├── cgroup.conf              Core and memory limits for jobs
│   ├── slurmdbd.conf.template   Accounting service configuration
│   ├── exports                  NFS share on ctl
│   ├── cn1-nfs-mount.txt        NFS mount line for cn1's /etc/fstab
│   └── systemd/                 Start order of the SLURM services
├── scripts/
│   ├── common.sh                Setup for both nodes: hosts, clock, users, MUNGE
│   ├── ctl.sh                   Controller setup
│   ├── cn1.sh                   Compute node setup
│   └── verify.sh                Health check
├── project/                     Copied to /shared/project on the cluster
│   ├── src/
│   │   ├── calculate_pi.py      Pi in Python
│   │   ├── pi_openmp.c          Pi in C with OpenMP
│   │   └── build_reports.py     Checks the results and builds the reports
│   └── jobs/
│       ├── calculate_pi.sbatch  Python job
│       ├── openmp.sbatch        OpenMP job
│       ├── container.sbatch     Container job
│       └── run_experiments.sh   Runs all 40 measurements
└── docs/
    └── troubleshooting.md       Problems we met and how we solved them
```

## 🔄 Managing the VMs

Run these on your laptop, in the project folder.

| Task | Command |
| --- | --- |
| Start | `vagrant up` |
| Shut down | `vagrant halt` |
| Check status | `vagrant status` |
| Log in as admin | `vagrant ssh ctl` |
| Apply changes to `configs/`, `scripts/` or `project/` | `vagrant provision` |
| Rebuild the compute node | `vagrant destroy cn1 -f`, then `vagrant up cn1` |
| Delete everything, results included | `vagrant destroy -f` |

## 🔧 Troubleshooting

| Problem | Try this |
| --- | --- |
| `Unable to contact slurm controller` | On `ctl`: `sudo systemctl restart slurmdbd slurmctld` |
| `Protocol authentication error` | The clocks differ. On both nodes: `sudo systemctl restart systemd-timesyncd` |
| `cn1` is `down` or `drained` in `sinfo` | On `ctl`: `sudo scontrol update nodename=cn1 state=resume` |
| `/shared/project` is empty on `cn1` | Check that `ctl` is running, then on `cn1`: `sudo systemctl restart shared-project.automount` |
| A job stays `PENDING` | `squeue` shows the reason in its last column. `Resources` means `cn1` is busy |

The problems we met while building the cluster, with causes and fixes, are in [docs/troubleshooting.md](docs/troubleshooting.md).

## 🔒 Security

This is a learning environment for a private network on one laptop. The passwords in this repository are public, so don't reuse them or expose the VMs to another network. To choose your own researcher password, set `RESEARCHER_PASSWORD` before `vagrant up`.

The first build creates the MUNGE key in `.secrets/`. Git ignores that folder; never commit it.
