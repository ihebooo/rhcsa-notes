#!/usr/bin/env bash
# Checks the answers of the practice exam on a lab VM. It does not change the configuration.
#
# Usage: check.sh [-t TASKS] [-h]
#   -t TASKS   only these tasks, comma-separated (example: -t 5,6,7)
#   -h         show this help
# Exit:  0 = passed (70 % of the points), 1 = not passed, 2 = cannot run / wrong usage

# The task functions are called through check() and by number.
# shellcheck disable=SC2317,SC2329
set -euo pipefail

export LC_ALL=C

readonly POINTS=20
readonly LAST_TASK=15

usage() { sed -n '2,7s/^# \{0,1\}//p' "${BASH_SOURCE[0]}"; }

# --- helpers -----------------------------------------------------------------------------

task_ok=1

# check DESCRIPTION COMMAND...: one line of the report
check() {
  local text=$1
  shift
  if "$@" > /dev/null 2>&1; then
    echo "  ok    $text"
  else
    echo "  FAIL  $text"
    task_ok=0
  fi
}

# has REGEX COMMAND...: the output of COMMAND has a matching line
has() {
  local regex=$1 out
  shift
  out=$("$@" 2>&1) || true
  grep -qE -- "$regex" <<< "$out"
}

# is VALUE COMMAND...: the output of COMMAND is exactly VALUE
is() {
  local want=$1 out
  shift
  out=$("$@" 2> /dev/null) || return 1
  [ "$out" = "$want" ]
}

# not COMMAND...: COMMAND fails
not() { ! "$@"; }

enabled_and_active() { systemctl is-enabled "$1" && systemctl is-active "$1"; }

in_group() { id -nG "$1" | tr ' ' '\n' | grep -x "$2"; }

# --- tasks -------------------------------------------------------------------------------

address_is_saved() {
  local uuid
  while read -r uuid; do
    if has '(^|[ ,])192\.0\.2\.10/24' nmcli -g ipv4.addresses con show "$uuid" \
      && is yes nmcli -g connection.autoconnect con show "$uuid"; then
      return 0
    fi
  done < <(nmcli -g UUID con show)
  return 1
}

task_1() { # network
  check "hostname is server1.example.com" is server1.example.com hostnamectl --static
  check "192.0.2.10/24 is active" has 'inet 192\.0\.2\.10/24' ip -4 -o addr show
  check "192.0.2.10/24 is saved in a connection that starts at boot" address_is_saved
  check "repo.example.com is 192.0.2.20" has '^192\.0\.2\.20[[:space:]]' getent ahostsv4 repo.example.com
  check "repo is 192.0.2.20" has '^192\.0\.2\.20[[:space:]]' getent ahostsv4 repo
}

