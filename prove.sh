#!/usr/bin/env bash
set -euo pipefail
[[ "$RUNNER_ENVIRONMENT" == github-hosted ]]
[[ "$ImageOS" == ubuntu24 ]]
[[ "$(cat /proc/1/comm)" == systemd ]]
[[ "$(systemd-detect-virt --vm)" != none ]]
[[ "$(systemd-detect-virt --container || true)" == none ]]
[[ "$(stat -fc %T /sys/fs/cgroup)" == cgroup2fs ]]
findmnt -n -o SOURCE,FSTYPE /
uname -m
printf 'pid1=%s vm=%s cgroup=%s\n' "$(cat /proc/1/comm)" "$(systemd-detect-virt --vm)" "$(stat -fc %T /sys/fs/cgroup)"
sudo -n systemctl show system.slice -p ControlGroup --value | grep -x /system.slice
id p4-timer-lab >/dev/null 2>&1 && exit 1
for p in /opt/p4-timer-lab /etc/p4-timer-lab /var/lib/p4-timer-lab /var/lib/p4-timer-lab-custody /var/lib/p4-timer-lab-anchor /etc/systemd/system/lab-collect.service /etc/systemd/system/lab-collect.timer /etc/systemd/system/lab-collect.timer.d; do test ! -e "$p"; done
sudo useradd --system --user-group --no-create-home --shell /usr/sbin/nologin p4-timer-lab
sudo install -d -m 0755 /opt/p4-timer-lab /etc/p4-timer-lab /var/lib/p4-timer-lab /var/lib/p4-timer-lab/rotation /etc/systemd/system/lab-collect.timer.d
sudo install -d -m 0755 /var/lib/p4-timer-lab/input /var/lib/p4-timer-lab/vault /var/lib/p4-timer-lab/public
sudo chown p4-timer-lab:p4-timer-lab /var/lib/p4-timer-lab/{vault,public}
sudo install -d -m 0700 /var/lib/p4-timer-lab-custody /var/lib/p4-timer-lab-anchor
sudo touch /var/lib/p4-timer-lab-custody/marker /var/lib/p4-timer-lab-anchor/marker
uid=$(id -u p4-timer-lab)
gid=$(id -g p4-timer-lab)
sudo mount -t tmpfs -o "mode=0700,uid=$uid,gid=$gid,size=2m" tmpfs /var/lib/p4-timer-lab/input
cleanup() {
  systemctl show lab-collect.timer -p LastTriggerUSec -p NextElapseUSecRealtime -p ActiveState || true
  sudo journalctl -u lab-collect.service --no-pager -n 12 -o short-monotonic || true
  sudo systemctl stop lab-collect.timer lab-collect.service || true
  sudo umount /var/lib/p4-timer-lab/input || true
}
trap cleanup EXIT
sudo install -m 0644 executor.py /opt/p4-timer-lab/executor.py
sudo install -m 0644 lab-collect.service lab-collect.timer /etc/systemd/system/
# Keep the original calendar unit. Accelerate its calendar with a fixture-only drop-in.
sudo tee /etc/systemd/system/lab-collect.timer.d/fixture-interval.conf >/dev/null <<'CONF'
[Timer]
OnCalendar=
OnCalendar=*-*-* *:*:00/15 America/Sao_Paulo
AccuracySec=100ms
CONF
sudo touch /etc/p4-timer-lab/enabled
sha256sum lab-collect.service lab-collect.timer executor.py prove.sh .github/workflows/systemd.yml
sudo systemctl daemon-reload
sudo systemctl start lab-collect.timer
for _ in $(seq 1 22); do
    stamp=$(systemctl show lab-collect.timer -p LastTriggerUSec --value)
    status=$(systemctl show lab-collect.service -p ExecMainExitTimestampMonotonic --value)
    if [[ -n "$stamp" && "$stamp" != "n/a" && "$status" =~ ^[1-9][0-9]*$ ]]; then break; fi
    sleep 1
done
[[ -n "$stamp" && "$stamp" != "n/a" && "$status" =~ ^[1-9][0-9]*$ ]]
[[ $(systemctl show lab-collect.service -p Result --value) == success ]]
[[ $(systemctl show lab-collect.service -p ExecMainStatus --value) == 0 ]]
[[ $(systemctl show lab-collect.service -p ActiveState --value) == inactive ]]
before=$(sudo cat /var/lib/p4-timer-lab/vault/runs | wc -l)
[[ "$before" == 1 ]]
systemctl show lab-collect.timer -p Triggers -p LastTriggerUSec -p ActiveState
systemctl show lab-collect.service -p TriggeredBy -p ExecMainStatus -p Result -p User -p ExecMainExitTimestampMonotonic
journal_before=$(sudo journalctl -u lab-collect.service --no-pager -o cat | grep -Fc 'Finished lab-collect.service')
[[ "$journal_before" == 1 ]]
sudo journalctl -u lab-collect.service --no-pager -n 8 -o short-monotonic
sudo systemctl stop lab-collect.timer
sleep 32
after=$(sudo cat /var/lib/p4-timer-lab/vault/runs | wc -l)
[[ "$after" == "$before" ]]
[[ $(systemctl show lab-collect.timer -p ActiveState --value) == inactive ]]
journal_after=$(sudo journalctl -u lab-collect.service --no-pager -o cat | grep -Fc 'Finished lab-collect.service')
[[ "$journal_after" == "$journal_before" ]]
echo "PASS timer_triggered_oneshot=1 systemd_result=success cancelled_observation_seconds=32 executions_after_stop=0"

