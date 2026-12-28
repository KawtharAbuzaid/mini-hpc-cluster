#!/usr/bin/env bash
# cn1 (compute node): mount /shared, install slurmd from the packages head-node built,
# copy the MUNGE key and slurm.conf from head-node, start slurmd.
# Safe to run more than once (vagrant provision).
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive

VER="${SLURM_VERSION:?SLURM_VERSION not set}"
SECRETS=/vagrant/.secrets

echo "==> [cn1] mount head-node:/shared"
mkdir -p /shared
grep -q '^head-node:/shared ' /etc/fstab || \
  echo 'head-node:/shared /shared nfs defaults,_netdev 0 0' >> /etc/fstab
systemctl daemon-reload
for _ in $(seq 1 30); do
  mountpoint -q /shared && break
  mount /shared 2>/dev/null || sleep 5
done
mountpoint -q /shared || { echo "ERROR: /shared is not mounted. Is head-node up?"; exit 1; }

echo "==> [cn1] wait for the packages head-node built"
for _ in $(seq 1 60); do
  ls /shared/pkgs/slurm-smd-slurmd_"${VER}"-*_amd64.deb &>/dev/null && break
  sleep 10
done

echo "==> [cn1] install the compute node packages only"
apt-get install -y -q \
  /shared/pkgs/slurm-smd_"${VER}"-*_amd64.deb \
  /shared/pkgs/slurm-smd-client_"${VER}"-*_amd64.deb \
  /shared/pkgs/slurm-smd-slurmd_"${VER}"-*_amd64.deb

echo "==> [cn1] MUNGE key from head-node (never create one here)"
cp "$SECRETS/munge.key" /etc/munge/munge.key
chown munge: /etc/munge/munge.key
chmod 400 /etc/munge/munge.key
systemctl enable munge
systemctl restart munge

echo "==> [cn1] admin SSH access from head-node"
install -d -m 700 -o vagrant -g vagrant /home/vagrant/.ssh
touch /home/vagrant/.ssh/authorized_keys
grep -qF "$(cat "$SECRETS/head_vagrant.pub")" /home/vagrant/.ssh/authorized_keys || \
  cat "$SECRETS/head_vagrant.pub" >> /home/vagrant/.ssh/authorized_keys
chown vagrant:vagrant /home/vagrant/.ssh/authorized_keys
chmod 600 /home/vagrant/.ssh/authorized_keys

echo "==> [cn1] slurm.conf, folders and logs"
mkdir -p /etc/slurm /var/spool/slurm/slurmd /var/log/slurm
cp /shared/config/slurm.conf /etc/slurm/slurm.conf
chmod 644 /etc/slurm/slurm.conf
chown -R slurm:slurm /var/spool/slurm /var/log/slurm

echo "==> [cn1] start order: slurmd waits for the network, MUNGE and /shared"
mkdir -p /etc/systemd/system/slurmd.service.d
cat > /etc/systemd/system/slurmd.service.d/override.conf <<'EOF'
[Unit]
After=network-online.target munge.service remote-fs.target
Wants=network-online.target

[Service]
Restart=on-failure
RestartSec=10
EOF
systemctl daemon-reload
systemctl enable slurmd
systemctl restart slurmd
sleep 5
scontrol update nodename=cn1 state=resume 2>/dev/null || true

echo "==> [cn1] done"
systemctl is-active munge slurmd
