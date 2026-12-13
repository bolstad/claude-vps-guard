#!/usr/bin/env bash
# Tests for ccx auto-resume: 'ccx <name> -a <account>' with no tmux session of
# that name resumes the conversation the name last ran.
# Uses a real tmux on throwaway sockets and a fake claude; never touches the
# user's own sessions. Run: bash tests/test_ccx_autoresume.sh
set -u
here="$(cd "$(dirname "$0")/.." && pwd)"
command -v tmux >/dev/null 2>&1 || { echo "skip: no tmux"; exit 0; }
tmp="$(mktemp -d)"
sock="ccxtest$$"; legacy="ccxtestl$$"
cleanup() { tmux -L "$sock" kill-server 2>/dev/null; tmux -L "$legacy" kill-server 2>/dev/null; [ -n "${bg:-}" ] && kill "$bg" 2>/dev/null; rm -rf "$tmp"; }
trap cleanup EXIT
fails=0
H="$tmp/home"; LOG="$tmp/claude.log"
mkdir -p "$H/.local/bin" "$H/.claude-accounts/acme" "$H/.claude-accounts/other" "$tmp/work"

# Fake claude: log its arguments and account, then stay alive like a session.
cat > "$tmp/claude" <<EOF
#!/usr/bin/env bash
echo "\$(basename "\${CLAUDE_CONFIG_DIR:--}") \$PWD \$*" >> "$LOG"
[ -z "\${X_PROXY:-}" ] || echo "\$X_PROXY" > "$tmp/proxy"
sleep 30
EOF
# tmux wrapper (ccx puts ~/.local/bin first): everything goes to the real tmux
# except 'attach', which would need a terminal.
real_tmux="$(command -v tmux)"
cat > "$H/.local/bin/tmux" <<EOF
#!/usr/bin/env bash
for a in "\$@"; do [ "\$a" = attach ] && { echo "ATTACH \$*" >> "$LOG"; exit 0; }; done
exec "$real_tmux" "\$@"
EOF
chmod +x "$tmp/claude" "$H/.local/bin/tmux"

ccx() {
    ( cd "$tmp/work" && env -u TMUX -u HC_TERMINAL_ID -u CLAUDE_CONFIG_DIR -u CLAUDE_ACCOUNT HOME="$H" \
        CLAUDE_GUARD_CONFIG=/nonexistent CLAUDE_BIN="$tmp/claude" CCX_NO_WARN=1 \
        CCX_TMUX_SOCKET="$sock" CCX_LEGACY_SOCKET="$legacy" CLAUDE_ACCOUNTS_DIR="$H/.claude-accounts" \
        bash "$here/bin/ccx" "$@" 2>>"$tmp/stderr" )
}
last_run() { for _ in 1 2 3 4 5 6 7 8 9 10; do [ -s "$LOG" ] && grep -q -v '^ATTACH' "$LOG" && break; sleep 0.2; done; grep -v '^ATTACH' "$LOG" | tail -1; }
reset() { tmux -L "$sock" kill-server 2>/dev/null; : > "$LOG"; sleep 0.2; }
check() { # name, output, must-contain, must-not-contain
    case "$2" in *"$3"*) ;; *) echo "FAIL $1: missing '$3' in '$2'"; fails=$((fails+1)); return;; esac
    if [ -n "$4" ]; then case "$2" in *"$4"*) echo "FAIL $1: contains '$4' in '$2'"; fails=$((fails+1)); return;; esac; fi
    echo "ok   $1"
}
conv() { # account, id, cwd: a conversation file Claude Code would have written
    mkdir -p "$H/.claude-accounts/$1/projects/p"
    printf '{"type":"user","cwd":"%s","sessionId":"%s"}\n' "$3" "$2" > "$H/.claude-accounts/$1/projects/p/$2.jsonl"
}

# 1. A brand-new name starts a blank conversation with an id ccx chose.
reset; ccx proj -a acme
out="$(last_run)"
check "new name: blank conversation with --session-id" "$out" "acme $tmp/work --session-id " "--resume"
id="$(sed -n 's/.*--session-id \([0-9a-f-]*\).*/\1/p' <<<"$out")"
check "new name: recorded in the registry" "$(cat "$H/.cache/claude-vps-guard/ccx-names.tsv")" "proj	acme	$tmp/work	$id" ""

# 2. Session gone, conversation on disk: the same command resumes it.
conv acme "$id" "$tmp/work"
reset; ccx proj -a acme
check "same name again: resumes that conversation" "$(last_run)" "acme $tmp/work --resume $id" "--session-id"

# 3. Another account does not pick up acme's conversation.
reset; ccx proj -a other
check "other account: blank conversation" "$(last_run)" "other $tmp/work --session-id " "$id"

# 4. --fresh skips it.
reset; ccx proj -a acme --fresh
check "--fresh: blank conversation" "$(last_run)" "--session-id " "--resume"

# 5. Conversation file gone: blank, no error.
reset; ccx gone -a acme
gid="$(sed -n 's/.*--session-id \([0-9a-f-]*\).*/\1/p' <<<"$(last_run)")"
reset; ccx gone -a acme
check "no conversation file: blank conversation" "$(last_run)" "--session-id " "$gid"

# 6. A conversation switched inside a running session (/resume, /clear) is
#    learnt from Claude Code's lock file by any later ccx call.
sleep 60 & bg=$!
mkdir -p "$H/.claude-accounts/acme/sessions"
conv acme 11111111-2222-3333-4444-555555555555 "$tmp/work"
printf '{"pid":%s,"sessionId":"11111111-2222-3333-4444-555555555555","cwd":"%s","tmux":"proj2:@1.%%1","status":"idle"}\n' "$bg" "$tmp/work" > "$H/.claude-accounts/acme/sessions/$bg.json"
reset; ccx unrelated -a acme
kill "$bg" 2>/dev/null; bg=""
reset; ccx proj2 -a acme
check "lock file learnt: resumes the switched conversation" "$(last_run)" "--resume 11111111-2222-3333-4444-555555555555" ""

# 7. A running tmux session is still just reattached.
reset; ccx proj -a acme; : > "$LOG"; ccx proj -a acme
check "running session: plain attach" "$(cat "$LOG")" "ATTACH" "--resume"

# 8. A blank session that never got a message does not hide the conversation
#    before it (steps 4 and 7 left acme ids without a conversation file).
reset; ccx proj -a acme
check "unused blank id skipped: older conversation resumed" "$(last_run)" "acme $tmp/work --resume $id" ""

# 9. Without -a the remembered account is used.
reset; ccx proj
check "no -a: remembered account" "$(last_run)" "acme $tmp/work --resume $id" ""

# 10. --proxy: CCX_PROXY_ENV reaches Claude Code in tmux, quoted.
reset; CCX_PROXY_ENV="X_PROXY=http://h:1/\$HOME'\"" ccx prox -a acme --proxy; last_run >/dev/null
check "--proxy: variable handed over as it is" "$(cat "$tmp/proxy" 2>/dev/null)" "http://h:1/\$HOME'\"" ""
rm -f "$tmp/proxy"; reset; CCX_PROXY_ENV="X_PROXY=1" ccx noprox -a acme; last_run >/dev/null
check "no --proxy: not handed over" "$(cat "$tmp/proxy" 2>/dev/null)" "" "1"

[ "$fails" -eq 0 ] && echo "all ok" || { echo "$fails failed"; sed 's/^/stderr: /' "$tmp/stderr"; exit 1; }
