# Deploy, configure and maintain systems

Status: ✅ notes + 5 exercises (Day 44); chrony, `dnf` repositories and boot loader settings added
with the [practice exam](../practice-exam/README.md) (Day 46)

## What the exam expects

- Schedule tasks with `cron`, `at` and systemd timers
- Enable services at boot, set the default target
- Configure time synchronisation with chrony
- Install and update software from repositories with `dnf`
- Make the boot loader settings persistent

## Services at boot

```bash
systemctl enable --now httpd     # start now + at every boot
systemctl disable --now httpd
systemctl is-enabled httpd       # enabled / disabled / masked / static
systemctl list-unit-files --type=service --state=enabled
systemctl set-default multi-user.target   # default target: see 03 — running systems
```

`enable` only creates a symlink in `/etc/systemd/system/<target>.wants/`. It does **not**
start the service — `--now` does both.

### Override a unit without editing it

```bash
systemctl edit httpd             # creates /etc/systemd/system/httpd.service.d/override.conf
systemctl cat httpd              # unit file + every drop-in, in order
systemctl daemon-reload          # needed after editing unit files by hand (edit does it for you)
```

## cron

```bash
crontab -e                       # edit your own crontab
crontab -e -u alice              # as root: someone else's
crontab -l -u alice
```

```text
# min  hour  day-of-month  month  day-of-week  command
  */5  *     *             *      *            /usr/local/bin/check.sh
  30   2     *             *      1-5          logger "weekday backup"
  0    0     1             *      *            /usr/local/bin/monthly.sh
```

- `day-of-week`: `0` and `7` are Sunday. `1-5` = Monday to Friday. `*/15` = every 15 units.
- If both day-of-month and day-of-week are set (not `*`), the job runs when **either** matches.
- System-wide jobs: `/etc/crontab` and files in `/etc/cron.d/` have an extra **user** column
  after the time fields. `/etc/cron.{hourly,daily,weekly,monthly}/` take plain scripts.
- Who may use cron: `/etc/cron.allow` (if it exists, only listed users), else `/etc/cron.deny`.
- Output of a job is mailed to the user; on a lab VM, use `logger` and check with
  `journalctl -t <tag>` or `grep CRON /var/log/cron`.

## at — run once

```bash
systemctl enable --now atd
at now + 5 minutes               # type commands, finish with Ctrl+d
echo 'logger "at job ran"' | at 16:30
echo 'touch /tmp/at-test' | at teatime tomorrow   # 16:00
atq                              # list queued jobs
at -c 3                          # show job 3
atrm 3                           # delete job 3
```

`/etc/at.allow` and `/etc/at.deny` work like the cron files.

## systemd timers

A timer starts a service unit with the same name. Two files:

```ini
# /etc/systemd/system/cleanup.service
[Unit]
Description=Delete files older than 7 days in /var/tmp/scratch

[Service]
Type=oneshot
ExecStart=/usr/bin/find /var/tmp/scratch -type f -mtime +7 -delete
```

```ini
# /etc/systemd/system/cleanup.timer
[Unit]
Description=Run cleanup every day

[Timer]
OnCalendar=*-*-* 03:15:00
Persistent=true

[Install]
WantedBy=timers.target
```

```bash
systemctl daemon-reload
systemctl enable --now cleanup.timer      # enable the TIMER, not the service
systemctl list-timers                     # next and last run
systemctl start cleanup.service           # run it once by hand to test
journalctl -u cleanup.service
systemd-analyze calendar 'Mon..Fri 08:00' # check an OnCalendar expression
```

| Setting | Meaning |
| --- | --- |
| `OnCalendar=hourly` / `daily` / `weekly` | fixed calendar times |
| `OnCalendar=Mon..Fri *-*-* 08:00` | weekdays at 08:00 |
| `OnBootSec=15min` | 15 minutes after boot |
| `OnUnitActiveSec=1h` | 1 hour after the service last ran |
| `Persistent=true` | catch up on a run missed while the machine was off |
| `RandomizedDelaySec=10min` | spread load when many machines run the same timer |

Timers for a normal user: put the files in `~/.config/systemd/user/`, use
`systemctl --user …`, and run `loginctl enable-linger alice` so they run without a login.

### Temporary files

`systemd-tmpfiles` cleans directories by age — often simpler than a timer:

```bash
cat > /etc/tmpfiles.d/scratch.conf <<'EOF'
d /var/tmp/scratch 1777 root root 7d
EOF
systemd-tmpfiles --create /etc/tmpfiles.d/scratch.conf   # create the directory now
systemd-tmpfiles --clean                                 # what the daily timer runs
```

## Time synchronisation with chrony

```bash
timedatectl                                  # time zone, clock synchronised or not
timedatectl set-timezone Europe/Paris        # names: timedatectl list-timezones
vi /etc/chrony.conf                          # server ntp.example.com iburst
systemctl enable --now chronyd
systemctl restart chronyd                    # after a change in the file
chronyc sources -v                           # ^* = the server in use, ^? = not reachable
```

