# Manage users and groups

Status: done (Day 43) — includes permissions, setgid/sticky directories, `umask` and ACLs.
SELinux is in [09 — security](../09-security/README.md).

## What the exam expects

- Create, delete and modify local users and groups
- Change passwords and password ageing
- Give administrative rights with sudo
- Shared group directories with the setgid bit, default permissions with `umask`
- Fine-grained access with ACLs

## Look before you change

```bash
id alice                  # uid, primary group, supplementary groups
getent passwd alice       # the /etc/passwd line (works with LDAP/SSSD too)
getent group devs         # group members
chage -l alice            # password ageing
ls -ld /shared; getfacl /shared
```

Files: `/etc/passwd` (accounts), `/etc/shadow` (hashes + ageing), `/etc/group`,
`/etc/gshadow`, defaults in `/etc/login.defs` and `/etc/default/useradd`, home skeleton in `/etc/skel`.

## Users

```bash
useradd alice                              # home, private group "alice", defaults from login.defs
useradd -u 2001 -G devs,wheel -c "Bob Ops" bob
useradd -s /sbin/nologin -M svcbackup      # no login shell, no home (service account)
passwd alice                               # interactive
echo 'Redhat123!' | passwd --stdin alice   # non-interactive (RHEL only)
usermod -aG devs alice                     # ADD a supplementary group (-a is essential)
usermod -L alice; usermod -U alice         # lock / unlock the password
usermod -s /bin/bash -d /home/alice2 -m alice   # new shell, move the home directory
userdel -r alice                           # delete with home and mail spool
```

`usermod -G devs alice` **without** `-a` replaces all supplementary groups — a classic exam mistake.

## Groups

```bash
groupadd devs
groupadd -g 3000 ops
groupmod -n developers devs     # rename
gpasswd -a alice devs           # add one member
gpasswd -d alice devs           # remove one member
groupdel ops
```

A user sees new group membership only after a new login (`su - alice`, or `newgrp devs` in the current shell).

## Password ageing

```bash
chage -M 90 -m 1 -W 7 alice     # max 90 days, min 1 day, warn 7 days before
chage -E 2027-12-31 alice       # account expires on that date
chage -d 0 alice                # force a password change at next login
chage -l alice
```

For **new** users, set the defaults in `/etc/login.defs` (`PASS_MAX_DAYS`, `PASS_MIN_DAYS`,
`PASS_WARN_AGE`). Existing users keep their values — change them with `chage`.

## sudo

```bash
usermod -aG wheel alice                               # full sudo via the wheel group
echo '%devs ALL=(ALL) /usr/bin/systemctl restart httpd' > /etc/sudoers.d/devs
echo 'bob ALL=(ALL) NOPASSWD: ALL' > /etc/sudoers.d/bob
chmod 440 /etc/sudoers.d/devs /etc/sudoers.d/bob
visudo -c                                             # syntax check of everything
sudo -l -U bob                                        # what may bob run?
```

Never edit `/etc/sudoers` without `visudo` — a syntax error there locks out every sudo user.

## Permissions

```bash
chown alice:devs file; chgrp devs file
chmod 640 file                 # rw- r-- ---
chmod u+x,g-w,o= script.sh     # symbolic
chmod -R g+rwX /shared         # capital X = execute only on directories (and already-executable files)
```

| Bit | On a file | On a directory | Set with |
| --- | --- | --- | --- |
| setuid (4) | runs as the file owner (`passwd`) | — | `chmod u+s` |
| setgid (2) | runs as the file group | **new files inherit the directory's group** | `chmod g+s` |
| sticky (1) | — | only the owner may delete a file (`/tmp`) | `chmod o+t` |

### umask

```bash
umask            # 0022 → new files 644, new directories 755
umask 027        # this shell only → files 640, directories 750
```

Persistent for one user: add `umask 027` to `~/.bashrc`. For all users: a file in
`/etc/profile.d/` (e.g. `umask.sh`). New file = 666 minus umask, new directory = 777 minus umask.

## ACLs

```bash
setfacl -m u:bob:rw report.txt          # give bob read/write
setfacl -m g:ops:rx /shared             # give a group access
setfacl -m d:g:ops:rwx /shared          # DEFAULT ACL: inherited by new files in /shared
setfacl -x u:bob report.txt             # remove one entry
setfacl -b report.txt                   # remove all ACLs
getfacl report.txt
```

