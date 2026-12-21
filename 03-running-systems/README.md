# Operate running systems

Status: ✅ notes + 5 exercises (Day 44) — scheduling and enabling services are in
[06 — deploy and maintain](../06-deploy-maintain/README.md)

## What the exam expects

- Boot, reboot and shut down cleanly
- Boot into a different target manually, reach rescue mode
- Reset a lost root password
- Find and kill processes, adjust their priority
- Read logs with `journalctl` and keep the journal persistent
- Start, stop and check network services
- Copy files between systems securely

## Boot, reboot, shut down

```bash
systemctl reboot               # same as: reboot
systemctl poweroff             # same as: poweroff / shutdown -h now
shutdown -r +10 "maintenance"  # reboot in 10 minutes, warn logged-in users
shutdown -c                    # cancel a planned shutdown
```

## Targets

A target is a group of units — the systemd version of a runlevel.

```bash
systemctl get-default                    # usually multi-user.target or graphical.target
systemctl set-default multi-user.target  # persistent: what the next boot reaches
systemctl isolate rescue.target          # switch now, no reboot (stops what the target does not need)
systemctl list-units --type=target       # active targets
systemctl list-dependencies multi-user.target
```

| Target | What you get |
| --- | --- |
| `emergency.target` | read-only `/`, almost nothing started, root shell |
| `rescue.target` | single-user: local file systems mounted, no network, root shell |
| `multi-user.target` | normal server: network, services, text login |
| `graphical.target` | `multi-user.target` + display manager |

Choose a target **for one boot only** from the GRUB menu: press `e` on the entry, go to the
line that starts with `linux`, append `systemd.unit=rescue.target`, boot with `Ctrl+x`.

## Reset a lost root password

The classic exam task. On RHEL 9 the clean way is `rd.break` (stop in the initramfs):

1. Reboot, press `e` on the GRUB entry (press a key quickly to stop the countdown).
2. At the end of the `linux` line, append `rd.break`. Remove `console=ttyS0…` arguments if
   the console you see is not the serial one. Boot with `Ctrl+x`.
3. In the `switch_root:/#` shell:

```bash
mount -o remount,rw /sysroot
chroot /sysroot
passwd root                    # or: echo 'NewPass1!' | passwd --stdin root
touch /.autorelabel            # SELinux: /etc/shadow was written without the right label
exit                           # leave the chroot
exit                           # continue the boot (relabel runs, then one more reboot)
```

- Forgetting `touch /.autorelabel` is the most common failure: the new `/etc/shadow` gets the
  wrong SELinux label and **nobody** can log in after the reboot.
- The relabel takes a minute or two on a small VM. Do not interrupt it.
- Alternative: `init=/bin/bash` instead of `rd.break` — then `mount -o remount,rw /`,
  `passwd`, `touch /.autorelabel`, `exec /sbin/init`.

## Processes and priority

```bash
ps aux --sort=-%cpu | head     # top CPU users
ps -eo pid,ppid,ni,pri,cmd     # with nice value
pgrep -a sshd                  # PIDs + command line
top                            # interactive: k = kill, r = renice, P / M = sort CPU / memory

kill PID                       # SIGTERM (15): ask nicely
kill -9 PID                    # SIGKILL: cannot be caught, last resort
pkill -u alice                 # all processes of a user
killall dd                     # by name

nice -n 10 tar czf /tmp/x.tgz /usr/share    # start with lower priority (nice 10)
renice -n 5 -p PID             # change a running process; only root may lower the nice value
```

Nice values go from `-20` (highest priority) to `19` (lowest); the default is `0`.

### Tuning profiles

```bash
dnf install -y tuned && systemctl enable --now tuned
tuned-adm list                 # available profiles
tuned-adm recommend            # what tuned suggests for this machine
tuned-adm profile virtual-guest
tuned-adm active
```

## Logs with journalctl

```bash
journalctl -u sshd                     # one unit
journalctl -u sshd -f                  # follow
journalctl -p err -b                   # priority err and worse, this boot
journalctl -b -1                       # previous boot (needs a persistent journal)
journalctl --since "1 hour ago"        # also: --since "2026-12-21 08:00" --until today
journalctl _PID=1234                   # by field
journalctl -o verbose -n 1             # every field of the last entry
journalctl --list-boots
```

### Persistent journal

By default (`Storage=auto`) the journal lives in `/run/log/journal` and is lost at reboot.
It becomes persistent as soon as `/var/log/journal` exists:

