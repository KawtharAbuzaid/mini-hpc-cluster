#!/usr/bin/env bash
# cn1 (compute node): mount the project folder, install slurmd from the packages ctl built,
# copy the MUNGE key, install Apptainer, start slurmd.
# Safe to run more than once (vagrant provision).
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive

VER="${SLURM_VERSION:?SLURM_VERSION not set}"
APPTAINER="${APPTAINER_VERSION:?APPTAINER_VERSION not set}"
CONFIGS=/vagrant/configs
SECRETS=/vagrant/.secrets
PKGS=/vagrant/.cache/pkgs
PROJECT=/shared/project

echo "==> [cn1] mount ctl:$PROJECT"
mkdir -p "$PROJECT"
grep -q "^ctl:$PROJECT " /etc/fstab || grep '^ctl:' "$CONFIGS/cn1-nfs-mount.txt" >> /etc/fstab
systemctl daemon-reload
systemctl start shared-project.automount
for _ in $(seq 1 12); do
  [ -d "$PROJECT/src" ] && break
  sleep 5
done
[ -d "$PROJECT/src" ] || { echo "ERROR: $PROJECT is not mounted. Is ctl up?"; exit 1; }

echo "==> [cn1] install the compute node packages"
ls "$PKGS"/slurm-smd-slurmd_"${VER}"-*_amd64.deb >/dev/null || {
  echo "ERROR: no SLURM packages found. Run 'vagrant up ctl' first."; exit 1; }
apt-get install -y -q wget libgomp1 \
  "$PKGS"/slurm-smd_"${VER}"-*_amd64.deb \
  "$PKGS"/slurm-smd-client_"${VER}"-*_amd64.deb \
  "$PKGS"/slurm-smd-slurmd_"${VER}"-*_amd64.deb

echo "==> [cn1] MUNGE key from ctl (never create one here)"
install -m 400 -o munge -g munge "$SECRETS/munge.key" /etc/munge/munge.key
systemctl enable munge
systemctl restart munge

echo "==> [cn1] accept the SSH keys created on ctl"
for u in vagrant researcher1; do
  home="$(getent passwd "$u" | cut -d: -f6)"
  group="$(id -gn "$u")"
  keys="$home/.ssh/authorized_keys"
  install -d -m 700 -o "$u" -g "$group" "$home/.ssh"
  touch "$keys"
  grep -qxFf "$SECRETS/$u.pub" "$keys" || cat "$SECRETS/$u.pub" >> "$keys"
  chown "$u:$group" "$keys"
  chmod 600 "$keys"
done

echo "==> [cn1] Apptainer ${APPTAINER} and the Python container image"
deb="/vagrant/.cache/apptainer_${APPTAINER}_amd64.deb"
if [ ! -s "$deb" ]; then
  wget -q -O "$deb.tmp" "https://github.com/apptainer/apptainer/releases/download/v${APPTAINER}/apptainer_${APPTAINER}_amd64.deb"
  mv "$deb.tmp" "$deb"
fi
apt-get install -y -q "$deb"
if [ ! -s "$PROJECT/containers/python.sif" ]; then
  # Built on the local disk, then copied, because NFS maps root to nobody.
  sudo -u researcher1 -H bash -c "
    set -e
    apptainer pull --force /tmp/python.sif docker://python:3.12-slim
    cp /tmp/python.sif $PROJECT/containers/python.sif
    rm /tmp/python.sif"
fi

echo "==> [cn1] SLURM configuration and start order"
install -d /etc/slurm
install -d -o slurm -g slurm /var/spool/slurmd /var/log/slurm
install -m 644 "$CONFIGS/slurm.conf" "$CONFIGS/cgroup.conf" /etc/slurm/
install -D -m 644 "$CONFIGS/systemd/slurmd.conf" /etc/systemd/system/slurmd.service.d/override.conf
systemctl daemon-reload
systemctl enable slurmd
systemctl restart slurmd
sleep 5
scontrol update nodename=cn1 state=resume 2>/dev/null || true

echo "==> [cn1] done"
systemctl is-active munge slurmd
