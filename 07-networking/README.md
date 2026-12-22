# Manage basic networking

Status: ✅ notes + 5 exercises (Day 45) — firewalld is in
[09 — security](../09-security/README.md#firewalld)

## What the exam expects

- Configure IPv4 and IPv6 addresses with `nmcli`
- Set the hostname and name resolution
- Start network services at boot
- Allow or block traffic with firewalld

## Look first

```bash
ip -br addr                      # interfaces and addresses, one line each
ip route                         # default gateway
ss -tlnp                         # listening TCP ports and their process
nmcli device status              # device ↔ connection profile
nmcli con show                   # all profiles
nmcli con show static-lab        # every property of one profile
```

A **device** is the network card (`enp1s0`). A **connection** is a saved profile that is
applied to a device. You edit the profile, then activate it. `ip addr add` changes only the
running system and is lost at reboot.

## Static address with nmcli

```bash
# create a static profile
nmcli con add type ethernet con-name static-lab ifname enp1s0 \
  ipv4.method manual ipv4.addresses 192.0.2.10/24 ipv4.gateway 192.0.2.1 \
  ipv4.dns 192.0.2.53 ipv4.dns-search example.com \
  ipv6.method manual ipv6.addresses 2001:db8::10/64 ipv6.gateway 2001:db8::1 \
  connection.autoconnect yes
```

```bash
nmcli con up static-lab                               # activate it
nmcli con mod static-lab ipv4.dns 192.0.2.54          # replace a value
nmcli con mod static-lab +ipv4.dns 192.0.2.55         # + adds to the list
nmcli con mod static-lab -ipv4.dns 192.0.2.54         # - removes from the list
nmcli con mod static-lab +ipv4.addresses 192.0.2.11/24    # second address
nmcli con mod static-lab +ipv4.routes '198.51.100.0/24 192.0.2.254'   # static route
nmcli con up static-lab                               # apply the changes
```

- `con mod` only saves the profile. Nothing changes on the device until `con up`.
- Set the address **before or together with** `ipv4.method manual`: a manual profile without
  an address is refused.
- Back to DHCP: `nmcli con mod static-lab ipv4.method auto ipv4.addresses '' ipv4.gateway ''`.
- Profiles are stored in `/etc/NetworkManager/system-connections/*.nmconnection`. After editing
  a file by hand: `nmcli con reload`, then `con up`.
- `nmtui` does the same in a menu. Forgotten a property name? `man nmcli-examples`.

## Hostname and name resolution

```bash
hostnamectl set-hostname server1.example.com      # persistent, written to /etc/hostname
echo '192.0.2.20 server2.example.com server2' >> /etc/hosts
getent hosts server2                              # uses /etc/hosts AND DNS, like applications
dig +short server2.example.com                    # asks DNS only, ignores /etc/hosts
grep ^hosts: /etc/nsswitch.conf                   # lookup order, normally files first
```

NetworkManager writes `/etc/resolv.conf`. Set DNS servers in the profile (`ipv4.dns`), not in that file.

## Network services at boot

```bash
systemctl is-enabled NetworkManager
systemctl enable --now httpd
nmcli -g connection.autoconnect con show static-lab    # must print yes
```

## Exercises

Work on the VM **console**, not over SSH: a wrong address cuts your session. Replace `enp1s0`
and the addresses with values that fit your lab network. Reboot at the end and check again.

### Exercise 1 — static IPv4

Create a profile `static-lab`: address `192.0.2.10/24`, gateway `192.0.2.1`, DNS `192.0.2.53`.
It is active now and after a reboot.

<details>
<summary>Solution</summary>

```bash
nmcli con add type ethernet con-name static-lab ifname enp1s0 \
  ipv4.method manual ipv4.addresses 192.0.2.10/24 ipv4.gateway 192.0.2.1 ipv4.dns 192.0.2.53
nmcli con mod OLD-PROFILE connection.autoconnect no    # or the old one may win at boot
nmcli con up static-lab
ip -br addr show enp1s0; ip route; cat /etc/resolv.conf
```

</details>

### Exercise 2 — second address and IPv6

Add `192.0.2.11/24` and `2001:db8::10/64` to `static-lab` without losing the first address.

<details>
<summary>Solution</summary>

```bash
nmcli con mod static-lab +ipv4.addresses 192.0.2.11/24
nmcli con mod static-lab ipv6.method manual ipv6.addresses 2001:db8::10/64
nmcli con up static-lab
ip -br addr show enp1s0          # three addresses + the fe80:: link-local one
```

</details>

### Exercise 3 — hostname and local resolution

The host is `server1.example.com`. The name `server2` resolves to `192.0.2.20` without DNS.

<details>
<summary>Solution</summary>

```bash
hostnamectl set-hostname server1.example.com
echo '192.0.2.20 server2.example.com server2' >> /etc/hosts
hostname; getent hosts server2
```

</details>

### Exercise 4 — static route

Traffic to `198.51.100.0/24` goes through `192.0.2.254`, persistently.

<details>
<summary>Solution</summary>

```bash
nmcli con mod static-lab +ipv4.routes '198.51.100.0/24 192.0.2.254'
nmcli con up static-lab
ip route get 198.51.100.7        # "via 192.0.2.254"
```

</details>

### Exercise 5 — repair

Break it: `nmcli con mod static-lab ipv4.gateway 192.0.2.99 ipv4.dns 192.0.2.98; nmcli con up static-lab`.
Now find both faults step by step, as if you did not know them.

<details>
<summary>Solution</summary>

```bash
ip -br addr                      # 1. address and prefix correct?
ip route                         # 2. default via 192.0.2.99 …
ping -c2 192.0.2.99              #    … which does not answer: wrong gateway
cat /etc/resolv.conf             # 3. wrong DNS server
nmcli con mod static-lab ipv4.gateway 192.0.2.1 ipv4.dns 192.0.2.53
nmcli con up static-lab
ip route; getent hosts www.example.com
```

Always the same order: link → address → gateway → DNS → service → firewall.

</details>

## Common mistakes

- `con mod` without `con up` — correct after a reboot, wrong right now.
- Forgetting the prefix: `192.0.2.10` alone becomes a `/32`, and the gateway is unreachable.
- Two profiles with autoconnect on the same device — the wrong one may start at boot.
- `ipv4.dns X` when you meant `+ipv4.dns X`: the first form replaces the list.
- Editing `/etc/resolv.conf` by hand — NetworkManager overwrites it.

[Back to the study plan](../README.md)
