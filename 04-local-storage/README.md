# Configure local storage

Status: done (Day 42) — file system commands are in [05 — file systems](../05-file-systems/README.md)

## What the exam expects

- Create and delete MBR and GPT partitions
- Create physical volumes, volume groups and logical volumes
- Mount file systems at boot by UUID or label
- Add partitions, LVs and swap without losing data
- Extend a logical volume and its file system

## Lab

Two extra empty disks: `/dev/vdb` and `/dev/vdc` (5 GB each). On VMware or physical
hardware they are called `/dev/sdb` and `/dev/sdc`. Check with `lsblk` before you
touch anything — **writing to the wrong disk is the fastest way to fail the exam**.

## Look before you change

```bash
lsblk -f                 # disks, partitions, file systems, UUIDs, mount points
blkid /dev/vdb1          # UUID and type of one device
parted /dev/vdb print    # partition table type (msdos = MBR, gpt) and partitions
pvs; vgs; lvs            # LVM summary
findmnt --verify         # check /etc/fstab for mistakes without mounting
```

## Partitions

### `parted` (scriptable, my default)

```bash
parted -s /dev/vdb mklabel gpt                       # new GPT label (wipes the table!)
parted -s /dev/vdb mkpart data xfs 1MiB 1GiB         # partition 1
parted -s /dev/vdb mkpart lvm 1GiB 3GiB              # partition 2
parted -s /dev/vdb set 2 lvm on                      # LVM flag (optional but clear)
parted -s /dev/vdb mkpart swap linux-swap 3GiB 3.5GiB
parted -s /dev/vdb rm 3                              # delete partition 3
udevadm settle                                       # wait for /dev/vdb1.. to appear
```

- MBR: `mklabel msdos`, then `mkpart primary ...`. Max 4 primary partitions
  (or 3 primary + 1 extended with logical partitions inside), max 2 TiB disk.
- GPT: up to 128 partitions, no primary/extended distinction. Use it unless the task says MBR.
- Start at `1MiB` for correct alignment.

### `fdisk` / `gdisk` (interactive)

`fdisk /dev/vdb` → `g` (new GPT) or `o` (new MBR), `n` (new), size `+1G`, `t` (type:
`lvm`, `swap`), `p` (print), `w` (write). Nothing is written before `w`.

If the kernel did not pick up the new table: `partprobe /dev/vdb`.

## LVM

```bash
pvcreate /dev/vdb2 /dev/vdc
vgcreate vgdata /dev/vdb2               # default extent size: 4 MiB
vgcreate -s 16M vgbig /dev/vdc          # custom physical extent (PE) size
lvcreate -n lvapp -L 500M vgdata        # by size
lvcreate -n lvlogs -l 50 vgdata         # by extents (50 x PE size)
lvcreate -n lvrest -l 100%FREE vgdata   # everything that is left
```

Extend (online, no unmount needed):

```bash
vgextend vgdata /dev/vdc                # add a PV when the VG is full
lvextend -r -L +300M /dev/vgdata/lvapp  # -r grows the file system too (xfs_growfs / resize2fs)
```

Reduce: **XFS cannot shrink**. ext4 can, but only unmounted:
`lvreduce -r -L 400M /dev/vgdata/lvext4`.

Remove in reverse order: `umount` → remove the `/etc/fstab` line → `lvremove` →
`vgremove` → `pvremove`.

## Swap

```bash
mkswap /dev/vdb3                        # partition (type linux-swap) or an LV
swapon /dev/vdb3
swapon --show; free -h
```

fstab line: `UUID=<uuid>  none  swap  defaults  0 0`, then `swapon -a` to test it.

## Persistent mounts with UUIDs

```bash
blkid -s UUID -o value /dev/vgdata/lvapp     # print only the UUID
mkdir -p /app
echo "UUID=$(blkid -s UUID -o value /dev/vgdata/lvapp)  /app  xfs  defaults  0 0" >> /etc/fstab
systemctl daemon-reload                      # systemd regenerates its mount units from fstab
mount -a && findmnt /app                     # mount everything, then prove it worked
```

- Always test with `mount -a` (and `swapon -a`) **before** rebooting. A broken fstab line
  drops the VM into emergency mode — fix it from there with `vi /etc/fstab` after
  `mount -o remount,rw /`.
