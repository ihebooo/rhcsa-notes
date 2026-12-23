# Practice exam — solutions

Try the [exam](README.md) first. There is often more than one right way: the checker looks at
the result, not at your commands. Blocks are run as root.

## Task 1 — network

```bash
# task 1
hostnamectl set-hostname server1.example.com
con=$(nmcli -g NAME,DEVICE con show --active | grep -v ':lo$' | head -n 1 | cut -d: -f1)
nmcli con mod "$con" +ipv4.addresses 192.0.2.10/24 connection.autoconnect yes
nmcli con up "$con"
echo '192.0.2.20  repo.example.com repo' >> /etc/hosts
```

The `+` adds an address. Without it you replace the existing one and may lose your connection.

## Task 2 — package repository

```bash
# task 2
cat > /etc/yum.repos.d/exam-tools.repo <<'REPO'
[exam-tools]
name=Exam tools
baseurl=http://repo.example.com/tools
enabled=0
gpgcheck=1
gpgkey=http://repo.example.com/RPM-GPG-KEY-exam
REPO
dnf repolist --all | grep exam-tools
```

## Task 3 — shell script

```bash
# task 3
cat > /usr/local/bin/shellusers.sh <<'SCRIPT'
#!/bin/bash
if [ $# -ne 1 ]; then
  echo "usage: $0 LOGIN_SHELL" >&2
  exit 2
fi
users=$(awk -F: -v s="$1" '$7 == s { print $1 }' /etc/passwd | sort)
[ -n "$users" ] || exit 1
echo "$users"
SCRIPT
chmod 755 /usr/local/bin/shellusers.sh
/usr/local/bin/shellusers.sh /bin/bash
```

`grep "$1"` alone is not exact: `/bin/sh` could also match longer names.

## Task 4 — find and archive

```bash
# task 4
find /usr -type f -perm -4000 > /root/suid.txt
tar -czf /root/ssh-backup.tar.gz /etc/ssh
tar -tzf /root/ssh-backup.tar.gz
```

`-perm -4000` means "at least the SUID bit". `-perm 4000` would be exactly mode 4000.

## Task 5 — users and groups

```bash
# task 5
groupadd -g 5000 ops
useradd -u 3001 -G ops maya
useradd -G ops omar
useradd -s /sbin/nologin batch
chage -M 60 -W 10 maya
```

Set passwords with `passwd maya` if you want to log in. The checker does not ask for them.

## Task 6 — sudo

```bash
# task 6
echo '%ops ALL=(root) NOPASSWD: /usr/bin/systemctl restart crond' > /etc/sudoers.d/ops
chmod 440 /etc/sudoers.d/ops
visudo -c
sudo -l -U maya
```

## Task 7 — shared directory

```bash
# task 7
mkdir /srv/ops
chgrp ops /srv/ops
chmod 2770 /srv/ops
setfacl -m u:batch:rx /srv/ops
setfacl -d -m u::rwx,g::rwx,o::---,u:batch:rx /srv/ops
getfacl /srv/ops
```

The first ACL is for the directory itself, the **default** ACL (`-d`) for files created later.

## Task 8 — scheduled jobs

```bash
# task 8
echo '30 2 * * 1-5 /usr/bin/logger "exam backup"' | crontab -u maya -
echo omar >> /etc/cron.deny
cat > /etc/systemd/system/exam-report.service <<'UNIT'
[Unit]
Description=Write a disk usage report

[Service]
Type=oneshot
ExecStart=/bin/sh -c '/usr/bin/df -h > /var/log/exam-report.log'
UNIT
cat > /etc/systemd/system/exam-report.timer <<'UNIT'
[Unit]
Description=Disk usage report every day

[Timer]
OnCalendar=*-*-* 06:00:00
Persistent=true

[Install]
WantedBy=timers.target
UNIT
systemctl daemon-reload
systemctl enable --now exam-report.timer
systemctl start exam-report.service
```

If `/etc/cron.allow` exists, `cron.deny` is ignored. `>` is shell syntax, so `ExecStart` needs
`sh -c`.

## Task 9 — time

```bash
# task 9
timedatectl set-timezone Europe/Paris
sed -i -E 's/^(server|pool|peer) /#&/' /etc/chrony.conf
echo 'server 192.0.2.123 iburst' >> /etc/chrony.conf
systemctl enable chronyd
systemctl restart chronyd
```

## Task 10 — boot target and journal

```bash
# task 10
systemctl set-default multi-user.target
mkdir -p /etc/systemd/journald.conf.d
cat > /etc/systemd/journald.conf.d/exam.conf <<'CONF'
[Journal]
Storage=persistent
SystemMaxUse=200M
CONF
systemctl restart systemd-journald
journalctl --flush
```

## Task 11 — kernel argument

```bash
# task 11
grubby --update-kernel=ALL --args='audit=1'
grubby --info=ALL | grep ^args
```

Reboot, then `cat /proc/cmdline` shows the argument.

## Task 12 — logical volume

```bash
# task 12
pvcreate /dev/vdb
vgcreate -s 16M vgexam /dev/vdb
lvcreate -n lvdata -l 50 vgexam
mkfs.xfs /dev/vgexam/lvdata
mkdir -p /data
echo "UUID=$(blkid -s UUID -o value /dev/vgexam/lvdata)  /data  xfs  defaults  0 0" >> /etc/fstab
systemctl daemon-reload
mount -a
```

`-l 50` is 50 **extents**, `-L 50` would be 50 MiB.

## Task 13 — swap

```bash
# task 13
parted -s /dev/vdc mklabel gpt mkpart swap linux-swap 1MiB 513MiB
udevadm settle
mkswap /dev/vdc1
echo "UUID=$(blkid -s UUID -o value /dev/vdc1)  none  swap  defaults  0 0" >> /etc/fstab
systemctl daemon-reload
swapon -a
```

## Task 14 — web server, SELinux, firewall

```bash
# task 14
mkdir -p /web
echo 'RHCSA practice exam' > /web/index.html
sed -i 's/^Listen .*/Listen 82/' /etc/httpd/conf/httpd.conf
cat > /etc/httpd/conf.d/exam.conf <<'CONF'
DocumentRoot /web
<Directory /web>
    Require all granted
</Directory>
CONF
semanage fcontext -a -t httpd_sys_content_t '/web(/.*)?'
restorecon -Rv /web
semanage port -a -t http_port_t -p tcp 82
systemctl enable --now httpd
firewall-cmd --permanent --add-port=82/tcp
firewall-cmd --reload
```

`chcon` works until the next relabel. `semanage fcontext` + `restorecon` stays.

## Task 15 — rootless container

As root, `loginctl enable-linger maya` and set a password. Then log in as `maya` with **SSH**
(not `su -`) and run:

```bash
# task 15
mkdir -p ~/web ~/.config/containers/systemd
echo 'hello from a container' > ~/web/index.html
podman pull registry.access.redhat.com/ubi9/httpd-24
cat > ~/.config/containers/systemd/web.container <<'UNIT'
[Container]
Image=registry.access.redhat.com/ubi9/httpd-24
ContainerName=web
PublishPort=8080:8080
Volume=%h/web:/var/www/html:Z

[Install]
WantedBy=default.target
UNIT
systemctl --user daemon-reload
systemctl --user start web.service
curl -s http://localhost:8080/
```

[Back to the exam](README.md)
