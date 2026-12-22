# Create and configure file systems

Status: ✅ XFS / ext4 (Day 42), setgid directories and permissions (Day 43), NFS and autofs + 2 exercises (Day 45)

## What the exam expects

- Create, mount and unmount `xfs` and `ext4` file systems
- Mount NFS shares, use autofs
- Use group-owned directories with the setgid bit
- Diagnose permission problems

Partitions, LVM, swap and `/etc/fstab` are in [04 — local storage](../04-local-storage/README.md),
together with 5 exercises that cover this page too.

## XFS vs ext4 in one table

| | XFS (RHEL default) | ext4 |
| --- | --- | --- |
| Create | `mkfs.xfs /dev/X` | `mkfs.ext4 /dev/X` |
| Create with a label | `mkfs.xfs -L DATA /dev/X` | `mkfs.ext4 -L DATA /dev/X` |
| Change the label | `xfs_admin -L DATA /dev/X` (unmounted) | `e2label /dev/X DATA` |
| Grow | `xfs_growfs /mountpoint` (mounted) | `resize2fs /dev/X` (mounted or not) |
| Shrink | **not possible** | `resize2fs` unmounted, or `lvreduce -r` |
| Check / repair | `xfs_repair /dev/X` (unmounted) | `e2fsck -f /dev/X` (unmounted) |
| Info | `xfs_info /mountpoint` | `tune2fs -l /dev/X` |

Overwriting a device that already has a file system needs `-f` (`mkfs.xfs -f`); that is
a good moment to double-check the device name.

## Mount and unmount

```bash
mount /dev/vgdata/lvapp /app       # temporary, gone after reboot
mount -o ro,noexec /dev/vdb1 /mnt  # with options
mount -o remount,rw /app           # change options on a mounted file system
umount /app
findmnt /app                       # what is mounted where, with which options
```

`umount: target is busy` → find who uses it with `lsof +D /app` or `fuser -vm /app`,
then leave the directory (`cd /`) or stop the process.

## fstab fields

```text
UUID=3c1f...  /app  xfs  defaults,noatime  0 0
   device     mount  type   options       dump fsck-order
```

- fsck order: `0` for XFS (it has no boot-time fsck), `1` for `/`, `2` for other ext4.
- After editing: `systemctl daemon-reload`, `mount -a`, `findmnt --verify`.

## Shared directories and permission problems

setgid directories, the sticky bit, `umask` and ACLs — with exercises — are in
[08 — users and groups](../08-users-groups/README.md#permissions).

Quick checklist when a user gets "Permission denied":

1. `id user` — is the user really in the group (and logged in again since being added)?
2. `namei -l /path/to/file` — every parent directory needs `x` for that user.
3. `getfacl file` — an ACL or its `mask` may restrict access.
4. `ls -Z file` — if the classic permissions are fine, it is probably SELinux ([09](../09-security/README.md)).

## NFS client

```bash
dnf install -y nfs-utils
showmount -e server2.example.com                     # list the exports (NFSv3 / mountd)
mount -t nfs server2.example.com:/exports/data /mnt/data
```

```text
# /etc/fstab
server2.example.com:/exports/data  /mnt/data  nfs  defaults,_netdev  0 0
```

`_netdev` tells systemd to wait for the network. Without it (and without `nofail`) an
unreachable server can hold up the boot.

## autofs

autofs mounts a share when somebody uses the path and unmounts it when idle. A **master map**
says which directory is managed, a second map says what to mount below it.

```bash
dnf install -y autofs nfs-utils
echo '/shares /etc/auto.shares' > /etc/auto.master.d/shares.autofs    # name must end in .autofs
echo 'data -rw,sync server2.example.com:/exports/data' > /etc/auto.shares
systemctl enable --now autofs
ls /shares/data                  # the access triggers the mount
```

| Map | Master entry | Map entry |
| --- | --- | --- |
| Indirect | `/shares /etc/auto.shares` | `data -rw server:/exports/data` |
| Direct | `/- /etc/auto.direct` | `/mnt/docs -ro server:/exports/docs` |
| Wildcard (home directories) | `/rhome /etc/auto.rhome` | `* -rw server:/exports/home/&` |

In the wildcard map, `*` is the directory asked for and `&` repeats it. An empty `ls /shares` is
normal: the directory appears only when you access it by name.

## Exercises

Prepare a small NFS server on a second VM (or on the same one, then use `localhost`):

```bash
dnf install -y nfs-utils
mkdir -p /exports/data /exports/home/ruser1 && echo ok > /exports/data/file
useradd -u 5001 -M -d /rhome/ruser1 ruser1
chown ruser1: /exports/home/ruser1
echo '/exports *(rw,sync)' > /etc/exports
systemctl enable --now nfs-server && exportfs -rav
firewall-cmd --permanent --add-service={nfs,mountd,rpc-bind} && firewall-cmd --reload
```

### Exercise 1 — persistent NFS mount

Mount `/exports/data` on `/mnt/data` at every boot.

<details>
<summary>Solution</summary>

```bash
mkdir -p /mnt/data
echo 'server2.example.com:/exports/data /mnt/data nfs defaults,_netdev 0 0' >> /etc/fstab
systemctl daemon-reload
mount -a && findmnt /mnt/data
```

</details>

### Exercise 2 — home directories with autofs

User `ruser1` (UID 5001, home `/rhome/ruser1`) gets the home directory from
`/exports/home/ruser1` at login. The same map must work for any later `ruserN`.

<details>
<summary>Solution</summary>

```bash
id ruser1 || useradd -u 5001 -M -d /rhome/ruser1 ruser1    # same UID as on the server
echo '/rhome /etc/auto.rhome' > /etc/auto.master.d/rhome.autofs
echo '* -rw,sync server2.example.com:/exports/home/&' > /etc/auto.rhome
setsebool -P use_nfs_home_dirs on
systemctl enable autofs && systemctl restart autofs
su - ruser1 -c 'pwd; touch testfile; ls -l'
findmnt /rhome/ruser1
```

</details>

## Common mistakes

- Creating `/shares/data` by hand: autofs creates it. Only the direct-map target may exist.
- A master map file without the `.autofs` ending — it is ignored without an error.
- Changing the master map without `systemctl restart autofs`.
- Different UIDs on client and server — files belong to the wrong user.

[Back to the study plan](../README.md)
