# Changelog

Version is in `ntfy-notify` (`VERSION=`). Check what a machine runs: `ntfy-notify --version`
(shows the git commit too) or `ntfy-notify --check`.

## 1.3.1

- Works with `HOME` unset (cron `env -i`, minimal systemd units): the `.env` next to the script is still found, the `~/.config` path is skipped, and `NTFY_LOG_FILE=~/...` no longer aborts.

## 1.3.0

- `--option=value` works for options that take a value (`--title=Hi`).
- `-f` / `-A` without text no longer wait for stdin. Multi-line text with `-f` is no longer cut after the first line.
- `--best-effort` now also covers usage errors (exit 1), and `NTFY_BEST_EFFORT=1` from the environment applies from the start.
- `--check` fails (exit 2) when the health URL returns an HTTP error.
- `NTFY_TIMEOUT`, `NTFY_RETRIES`, `NTFY_STDIN_TIMEOUT` and `NTFY_UPLOAD_TIMEOUT` are validated.
- New `NTFY_UPLOAD_TIMEOUT` (default 300s): file uploads no longer share the 10s request timeout.
- `--file` warns when it cuts the message to 1000 bytes.
- `--listen` resumes after the last message id and drops repeats after a reconnect.
- `--once-per`: very long keys work, concurrent runs with the same key send once, `--dry-run` says when it would skip.
- Env file: indented lines are read, lines that are not `NTFY_NAME=value` give a warning.
- Note: a retry after a timeout can deliver a message twice (a duplicate is preferred over a lost alert).

## 1.2.1

- `--read` and `--listen` print `title: text` (no extra brackets around titles that already have a prefix).

## 1.2.0

- Receiving: `--read` (recent messages), `--listen` (stream), `--since`, `--json`. Needs an account with read access.

## 1.1.1

- `NTFY_LOG_FILE` accepts `~/path`.

## 1.1.0

- Additional channels: `NTFY_ADD_TOPICn` and `-C`, `--list-channels`.
- `--once-per` and `--key` to suppress repeated alerts.
- Optional `NTFY_LOG_FILE`, default title prefix `[hostname]`, 401/403 hint.
- Split mode no longer cuts UTF-8 characters; prefers line breaks.
- Silent stdin now times out (`NTFY_STDIN_TIMEOUT`) instead of hanging.
- Dry-run shows `PUT ` correctly; `.env` warning only when others can read it.
- Optional `install.sh` (one symlink, nothing copied). Offline tests in `tests/run.sh`.
- Version shown by `--version` and `--check`.

## 1.0.0

- First release: priority, tags, click, actions, icon, Markdown, delay, email, call,
  attachments, long-message handling, retries, `--best-effort`, `--check`, `--dry-run`.
