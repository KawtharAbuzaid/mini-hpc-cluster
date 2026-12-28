# 🔧 Problems we met and how we solved them

These come from building the first version of the cluster by hand. For problems inside the VMs, the last column says how this repository avoids them.

## 🌟 Main example: SLURM did not start after a reboot

**What we saw:** after every reboot, SLURM commands failed with `Unable to contact slurm controller`.

**Cause:** `slurmctld` started before the network and `slurmdbd` were ready, so it stopped. Nothing started it again.

**Fix:** a systemd override that makes `slurmctld` wait for the services it needs, and retries if it still fails:

```ini
[Unit]
After=network-online.target slurmdbd.service munge.service

[Service]
Restart=on-failure
RestartSec=10
```

`slurmd` on `cn1` has a similar override. SLURM now comes up by itself after every boot. The files are in [`configs/systemd/`](../configs/systemd).

## 🐧 Problems inside the VMs

| Problem | Cause | Fix | In this repository |
| --- | --- | --- | --- |
| `srun`: `Protocol authentication error` | The clocks of the two nodes differed, so MUNGE rejected the messages | Synchronized the clocks | `common.sh` turns on time synchronization |
| `apt`: `Release file is not valid yet` | The VM clock was 3 hours behind | Corrected the time | `common.sh` sets the time zone and synchronization |
| No network after a reboot | NetworkManager was not enabled | `sudo systemctl enable --now NetworkManager` | Vagrant configures the network |
| `cn1` froze with a kernel panic | The laptop was overloaded | Reduced each VM to 2 CPUs and ran `cn1` without a desktop | Both VMs have 2 CPUs and no desktop |

## 💻 Problems on the laptop

| Problem | Cause | Fix |
| --- | --- | --- |
| VM paused with `VERR_DISK_FULL` | The laptop's disk was full | Moved the VMs to a drive with more space |
| VirtualBox lost its list of VMs | `VirtualBox.xml` was corrupted (0 bytes) | Restored it from `VirtualBox.xml-prev` |

## 🔍 Where to look first

| Where | Command |
| --- | --- |
| Controller log, on `ctl` | `sudo tail -50 /var/log/slurm/slurmctld.log` |
| Accounting log, on `ctl` | `sudo tail -50 /var/log/slurm/slurmdbd.log` |
| Compute node log, on `cn1` | `sudo tail -50 /var/log/slurm/slurmd.log` |
| Service status | `systemctl status slurmctld` |
| Test MUNGE between nodes, on `ctl` | `munge -n \| ssh cn1 unmunge` |
