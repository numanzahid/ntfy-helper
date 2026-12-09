# Changelog

Version is in `ntfy-notify` (`VERSION=`). Check what a machine runs: `ntfy-notify --version`
(shows the git commit too) or `ntfy-notify --check`.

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
