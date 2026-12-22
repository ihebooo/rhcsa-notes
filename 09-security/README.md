# Manage security

Status: ✅ notes + 8 exercises (SELinux Day 43, firewalld and SSH Day 45) — `umask` is in
[08 — users and groups](../08-users-groups/README.md)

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

## firewalld

```bash
firewall-cmd --state
firewall-cmd --get-active-zones                # which zone does my interface use?
firewall-cmd --list-all                        # running rules of the default zone
firewall-cmd --list-all --permanent            # saved rules
firewall-cmd --get-services                    # known service names
```

```bash
# open services and ports
firewall-cmd --permanent --zone=public --add-service=http
firewall-cmd --permanent --zone=public --add-port=8080/tcp
firewall-cmd --permanent --zone=public --add-rich-rule='rule family="ipv4" source address="198.51.100.0/24" service name="mysql" accept'
firewall-cmd --reload
```

- `--permanent` changes only the saved rules, no `--permanent` only the running ones. Use
  `--permanent` and then `--reload`, or test first and save with `--runtime-to-permanent`.
- Without `--zone` the command uses the **default** zone. Check that your interface is in it.
- Remove with `--remove-service=` / `--remove-port=`.
- Test from **another** host: traffic to `localhost` is always accepted.

## SSH keys

```bash
ssh-keygen -t ed25519                          # on the client; a passphrase is recommended
ssh-copy-id alice@server1.example.com          # appends the .pub key on the server
ssh alice@server1.example.com                  # no account password asked
ssh -v alice@server1.example.com               # why was my key refused? (client side)
journalctl -u sshd -n 20                       # … and the server side
```

What the server needs: `~/.ssh` mode `700`, `~/.ssh/authorized_keys` mode `600`, both owned by
the user, home directory not writable by others, and the right SELinux type
(`restorecon -Rv ~/.ssh`).

Server settings go into a drop-in file:

```text
# /etc/ssh/sshd_config.d/00-lab.conf
PermitRootLogin no
PasswordAuthentication no
KbdInteractiveAuthentication no
```

```bash
sshd -t && systemctl reload sshd               # check the syntax before the reload
sshd -T | grep -Ei 'permitroot|passwordauth'   # the values sshd really uses
```

For most sshd settings the **first** value found wins, and the drop-ins are read before the
rest of `sshd_config`. That is why the file is called `00-…`. Keep your session open and test
the login in a second one before you log out.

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

### Exercise 6 — firewall

HTTP is open for everybody. TCP port 3306 (service `mysql`) is open only for `198.51.100.0/24`.
Both survive a reboot.

<details>
<summary>Solution</summary>

```bash
firewall-cmd --permanent --add-service=http
firewall-cmd --permanent --add-rich-rule='rule family="ipv4" source address="198.51.100.0/24" service name="mysql" accept'
firewall-cmd --reload
firewall-cmd --list-all
```

</details>

### Exercise 7 — key login only

User `alice` logs in with a key. Passwords are refused for everybody, root cannot log in over SSH.

<details>
<summary>Solution</summary>

```bash
useradd alice && passwd alice                  # on the server
ssh-keygen -t ed25519                          # on the client
ssh-copy-id alice@server1.example.com          # while passwords still work!
```

Only when the key login works, on the server:

```bash
cat > /etc/ssh/sshd_config.d/00-lab.conf <<'EOF'
PermitRootLogin no
PasswordAuthentication no
KbdInteractiveAuthentication no
EOF
sshd -t && systemctl reload sshd
```

Check from the client; it must answer "Permission denied (publickey…)":

```bash
ssh -o PubkeyAuthentication=no alice@server1.example.com
```

</details>

### Exercise 8 — SSH on a second port

sshd listens on 22 **and** 2222, SELinux enforcing, reachable from other hosts.

<details>
<summary>Solution</summary>

```bash
printf 'Port 22\nPort 2222\n' > /etc/ssh/sshd_config.d/01-port.conf
semanage port -a -t ssh_port_t -p tcp 2222
firewall-cmd --permanent --add-port=2222/tcp && firewall-cmd --reload
sshd -t && systemctl restart sshd
ss -tlnp | grep sshd
```

</details>

## Common mistakes

- `chcon` instead of `semanage fcontext` + `restorecon` — works until the next relabel.
- `setsebool` without `-P` — the boolean resets at reboot.
- Adding the firewall port but not the SELinux port label (or the other way round).
- Forgetting the regex `'(/.*)?'` — then only the directory itself gets the new type, not its content.
- `firewall-cmd` without `--permanent` (gone after a reboot) or without `--reload` (not active yet).
- Switching off SSH passwords before the key login was tested.
- Disabling SELinux to "fix" a problem. It counts as a failed task.

[Back to the study plan](../README.md)
