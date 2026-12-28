#!/usr/bin/env bash
# ctl (controller): NFS server, MUNGE key, SLURM built from source, MariaDB + slurmdbd,
# slurmctld, accounting and the shared project folder.
# Safe to run more than once (vagrant provision).
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive

VER="${SLURM_VERSION:?SLURM_VERSION not set}"
DB_PASS="${SLURM_DB_PASS:-slurm_db_pass}"
CONFIGS=/vagrant/configs
SECRETS=/vagrant/.secrets       # synced with the laptop; ignored by git
PKGS=/vagrant/.cache/pkgs       # built packages; cn1 installs from here too
PROJECT=/shared/project

echo "==> [ctl] project folder and NFS export"
apt-get install -y -q nfs-kernel-server
mkdir -p "$PROJECT"/{src,jobs,bin,containers,logs,results,reports}
chown root:research "$PROJECT" "$PROJECT"/*/
chmod 2775 "$PROJECT" "$PROJECT"/*/
mkdir -p /etc/exports.d
install -m 644 "$CONFIGS/exports" /etc/exports.d/project.exports
systemctl enable --now nfs-server
exportfs -ra

echo "==> [ctl] MUNGE key: create once, reuse on every rebuild"
mkdir -p "$SECRETS"
if [ ! -s "$SECRETS/munge.key" ]; then
  mungekey -c -f -k /etc/munge/munge.key
  cp /etc/munge/munge.key "$SECRETS/munge.key"
fi
install -m 400 -o munge -g munge "$SECRETS/munge.key" /etc/munge/munge.key
systemctl enable munge
systemctl restart munge

echo "==> [ctl] SSH keys so 'ssh cn1' works for the admin and for researcher1"
for u in vagrant researcher1; do
  home="$(getent passwd "$u" | cut -d: -f6)"
  group="$(id -gn "$u")"
  install -d -m 700 -o "$u" -g "$group" "$home/.ssh"
  if [ ! -f "$home/.ssh/id_ed25519" ]; then
    sudo -u "$u" ssh-keygen -q -t ed25519 -N "" -f "$home/.ssh/id_ed25519"
  fi
  cp "$home/.ssh/id_ed25519.pub" "$SECRETS/$u.pub"
  printf 'Host cn1\n  StrictHostKeyChecking accept-new\n' > "$home/.ssh/config"
  chown "$u:$group" "$home/.ssh/config"
  chmod 600 "$home/.ssh/config"
done

echo "==> [ctl] build SLURM ${VER} from source (the slow part)"
apt-get install -y -q build-essential fakeroot devscripts wget mariadb-server
if ls "$PKGS"/slurm-smd_"${VER}"-*_amd64.deb &>/dev/null; then
  echo "    using the packages already built in .cache/pkgs"
else
  BUILD=/root/slurm-build
  mkdir -p "$BUILD" "$PKGS"
  cd "$BUILD"
  [ -s "slurm-${VER}.tar.bz2" ] || {
    wget -q -O download.tmp "https://download.schedmd.com/slurm/slurm-${VER}.tar.bz2"
    mv download.tmp "slurm-${VER}.tar.bz2"
  }
  rm -rf "slurm-${VER}"
  tar -xaf "slurm-${VER}.tar.bz2"
  apt-get build-dep -y -q "./slurm-${VER}"
  (cd "slurm-${VER}" && debuild --no-lintian -b -uc -us)
  cp "$BUILD"/slurm-smd*_"${VER}"-*.deb "$PKGS"/
  cd /
fi

echo "==> [ctl] install the controller and database packages"
apt-get install -y -q \
  "$PKGS"/slurm-smd_"${VER}"-*_amd64.deb \
  "$PKGS"/slurm-smd-client_"${VER}"-*_amd64.deb \
  "$PKGS"/slurm-smd-slurmctld_"${VER}"-*_amd64.deb \
  "$PKGS"/slurm-smd-slurmdbd_"${VER}"-*_amd64.deb

echo "==> [ctl] SLURM configuration, folders and start order"
install -d /etc/slurm
install -d -o slurm -g slurm /var/spool/slurmctld /var/log/slurm
install -m 644 "$CONFIGS/slurm.conf" "$CONFIGS/cgroup.conf" /etc/slurm/
sed "s|@DB_PASS@|${DB_PASS}|" "$CONFIGS/slurmdbd.conf.template" > /etc/slurm/slurmdbd.conf
chown slurm:slurm /etc/slurm/slurmdbd.conf
chmod 600 /etc/slurm/slurmdbd.conf
for s in slurmdbd slurmctld; do
  install -D -m 644 "$CONFIGS/systemd/$s.conf" "/etc/systemd/system/$s.service.d/override.conf"
done
systemctl daemon-reload

echo "==> [ctl] MariaDB user for SLURM accounting"
systemctl enable --now mariadb
mariadb -e "CREATE USER IF NOT EXISTS 'slurm'@'localhost' IDENTIFIED BY '${DB_PASS}';
            ALTER USER 'slurm'@'localhost' IDENTIFIED BY '${DB_PASS}';
            GRANT ALL ON slurm_acct_db.* TO 'slurm'@'localhost';"

echo "==> [ctl] start slurmdbd, register the cluster, start slurmctld"
systemctl enable slurmdbd slurmctld
systemctl restart slurmdbd
for _ in $(seq 1 30); do
  sacctmgr -n show cluster &>/dev/null && break
  sleep 2
done
# "Nothing new added" (already registered) is fine on a second run.
sacctmgr -i add cluster project || true
sacctmgr -i add account research Description="Research team" Organization=research || true
sacctmgr -i add user researcher1,researcher2 account=research || true
systemctl restart slurmctld

echo "==> [ctl] install the pi project into $PROJECT"
install -m 664 -g research /vagrant/project/src/*  "$PROJECT/src/"
install -m 775 -g research /vagrant/project/jobs/* "$PROJECT/jobs/"
gcc -O2 -fopenmp "$PROJECT/src/pi_openmp.c" -o "$PROJECT/bin/pi_openmp"

echo "==> [ctl] done"
systemctl is-active munge mariadb slurmdbd slurmctld nfs-server
