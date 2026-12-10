# Setting up a machine

`ntfy-notify` only sends. What a machine reports is decided by small scripts that live on that
machine and call `ntfy-notify`. This note is the standard those scripts follow, so every
machine sounds the same. Nothing here is run by the helper.

## 1. Install (every machine)

```bash
cd ~/.local/bin && git clone https://github.com/numanzahid/ntfy-helper.git
cd ntfy-helper && cp sample.env .env && chmod 600 .env && $EDITOR .env
./install.sh                 # symlink, see README
ntfy-notify --check && ntfy-notify --test
```

`.env` for a machine called `workspace`. Every machine has the same keys and the same log path.
Put comments on their own line: a `#` after a value becomes part of the value.

```
NTFY_URL=https://ntfy.example.com
# the one main topic = machine name, no suffix
NTFY_TOPIC=workspace
# token for that topic
NTFY_TOKEN=...
NTFY_USER=workspace
NTFY_PASSWORD=...
# prefix = [machine name]
NTFY_TITLE_PREFIX=[workspace]
NTFY_LOG_FILE=~/.local/state/ntfy-helper/ntfy.log
```

Use only the main topic. Do not add `-alerts` or other topics per machine. The helper lives in
`~/.local/bin/ntfy-helper` on every machine. The log and the `--once-per` state share
`~/.local/state/ntfy-helper/`.

A script started by systemd, cron, ZED or smartd may have no `HOME`. Version 1.3.1 or later still
finds the `.env` next to the script, but `~` in `NTFY_LOG_FILE` is then not expanded and the
`--once-per` state goes to `/tmp/.local/state/ntfy-helper`. Set `Environment=HOME=...` in the
unit (or `export HOME` in the script) so both land in the right place.

Run git as the owner of the clone (`sudo -u USER git pull`), never as root, or `.git` ends up
root-owned and the next pull fails.

## 2. Message style

- Title: a short noun phrase for what is being watched: `Root disk space`, `Docker containers`.
  The `[machine]` prefix is added for you. Do not repeat the machine name in the title.
- Body: one plain-text line. The fact, the limit, then what to check:
  `Root filesystem is 91% full (limit 85%). Check what is growing.`
  No Markdown, no bold, no timestamps (ntfy shows the time), no logs.
- Levels with `-l`: `ok` (recovered or done), `warn` (look soon), `error` (broken), `critical` (outage).
- When one machine reports about another, name it as name plus number:
  `CT 101 FileShare: port 445 is not answering.`
- Always give a recurring alert a stable name with `--key` and rate-limit it with `--once-per`.
- Send a recovery (`-l ok`, same title) only for alerts that reached `error` or `critical`.

## 3. Who reports what

Every condition has exactly one owner, so nothing is reported twice and nothing is missed.

| Owner | Reports |
|---|---|
| The machine itself | its own disk and inodes, its containers and services, its updates |
| The Proxmox host | guest up or down, ZFS pools, SMART, boot, and ports of guests that have no helper |
| The monitoring guest (uptime-kuma) | whether a service answers from the network |

A guest that is simple (one service, no Docker) does not get its own helper. The host watches it.

## 4. Recipes

Run them from a systemd timer (or cron) as a small script on the machine. Keep the script short
and specific to what that machine does.

Disk space, warn at 85%, error at 95%, quiet for 12 hours:

```bash
pct=$(df --output=pcent / | tail -1 | tr -dc 0-9)
if   [ "$pct" -ge 95 ]; then lvl=error
elif [ "$pct" -ge 85 ]; then lvl=warn; fi
[ -n "${lvl:-}" ] && ntfy-notify -l "$lvl" --once-per 12h --key disk-root \
  -t "Root disk space" "Root filesystem is ${pct}% full (limit 85%). Check what is growing."
```

A service that must be running:

```bash
systemctl is-active --quiet nginx || ntfy-notify -l error --once-per 1h --key svc-nginx \
  -t "nginx" "nginx is not running. Check: systemctl status nginx"
```

A port that must answer (from the Proxmox host into a guest: `pct exec ID -- ...`):

```bash
timeout 3 bash -c '</dev/tcp/127.0.0.1/445' 2>/dev/null || ntfy-notify -l error --once-per 1h \
  --key port-445 -t "SMB" "CT 101 FileShare: port 445 is not answering."
```

Pressure and other noisy signals: alert only when it stays high for several checks in a row
(about 10 minutes), repeat at most every 12 hours, and skip the recovery message unless it
reached `error`. A busy shared disk should not produce a message per spike.

## 5. Reference scripts

Per-machine scripts are not part of this repo. Two working examples to copy from:

- `workspace-health-notify` (VM, Python): disk, inodes, services, memory, CPU and I/O pressure,
  updates. I/O alerts need 5 bad checks in a row and send no recovery unless it reached error.
- `health-notify` (Docker hosts, Python): disk, inodes, systemd services, and Docker containers
  that were running and stopped, restart, or turn unhealthy. A `CONFIG` block at the top lists
  this machine's services. Run it from a 5 minute systemd timer.
- Proxmox host: bash scripts for boot, apt, smartd, ZED and a monitor with guest port probes.

## 6. Machine types

- Proxmox host: boot notice, package changes, SMART, ZFS events, guest up or down, guest ports.
- Docker host: disk, inodes, containers that are unhealthy, restarting, or stopped but set to
  restart. Keep an ignore list for containers that are meant to be stopped.
- Plain service guest: no helper. The Proxmox host checks that it runs and its port answers.
- VM with a desktop or build load: disk, inodes, memory and I/O pressure (sustained), updates.