# repo_value KEY: value of KEY in the section [exam-tools]
repo_value() {
  awk -v key="$1" '
    /^\[/ { inside = ($0 ~ /^\[exam-tools\]/) }
    inside && $0 ~ "^" key "[ \t]*=" { sub(/^[^=]*=[ \t]*/, ""); sub(/[ \t]+$/, ""); value = $0 }
    END { print value }' /etc/yum.repos.d/*.repo
}

task_2() { # package repository
  check "base URL" has '^http://repo\.example\.com/tools/?$' repo_value baseurl
  check "signature check is on" has '^(1|[Tt]rue|[Yy]es)$' repo_value gpgcheck
  check "GPG key" is http://repo.example.com/RPM-GPG-KEY-exam repo_value gpgkey
  check "disabled by default" has '^(0|[Ff]alse|[Nn]o)$' repo_value enabled
}

readonly SCRIPT=/usr/local/bin/shellusers.sh

run_script() { timeout 10 runuser -u nobody -- "$SCRIPT" "$@"; }

script_lists_users() {
  local shell want got
  for shell in /sbin/nologin /bin/bash; do
    want=$(awk -F: -v s="$shell" '$7 == s { print $1 }' /etc/passwd | sort)
    got=$(run_script "$shell") || return 1
    [ "$got" = "$want" ] || return 1
  done
}

script_without_argument() {
  local out err rc=0
  out=$(run_script 2> /dev/null) || rc=$?
  err=$(run_script 2>&1 > /dev/null) || true
  [ "$rc" -eq 2 ] && [ -z "$out" ] && [ -n "$err" ]
}

script_without_match() {
  local out rc=0
  out=$(run_script /no/such/shell 2>&1) || rc=$?
  [ "$rc" -eq 1 ] && [ -z "$out" ]
}

task_3() { # shell script
  check "every user can run $SCRIPT" runuser -u nobody -- test -x "$SCRIPT"
  check "lists the users of a shell, sorted" script_lists_users
  check "no argument: message on stderr, exit code 2" script_without_argument
  check "no match: no output, exit code 1" script_without_match
}

suid_list_is_complete() {
  local want got
  want=$(find /usr -type f -perm -4000 | sort)
  got=$(sort /root/suid.txt) || return 1
  [ "$got" = "$want" ]
}

task_4() { # find and archive
  check "/root/suid.txt lists every SUID file under /usr" suid_list_is_complete
  check "/root/ssh-backup.tar.gz is gzip-compressed" gzip -t /root/ssh-backup.tar.gz
  check "the archive contains /etc/ssh" has '(^|/)etc/ssh/sshd_config$' tar -tzf /root/ssh-backup.tar.gz
}

is_secondary_ops() { in_group "$1" ops && [ "$(id -gn "$1")" != ops ]; }

batch_not_in_ops() { id batch && not in_group batch ops; }

task_5() { # users and groups
  check "group ops has GID 5000" has '^ops:[^:]*:5000:' getent group ops
  check "maya has UID 3001" is 3001 id -u maya
  check "maya is in ops (secondary group)" is_secondary_ops maya
  check "omar is in ops (secondary group)" is_secondary_ops omar
  check "batch has no interactive shell" has ':(/usr)?(/sbin/nologin|/bin/false)$' getent passwd batch
  check "batch is not in ops" batch_not_in_ops
  check "maya: password expires after 60 days" has '^Maximum.*: 60$' chage -l maya
  check "maya: warning 10 days before" has 'warning.*: 10$' chage -l maya
}

only_one_sudo_rule() {
  local rules
  rules=$(sudo -l -U "$1" | grep -E '^[[:space:]]+\(') || return 1
  [ "$(wc -l <<< "$rules")" -eq 1 ] && not grep -E ',|: ALL' <<< "$rules"
}

task_6() { # sudo
  local user
  check "sudoers files are valid" visudo -c
  for user in maya omar; do
    check "$user can restart crond without a password" \
      has 'NOPASSWD: /usr/bin/systemctl restart crond$' sudo -l -U "$user"
    check "$user can run nothing else" only_one_sudo_rule "$user"
  done
}

task_7() { # shared directory
  check "group ops, set-GID, no access for others" is "ops 2770" stat -c '%G %a' /srv/ops
  check "group ops can write" has '^group::rwx' getfacl -cp /srv/ops
  check "batch can read the directory" has '^user:batch:r-x' getfacl -cp /srv/ops
  check "batch can read files created later" has '^default:user:batch:r-[xX]' getfacl -cp /srv/ops
  check "group ops can write to files created later" has '^default:group::rwx' getfacl -cp /srv/ops
  check "others cannot read files created later" has '^default:other::---' getfacl -cp /srv/ops
}

task_8() { # scheduled jobs
  check "maya: job at 02:30, Monday to Friday" \
    has '^30[[:space:]]+0?2[[:space:]]+\*[[:space:]]+\*[[:space:]]+(1-5|1,2,3,4,5|[Mm]on-[Ff]ri)[[:space:]]+/usr/bin/logger .*exam backup' \
    runuser -u maya -- crontab -l
  check "omar cannot use crontab" has 'not allowed' runuser -u omar -- crontab -l
  check "crond is enabled and running" enabled_and_active crond
  check "exam-report.timer is enabled and running" enabled_and_active exam-report.timer
  check "the timer runs every day at 06:00" \
    has 'OnCalendar=\*-\*-\* 06:00:00 ' systemctl show -p TimersCalendar exam-report.timer
  check "a missed run is made up" is yes systemctl show -p Persistent --value exam-report.timer
  check "the report was written" has '^Filesystem' cat /var/log/exam-report.log
}

only_exam_time_server() {
  local servers
  servers=$(grep -E '^[[:space:]]*(server|pool|peer)[[:space:]]' /etc/chrony.conf) || return 1
  [ "$(wc -l <<< "$servers")" -eq 1 ] \
    && grep -E '^[[:space:]]*server[[:space:]]+192\.0\.2\.123[[:space:]](.*[[:space:]])?iburst' <<< "$servers"
}

task_9() { # time
  check "time zone is Europe/Paris" has '/Europe/Paris$' readlink /etc/localtime
  check "chronyd is enabled and running" enabled_and_active chronyd
  check "192.0.2.123 with iburst is the only server" only_exam_time_server
}

# journald_value KEY: the last value wins, over the main file and all drop-ins
journald_value() {
  systemd-analyze cat-config systemd/journald.conf \
    | awk -F= -v key="$1" '$1 == key { value = $2 } END { print value }'
}

journal_on_disk() { [ -n "$(find "/var/log/journal/$(cat /etc/machine-id)" -name '*.journal')" ]; }

task_10() { # boot target and journal
  check "default target is multi-user.target" is multi-user.target systemctl get-default
  check "Storage=persistent" is persistent journald_value Storage
  check "SystemMaxUse=200M" is 200M journald_value SystemMaxUse
  check "journal files are in /var/log/journal" journal_on_disk
}

all_kernels_have_audit() {
  local args
  args=$(grubby --info=ALL | grep '^args=') || return 1
  not grep -vE '["[:space:]]audit=1(["[:space:]]|$)' <<< "$args"
}

task_11() { # kernel argument
  check "all kernels have audit=1" all_kernels_have_audit
  check "the running kernel has audit=1 (after a reboot)" has '(^| )audit=1( |$)' cat /proc/cmdline
}

task_12() { # logical volume
  check "vgexam has 16 MiB extents" \
    has '^ *16\.00$' vgs --noheadings --nosuffix --units m -o vg_extent_size vgexam
  check "lvdata has 50 extents (800 MiB)" \
    has '^ *800\.00$' lvs --noheadings --nosuffix --units m -o lv_size vgexam/lvdata
  check "/data is lvdata" is /dev/mapper/vgexam-lvdata findmnt -n -o SOURCE /data
  check "/data is XFS" is xfs findmnt -n -o FSTYPE /data
  check "/data is in /etc/fstab by UUID" has '^UUID=' findmnt --fstab -n -o SOURCE /data
}

# a 512 MiB swap area (the kernel shows it 4 KiB smaller) that is in fstab by UUID
swap_512_by_uuid() {
  local name size uuid
  while read -r name size; do
    if [ "$size" -lt $((510 * 1024 * 1024)) ] || [ "$size" -gt $((514 * 1024 * 1024)) ]; then
      continue
    fi
    uuid=$(blkid -s UUID -o value "$name") || continue
    if grep -E "^UUID=\"?$uuid\"?[[:space:]]+[^[:space:]]+[[:space:]]+swap[[:space:]]" /etc/fstab; then
      return 0
    fi
  done < <(swapon --show=NAME,SIZE --bytes --noheadings)
  return 1
}

task_13() { # swap
  check "512 MiB of swap is active and in /etc/fstab by UUID" swap_512_by_uuid
}

port_82_open() { firewall-cmd --query-port=82/tcp && firewall-cmd --permanent --query-port=82/tcp; }

task_14() { # web server, SELinux, firewall
  check "SELinux is enforcing" is Enforcing getenforce
  check "SELinux is enforcing at boot" has '^SELINUX=enforcing' cat /etc/selinux/config
  check "httpd is enabled and running" enabled_and_active httpd
  check "the page answers on port 82" has '^RHCSA practice exam$' curl -s -m 5 http://localhost:82/
  check "/web/index.html has a web content label" \
    has ':httpd_sys_content_t:' stat -c '%C' /web/index.html
  check "the label survives a relabel" has ':httpd_sys_content_t:' matchpathcon -n /web/index.html
  check "firewalld is enabled and running" enabled_and_active firewalld
  check "port 82/tcp is open, now and after a reload" port_82_open
}

as_maya() { runuser -u maya -- env HOME=/home/maya "XDG_RUNTIME_DIR=/run/user/$(id -u maya)" "$@"; }

container_has_unit() {
  grep -rE 'httpd-24|podman.* start' /home/maya/.config/containers/systemd \
    /home/maya/.config/systemd/user
}

task_15() { # rootless container
  check "container web of maya is running" \
    has '^web .*ubi9/httpd-24' as_maya podman ps --format '{{.Names}} {{.Image}}'
  check "it has a systemd unit" container_has_unit
  check "it starts without a login (linger)" is yes loginctl show-user maya -p Linger --value
  check "/home/maya/web is mounted" \
    has '^/home/maya/web:/var/www/html$' \
    as_maya podman inspect web --format '{{range .Mounts}}{{.Source}}:{{.Destination}}{{"\n"}}{{end}}'
  check "the page answers on port 8080" has '^hello from a container$' curl -s -m 5 http://localhost:8080/
}

readonly TITLES=(
  "" "network" "package repository" "shell script" "find and archive" "users and groups" "sudo"
  "shared directory" "scheduled jobs" "time" "boot target and journal" "kernel argument"
  "logical volume" "swap" "web server, SELinux, firewall" "rootless container"
)

# --- main --------------------------------------------------------------------------------

tasks=()
while getopts ':t:h' opt; do
  case $opt in
    t) IFS=, read -r -a tasks <<< "$OPTARG" ;;
    h) usage; exit 0 ;;
    *) usage >&2; exit 2 ;;
  esac
