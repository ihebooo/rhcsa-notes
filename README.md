# rhcsa-notes

[![Lint](https://github.com/ihebooo/rhcsa-notes/actions/workflows/lint.yml/badge.svg)](https://github.com/ihebooo/rhcsa-notes/actions/workflows/lint.yml)
[![License: CC BY 4.0](https://img.shields.io/badge/License-CC%20BY%204.0-lightgrey.svg)](LICENSE)

My preparation for the **RHCSA exam (EX200, RHEL 9)**, written in public.
One folder per exam objective: the commands I actually use, short explanations,
and exercises with solutions you can run on a lab VM.

> These are personal study notes, not official Red Hat material.
> Always check the current exam objectives on the Red Hat website before you book the exam.

## 📚 Exam objectives

| # | Objective | Status |
| --- | --- | --- |
| 01 | [Understand and use essential tools](01-essential-tools/README.md) | planned |
| 02 | [Create simple shell scripts](02-shell-scripts/README.md) | planned |
| 03 | [Operate running systems](03-running-systems/README.md) | ✅ notes + 5 exercises |
| 04 | [Configure local storage](04-local-storage/README.md) | ✅ notes + 5 exercises |
| 05 | [Create and configure file systems](05-file-systems/README.md) | ✅ notes + 2 exercises (NFS, autofs) |
| 06 | [Deploy, configure and maintain systems](06-deploy-maintain/README.md) | ✅ notes + 5 exercises |
| 07 | [Manage basic networking](07-networking/README.md) | ✅ notes + 5 exercises |
| 08 | [Manage users and groups](08-users-groups/README.md) | ✅ notes + 5 exercises |
| 09 | [Manage security](09-security/README.md) | ✅ notes + 8 exercises (SELinux, firewalld, SSH) |
| 10 | [Manage containers](10-containers/README.md) | ✅ notes + 5 exercises |
| — | [Practice exam + `check.sh`](practice-exam/README.md) | ✅ 15 tasks + solutions |

## 🗓️ Study plan

| Day | Topic | Output |
| --- | --- | --- |
| 41 | Repository, objectives, study plan | this README |
| 42 | Storage: partitions, LVM create/extend, XFS, swap, `/etc/fstab` with UUIDs | ✅ [commands + 5 exercises](04-local-storage/README.md) |
| 43 | Users, groups, permissions, ACLs, SELinux contexts, booleans and ports | ✅ [users + ACLs](08-users-groups/README.md), [SELinux](09-security/README.md): 2 × 5 exercises |
| 44 | systemd services and targets, journald, cron, `at` and timers, rescue boot, root password reset | ✅ [running systems](03-running-systems/README.md), [scheduling + services](06-deploy-maintain/README.md): 2 × 5 exercises |
| 45 | Networking with `nmcli`, hostname, firewalld, SSH keys, NFS/autofs; rootless Podman as a systemd service | ✅ [networking](07-networking/README.md), [firewalld + SSH](09-security/README.md#firewalld), [NFS + autofs](05-file-systems/README.md#nfs-client), [containers](10-containers/README.md): 15 exercises |
| 46 | Practice exam: 15 tasks and a script that checks the answers; chrony, `dnf` repositories, GRUB | ✅ [exam](practice-exam/README.md), [solutions](practice-exam/solutions.md), [notes](06-deploy-maintain/README.md#time-synchronisation-with-chrony) |

How I study each topic:

1. Read the objective and write down the commands from memory.
2. Do every exercise on a fresh lab VM (Rocky Linux 9 or AlmaLinux 9), **without** looking at the solution.
3. Reboot the VM. Anything that did not survive the reboot counts as failed — the exam checks after a reboot too.
4. Only then compare with the solution and note what I got wrong.

## 🧪 Lab setup

Any RHEL-compatible 9.x VM works. A minimal lab:

- 1 VM, 2 vCPU, 2 GB RAM, one system disk + **two extra empty 5 GB disks** for the storage exercises
- a snapshot taken right after install, so you can reset after each exercise

## ✍️ Conventions

- `#` prompt = run as root, `$` prompt = run as a normal user
- Example addresses use the documentation ranges `192.0.2.0/24` and `198.51.100.0/24`, domains use `example.com`
- Markdown is checked with [markdownlint](https://github.com/DavidAnson/markdownlint) on every push
- The `nmcli`, firewalld, sshd and Quadlet examples are extracted from the notes and checked with the
  real tools in a Rocky Linux 9 container ([`tests/check-notes.sh`](tests/check-notes.sh))
- The practice exam solutions for tasks 2 to 10 are applied and checked in a Rocky Linux 9 container with
  systemd ([`tests/run-exam.sh`](tests/run-exam.sh)); the other tasks need a real VM

## 📄 License

[CC BY 4.0](LICENSE) — reuse and adapt freely, with attribution.

Related: [linux-ops-runbooks](https://github.com/ihebooo/linux-ops-runbooks) ·
[ansible-rhel-baseline](https://github.com/ihebooo/ansible-rhel-baseline)