`server` is one machine, `pool` a name with several addresses. `iburst` makes the first
synchronisation faster.

## Software with dnf

```ini
# /etc/yum.repos.d/tools.repo
[tools]
name=Internal tools
baseurl=http://repo.example.com/tools
enabled=1
gpgcheck=1
gpgkey=http://repo.example.com/RPM-GPG-KEY-tools
```

```bash
dnf repolist --all                           # every repository, enabled or not
dnf --enablerepo=tools install mytool        # use a disabled repository once
dnf provides '*/semanage'                    # which package contains this file?
dnf history                                  # past transactions
dnf history undo last                        # revert the last one
```

The part in brackets is the repository ID. It must be unique.

## Boot loader settings

```bash
grubby --info=ALL                            # kernels and their arguments
grubby --update-kernel=ALL --args='audit=1'  # add an argument to every kernel
grubby --update-kernel=ALL --remove-args='quiet'
grubby --default-kernel
cat /proc/cmdline                            # what the running kernel got (after a reboot)
```

The menu timeout is `GRUB_TIMEOUT` in `/etc/default/grub`. Changes in that file need
`grub2-mkconfig -o /boot/grub2/grub.cfg`.

## Exercises

Do them on a fresh VM, then reboot and check again.

### Exercise 1 — user crontab

User `natasha` runs `logger "EX200 in progress"` every 2 minutes between 09:00 and 16:59,
Monday to Friday.

<details>
<summary>Solution</summary>

```bash
useradd natasha 2>/dev/null || true
echo '*/2 9-16 * * 1-5 logger "EX200 in progress"' | crontab -u natasha -
crontab -l -u natasha
journalctl -t natasha -n 3       # logger tags messages with the user name
```

</details>

### Exercise 2 — one-time job

In 3 minutes, write the current date into `/root/at-ran.txt`. Show the queue, then
schedule a second job for tomorrow 09:00 and delete it again.

<details>
<summary>Solution</summary>

```bash
systemctl enable --now atd
echo 'date > /root/at-ran.txt' | at now + 3 minutes
echo 'touch /root/never' | at 09:00 tomorrow
atq
atrm "$(atq | sort -n | tail -1 | cut -f1)"   # job numbers grow: the newest is the highest
atq
```

</details>

### Exercise 3 — systemd timer

Every 10 minutes, and 2 minutes after boot, run `df -h / > /var/log/rootfs-usage.txt`.
The job must survive a reboot.

<details>
<summary>Solution</summary>

```bash
cat > /etc/systemd/system/rootfs-usage.service <<'EOF'
[Unit]
Description=Record root file system usage

[Service]
Type=oneshot
ExecStart=/bin/sh -c 'df -h / > /var/log/rootfs-usage.txt'
EOF
cat > /etc/systemd/system/rootfs-usage.timer <<'EOF'
[Unit]
Description=Record root file system usage every 10 minutes

[Timer]
OnBootSec=2min
OnUnitActiveSec=10min

[Install]
WantedBy=timers.target
EOF
systemctl daemon-reload
systemctl enable --now rootfs-usage.timer
systemctl list-timers rootfs-usage.timer
```

</details>

### Exercise 4 — enable, disable, mask

`chronyd` runs at boot. `postfix` (install it first) must not start, not even by hand.
`atd` is enabled but stopped until the next reboot.

<details>
<summary>Solution</summary>

```bash
systemctl enable --now chronyd
dnf install -y postfix
systemctl mask --now postfix
systemctl start postfix          # fails: "Unit postfix.service is masked."
systemctl enable atd; systemctl stop atd
systemctl is-enabled chronyd postfix atd   # enabled / masked / enabled
```

</details>

### Exercise 5 — restrict cron

Only `root` and `natasha` may use `crontab`. Show that another user is refused.

<details>
<summary>Solution</summary>

```bash
echo natasha > /etc/cron.allow   # root is always allowed
useradd harry 2>/dev/null || true
su - harry -c 'crontab -l'       # "You (harry) are not allowed to use this program"
su - natasha -c 'crontab -l'
```

</details>

## Common mistakes

- `systemctl enable cleanup.service` instead of the `.timer` — the service has no
  `[Install]` section, so nothing is scheduled.
- Forgetting `systemctl daemon-reload` after writing a unit file by hand.
- `/etc/crontab` lines without the user column (or personal crontabs **with** one).
- `%` in a crontab command is a newline — escape it as `\%` (e.g. `date +\%F`).
- `atd` not running: `at` accepts the job, but it never runs.
- A cron or timer job that works in your shell but not in the job: no `PATH`, no
  environment — use absolute paths.

[Back to the study plan](../README.md)