done
shift $((OPTIND - 1))
[ $# -eq 0 ] || { usage >&2; exit 2; }

if [ "${#tasks[@]}" -eq 0 ]; then
  mapfile -t tasks < <(seq 1 "$LAST_TASK")
fi
for t in "${tasks[@]}"; do
  if ! [[ $t =~ ^[1-9][0-9]?$ ]] || [ "$t" -gt "$LAST_TASK" ]; then
    echo "unknown task: '$t' (1 to $LAST_TASK)" >&2
    exit 2
  fi
done
[ "$(id -u)" -eq 0 ] || { echo "run as root" >&2; exit 2; }
cd /   # the commands run as other users need a directory they can enter

score=0
for t in "${tasks[@]}"; do
  echo "Task $t: ${TITLES[$t]}"
  task_ok=1
  "task_$t"
  if [ "$task_ok" -eq 1 ]; then
    score=$((score + POINTS))
    echo "  => $POINTS/$POINTS"
  else
    echo "  => 0/$POINTS"
  fi
done

max=$((${#tasks[@]} * POINTS))
echo
echo "Score: $score/$max (pass mark: $((max * 70 / 100)))"
if [ $((score * 100)) -ge $((max * 70)) ]; then
  echo "PASSED"
else
  echo "NOT PASSED"
  exit 1
fi