- `nofail` in the options lets the system boot even if the device is missing.
- LVs also have stable paths (`/dev/vgdata/lvapp`, `/dev/mapper/vgdata-lvapp`), but if a
  task says "by UUID", use the UUID. By label: `xfs_admin -L APP /dev/...` then `LABEL=APP`.

## Exercises

Do them in order on a fresh VM, then **reboot** and check everything is still mounted.

### Exercise 1 — GPT partition with XFS

On `/dev/vdb` create a GPT label and a 1 GiB partition. Format it XFS and mount it
persistently, by UUID, on `/data`.

<details>
<summary>Solution</summary>

```bash
parted -s /dev/vdb mklabel gpt mkpart data xfs 1MiB 1025MiB
udevadm settle
mkfs.xfs /dev/vdb1
mkdir -p /data
echo "UUID=$(blkid -s UUID -o value /dev/vdb1)  /data  xfs  defaults  0 0" >> /etc/fstab
systemctl daemon-reload && mount -a && findmnt /data
```

</details>

### Exercise 2 — volume group with a custom extent size

Use the rest of `/dev/vdb` (as partition 2) to create a volume group `vgexam` with a
physical extent size of 8 MiB. Create a logical volume `lvweb` of exactly **40 extents**,
format it ext4 and mount it on `/web` at boot.

<details>
<summary>Solution</summary>

```bash
parted -s /dev/vdb mkpart lvm 1025MiB 100% set 2 lvm on
udevadm settle
pvcreate /dev/vdb2
vgcreate -s 8M vgexam /dev/vdb2
lvcreate -n lvweb -l 40 vgexam        # 40 x 8 MiB = 320 MiB
mkfs.ext4 /dev/vgexam/lvweb
mkdir -p /web
echo "UUID=$(blkid -s UUID -o value /dev/vgexam/lvweb)  /web  ext4  defaults  0 0" >> /etc/fstab
systemctl daemon-reload && mount -a
vgdisplay vgexam | grep 'PE Size'; lvs vgexam
```

</details>

### Exercise 3 — extend without unmounting

Copy a few files to `/web`. Then grow `lvweb` to 600 MiB while it stays mounted, and
make sure the file system sees the new size. The files must still be there.

<details>
<summary>Solution</summary>

```bash
cp /etc/*.conf /web/
lvextend -r -L 600M /dev/vgexam/lvweb   # -r runs resize2fs for ext4 (xfs_growfs for XFS)
df -h /web; ls /web | head
```

Forgot `-r`? Run `resize2fs /dev/vgexam/lvweb` (ext4) or `xfs_growfs /web` (XFS, takes the mount point).
600 MiB is not a multiple of 8 MiB → LVM rounds up to 608 MiB; that is accepted.

</details>

### Exercise 4 — add swap

Add 512 MiB of swap as a new logical volume `lvswap` in `vgexam`. It must be active
after a reboot, and the existing swap must keep working.

<details>
<summary>Solution</summary>

```bash
vgs vgexam                               # enough free space? If not: vgextend vgexam /dev/vdc
lvcreate -n lvswap -L 512M vgexam
mkswap /dev/vgexam/lvswap
echo "UUID=$(blkid -s UUID -o value /dev/vgexam/lvswap)  none  swap  defaults  0 0" >> /etc/fstab
swapon -a
swapon --show                            # old and new swap both listed
```

</details>

### Exercise 5 — the volume group is full

Grow `lvweb` by another 5 GiB. `vgexam` does not have that much free space, so add the
second disk `/dev/vdc` to it first. No data may be lost and `/web` stays mounted.

<details>
<summary>Solution</summary>

```bash
vgs vgexam                               # VFree is smaller than 5 GiB
pvcreate /dev/vdc
vgextend vgexam /dev/vdc
lvextend -r -L +5G /dev/vgexam/lvweb
pvs; lvs vgexam; df -h /web
```

</details>

## Common mistakes

- Device name in fstab (`/dev/vdb1`) instead of the UUID — names can change between boots.
- Forgetting `mount -a` before the reboot, then losing the VM to emergency mode.
- `lvextend` without `-r`: the LV is bigger but `df` shows the old size.
- Trying to shrink XFS. It is not possible — back up, recreate, restore.
- Using the UUID of the **partition table** (`PTUUID`) or `PARTUUID` instead of the file system `UUID`.

[Back to the study plan](../README.md)
