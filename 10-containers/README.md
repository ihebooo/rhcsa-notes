# Manage containers

Status: ✅ notes + 5 exercises (Day 45)

## What the exam expects

- Find and pull images from a registry
- Inspect images, run and manage containers with `podman`
- Attach persistent storage to a container
- Run a rootless container as a systemd service that starts at boot

## Images

```bash
dnf install -y container-tools                       # podman, skopeo, buildah
podman login registry.example.com                    # only for private registries
podman search registry.access.redhat.com/ubi9
skopeo inspect docker://registry.access.redhat.com/ubi9/httpd-24    # look without pulling
podman pull registry.access.redhat.com/ubi9/httpd-24
podman images
podman image inspect ubi9/httpd-24 --format '{{.Config.User}} {{.Config.ExposedPorts}}'
```

Read the user and the exposed port **before** running: this image runs as UID 1001 and
listens on 8080, not 80.

### Build from a Containerfile

```bash
mkdir -p ~/build && cd ~/build
cat > Containerfile <<'EOF'
FROM registry.access.redhat.com/ubi9/httpd-24
COPY index.html /var/www/html/index.html
EOF
echo 'built by me' > index.html
podman build -t localhost/myweb:1.0 .
```

## Run and manage

```bash
podman run -d --name web -p 8080:8080 registry.access.redhat.com/ubi9/httpd-24
podman ps -a                     # -a also shows stopped containers
podman logs web
podman exec -it web /bin/bash
podman port web
podman stop web && podman rm web # or: podman rm -f web
```

| Option | Meaning |
| --- | --- |
| `-d` / `-it` | in the background / interactive with a terminal |
| `-p 8080:80` | host port : container port |
| `-v ~/web:/data:Z` | host directory : container directory, relabelled for SELinux |
| `-e KEY=value` | environment variable |
| `--rm` | delete the container when it stops |

Rootless containers cannot publish host ports below 1024. Images and containers belong to the
user who created them: `podman ps` as root does not show alice's containers.

## Persistent storage

```bash
mkdir -p ~/web && echo 'hello from a volume' > ~/web/index.html
podman run -d --name web -p 8080:8080 -v ~/web:/var/www/html:Z \
  registry.access.redhat.com/ubi9/httpd-24
curl -s http://localhost:8080/
```

- `:Z` = private SELinux label for this container, `:z` = shared between containers. Without
  either, SELinux denies the access. Never use `:Z` on a whole home or system directory.
- In a rootless container, root **inside** is your own user **outside**. Another UID inside maps
  to a subordinate UID (`/etc/subuid`). For a directory the container must write to:
  `podman unshare chown 1001 ~/data`.

## Rootless container as a systemd service

On RHEL 9.2 and later the current way is **Quadlet**: you write a `.container` file and systemd
generates the service from it.

```ini
# ~/.config/containers/systemd/web.container
[Unit]
Description=Web server in a rootless container

[Container]
Image=registry.access.redhat.com/ubi9/httpd-24
ContainerName=web
PublishPort=8080:8080
Volume=%h/web:/var/www/html:Z

[Service]
Restart=always

[Install]
WantedBy=default.target
```

```bash
loginctl enable-linger "$USER"             # start at boot, keep running after logout
systemctl --user daemon-reload             # web.container → web.service
systemctl --user start web.service
systemctl --user status web.service
/usr/libexec/podman/quadlet -dryrun -user  # no service generated? this shows why
```

- No `systemctl --user enable`: generated units cannot be enabled. The `[Install]` section
  does it at `daemon-reload`.
- Pull the image first. A slow pull during `start` can hit the systemd start timeout.
- Log in as the user with **SSH** or on the console. After `su - alice` there is no user
  session, and `systemctl --user` fails with "Failed to connect to bus".

### The older way: podman generate systemd

Deprecated, but it still works in RHEL 9 and many guides use it:

```bash
mkdir -p ~/.config/systemd/user && cd ~/.config/systemd/user
podman generate systemd --new --files --name web    # writes container-web.service
podman rm -f web                                    # the service creates its own
systemctl --user daemon-reload
systemctl --user enable --now container-web.service # here you DO need enable
```

## Exercises

As root: `dnf install -y container-tools`, then `useradd student`, `passwd student`. Do
everything else as `student`, logged in with `ssh student@localhost`.

### Exercise 1 — inspect before you run

Without pulling the image, find out which user and port `ubi9/httpd-24` uses.

<details>
<summary>Solution</summary>

```bash
skopeo inspect --config docker://registry.access.redhat.com/ubi9/httpd-24 \
  | grep -E '"User"|/tcp'
```

</details>

### Exercise 2 — run a web server

Run it as `web1`, reachable on host port 8081. Show its log, then delete it.

<details>
<summary>Solution</summary>

```bash
podman run -d --name web1 -p 8081:8080 registry.access.redhat.com/ubi9/httpd-24
curl -s -o /dev/null -w '%{http_code}\n' http://localhost:8081/   # 403 = running, test page
podman logs web1
podman rm -f web1
```

</details>

### Exercise 3 — persistent content

Serve `~/web/index.html` (content: `persistent`) from a container `web` on port 8080. Delete the
container, create it again: the page is still there.

<details>
<summary>Solution</summary>

```bash
mkdir -p ~/web && echo persistent > ~/web/index.html
run_web() {
  podman run -d --name web -p 8080:8080 -v ~/web:/var/www/html:Z \
    registry.access.redhat.com/ubi9/httpd-24
}
run_web; sleep 2; curl -s http://localhost:8080/
podman rm -f web
run_web; sleep 2; curl -s http://localhost:8080/
```

</details>

### Exercise 4 — start at boot

Turn the container from exercise 3 into a systemd service of `student`. After a reboot, and
**before** anybody logs in as `student`, the page answers.

<details>
<summary>Solution</summary>

```bash
podman rm -f web
mkdir -p ~/.config/containers/systemd
vi ~/.config/containers/systemd/web.container      # the file shown in the notes above
loginctl enable-linger student
systemctl --user daemon-reload
systemctl --user start web.service
curl -s http://localhost:8080/
```

Reboot, log in as **root** and check:

```bash
loginctl show-user student -p Linger               # Linger=yes
curl -s http://localhost:8080/
```

</details>

### Exercise 5 — reachable from outside

Another host gets a timeout on port 8080, although `curl` works on the VM. Fix it persistently.

<details>
<summary>Solution</summary>

```bash
# as root
firewall-cmd --permanent --add-port=8080/tcp
firewall-cmd --reload
```

`curl localhost` never crosses the firewall zone, so it does not prove the port is open.

</details>

## Common mistakes

- Forgetting `loginctl enable-linger` — the container stops at logout and does not start at boot.
- Doing the task as root when it says "as user student" (or the other way round).
- Missing `:Z` on the volume — "Permission denied" inside the container.
- `su - student` and then `systemctl --user` — no user session. Use SSH.
- Leaving the hand-made container `web` in place: the service fails or replaces it. Remove it first.

[Back to the study plan](../README.md)
