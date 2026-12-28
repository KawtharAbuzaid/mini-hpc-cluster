#!/usr/bin/env bash
# head-node: NFS server, MUNGE key, SLURM built from source, MariaDB + slurmdbd,
# slurmctld, accounting and the researcher project folder.
# Safe to run more than once (vagrant provision).
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive

VER="${SLURM_VERSION:?SLURM_VERSION not set}"
DB_PASS="${SLURM_DB_PASS:-slurm_db_pass}"
SECRETS=/vagrant/.secrets       # synced with the host; ignored by git
CACHE=/vagrant/.cache/pkgs      # keeps the built packages so a rebuild skips compiling

echo "==> [head] NFS server: share /shared with the cluster network"
apt-get install -y -q nfs-kernel-server
mkdir -p /shared/{home,projects,pkgs,config}
chmod 755 /shared
grep -q '^/shared ' /etc/exports || echo '/shared 192.168.56.0/24(rw,sync,no_subtree_check)' >> /etc/exports
exportfs -ra
systemctl enable --now nfs-server

echo "==> [head] researcher homes and the shared project folder"
for u in researcher1 researcher2; do
  if [ ! -d "/shared/home/$u" ]; then
    mkdir -p "/shared/home/$u"
    cp -R /etc/skel/. "/shared/home/$u/"
    chown -R "$u:research" "/shared/home/$u"
    chmod 750 "/shared/home/$u"
  fi
done
chown root:research /shared/projects
chmod 2770 /shared/projects

echo "==> [head] MUNGE key: create once, reuse on every rebuild"
mkdir -p "$SECRETS"
if [ -s "$SECRETS/munge.key" ]; then
  cp "$SECRETS/munge.key" /etc/munge/munge.key
else
  mungekey -c -f -k /etc/munge/munge.key
  cp /etc/munge/munge.key "$SECRETS/munge.key"
fi
chown munge: /etc/munge/munge.key
chmod 400 /etc/munge/munge.key
systemctl enable munge
systemctl restart munge

echo "==> [head] SSH key so the admin user can run 'ssh cn1 ...'"
if [ ! -f /home/vagrant/.ssh/id_ed25519 ]; then
  sudo -u vagrant ssh-keygen -q -t ed25519 -N "" -f /home/vagrant/.ssh/id_ed25519
fi
cp /home/vagrant/.ssh/id_ed25519.pub "$SECRETS/head_vagrant.pub"
cat > /home/vagrant/.ssh/config <<'EOF'
Host cn1
  StrictHostKeyChecking accept-new
EOF
chown vagrant:vagrant /home/vagrant/.ssh/config
chmod 600 /home/vagrant/.ssh/config

