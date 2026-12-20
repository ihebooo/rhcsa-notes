# Manage security

Status: SELinux done (Day 43) — `umask` is in [08 — users and groups](../08-users-groups/README.md),
firewalld and SSH keys come with Day 45

## What the exam expects

- Configure firewalld zones, services and ports
- Manage default file permissions (`umask`)
- Set up key-based SSH authentication
- Switch SELinux between enforcing and permissive
- List and restore SELinux file contexts
- Manage SELinux port labels and booleans
- Diagnose routine SELinux denials

## SELinux modes

```bash
getenforce                     # Enforcing / Permissive / Disabled
setenforce 0                   # permissive until reboot (1 = enforcing)
sestatus                       # mode, policy, config-file mode
vi /etc/selinux/config         # SELINUX=enforcing → persistent
```

- Permissive logs denials but allows them — useful to confirm SELinux is the problem.
- Going from `disabled` to `enforcing` needs a reboot and a full relabel (`touch /.autorelabel`).
- At the exam, leave SELinux **enforcing**. A service that only works with SELinux off is not done.

## Contexts

```bash
ls -Z /var/www/html            # file context: user:role:TYPE:level — the type is what matters
ps -eZ | grep httpd            # process context (domain), e.g. httpd_t
id -Z                          # your own context
```

Change contexts the persistent way — rule first, then apply it:

```bash
semanage fcontext -a -t httpd_sys_content_t '/web(/.*)?'   # add a rule to the policy
restorecon -Rv /web                                       # apply the rules to the files
semanage fcontext -l | grep '^/web'                       # list my rule
semanage fcontext -d '/web(/.*)?'                         # delete the rule
```

- `chcon -t httpd_sys_content_t /web` works too, but a relabel or `restorecon` undoes it.
- `mv` keeps the old context, `cp` gets the context of the target directory. Files moved
  from a home directory into `/var/www/html` are a typical cause of "403 Forbidden".
- Find the right type by copying a known-good path: `semanage fcontext -l | grep '/var/www'`.

## Booleans

```bash
getsebool -a | grep httpd               # list
semanage boolean -l | grep home_dirs    # list with a description
setsebool -P httpd_enable_homedirs on   # -P = persistent; without -P it is lost at reboot
```

## Ports

```bash
semanage port -l | grep http_port_t                 # which ports may httpd bind to?
semanage port -a -t http_port_t -p tcp 82           # allow httpd on port 82
semanage port -m -t http_port_t -p tcp 82           # modify if the port already has another type
semanage port -d -t http_port_t -p tcp 82           # remove
```

A service that must listen on a new port needs **two** changes: the SELinux port label and
the firewall (`firewall-cmd --permanent --add-port=82/tcp; firewall-cmd --reload`).

## Diagnose denials

```bash
ausearch -m AVC -ts recent              # raw denials from the audit log
journalctl -t setroubleshoot            # human-readable explanation (setroubleshoot-server)
sealert -a /var/log/audit/audit.log     # same, with suggested commands
```

Read the denial: `scontext` = who (e.g. `httpd_t`), `tcontext` = what (file type or port),
`tclass` = file / dir / tcp_socket. Then pick the fix: wrong file type → `semanage fcontext`
and `restorecon`; non-standard port → `semanage port`; feature switched off → a boolean.
Do **not** use `audit2allow` to build custom modules at the exam — the intended fix is always one of these three.

## Exercises

`dnf install -y httpd policycoreutils-python-utils setroubleshoot-server` first. Reboot at
the end: everything must still work in **enforcing** mode.

### Exercise 1 — modes

The VM boots in permissive mode. Make it enforcing now and after every reboot.

<details>
<summary>Solution</summary>

```bash
setenforce 1
sed -i 's/^SELINUX=.*/SELINUX=enforcing/' /etc/selinux/config
getenforce; grep ^SELINUX= /etc/selinux/config
```

</details>

### Exercise 2 — web content in a custom directory

Serve `/web/index.html` (content: `hello from /web`) with Apache as its document root.
SELinux stays enforcing.

<details>
<summary>Solution</summary>

```bash
mkdir -p /web && echo 'hello from /web' > /web/index.html
sed -i 's|/var/www/html|/web|g' /etc/httpd/conf/httpd.conf
semanage fcontext -a -t httpd_sys_content_t '/web(/.*)?'
restorecon -Rv /web
systemctl enable --now httpd
curl -s http://localhost/
```

</details>

### Exercise 3 — a non-standard port

Apache must also listen on TCP port 82 and serve the same page there, reachable from other hosts.

<details>
<summary>Solution</summary>

```bash
echo 'Listen 82' >> /etc/httpd/conf/httpd.conf
semanage port -a -t http_port_t -p tcp 82
firewall-cmd --permanent --add-port=82/tcp && firewall-cmd --reload
systemctl restart httpd
curl -s http://localhost:82/
```

If `systemctl restart httpd` fails with "Permission denied: could not bind to address", the port label is missing.

</details>

### Exercise 4 — the moved file

As root, create `/root/about.html` and **move** it to `/web/`. The page returns 403. Find
out why from the logs, then fix it without changing the policy.

<details>
<summary>Solution</summary>

```bash
echo about > /root/about.html && mv /root/about.html /web/
curl -s -o /dev/null -w '%{http_code}\n' http://localhost/about.html   # 403
ls -Z /web/about.html                     # admin_home_t, kept from /root
ausearch -m AVC -ts recent | grep about.html
restorecon -v /web/about.html             # back to httpd_sys_content_t (rule from exercise 2)
curl -s http://localhost/about.html
```

</details>

### Exercise 5 — a boolean

Users' `~/public_html` pages must be served by Apache (`UserDir` enabled). Keep it working after a reboot.

<details>
<summary>Solution</summary>

```bash
sed -i 's/^\s*UserDir disabled/#&/; s/^\s*#\s*UserDir public_html/    UserDir public_html/' /etc/httpd/conf.d/userdir.conf
systemctl restart httpd
setsebool -P httpd_enable_homedirs on
su - natasha -c 'mkdir -p ~/public_html && echo hi > ~/public_html/index.html && chmod 711 ~ && chmod 755 ~/public_html'
curl -s http://localhost/~natasha/
```

Without the boolean the denial shows `httpd_t` trying to read `user_home_dir_t`.

</details>

## Common mistakes

- `chcon` instead of `semanage fcontext` + `restorecon` — works until the next relabel.
- `setsebool` without `-P` — the boolean resets at reboot.
- Adding the firewall port but not the SELinux port label (or the other way round).
- Forgetting the regex `'(/.*)?'` — then only the directory itself gets the new type, not its content.
- Disabling SELinux to "fix" a problem. It counts as a failed task.

[Back to the study plan](../README.md)