```bash
mkdir -p /var/log/journal
systemd-tmpfiles --create --prefix /var/log/journal
systemctl restart systemd-journald
journalctl --disk-usage
```

Or set it explicitly in a drop-in (survives package updates better than editing `journald.conf`):

```bash
mkdir -p /etc/systemd/journald.conf.d
cat > /etc/systemd/journald.conf.d/persistent.conf <<'EOF'
[Journal]
Storage=persistent
SystemMaxUse=200M
EOF
systemctl restart systemd-journald
```

`rsyslog` still writes the classic files: `/var/log/messages`, `/var/log/secure`, `/var/log/cron`.

## Services

```bash
systemctl status sshd          # state, PID, last log lines
systemctl start | stop | restart | reload sshd
systemctl is-active sshd; systemctl is-enabled sshd
systemctl --failed             # units that failed
systemctl mask cups            # cannot be started at all, even by hand (unmask to undo)
```

## Copy files securely

```bash
scp file.txt alice@192.0.2.10:/tmp/
scp -r alice@192.0.2.10:/etc/ssh ./ssh-backup
rsync -avz --delete /srv/data/ alice@192.0.2.10:/srv/data/   # trailing / = copy the contents
sftp alice@192.0.2.10
```

## Exercises

Do them on a fresh VM, then reboot and check again.

### Exercise 1 — reset the root password

You do not know the root password. Set it to `Exam2026!` without reinstalling, and make sure
you can log in as root after the reboot with SELinux still enforcing.

<details>
<summary>Solution</summary>

GRUB → `e` → append `rd.break` to the `linux` line → `Ctrl+x`, then:

```bash
mount -o remount,rw /sysroot
chroot /sysroot
echo 'Exam2026!' | passwd --stdin root
touch /.autorelabel
exit
exit
```

After the relabel and reboot: log in as root, `getenforce` → `Enforcing`.

</details>

### Exercise 2 — default target

The server must boot to a text console by default. Switch to it now without rebooting.
Then boot **once** into `rescue.target` from GRUB and come back.

<details>
<summary>Solution</summary>

```bash
systemctl set-default multi-user.target
systemctl isolate multi-user.target
systemctl get-default
```

Reboot → GRUB → `e` → append `systemd.unit=rescue.target` → `Ctrl+x` → enter the root
password → `systemctl default` (or `reboot`) to go back.

</details>

### Exercise 3 — persistent journal

Logs must survive a reboot and use at most 100 MB. Show the errors of the **previous** boot.

<details>
<summary>Solution</summary>

```bash
mkdir -p /etc/systemd/journald.conf.d
printf '[Journal]\nStorage=persistent\nSystemMaxUse=100M\n' \
  > /etc/systemd/journald.conf.d/persistent.conf
systemctl restart systemd-journald
ls /var/log/journal/           # a directory named after the machine-id
reboot
journalctl --list-boots        # at least two boots now
journalctl -b -1 -p err
```

</details>

### Exercise 4 — processes

Start `dd if=/dev/zero of=/dev/null` twice in the background. Give the first one nice value
`10` and the second one `-5`, check both values, then kill all `dd` processes.

<details>
<summary>Solution</summary>

```bash
dd if=/dev/zero of=/dev/null &
dd if=/dev/zero of=/dev/null &
pgrep -a dd
renice -n 10 -p "$(pgrep dd | head -1)"
renice -n -5 -p "$(pgrep dd | tail -1)"
ps -o pid,ni,cmd -C dd
pkill dd                       # or: killall dd
```

</details>

### Exercise 5 — tuning profile

Apply the tuning profile that `tuned` recommends for this machine, and make sure it is still
active after a reboot.

<details>
<summary>Solution</summary>

```bash
dnf install -y tuned
systemctl enable --now tuned
tuned-adm profile "$(tuned-adm recommend)"
tuned-adm active
reboot                         # then: tuned-adm active
```

</details>

## Common mistakes

- Root password reset without `touch /.autorelabel` — the system boots but nobody can log in.
- `systemctl isolate` instead of `set-default` — it is gone after the reboot.
- Creating `/var/log/journal` but not restarting `systemd-journald` (or rebooting) — the
  journal stays volatile until then.
- `kill -9` first — services get no chance to clean up (PID files, locks, half-written data).
- `renice` to a negative value as a normal user — only root can raise priority.

[Back to the study plan](../README.md)