echo "==> [head] build SLURM ${VER} from source (the slow part: 10-40 minutes)"
apt-get install -y -q build-essential fakeroot devscripts equivs wget mariadb-server libmariadb-dev libmunge-dev
if ! ls /shared/pkgs/slurm-smd_"${VER}"-*_amd64.deb &>/dev/null; then
  if ls "$CACHE"/slurm-smd_"${VER}"-*_amd64.deb &>/dev/null; then
    echo "    using cached packages from $CACHE"
    cp "$CACHE"/*.deb /shared/pkgs/
  else
    BUILD=/root/slurm-build
    mkdir -p "$BUILD"
    cd "$BUILD"
    [ -f "slurm-${VER}.tar.bz2" ] || wget -q "https://download.schedmd.com/slurm/slurm-${VER}.tar.bz2"
    rm -rf "slurm-${VER}"
    tar -xaf "slurm-${VER}.tar.bz2"
    cd "slurm-${VER}"
    mk-build-deps -i -r -t "apt-get -y -q --no-install-recommends" debian/control
    debuild --no-lintian -b -uc -us
    cp "$BUILD"/slurm-smd*_"${VER}"-*.deb /shared/pkgs/
    mkdir -p "$CACHE"
    cp /shared/pkgs/*.deb "$CACHE"/
    cd /
  fi
fi

echo "==> [head] install the controller and database packages"
apt-get install -y -q \
  /shared/pkgs/slurm-smd_"${VER}"-*_amd64.deb \
  /shared/pkgs/slurm-smd-client_"${VER}"-*_amd64.deb \
  /shared/pkgs/slurm-smd-slurmctld_"${VER}"-*_amd64.deb \
  /shared/pkgs/slurm-smd-slurmdbd_"${VER}"-*_amd64.deb

echo "==> [head] SLURM folders and log files"
mkdir -p /etc/slurm /var/spool/slurm/{cluster_state,slurmctld} /var/log/slurm
touch /var/log/slurmctld.log /var/log/slurm_jobacct.log /var/log/slurm/slurmdbd.log
chown -R slurm:slurm /var/spool/slurm /var/log/slurm /var/log/slurmctld.log /var/log/slurm_jobacct.log
chmod 755 /var/spool/slurm

echo "==> [head] MariaDB user for SLURM accounting"
systemctl enable --now mariadb
mariadb -e "CREATE USER IF NOT EXISTS 'slurm'@'localhost' IDENTIFIED BY '${DB_PASS}';
            ALTER USER 'slurm'@'localhost' IDENTIFIED BY '${DB_PASS}';
            GRANT ALL ON slurm_acct_db.* TO 'slurm'@'localhost';
            FLUSH PRIVILEGES;"

echo "==> [head] slurmdbd.conf"
cat > /etc/slurm/slurmdbd.conf <<EOF
AuthType=auth/munge
DbdAddr=192.168.56.10
DbdHost=head-node
DbdPort=1234
SlurmUser=slurm
DebugLevel=verbose
LogFile=/var/log/slurm/slurmdbd.log
PidFile=/run/slurmdbd.pid
StorageType=accounting_storage/mysql
StorageHost=localhost
StoragePort=3306
StorageUser=slurm
StoragePass=${DB_PASS}
StorageLoc=slurm_acct_db
EOF
chown slurm:slurm /etc/slurm/slurmdbd.conf
chmod 600 /etc/slurm/slurmdbd.conf

echo "==> [head] slurm.conf (shared with cn1 through /shared/config)"
cat > /etc/slurm/slurm.conf <<'EOF'
# ===== Cluster =====
ClusterName=easy_cluster
SlurmctldHost=head-node
SlurmctldPort=6817
SlurmdPort=6818
SlurmUser=slurm
AuthType=auth/munge
MpiDefault=none
ReturnToService=2

# ===== Folders, PIDs and logs =====
StateSaveLocation=/var/spool/slurm/cluster_state
SlurmdSpoolDir=/var/spool/slurm/slurmd
SlurmctldPidFile=/run/slurmctld.pid
SlurmdPidFile=/run/slurmd.pid
SlurmctldLogFile=/var/log/slurmctld.log
SlurmdLogFile=/var/log/slurm/slurmd.log

# ===== Scheduling =====
SchedulerType=sched/backfill
SelectType=select/cons_tres
SelectTypeParameters=CR_Core_Memory
ProctrackType=proctrack/linuxproc
TaskPlugin=task/none

# ===== Accounting (slurmdbd + MariaDB) =====
AccountingStorageType=accounting_storage/slurmdbd
AccountingStorageHost=head-node
AccountingStoragePort=1234
JobAcctGatherType=jobacct_gather/linux
JobCompType=jobcomp/filetxt
JobCompLoc=/var/log/slurm_jobacct.log

# ===== Nodes and partition =====
NodeName=cn1 NodeAddr=192.168.56.11 CPUs=2 Boards=1 SocketsPerBoard=1 CoresPerSocket=2 ThreadsPerCore=1 RealMemory=1200
PartitionName=test Nodes=ALL Default=YES MaxTime=INFINITE State=UP
EOF
cp /etc/slurm/slurm.conf /shared/config/slurm.conf
chmod 644 /etc/slurm/slurm.conf /shared/config/slurm.conf

echo "==> [head] start order: slurmdbd waits for MariaDB, slurmctld waits for slurmdbd"
mkdir -p /etc/systemd/system/slurmdbd.service.d /etc/systemd/system/slurmctld.service.d
cat > /etc/systemd/system/slurmdbd.service.d/override.conf <<'EOF'
[Unit]
After=network-online.target mariadb.service munge.service
Wants=network-online.target mariadb.service

[Service]
Restart=on-failure
RestartSec=10
EOF
cat > /etc/systemd/system/slurmctld.service.d/override.conf <<'EOF'
[Unit]
After=network-online.target slurmdbd.service munge.service
Wants=network-online.target

[Service]
Restart=on-failure
RestartSec=10
EOF
systemctl daemon-reload

echo "==> [head] start slurmdbd, then slurmctld"
systemctl enable slurmdbd slurmctld
systemctl restart slurmdbd
for _ in $(seq 1 30); do
  grep -q ':1234 ' <<< "$(ss -ltn)" && break
  sleep 2
done
systemctl restart slurmctld
sleep 5

echo "==> [head] accounting: cluster, account and researchers"
sacctmgr -i add cluster easy_cluster >/dev/null 2>&1 || true
sacctmgr -i add account research Description="Research team" Organization=research >/dev/null 2>&1 || true
sacctmgr -i add user researcher1 account=research >/dev/null 2>&1 || true
sacctmgr -i add user researcher2 account=research >/dev/null 2>&1 || true

echo "==> [head] Monte Carlo pi project for the demo"
if [ -d /vagrant/project/pi ]; then
  mkdir -p /shared/projects/pi/{results,logs}
  cp /vagrant/project/pi/*.py /vagrant/project/pi/*.sh /shared/projects/pi/
  chmod +x /shared/projects/pi/*.py /shared/projects/pi/*.sh
  chown -R researcher1:research /shared/projects/pi
  chmod -R g+rwX /shared/projects/pi
fi

echo "==> [head] done"
systemctl is-active munge mariadb slurmdbd slurmctld nfs-server
