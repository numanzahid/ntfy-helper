#!/usr/bin/env bash
# Offline tests for ntfy-notify. Uses a fake curl, sends nothing. Run: tests/run.sh
set -u
here=$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)
N=$here/ntfy-notify
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
pass=0 fail=0

# fake curl: copies the request body to $CAP/body.N and answers HTTP 200
mkdir -p "$tmp/bin" "$tmp/cap"
cat > "$tmp/bin/curl" <<'FAKE'
#!/usr/bin/env bash
out="" body="" ff=""
for last; do :; done; echo "$last" >> "$CAP/urls"
while [ $# -gt 0 ]; do
  case $1 in -o) out=$2; shift 2 ;; --data-binary) body=${2#@}; shift 2 ;; -T) body=$2; shift 2 ;;
    -H) echo "$2" >> "$CAP/hdrs"; shift 2 ;; -m) echo "$2" >> "$CAP/mvals"; shift 2 ;;
    -K|--connect-timeout|-w|-X) shift 2 ;; -f) ff=1; shift ;; *) shift ;; esac
done
n=$(find "$CAP" -name 'body.*' | wc -l)
[ -n "$body" ] && cp "$body" "$CAP/body.$((n + 1))"
[ -n "$out" ] && : > "$out"
if [ -z "$out" ] && [ -n "${FAKE_FAIL:-}" ] && [ -n "$ff" ]; then echo "curl: (22) HTTP 502" >&2; exit 22; fi
if [ -z "$out" ] && [ -n "${FAKE_STDOUT:-}" ]; then cat "$FAKE_STDOUT"; exit 0; fi
printf 200
FAKE
chmod +x "$tmp/bin/curl"
export CAP=$tmp/cap PATH=$tmp/bin:$PATH
export NTFY_ENV_FILE=$tmp/env NTFY_STATE_DIR=$tmp/state
printf 'NTFY_URL=https://ntfy.invalid\nNTFY_TOPIC=t1\nNTFY_TOKEN=secret\nNTFY_ADD_TOPIC1=warn\nNTFY_TITLE_PREFIX=[test]\n' > "$tmp/env"
chmod 600 "$tmp/env"

check() { # check NAME CONDITION-EXIT-CODE
  if [ "$2" = 0 ]; then pass=$((pass + 1)); echo "PASS  $1"; else fail=$((fail + 1)); echo "FAIL  $1"; fi
}
sent() { find "$CAP" -name 'body.*' | wc -l; }
reset() { rm -f "$CAP"/body.* "$CAP"/hdrs "$CAP"/urls "$CAP"/mvals; rm -rf "$tmp/state"; }

out=$("$N" --dry-run -l warn -t Hi "text" 2>&1)
echo "$out" | grep -q 'POST https://ntfy.invalid/t1' && echo "$out" | grep -q 'Title: \[test\] Hi' && echo "$out" | grep -q 'Priority: 4'; check "dry run shows topic, prefix, level" $?
echo "$out" | grep -q secret; [ $? -ne 0 ]; check "token never printed" $?

echo data > "$tmp/f.txt"
"$N" --dry-run -f "$tmp/f.txt" x 2>&1 | grep -q 'dry run: PUT https://'; check "dry run with file says PUT with a space" $?

"$N" --list-channels -C warn | grep -q 'would go to: t1-warn'; check "channel maps to main-suffix" $?
"$N" -C nope --list-channels >/dev/null 2>&1; [ $? -eq 1 ]; check "unknown channel is exit 1" $?
"$N" -p 9 x >/dev/null 2>&1; [ $? -eq 1 ]; check "bad priority is exit 1" $?
"$N" -T 'bad topic' x >/dev/null 2>&1; [ $? -eq 1 ]; check "bad topic is exit 1" $?
head -c 6000 /dev/zero | tr '\0' a | "$N" --long fail >/dev/null 2>&1; [ $? -eq 3 ]; check "too long with --long fail is exit 3" $?
head -c 6000 /dev/zero | tr '\0' a | "$N" --long fail --best-effort >/dev/null 2>&1; [ $? -eq 0 ]; check "--best-effort turns exit 3 into 0" $?

