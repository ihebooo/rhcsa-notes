#!/usr/bin/env bash
# Tests practice-exam/check.sh and solutions.md on Rocky Linux 9 with systemd, in a container:
#   1. a fresh system scores 0 in every task
#   2. the solutions, extracted from solutions.md, are applied
#   3. after a restart of the container every task scores full points
# Only tasks 2 to 10: the others need a real VM (boot loader, disks, SELinux, user sessions).
#
# Usage: tests/run-exam.sh      (needs docker)
# Exit:  0 = ok, 1 = a test failed
set -euo pipefail

cd "$(dirname "$0")/.."

readonly IMAGE=rhcsa-exam NAME=rhcsa-exam
readonly TASKS=2,3,4,5,6,7,8,9,10

die() { echo "FAIL: $*" >&2; exit 1; }

wait_for_boot() {
  local state=
  for _ in $(seq 60); do
    state=$(docker exec "$NAME" systemctl is-system-running 2> /dev/null || true)
    case $state in
      running | degraded) echo "system is $state"; return 0 ;;
    esac
    sleep 1
  done
  die "the container did not boot (state: ${state:-unknown})"
}

run_check() { docker exec "$NAME" /exam/check.sh "$@"; }

docker build -q -t "$IMAGE" - <<'DOCKERFILE'
FROM rockylinux:9
RUN dnf install -y -q systemd dbus sudo cronie chrony acl tar gzip findutils util-linux openssh-server tzdata \
 && { [ -e /usr/share/zoneinfo/Europe/Paris ] || dnf reinstall -y -q tzdata; }
STOPSIGNAL SIGRTMIN+3
CMD ["/usr/sbin/init"]
DOCKERFILE

trap 'docker rm -f "$NAME" > /dev/null 2>&1 || true' EXIT
docker run -d --name "$NAME" --privileged --tmpfs /run --tmpfs /tmp \
  -v "$PWD/practice-exam:/exam:ro" "$IMAGE" > /dev/null
wait_for_boot

echo "== wrong usage gives exit code 2"
for args in "-t 16" "-t x" "-z"; do
  rc=0
  # shellcheck disable=SC2086  # split on purpose
  run_check $args > /dev/null 2>&1 || rc=$?
  [ "$rc" -eq 2 ] || die "check.sh $args: exit code $rc"
done

echo "== fresh system: every task must fail"
rc=0
out=$(run_check -t "$TASKS") || rc=$?
echo "$out"
[ "$rc" -eq 1 ] || die "exit code $rc, expected 1"
grep -q '^Score: 0/180 ' <<< "$out" || die "a task passes without any work"

echo "== apply the solutions"
for t in ${TASKS//,/ }; do
  echo "-- task $t"
  block=$(awk -v first="# task $t" '
    found && /^```/ { exit }
    found           { print; next }
    fence && $0 == first { found = 1 }
    { fence = /^```/ }' practice-exam/solutions.md)
  [ -n "$block" ] || die "no solution block for task $t"
  docker exec -i "$NAME" bash -euo pipefail -s <<< "$block" || die "solution of task $t"
done

echo "== restart, then every task must pass"
docker restart "$NAME" > /dev/null
wait_for_boot
rc=0
out=$(run_check -t "$TASKS") || rc=$?
echo "$out"
[ "$rc" -eq 0 ] || die "exit code $rc, expected 0"
grep -q '^Score: 180/180 ' <<< "$out" || die "a solution is not accepted"
echo "ok"
