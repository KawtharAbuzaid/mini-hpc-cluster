#!/usr/bin/env bash
# Quick health check. From the laptop:
#   vagrant ssh ctl -c "sudo bash /vagrant/scripts/verify.sh"
set -uo pipefail
cd /shared/project || exit 1
fail=0
check() {
  local name="$1"; shift
  if "$@" &>/dev/null; then echo "PASS  $name"; else echo "FAIL  $name"; fail=1; fi
}
as_user() { sudo -u researcher1 -H "$@"; }

for s in munge mariadb slurmdbd slurmctld nfs-server; do
  check "ctl service: $s" systemctl is-active --quiet "$s"
done
check "cn1 is idle or running jobs" bash -c "sinfo -h -n cn1 -o %t | grep -Eq '^(idle|mix|alloc)$'"
check "interactive step runs on cn1" bash -c "[ \"\$(sudo -u researcher1 srun --mem=100M hostname)\" = cn1 ]"
check "batch job"     as_user sbatch --wait jobs/calculate_pi.sbatch 1000000
check "container job" as_user sbatch --wait jobs/container.sbatch 1000000
check "accounting"    bash -c "sacct -n -X -u researcher1 | grep -q COMPLETED"

[ "$fail" -eq 0 ] && echo "Cluster is ready." || echo "Something failed: see docs/troubleshooting.md"
exit "$fail"
