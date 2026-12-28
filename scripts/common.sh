#!/usr/bin/env bash
# Runs on every node: host names, time, swap, users with fixed IDs, MUNGE package.
# Safe to run more than once (vagrant provision).
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive

RESEARCHER_PASSWORD="${RESEARCHER_PASSWORD:-hpc-demo-2026}"

echo "==> [common] host names"
# Vagrant maps the node's own name to 127.0.x.1; SLURM needs the cluster IP instead.
sed -i -E '/^127\.0\.[12]\.1[[:space:]]/d' /etc/hosts
grep -q '^192.168.56.10 head-node' /etc/hosts || echo '192.168.56.10 head-node' >> /etc/hosts
grep -q '^192.168.56.11 cn1'       /etc/hosts || echo '192.168.56.11 cn1'       >> /etc/hosts

echo "==> [common] time zone and NTP (MUNGE needs matching clocks)"
timedatectl set-timezone Asia/Riyadh
timedatectl set-ntp true || true

echo "==> [common] swap (safety net for a small laptop)"
if [ -z "$(swapon --show --noheadings)" ]; then
  fallocate -l 1G /swapfile
  chmod 600 /swapfile
  mkswap /swapfile >/dev/null
  swapon /swapfile
  grep -q '^/swapfile ' /etc/fstab || echo '/swapfile none swap sw 0 0' >> /etc/fstab
fi

echo "==> [common] users and groups with the same IDs on every node"
make_group() { getent group "$1" >/dev/null || groupadd -g "$2" "$1"; }
make_user()  { local name="$1"; shift; id "$name" &>/dev/null || useradd "$@" "$name"; }

make_group munge 966
make_user  munge -u 966 -g munge -m -d /var/lib/munge -s /sbin/nologin -c "MUNGE Uid N Gid Emporium"
make_group slurm 967
make_user  slurm -u 967 -g slurm -m -d /var/lib/slurm -s /bin/bash -c "SLURM workload manager"
make_group research 2000
make_user  researcher1 -u 2001 -g research -M -d /shared/home/researcher1 -s /bin/bash
make_user  researcher2 -u 2002 -g research -M -d /shared/home/researcher2 -s /bin/bash
echo "researcher1:${RESEARCHER_PASSWORD}" | chpasswd
echo "researcher2:${RESEARCHER_PASSWORD}" | chpasswd

echo "==> [common] SSH password login (lets researchers log in from MobaXterm)"
# Files in sshd_config.d are read in order and the first value wins, so this one goes first.
echo 'PasswordAuthentication yes' > /etc/ssh/sshd_config.d/01-hpc-password.conf
systemctl restart ssh

echo "==> [common] packages"
apt-get update -q
apt-get install -y -q munge libmunge2 nfs-common

echo "==> [common] done"
