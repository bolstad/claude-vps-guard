#!/usr/bin/env bash
# Tests that odd input is refused rather than run, and that nothing but our own
# files and processes is touched. Throwaway home and tmux sockets.
# Run: bash tests/test_security.sh
set -u
here="$(cd "$(dirname "$0")/.." && pwd)"
tmp="$(cd "$(mktemp -d)" && pwd -P)"
S="sectest$$"
trap 'tmux -L "$S" kill-server 2>/dev/null; kill $(jobs -p) 2>/dev/null; rm -rf "$tmp"' EXIT
H="$tmp/home"; fails=0
mkdir -p "$H/.local/bin" "$H/.claude-accounts/acme" "$H/.claude/projects/p" "$tmp/work"
printf '#!/bin/sh\npwd > "%s/cwd"\necho "$*" > "%s/args"\nsleep 20\n' "$tmp" "$tmp" > "$H/.local/bin/claude"
# The cap needs a user session, which 'env -i' takes away: run the command as is.
printf '#!/bin/sh\nwhile [ "${1#-}" != "$1" ]; do [ "$1" = -p ] && shift; shift; done\nexec "$@"\n' > "$H/.local/bin/systemd-run"
chmod +x "$H/.local/bin/claude" "$H/.local/bin/systemd-run"
ok()  { if eval "$2"; then echo "ok: $1"; else echo "FAIL: $1 -- ${out:-}"; fails=$((fails + 1)); fi; }
E=(env -i "HOME=$H" "PATH=$PATH" TERM=xterm "CCX_TMUX_SOCKET=$S" "CCX_LEGACY_SOCKET=${S}x" CCX_WARN=never CCX_HC_BIN=nohc)
# A hung ccx is killed after ten seconds (rc above 128) instead of hanging the test.
ccx() {
    ( cd "$tmp/work" && exec "${E[@]}" "$here/bin/ccx" "$@" ) </dev/null >"$tmp/out" 2>&1 & local p=$! i
    for i in $(seq 1 100); do kill -0 "$p" 2>/dev/null || break; sleep 0.1; done
    kill -9 "$p" 2>/dev/null; wait "$p" 2>/dev/null; rc=$?; out="$(cat "$tmp/out")"
}
sessions() { tmux -L "$S" list-sessions -F '#{session_name}' 2>/dev/null; }

for o in -a -c --from; do ccx work $o; ok "$o without a value is refused" '[ $rc = 2 ]'; done
ccx work --porxy;       ok "unknown option is refused" '[ $rc = 2 ]'
ccx up --proxy;         ok "--proxy on 'up' is refused" '[ $rc = 2 ]'
for a in .. . ../x /etc -x; do ccx work -a "$a"; ok "account '$a' is refused" '[ $rc = 2 ]'; done
ccx work -c '.*';       ok "a pattern is not a session id" '[ $rc = 2 ]'
ok "nothing was started" '[ -z "$(sessions)" ]'

evil="q'\$(touch pwn)'"
plain=("${E[@]}"); E+=("CLAUDE_CONFIG_DIR=$tmp/$evil"); ccx quoted --fresh; sleep 1; E=("${plain[@]}")
ok "a quote in the config directory is not run" '[ -z "$(find "$tmp" -name pwn)" ] && [ -n "$(sessions)" ]'
d="$tmp/work/d'#(touch x)\$(touch y)"; mkdir -p "$d"; id=11111111-1111-4111-8111-111111111111
printf '{"cwd":"%s"}\n' "$d" > "$H/.claude/projects/p/$id.jsonl"
rm -f "$tmp/cwd"; ccx odd -c "$id"; sleep 1
ok "a directory with # and quotes is used as it is" '[ "$(cat "$tmp/cwd")" = "$d" ]'

# A list from somewhere else
printf 'a\003b\t-\t/tmp\t-\t1\n--new-account\t-\t/tmp\t-\t1\nc\t../x\t/tmp\t-\t1\nd\t-\t/tmp\tx;y\t1\nÄrende å\t-\t/tmp\t-\t1\n' > "$tmp/list"
ccx up -n --from "$tmp/list"
ok "up: bad rows are skipped, good ones kept" 'case "$out" in *"1 opened, 0 already open, 4 failed"*) true ;; *) false ;; esac'
ok "state directory is private" '[ "$(ls -ld "$H/.cache/claude-vps-guard" | cut -c1-10)" = drwx------ ]'

# claude-guard
G=("${E[@]}" "$here/bin/claude-guard"); P="$H/.cache/claude-vps-guard/paused"; mkdir -p "$P"
for a in -1 0 1 ../x 12x; do out="$("${G[@]}" resume "$a" 2>&1)"; rc=$?; ok "claude-guard: pid '$a' is refused" '[ $rc = 2 ]'; done
sleep 60 & running=$!; sleep 60 & frozen=$!; kill -STOP $frozen; sleep 0.2
echo x > "$P/$running"; echo x > "$P/$frozen"; out="$("${G[@]}" kill all 2>&1)"; sleep 0.2
ok "kill all: a reused pid is left alone" 'kill -0 $running 2>/dev/null && [ ! -e "$P/$running" ]'
wait "$frozen" 2>/dev/null; rc=$?
ok "kill all: the paused one is killed" '[ $rc = 137 ]'

# Installer
I=(env -i "HOME=$tmp/h2" "PATH=$PATH" NO_SERVICE=1); mkdir -p "$tmp/h2" "$tmp/shared/bin"; touch "$tmp/shared/bin/other"
for s in install uninstall; do
    "${I[@]}" "PREFIX=$tmp/shared" bash "$here/$s.sh" >/dev/null 2>&1; rc=$?
    ok "$s: refuses a PREFIX with other programs" '[ $rc != 0 ] && [ -e "$tmp/shared/bin/other" ]'
done
"${I[@]}" "PREFIX=$tmp/h2/.local" bash "$here/install.sh" >/dev/null 2>&1; rc=$?
ok "install: refuses PREFIX/bin = BINDIR" '[ $rc != 0 ]'
"${I[@]}" "PREFIX=$tmp/own" bash "$here/install.sh" >/dev/null 2>&1 && out="$("${I[@]}" "PREFIX=$tmp/own" bash "$here/install.sh" 2>&1)"; rc=$?
ok "install: twice into its own directory" '[ $rc = 0 ] && [ -x "$tmp/own/bin/ccx" ]'
ok "install: private config" '[ "$(ls -l "$tmp/h2/.config/claude-vps-guard/guard.conf" | cut -c1-10)" = -rw------- ]'

# Mail: an unknown security mode must not fall back to plain text
out="$(env -i PATH="$PATH" CLAUDE_GUARD_MAIL_ENV=/nonexistent SMTP_HOST=127.0.0.1 SMTP_PORT=9 SMTP_USER=u SMTP_PASS=p MAIL_FROM=a@b MAIL_TO=a@b SMTP_SECURITY=tls "$here/lib/notify-mail.py" s </dev/null 2>&1)"; rc=$?
ok "mail: unknown SMTP_SECURITY is refused" '[ $rc = 3 ]'

[ "$fails" -eq 0 ] && echo "all ok" || { echo "$fails failed"; exit 1; }
