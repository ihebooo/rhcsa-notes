#!/usr/bin/env bash
# Checks the configuration examples in the notes with the real tools of an EL9 system.
# The examples are extracted from the Markdown files, so the notes themselves are tested.
#
# Usage: tests/check-notes.sh      (as root, in a throw-away EL9 container or VM:
#                                   it writes to /etc/ssh and /etc/firewalld)
# Exit:  0 = all examples are valid, 1 = an example is wrong, 2 = cannot run here
set -euo pipefail

cd "$(dirname "$0")/.."

for tool in nmcli firewall-offline-cmd sshd /usr/libexec/podman/quadlet; do
  command -v "$tool" >/dev/null || { echo "missing tool: $tool" >&2; exit 2; }
done
[ "$(id -u)" -eq 0 ] || { echo "run as root in a throw-away container" >&2; exit 2; }

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
rc=0

# block FILE FIRST_LINE: print the fenced code block that starts with exactly FIRST_LINE
block() {
  awk -v first="$2" '
    found && /^```/ { exit }
    found           { print; next }
    fence && $0 == first { found = 1; print }
    { fence = /^```/ }
    END { if (!found) { print "block not found: " first > "/dev/stderr"; exit 1 } }
  ' "$1"
}

# expect NAME FILE PATTERN: FILE must contain a line that matches PATTERN
expect() {
  if grep -qE -- "$3" "$2"; then
    echo "ok   $1"
  else
    echo "FAIL $1 (no match for: $3)"
    rc=1
  fi
}

echo "== 07: nmcli static profile"
block 07-networking/README.md '# create a static profile' \
  | sed 's/^nmcli con add/nmcli --offline con add/' > "$tmp/nmcli.sh"
bash -e "$tmp/nmcli.sh" > "$tmp/profile"
expect "IPv4 address"  "$tmp/profile" '^address1=192\.0\.2\.10/24'
expect "IPv4 DNS"      "$tmp/profile" '^dns=192\.0\.2\.53'
expect "IPv6 address"  "$tmp/profile" '^address1=2001:db8::10/64'
expect "manual method" "$tmp/profile" '^method=manual'

echo "== 09: firewalld rules"
block 09-security/README.md '# open services and ports' \
  | sed -e '/--reload/d' -e 's/^firewall-cmd --permanent/firewall-offline-cmd/' > "$tmp/fw.sh"
bash -e "$tmp/fw.sh" > /dev/null
firewall-offline-cmd --zone=public --list-all > "$tmp/zone"
expect "service http"  "$tmp/zone" 'services:.*http'
expect "port 8080/tcp" "$tmp/zone" 'ports:.*8080/tcp'
expect "rich rule"     "$tmp/zone" 'rule family="ipv4" source address="198\.51\.100\.0/24"'

echo "== 09: sshd drop-in"
block 09-security/README.md '# /etc/ssh/sshd_config.d/00-lab.conf' \
  > /etc/ssh/sshd_config.d/00-lab.conf
ssh-keygen -A > /dev/null
sshd -t
sshd -T > "$tmp/sshd"
expect "no root login"     "$tmp/sshd" '^permitrootlogin no$'
expect "no password login" "$tmp/sshd" '^passwordauthentication no$'

echo "== 10: Quadlet unit"
mkdir "$tmp/quadlet"
block 10-containers/README.md '# ~/.config/containers/systemd/web.container' \
  > "$tmp/quadlet/web.container"
QUADLET_UNIT_DIRS="$tmp/quadlet" /usr/libexec/podman/quadlet -dryrun -user > "$tmp/unit"
expect "generates podman run" "$tmp/unit" '^ExecStart=.*podman run'
expect "published port"       "$tmp/unit" '8080:8080'
expect "starts at boot"       "$tmp/unit" '^WantedBy=default\.target'

exit "$rc"
