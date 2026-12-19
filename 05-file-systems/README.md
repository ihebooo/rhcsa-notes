# Create and configure file systems

Status: XFS / ext4 done (Day 42) — NFS, autofs and setgid directories come with Day 43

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

## Coming next

- NFS client mounts and autofs (indirect and wildcard maps)
- setgid directories for shared group folders, diagnosing permission problems

[Back to the study plan](../README.md)