reset
python3 -c "print('é' * 4001 + '\n' + '€' * 3000, end='')" > "$tmp/long.txt"
"$N" < "$tmp/long.txt"; rc=$?
n=$(sent); [ "$rc" = 0 ] && [ "$n" -ge 4 ]; check "long text split into $n parts" $?
bad=0; for f in "$CAP"/body.*; do iconv -f UTF-8 -t UTF-8 "$f" >/dev/null 2>&1 || bad=1; [ "$(wc -c < "$f")" -le 4000 ] || bad=1; done
[ "$bad" = 0 ]; check "every part is valid UTF-8 and at most 4000 bytes" $?
cat $(ls "$CAP"/body.* | sort -V) | cmp -s - "$tmp/long.txt"; check "parts joined equal the original text" $?

reset
"$N" --once-per 1h --key job1 "a"; "$N" --once-per 1h --key job1 "a"; [ "$(sent)" = 1 ]; check "--once-per suppresses a repeat" $?
"$N" --once-per 1h --key job2 "a"; [ "$(sent)" = 2 ]; check "--once-per keys are independent" $?
"$N" --once-per 5x "a" >/dev/null 2>&1; [ $? -eq 1 ]; check "bad --once-per value is exit 1" $?

( sleep 3 ) | NTFY_STDIN_TIMEOUT=1 "$N" >/dev/null 2>&1; [ $? -eq 1 ]; check "silent open stdin times out" $?

cp "$tmp/env" "$tmp/env640"; chmod 640 "$tmp/env640"
NTFY_ENV_FILE=$tmp/env640 "$N" --dry-run x 2>&1 | grep -q warning; [ $? -ne 0 ]; check "mode 640 (group read) gives no warning" $?
chmod 644 "$tmp/env640"
NTFY_ENV_FILE=$tmp/env640 "$N" --dry-run x 2>&1 | grep -q warning; check "mode 644 gives a warning" $?

reset; NTFY_LOG_FILE=$tmp/log/ntfy.log "$N" -t T "body text"; grep -q ' OK t1 ' "$tmp/log/ntfy.log" && ! grep -q 'body text' "$tmp/log/ntfy.log"; check "log file records sends, not message text" $?

reset; HOME=$tmp/home NTFY_LOG_FILE="~/x/ntfy.log" "$N" -t T body; [ -f "$tmp/home/x/ntfy.log" ]; check "NTFY_LOG_FILE accepts ~/path" $?

NTFY_TITLE_PREFIX= "$N" --dry-run -t Hi x 2>&1 | grep -q 'Title: Hi$'; check "empty NTFY_TITLE_PREFIX disables the prefix" $?
sed -i '/NTFY_TITLE_PREFIX/d' "$tmp/env"
"$N" --dry-run -t Hi x 2>&1 | grep -q "Title: \[$(hostname -s)\] Hi"; check "default prefix is the short hostname" $?

"$N" --version | grep -Eq "^ntfy-notify [0-9]+\.[0-9]+\.[0-9]+"; check "--version prints a version number" $?
"$N" --check 2>&1 | grep -q "^version"; check "--check shows the version" $?

printf '%s\n' '{"id":"a","time":1765000000,"event":"open","topic":"t1"}' '{"id":"b","time":1765000000,"event":"message","topic":"t1","title":"Hi","message":"hello there"}' > "$tmp/events"
FAKE_STDOUT=$tmp/events "$N" --read 2>&1 | grep -q 't1 Hi: hello there'; check "--read prints one line per message" $?
FAKE_STDOUT=$tmp/events "$N" --read --json 2>&1 | grep -q '"event":"message"'; check "--read --json prints raw events" $?
FAKE_STDOUT=$tmp/events "$N" --read -C warn 2>&1 | grep -c 'open' | grep -q '^0$'; check "--read hides non-message events" $?

