#!/usr/bin/env bash
# Tests for 'ccx --hc': sessions in Herdr Core instead of tmux.
# Uses a fake 'hc' that logs its calls and keeps live terminals as files;
# never touches a real Herdr Core or the user's sessions.
# Run: bash tests/test_ccx_hc.sh
set -u
here="$(cd "$(dirname "$0")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
fails=0
H="$tmp/home"; LOG="$tmp/hc.log"; LIVE="$tmp/live"
mkdir -p "$H/.local/bin" "$H/.claude-accounts/acme" "$tmp/work" "$LIVE"

# Fake hc: 'get' answers live for names in $LIVE, 'run' logs its argv and
# marks the name live, 'attach' logs.
cat > "$H/.local/bin/hc" <<EOF
#!/usr/bin/env bash
case "\$1" in
    get) [ -e "$LIVE/\$2" ] && { echo '{"name":"'"\$2"'","state":"live"}'; exit 0; }
         echo '{"error":{"kind":"not_found"}}'; exit 3 ;;
    run) echo "RUN \$*" >> "$LOG"
         while [ \$# -gt 0 ]; do [ "\$1" = --name ] && touch "$LIVE/\$2"; shift; done ;;
    attach) echo "ATTACH \$2" >> "$LOG" ;;
esac
EOF
chmod +x "$H/.local/bin/hc"

ccx() {
    ( cd "$tmp/work" && env -u TMUX -u CLAUDE_CONFIG_DIR -u CLAUDE_ACCOUNT -u CCX_BACKEND HOME="$H" \
        CLAUDE_GUARD_CONFIG=/nonexistent CCX_NO_WARN=1 CLAUDE_ACCOUNTS_DIR="$H/.claude-accounts" \
        CCX_TMUX_SOCKET="ccxhctest$$" CCX_LEGACY_SOCKET="ccxhctestl$$" \
        "$@" bash "$here/bin/ccx" "${ARGS[@]}" 2>>"$tmp/stderr" )
}
run() { ARGS=("$@"); ccx; }
reset() { rm -f "$LIVE"/* "$LOG"; : > "$tmp/stderr"; }
check() { # name, output, must-contain, must-not-contain
    case "$2" in *"$3"*) ;; *) echo "FAIL $1: missing '$3' in '$2'"; fails=$((fails+1)); return;; esac
    if [ -n "$4" ]; then case "$2" in *"$4"*) echo "FAIL $1: contains '$4' in '$2'"; fails=$((fails+1)); return;; esac; fi
    echo "ok   $1"
}

# 1. New name: started in hc with the account, a --session-id, and recorded.
reset; run proj -a acme --hc
out="$(cat "$LOG")"
check "new: hc run with name and cwd" "$out" "RUN run --bg --name proj --cwd $tmp/work -- env PATH=" ""
check "new: account handed over" "$out" "CLAUDE_CONFIG_DIR=$H/.claude-accounts/acme $here/bin/claude-guarded --session-id " "--resume"
id="$(sed -n 's/.*--session-id \([0-9a-f-]*\).*/\1/p' <<<"$out")"
check "new: recorded in the registry" "$(cat "$H/.cache/claude-vps-guard/ccx-names.tsv")" "proj	acme	$tmp/work	$id" ""
check "new: not a terminal, so no attach but a hint" "$(cat "$tmp/stderr")" "hc attach proj" ""

# 2. Live terminal of that name: no second one.
: > "$LOG"; run proj -a acme --hc
check "live: nothing started" "$(cat "$LOG")" "" "RUN"

# 3. Terminal gone, conversation on disk: resumed.
reset
mkdir -p "$H/.claude-accounts/acme/projects/p"
printf '{"type":"user","cwd":"%s","sessionId":"%s"}\n' "$tmp/work" "$id" > "$H/.claude-accounts/acme/projects/p/$id.jsonl"
run proj -a acme --hc
check "auto-resume: --resume that id" "$(cat "$LOG")" "claude-guarded --resume $id" "--session-id"

# 4. --fresh: blank again.
reset; run proj -a acme --hc --fresh
check "--fresh: blank conversation" "$(cat "$LOG")" "--session-id " "--resume"

# 5. Names hc does not allow are rewritten.
reset; run Mitt.Projekt --hc --fresh
check "name: rewritten for hc" "$(cat "$LOG")" "--name mitt-projekt " ""
check "name: says so" "$(cat "$tmp/stderr")" "using 'mitt-projekt'" ""

# 6. No account: CLAUDE_CONFIG_DIR is removed, not inherited from the core.
reset; run solo --hc --fresh
check "no account: env -u CLAUDE_CONFIG_DIR" "$(cat "$LOG")" "-- env -u CLAUDE_CONFIG_DIR PATH=" "CLAUDE_CONFIG_DIR=/"

# 7. CCX_BACKEND=hc does the same as --hc.
reset; ARGS=(viaenv --fresh); ccx CCX_BACKEND=hc
check "CCX_BACKEND=hc" "$(cat "$LOG")" "--name viaenv " ""

# 8. Without hc installed: a clear error, nothing started.
reset; ARGS=(nohc --hc); ccx CCX_HC_BIN=/nonexistent/hc
check "no hc: error" "$(cat "$tmp/stderr")" "needs Herdr Core" ""

# 9. tmux-only commands refuse --hc.
reset; run up --hc
check "up --hc: refused" "$(cat "$tmp/stderr")" "works on tmux sessions only" ""

# 10. In a terminal: says it is Herdr Core and names the detach key from hc's
#     config, attaches, and after a detach says the session still runs.
reset
mkdir -p "$H/.config/herdr-core"
printf 'detach_key = "ctrl+q"\n' > "$H/.config/herdr-core/config.toml"
line="cd $(printf %q "$tmp/work") && env -u TMUX -u CLAUDE_CONFIG_DIR -u CLAUDE_ACCOUNT -u CCX_BACKEND -u XDG_CONFIG_HOME HOME=$(printf %q "$H") CLAUDE_GUARD_CONFIG=/nonexistent CCX_NO_WARN=1 CCX_HC_PAUSE=0 CLAUDE_ACCOUNTS_DIR=$(printf %q "$H/.claude-accounts") bash $(printf %q "$here/bin/ccx") tty --hc --fresh"
if script -q /dev/null true </dev/null >/dev/null 2>&1; then
    out="$(script -q /dev/null bash -c "$line" </dev/null 2>&1)"          # BSD/macOS
else
    out="$(script -qec "bash -c $(printf %q "$line")" /dev/null </dev/null 2>&1)"   # util-linux
fi
check "tty: names Herdr Core and the detach key" "$out" "runs in Herdr Core, not tmux. Detach (Claude keeps running): ctrl+q" ""
check "tty: attached" "$(cat "$LOG")" "ATTACH tty" ""
check "tty: after detach, says it still runs" "$out" "detached from 'tty', still running" ""

echo
[ "$fails" -eq 0 ] && echo "all ok" || echo "$fails failed"
exit "$fails"