- A `+` at the end of `ls -l` permissions (`-rw-rw-r--+`) means an ACL is set.
- The `mask` entry limits every named user/group entry. `chmod g=r` on a file with ACLs
  changes the **mask**, not the owning group — check with `getfacl`.
- Default ACLs (`d:`) apply only to files created **after** you set them. Fix existing ones with `-R`.

## Exercises

Do them on a fresh VM, then reboot and check again.

### Exercise 1 — users, groups and a secondary group

Create group `sysadms` with GID 4000. Create users `natasha` and `harry` with `sysadms`
as a secondary group, and user `sarah` with no interactive shell who is **not** in
`sysadms`. All three have the password `Exam2026!`.

<details>
<summary>Solution</summary>

```bash
groupadd -g 4000 sysadms
useradd -G sysadms natasha
useradd -G sysadms harry
useradd -s /sbin/nologin sarah
for u in natasha harry sarah; do echo 'Exam2026!' | passwd --stdin "$u"; done
id natasha; id sarah; getent passwd sarah
```

</details>

### Exercise 2 — password policy

New users must change their password every 60 days. `harry` must change his password at
his next login, and his account expires on 2027-06-30.

<details>
<summary>Solution</summary>

```bash
sed -i 's/^PASS_MAX_DAYS.*/PASS_MAX_DAYS\t60/' /etc/login.defs
chage -d 0 -E 2027-06-30 harry
chage -l harry
useradd testuser && chage -l testuser | grep Maximum   # 60 for the new user
userdel -r testuser
```

</details>

### Exercise 3 — limited sudo

Members of `sysadms` may run `useradd`, `usermod` and `passwd` as root — nothing else —
without being asked for their password.

<details>
<summary>Solution</summary>

```bash
cat > /etc/sudoers.d/sysadms <<'EOF'
%sysadms ALL=(root) NOPASSWD: /usr/sbin/useradd, /usr/sbin/usermod, /usr/bin/passwd
EOF
chmod 440 /etc/sudoers.d/sysadms
visudo -c
sudo -l -U natasha
```

`which useradd usermod passwd` gives the full paths; sudoers needs absolute paths.

</details>

### Exercise 4 — shared group directory

Create `/common/sysadms`, owned by group `sysadms`. Members can read, write and create
files there; others have no access. New files automatically belong to `sysadms`, and a
member cannot delete another member's files.

<details>
<summary>Solution</summary>

```bash
mkdir -p /common/sysadms
chgrp sysadms /common/sysadms
chmod 3770 /common/sysadms         # 2 = setgid, 1 = sticky, 770 = rwx for owner and group
ls -ld /common/sysadms             # drwxrws--T.
su - natasha -c 'touch /common/sysadms/n.txt'
su - harry -c 'rm -f /common/sysadms/n.txt'   # "Operation not permitted"
ls -l /common/sysadms              # group is sysadms
```

</details>

### Exercise 5 — ACL for one extra user

Copy `/etc/fstab` to `/var/tmp/fstab`, owned by root. `natasha` can read and write it,
`harry` can do nothing with it, everyone else can read it. Then make every new file in
`/common/sysadms` readable by `sarah` too.

<details>
<summary>Solution</summary>

```bash
cp /etc/fstab /var/tmp/fstab
chown root:root /var/tmp/fstab; chmod 644 /var/tmp/fstab
setfacl -m u:natasha:rw,u:harry:--- /var/tmp/fstab
getfacl /var/tmp/fstab
setfacl -m d:u:sarah:r /common/sysadms   # default ACL for new files
setfacl -m u:sarah:rx /common/sysadms    # sarah must also be able to enter the directory
```

</details>

## Common mistakes

- `usermod -G` without `-a` — the user silently leaves all other groups.
- Editing `/etc/login.defs` and expecting existing users to change — it only affects new users.
- A sudoers drop-in with a typo or relative command path; always run `visudo -c`.
- setgid on the directory but forgetting the group write bit (or the other way round).
- Default ACL set, but no access ACL on the directory itself — the user cannot even `cd` into it.

[Back to the study plan](../README.md)