# --- stage 1: input handling ---
reset
( sleep 3 ) | NTFY_STDIN_TIMEOUT=1 "$N" -f "$tmp/f.txt" >/dev/null 2>&1; rc=$?
[ "$rc" = 0 ] && [ "$(sent)" = 1 ]; check "-f without a message does not wait for stdin" $?
reset
( sleep 3 ) | NTFY_STDIN_TIMEOUT=1 "$N" -A https://example.com/a.png >/dev/null 2>&1; [ $? = 0 ]; check "-A without a message does not wait for stdin" $?
reset
"$N" -f "$tmp/f.txt" $'line1\nline2' >/dev/null 2>&1
m=$(grep '^Message: ' "$CAP/hdrs" | head -1); m=${m#Message: =?UTF-8?B?}; m=${m%?=}
[ "$(printf '%s' "$m" | base64 -d)" = $'line1\nline2' ]; check "multi-line --file message is encoded in the header" $?
[ "$(wc -l < "$CAP/hdrs")" = "$(grep -c . "$CAP/hdrs")" ]; check "no header contains a raw line break" $?
"$N" --dry-run --title=Hi --priority=high x 2>&1 | grep -q 'Title: .*Hi$'; check "--title=value works" $?
"$N" --dry-run --priority=high x 2>&1 | grep -q 'Priority: 4'; check "--priority=value works" $?
"$N" --dry-run -- --title=x 2>&1 | grep -q 'body: 9 bytes'; check "-- keeps --title=x as message text" $?
printf '  NTFY_URL=https://ntfy.invalid\n\tNTFY_TOPIC=indent\n' > "$tmp/env_ws"; chmod 600 "$tmp/env_ws"
NTFY_ENV_FILE=$tmp/env_ws "$N" --dry-run x 2>&1 | grep -q 'POST https://ntfy.invalid/indent'; check "indented env lines are read" $?
printf 'NTFY_URL=https://ntfy.invalid\nNTFY_TOPIC=t\nJUNK\nFOO=bar\n' > "$tmp/env_bad"; chmod 600 "$tmp/env_bad"
w=$(NTFY_ENV_FILE=$tmp/env_bad "$N" --dry-run x 2>&1 >/dev/null)
echo "$w" | grep -q 'line 3 ignored' && echo "$w" | grep -q 'line 4 ignored'; check "env file lines that are not NTFY_ settings give a warning" $?

# --- stage 2: best-effort, check, validation ---
"$N" --best-effort -T 'bad topic' x >/dev/null 2>&1; [ $? -eq 0 ]; check "--best-effort also covers usage errors (bad topic)" $?
echo | "$N" --best-effort >/dev/null 2>&1; [ $? -eq 0 ]; check "--best-effort with an empty message exits 0" $?
NTFY_BEST_EFFORT=1 "$N" -p 9 x >/dev/null 2>&1; [ $? -eq 0 ]; check "NTFY_BEST_EFFORT=1 from the environment covers usage errors" $?
NTFY_BEST_EFFORT=1 NTFY_ENV_FILE=$tmp/missing "$N" x >/dev/null 2>&1; [ $? -eq 0 ]; check "NTFY_BEST_EFFORT=1 covers an unreadable env file" $?
NTFY_ENV_FILE=$tmp/missing "$N" x >/dev/null 2>&1; [ $? -eq 2 ]; check "unreadable env file is exit 2 without best-effort" $?
echo '{"healthy":true}' > "$tmp/health"
FAKE_STDOUT=$tmp/health "$N" --check 2>&1 | grep -q 'health      : {"healthy":true}'; check "--check shows the health reply" $?
FAKE_FAIL=1 FAKE_STDOUT=$tmp/health "$N" --check >/dev/null 2>&1; [ $? -eq 2 ]; check "--check on an HTTP error is exit 2" $?
NTFY_TIMEOUT=abc "$N" --dry-run x >/dev/null 2>&1; [ $? -eq 2 ]; check "non-numeric NTFY_TIMEOUT is exit 2" $?
NTFY_RETRIES=-1 "$N" --dry-run x >/dev/null 2>&1; [ $? -eq 2 ]; check "negative NTFY_RETRIES is exit 2" $?
NTFY_STDIN_TIMEOUT=x "$N" --dry-run x >/dev/null 2>&1; [ $? -eq 2 ]; check "non-numeric NTFY_STDIN_TIMEOUT is exit 2" $?

# --- stage 3: upload timeout, --file limit, listen, once-per ---
reset
"$N" -f "$tmp/f.txt" x >/dev/null 2>&1; [ "$(cat "$CAP/mvals")" = 300 ]; check "file upload uses the upload timeout (300)" $?
reset
NTFY_UPLOAD_TIMEOUT=900 "$N" -f "$tmp/f.txt" x >/dev/null 2>&1; [ "$(cat "$CAP/mvals")" = 900 ]; check "NTFY_UPLOAD_TIMEOUT is honored" $?
reset
"$N" x >/dev/null 2>&1; [ "$(cat "$CAP/mvals")" = 10 ]; check "plain message uses NTFY_TIMEOUT (10)" $?
NTFY_UPLOAD_TIMEOUT=abc "$N" --dry-run x >/dev/null 2>&1; [ $? -eq 2 ]; check "non-numeric NTFY_UPLOAD_TIMEOUT is exit 2" $?
reset
w=$("$N" -f "$tmp/f.txt" "$(head -c 1500 /dev/zero | tr '\0' a)" 2>&1 >/dev/null)
echo "$w" | grep -q 'limited to 1000 bytes'; check "--file warns when it cuts the message" $?

reset
printf '%s\n' '{"id":"o1","time":1765000000,"event":"open","topic":"t1"}' \
  '{"id":"a","time":1765000000,"event":"message","topic":"t1","message":"first"}' \
  '{"id":"b","time":1765000001,"event":"message","topic":"t1","message":"second"}' \
  '{"id":"b","time":1765000001,"event":"message","topic":"t1","message":"second"}' > "$tmp/ev2"
out=$(FAKE_STDOUT=$tmp/ev2 timeout 8 "$N" --listen 2>/dev/null)
[ "$(echo "$out" | grep -c second)" = 1 ] && [ "$(echo "$out" | grep -c first)" = 1 ]; check "--listen prints a repeated message once, across reconnects" $?
sed -n 2p "$CAP/urls" | grep -q 'since=b$'; check "--listen resumes after the last message id" $?

reset
k=$(head -c 300 /dev/zero | tr '\0' k)
"$N" --once-per 1h --key "$k" a; "$N" --once-per 1h --key "$k" a; [ "$(wc -l < "$CAP/urls")" = 1 ]; check "--once-per works with a very long --key" $?
reset
for i in 1 2 3 4 5; do "$N" --once-per 1h --key race x & done; wait
[ "$(wc -l < "$CAP/urls")" = 1 ]; check "--once-per: concurrent runs send once" $?
"$N" --dry-run --once-per 1h --key race x 2>&1 | grep -q 'would be skipped'; check "--dry-run says when --once-per would skip" $?

# --- HOME unset ---
mkdir -p "$tmp/nohome"; cp "$N" "$tmp/nohome/ntfy-notify"; cp "$tmp/env" "$tmp/nohome/.env"
env -u HOME -u NTFY_ENV_FILE -u XDG_CONFIG_HOME "$tmp/nohome/ntfy-notify" --dry-run x 2>&1 | grep -q 'POST https://ntfy.invalid/t1'; check "HOME unset: .env next to the script is still found" $?
env -u HOME -u NTFY_ENV_FILE -u XDG_CONFIG_HOME "$tmp/nohome/ntfy-notify" --dry-run x 2>&1 | grep -q 'unbound'; [ $? -ne 0 ]; check "HOME unset: no unbound variable error" $?
env -u HOME NTFY_LOG_FILE='~/x/ntfy.log' "$N" --dry-run x 2>&1 | grep -q 'unbound'; [ $? -ne 0 ]; check "HOME unset: NTFY_LOG_FILE with ~/ does not abort" $?
env -u HOME NTFY_LOG_FILE='~/x/ntfy.log' "$N" --dry-run x >/dev/null 2>&1; [ $? -eq 0 ]; check "HOME unset: dry run still succeeds" $?
env -u HOME -u NTFY_ENV_FILE -u XDG_CONFIG_HOME NTFY_URL=https://ntfy.invalid NTFY_TOPIC=t9 "$tmp/nohome/ntfy-notify" --list-channels 2>&1 | grep -q 'main -> t9'; check "HOME unset: environment-only config works" $?

if command -v shellcheck >/dev/null 2>&1; then shellcheck -S warning "$N"; check "shellcheck" $?; else echo "SKIP  shellcheck not installed"; fi

echo; echo "passed $pass, failed $fail"
[ "$fail" = 0 ]
