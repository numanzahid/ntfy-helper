# ntfy-notification-helper

> **Personal project.** I made this for my own machines and my own self-hosted
> [ntfy](https://ntfy.sh) server. It is public so I can clone it everywhere.
> It is shared as-is: no support, no warranty, and I may change it at any time.
> You are welcome to read it, copy it or adapt it, but it is not built for
> general use.

One small bash script, `ntfy-notify`, that sends push notifications to a
self-hosted ntfy server. The same script and the same `.env` layout go on every
machine, and only the `.env` differs.

## Features

- Title, priority, tags, click URL, action buttons, icon and Markdown.
- Extra channels per machine, named from the main topic (`myhost-alerts-warning`).
- Presets for common cases: `--level ok|info|warn|error|critical`.
- Scheduled delivery, email forwarding, phone call, no-cache and no-Firebase flags.
- Attachments (file upload or URL), when the server allows them.
- Long messages are split, truncated or rejected, so they never hit the server limit.
- Message from arguments or from stdin (pipe a log straight in).
- Non-ASCII titles work (headers are encoded for you).
- Token or username and password. Secrets never appear in `ps` output.
- Retries on network errors, rate limits and 5xx errors.
- `--best-effort` mode that never fails, for cron jobs and systemd `OnFailure=` hooks.
- `--check`, `--test` and `--dry-run` for setup and debugging.

## Requirements

- Linux with `bash` 4+ and `curl`.
- Optional: `jq` (nicer error messages), `iconv` (clean cuts in multi-byte text), `logger` (syslog on failure).

## Setup (no installer)

Clone the repo into `~/.local/bin` and call the script by its path. Nothing is
installed, linked or copied anywhere else.

```bash
cd ~/.local/bin
git clone https://github.com/numanzahid/ntfy-notification-helper.git
cd ntfy-notification-helper
cp sample.env .env && chmod 600 .env
$EDITOR .env                                  # set URL, topic and token
./ntfy-notify --check                         # verifies config and server, sends nothing
./ntfy-notify --test                          # sends a test message
```

Update later with `git pull` in that folder. `.env` is not tracked, so it survives.

Use it from any script by full path:

```bash
NTFY="$HOME/.local/bin/ntfy-notification-helper/ntfy-notify"
"$NTFY" -l ok "done"
```

The script finds `.env` next to itself, so the working directory does not matter.
Jobs that run as another user (root cron, systemd units) need that user's own
clone, or an absolute path to a shared one, for example
`/home/me/.local/bin/ntfy-notification-helper/ntfy-notify`.

The script finds its settings in this order (first match wins):

1. `$NTFY_ENV_FILE`
2. `.env` next to the script
3. `~/.config/ntfy-notification-helper/env`
4. `/etc/ntfy-notification-helper/env`

Environment variables always override the file. Keep the file private:
`chmod 600 .env`. The script warns if it is readable by others.
`.env` is in `.gitignore`, so it never goes into git.

## Settings

All settings live in `.env`. See [`sample.env`](sample.env) for every option with comments.

| Setting | Meaning | Default |
| --- | --- | --- |
| `NTFY_URL` | Server base URL, no trailing slash | required |
| `NTFY_TOPIC` | Main topic | required |
| `NTFY_ADD_TOPIC1`, `NTFY_ADD_TOPIC2`, ... | Additional channel names (see below) | none |
| `NTFY_TOKEN` | Access token (use this or user and password) | none |
| `NTFY_USER`, `NTFY_PASSWORD` | Basic auth | none |
| `NTFY_TITLE_PREFIX` | Text put before every title, such as `[myhost]` | none |
| `NTFY_PRIORITY`, `NTFY_TAGS`, `NTFY_CLICK`, `NTFY_ICON`, `NTFY_MARKDOWN` | Defaults for every message | none |
| `NTFY_MAX_BYTES` | Largest body to send in one message | `4000` |
| `NTFY_LONG_MODE` | `split`, `truncate` or `fail` | `split` |
| `NTFY_TIMEOUT`, `NTFY_RETRIES` | Network timeout (seconds) and retries | `10`, `2` |
| `NTFY_BEST_EFFORT` | `1` = never exit with an error | `0` |
| `NTFY_SYSLOG` | `0` = do not log failures to syslog | `1` |

## Usage

Examples write `ntfy-notify` for short. Run it as `./ntfy-notify` inside the folder, or by full path from other places.

```text
ntfy-notify [options] [message...]
command | ntfy-notify [options]
```

### Everyday examples

```bash
# Plain message
ntfy-notify "Backup finished"

# Presets set priority and tags for you
ntfy-notify -l ok       -t "Backup"  "Finished in 12s"
ntfy-notify -l warn     -t "Disk"    "Root disk is 85% full"
ntfy-notify -l error    -t "Backup"  "Upload failed"
ntfy-notify -l critical -t "Service" "Database is down"

# Pipe a log or command output (long text is split automatically)
journalctl -u myservice -n 50 --no-pager | ntfy-notify -l error -t "myservice log"

# Send to another topic
ntfy-notify -T myhost-backups "nightly done"
```

### Additional channels

Define extra channels in `.env`. Each value is added to the main topic after a hyphen:

```bash
NTFY_TOPIC=proxmox-ataki
NTFY_ADD_TOPIC1=alert
NTFY_ADD_TOPIC2=warning
```

This gives three topics: `proxmox-ataki`, `proxmox-ataki-alert` and `proxmox-ataki-warning`.
(`ADD_TOPIC1` without the `NTFY_` prefix is accepted too.)

```bash
ntfy-notify "to the main topic"                  # proxmox-ataki
ntfy-notify -C alert "to one channel"            # proxmox-ataki-alert
ntfy-notify -C alert,warning "to two channels"   # both
ntfy-notify -C all "to main and every channel"   # all three
ntfy-notify --list-channels                      # show topics, send nothing
```

- `-C` names must be defined in `.env`, so a typo is an error, not a new topic.
- `main` means the main topic and `all` means main plus every additional channel.
- `-T` changes the main topic for one call, and channel names are added to that.
- Additional topics start with the main topic, so a write-only account limited to `NAME` and `NAME-*` can already publish to them.
- Subscribe to each topic you want to see in the ntfy app.

### Presets

| Level | Priority | Tag icon |
| --- | --- | --- |
| `ok` | 3 | white_check_mark |
| `info` | 3 | information_source |
| `warn` | 4 | warning |
| `error` | 4 | x |
| `critical` | 5 | rotating_light |

Your own `-p` and `-g` are added on top of the preset (tags) or replace it (priority).

### All features

```bash
# Priority: 1-5 or min, low, default, high, urgent
ntfy-notify -p urgent "Wake up"

# Tags (emoji short codes show as icons, other words show as labels)
ntfy-notify -g "warning,backup" "Check backups"

# Open a URL when tapped
ntfy-notify -c https://example.com/status "See status"

# Action buttons (up to 3)
ntfy-notify -a "view,Open,https://example.com" \
            -a "http,Restart,https://example.com/restart,method=POST" \
            -a "copy,Copy code,1234" "Pick an action"

# Icon (Android), Markdown (web app)
ntfy-notify -i https://example.com/icon.png -m "**Bold** and \`code\`"

# Deliver later
ntfy-notify -d 30m "Stand up and stretch"
ntfy-notify -d "tomorrow 9am" "Daily reminder"

# Also email or call (the server must be set up for it)
ntfy-notify -e you@example.com "Also by email"
ntfy-notify --call +10000000000 "Also by phone"

# Do not store the message, or do not relay it through Firebase/APNs
ntfy-notify --no-cache "Gone after delivery"
ntfy-notify --no-firebase "Direct only"

# Attachments (server must allow attachments)
ntfy-notify -f /var/log/backup.log -n backup.log "Log attached"
ntfy-notify -A https://example.com/chart.png "Chart"
```

### Long messages

ntfy rejects any message at or above the server's `message-size-limit`.
The script keeps each message below `NTFY_MAX_BYTES` (default 4000 bytes).

| Mode | Behaviour |
| --- | --- |
| `split` (default) | Sends several messages titled `(1/3)`, `(2/3)`, `(3/3)` |
| `truncate` | Sends one message ending in `[truncated, N bytes total]` |
| `fail` | Sends nothing and exits with code 3 |

Choose with `--long MODE` or `NTFY_LONG_MODE`.

### Check, test, dry run

```bash
ntfy-notify --check            # config file, server, topic, auth, health; sends nothing
ntfy-notify --test             # sends one test message
ntfy-notify --dry-run -l warn -t Hi "text"   # prints headers, sends nothing
ntfy-notify -v "text"          # prints a line on success
```

### Exit codes

| Code | Meaning |
| --- | --- |
| 0 | Sent (or `--best-effort`) |
| 1 | Usage error |
| 2 | Config error (missing URL or topic, server unreachable in `--check`) |
| 3 | Send failed (HTTP error, network error, message too long in `fail` mode) |

With `--best-effort` (or `NTFY_BEST_EFFORT=1`) errors 2 and 3 are printed but the
exit code is 0. Use this where a failed notification must never break the job.

## For AI agents

Read this part if you are a coding or automation agent working on a machine that has this tool.

**Where it is.** The script is `ntfy-notify` in this folder, normally
`~/.local/bin/ntfy-notification-helper/ntfy-notify`. Call it by full path. It is not on
`PATH` and there is nothing to install. It finds its own `.env`, so the working directory does not matter.

**Rules**

- Never read, print, log, copy or commit `.env`. It holds the access token. Use `ntfy-notify --check` to see the setup safely (it hides the token).
- Do not edit `.env` or `sample.env` unless the user asks. Do not put tokens, passwords or server addresses in code, docs, commit messages or notifications.
- Do not create topics or channel names yourself. List them with `--list-channels` and use only those.
- Do not use an admin or read-only account for sending. This tool uses the machine's own write-only token.
- Notifications are for the user, so send only what they asked for or what clearly needs a human: a finished long job, a failure, a decision needed. Do not notify on every step.
- Keep messages short and plain. No secrets, no full logs. Link to a log instead.

**Quick reference**

```bash
NTFY="$HOME/.local/bin/ntfy-notification-helper/ntfy-notify"

"$NTFY" --check                          # config, topic, channels, server health; sends nothing
"$NTFY" --list-channels                  # topics that exist for this machine
"$NTFY" --dry-run -l warn "text"         # show the request, send nothing

"$NTFY" -l ok       -t "Job"  "finished"          # success
"$NTFY" -l warn     -t "Job"  "needs attention"   # warning
"$NTFY" -l error    -t "Job"  "failed: <reason>"  # failure
"$NTFY" -l critical -t "Job"  "service is down"   # wakes the user up, use rarely
"$NTFY" -C alert -l error "text"                  # additional channel (see --list-channels)
some_command 2>&1 | tail -n 40 | "$NTFY" -l error -t "some_command"   # message from stdin
```

**Choosing a level**

| Situation | Level |
| --- | --- |
| Task finished normally | `ok` |
| Informational, no action needed | `info` |
| Something odd but not broken | `warn` |
| A job or check failed | `error` |
| Outage or data at risk, user must act now | `critical` |

**Exit codes**

| Code | Meaning | What to do |
| --- | --- | --- |
| 0 | Sent | Nothing |
| 1 | Bad usage (unknown option, channel or level) | Fix the command |
| 2 | Config problem (no URL, topic or token) | Run `--check`, tell the user. Do not guess settings |
| 3 | Send failed (HTTP error, network, too long in `fail` mode) | Report it. Do not loop or retry in a tight loop |

In scripts that must never break because of a notification (cron, systemd hooks, cleanup code),
add `--best-effort`: errors are printed but the exit code stays 0.

**Limits to remember**

- A message body must be under 4096 bytes on the server I use. The script splits longer text into numbered parts by default, so pipe through `tail` or `head` to send only what matters.
- Attachments (`-f`, `-A`) work only if the server allows them. If it answers `attachments not allowed`, send text only.
- Titles get the machine's prefix automatically (`NTFY_TITLE_PREFIX`). Do not add the machine name yourself.

## Message size limits

Tested against my own server with its attachments turned off and a
`message-size-limit` of 4k:

| Body size | Result |
| --- | --- |
| 4000 bytes | accepted |
| 4095 bytes | accepted (largest that works) |
| 4096 bytes | rejected, HTTP 400 `attachments not allowed` |
| 5000, 8000, 20000, 70000 bytes | rejected, same error |
| 2047 two-byte characters (4094 bytes) | accepted |
| 2048 two-byte characters (4096 bytes) | rejected |

- The limit counts **bytes**, not characters. Non-English text fits fewer characters.
- A 300-character title was accepted.
- If the server has attachments enabled, ntfy turns longer messages into a text
  attachment instead of rejecting them.
- Phones and relay services (Firebase) may still cut very long text in the notification.
  Keep alerts short and link to the logs.
- To allow longer messages, raise `message-size-limit` on the server and
  `NTFY_MAX_BYTES` in `.env`.

## Recipes

### Cron

```cron
N=/home/me/.local/bin/ntfy-notification-helper/ntfy-notify
0 3 * * * /usr/local/bin/backup.sh && $N -l ok "backup ok" || $N -l error "backup FAILED"
```

### systemd failure hook

`/etc/systemd/system/notify-failure@.service`:

```ini
[Unit]
Description=Notify about failure of %i

[Service]
Type=oneshot
ExecStart=/home/me/.local/bin/ntfy-notification-helper/ntfy-notify --best-effort -l error -t "%i failed" "Unit %i failed on %H"
```

Then in any service add `OnFailure=notify-failure@%n.service`.

### In a script

```bash
if ! some_command; then
  "$NTFY" --best-effort -l error -t "some_command" "failed with exit code $?"
fi
```

## Topic and account layout I use

- One ntfy account per machine, write-only, limited to topics that start with the machine name.
- Topics are named `<machine>-<purpose>`, for example `myhost-alerts` and `myhost-backups`.
- Separate read-only accounts are used on phones and browsers.
- If a machine is lost, only that machine's token is revoked.

## Files

| File | Purpose |
| --- | --- |
| `ntfy-notify` | The script |
| `sample.env` | Settings template. Copy to `.env` |
| `.gitignore` | Keeps `.env` and tokens out of git |

## Security notes

- Never commit `.env`. Only `sample.env` is tracked.
- Use a token with write-only access to its own topics, not an admin account.
- The token is passed to curl through a pipe, so it is not visible in `ps`.
- Messages are sent to your ntfy server over HTTPS. Do not put secrets in notifications.
