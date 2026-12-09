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
out="" body=""
while [ $# -gt 0 ]; do
  case $1 in -o) out=$2; shift 2 ;; --data-binary) body=${2#@}; shift 2 ;; -T) body=$2; shift 2 ;; -K|-m|--connect-timeout|-w|-H|-X) shift 2 ;; *) shift ;; esac
done
n=$(find "$CAP" -name 'body.*' | wc -l)
[ -n "$body" ] && cp "$body" "$CAP/body.$((n + 1))"
[ -n "$out" ] && : > "$out"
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
reset() { rm -f "$CAP"/body.*; rm -rf "$tmp/state"; }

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
FAKE_STDOUT=$tmp/events "$N" --read 2>&1 | grep -q 't1 \[Hi\] hello there'; check "--read prints one line per message" $?
FAKE_STDOUT=$tmp/events "$N" --read --json 2>&1 | grep -q '"event":"message"'; check "--read --json prints raw events" $?
FAKE_STDOUT=$tmp/events "$N" --read -C warn 2>&1 | grep -c 'open' | grep -q '^0$'; check "--read hides non-message events" $?

if command -v shellcheck >/dev/null 2>&1; then shellcheck -S warning "$N"; check "shellcheck" $?; else echo "SKIP  shellcheck not installed"; fi

echo; echo "passed $pass, failed $fail"
[ "$fail" = 0 ]
