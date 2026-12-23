# Practice exam

Status: ✅ 15 tasks, solutions and `check.sh` (Day 46)

15 tasks in exam style. My own tasks, not real exam questions. Every task is worth 20 points
and counts only when **all** its parts are right. Pass mark: **210 of 300**. Time: **2 h 30 min**.

## Before you start

- A fresh RHEL-compatible 9.x VM with two extra empty disks of 5 GB, here `/dev/vdb` and
  `/dev/vdc` ([lab setup](../README.md#-lab-setup)). Take a snapshot first.
- Never run this on a machine you need: the tasks change users, storage and boot settings.
- Install the packages the tasks use:

```bash
dnf install -y httpd chrony cronie acl tar container-tools policycoreutils-python-utils
```

- Rules: work as root unless the task says otherwise, no internet except the container image,
  `man` pages allowed. SELinux stays **enforcing** and firewalld stays on.
- Everything must survive a reboot. Reboot **before** you run the checker.

## Tasks

### Task 1 — network

- Set the hostname to `server1.example.com`.
- Add `192.0.2.10/24` as an **additional** address to the active connection. The existing
  address keeps working.
- `repo.example.com` and the short name `repo` resolve to `192.0.2.20` without DNS.

### Task 2 — package repository

Configure a repository with the ID `exam-tools`:

- base URL `http://repo.example.com/tools`
- packages are signed, the key is `http://repo.example.com/RPM-GPG-KEY-exam`
- **disabled** by default (the server does not exist)

### Task 3 — shell script

Write `/usr/local/bin/shellusers.sh`. Every user can run it. It takes a login shell as argument:

- prints the names of the users in `/etc/passwd` with exactly this shell, sorted, one per line
- no argument: a usage message on standard **error**, exit code 2
- no user has this shell: no output, exit code 1

### Task 4 — find and archive

- Write the full path of every regular file under `/usr` with the SUID bit to `/root/suid.txt`,
  one per line.
- Create `/root/ssh-backup.tar.gz`, a gzip-compressed archive of `/etc/ssh`.

### Task 5 — users and groups

- Group `ops` with GID 5000.
- User `maya` with UID 3001 and user `omar`, both with `ops` as a **secondary** group.
- User `batch` without an interactive shell, not a member of `ops`.
- `maya` must change the password every 60 days and is warned 10 days before.

### Task 6 — sudo

Members of `ops` can run exactly `/usr/bin/systemctl restart crond` as root, without a
password. They can run nothing else with `sudo`.

### Task 7 — shared directory

Create `/srv/ops`:

- owned by group `ops`, members can create and delete files
- new files belong to the group `ops` automatically
- `batch` can read everything in it, **including files created later**, but not write
- nobody else has access

### Task 8 — scheduled jobs

- `maya` runs `/usr/bin/logger "exam backup"` from the personal crontab at 02:30, Monday to Friday.
- `omar` is not allowed to use `crontab`.
- A systemd timer `exam-report.timer` starts `exam-report.service` every day at 06:00. A run
  missed while the machine was off is made up. The service writes the output of `df -h` to
  `/var/log/exam-report.log`. Run it once now.

### Task 9 — time

- The time zone is `Europe/Paris`.
- `chronyd` runs, starts at boot and uses `192.0.2.123` as its **only** configured server, with
  `iburst`. (It never answers. Only the configuration counts.)

### Task 10 — boot target and journal

- The system boots into `multi-user.target`.
- The journal is stored on disk (set `Storage=` explicitly) and never uses more than 200 MB.

### Task 11 — kernel argument

All installed kernels boot with `audit=1`.

### Task 12 — logical volume

- On `/dev/vdb` create a volume group `vgexam` with a physical extent size of 16 MiB.
- Create a logical volume `lvdata` with 50 extents, formatted as XFS.
- Mount it on `/data` at boot, by UUID.

### Task 13 — swap

Add a 512 MiB swap partition on `/dev/vdc`, active at boot, by UUID. Existing swap stays active.

### Task 14 — web server, SELinux, firewall

- `httpd` starts at boot, listens on port **82** and serves `/web/index.html`, which contains
  the line `RHCSA practice exam`.
- SELinux is enforcing, and the labels survive a relabel.
- Other hosts can reach port 82.

### Task 15 — rootless container

As user `maya`, run a container named `web` from `registry.access.redhat.com/ubi9/httpd-24`:

- host port 8080 goes to container port 8080
- `/home/maya/web` is mounted on `/var/www/html`, its `index.html` contains
  the line `hello from a container`
- it is managed by systemd as a service of `maya` and starts at boot, before anybody logs in

## Check your answers

Copy [`check.sh`](check.sh) to the VM and run it as root, after a reboot:

```bash
./check.sh              # all tasks and the score
./check.sh -t 5,6,7     # only some tasks
```

```text
Task 5: users and groups
  ok    group ops has GID 5000
  ok    maya has UID 3001
  FAIL  maya is in ops (secondary group)
  ...
  => 0/20
```

It only looks, it does not repair or change the configuration. The one thing it executes from
you is the script of task 3, as user `nobody`. Exit code: 0 = passed, 1 = not passed,
2 = cannot run.

Then compare with the [solutions](solutions.md).

## What is tested in CI

[`tests/run-exam.sh`](../tests/run-exam.sh) boots a Rocky Linux 9 container with systemd and,
for tasks **2 to 10**: checks that a fresh system scores 0, runs the commands from
`solutions.md`, restarts the container and checks that every task scores full points.

Tasks 1 and 11 to 15 need a real VM (hostname, boot loader, disks, SELinux, user sessions),
so CI does **not** cover them.

NFS and autofs are not in this exam, because they need a second server. Practise them with the
[file system exercises](../05-file-systems/README.md).

[Back to the study plan](../README.md)
