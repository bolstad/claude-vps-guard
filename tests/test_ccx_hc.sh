#!/usr/bin/env bash
# Tests for 'ccx --hc': sessions in Herdr Core instead of tmux.
# Uses a fake 'hc' that logs its calls and keeps live terminals as files;
# never touches a real Herdr Core or the user's sessions.
# Run: bash tests/test_ccx_hc.sh
set -u
here="$(cd "$(dirname "$0")/.." && pwd)"
tmp="$(mktemp -d)"
trap '[ -n "${bg:-}" ] && { kill "$bg"; wait "$bg"; } 2>/dev/null; rm -rf "$tmp"' EXIT
fails=0
H="$tmp/home"; LOG="$tmp/hc.log"; LIVE="$tmp/live"; SPACES="$tmp/spaces"
mkdir -p "$H/.local/bin" "$H/.claude-accounts/acme" "$tmp/work" "$LIVE"

# Fake hc: a live terminal is a file $LIVE/<name> holding '<address> <pid>'.
# 'get' answers by name or address, 'ls' lists them, 'run' logs its argv and
# makes the name live, 'attach' logs.
cat > "$H/.local/bin/hc" <<EOF
#!/usr/bin/env bash
find_t() { for f in "$LIVE"/*; do [ -e "\$f" ] || continue; read -r a p < "\$f"
    if [ "\$(basename "\$f")" = "\$1" ] || [ "\$a" = "\$1" ]; then echo "\$(basename "\$f") \$a \$p"; return 0; fi; done; return 1; }
case "\$1" in
    get) # The caller's terminal t1 carries the space in \$tmp/herelabel, when that exists.
         if [ "\$2" = t1 ] && [ -e "$tmp/herelabel" ]; then
             echo '{"address":"t1","name":"shell","state":"live","pid":'"\$(cut -d' ' -f2 "$LIVE/shell1" 2>/dev/null || echo 0)"',"labels":{"herdr.space":"'"\$(cat "$tmp/herelabel")"'"}}'; exit 0; fi
         if t="\$(find_t "\$2")"; then set -- \$t
             echo '{"address":"'"\$2"'","name":"'"\$1"'",'"\$(cat "$tmp/records" 2>/dev/null)"'"state":"live","pid":'"\${3:-0}"',"labels":{'"\$(grep -q -- "--name \$1 .*--label herdr.space=" "$LOG" 2>/dev/null && echo '"herdr.space":"sp11aa"')"'}}'; exit 0; fi
         echo '{"error":{"kind":"not_found"}}'; exit 3 ;;
    ls)  out=""; for f in "$LIVE"/*; do [ -e "\$f" ] || continue; read -r a p < "\$f"
             out="\$out\${out:+,}{\"address\":\"\$a\",\"agent\":\"claude-code\",\"name\":\"\$(basename "\$f")\",\"state\":\"live\",\"status\":{\"app\":\"claude-code\"}}"; done
         echo "{\"machines\":[{\"name\":\"other\",\"state\":\"connected\"}],\"terminals\":[\$out]}" ;;
    run) echo "RUN \$*" >> "$LOG"
         while [ \$# -gt 0 ]; do [ "\$1" = --name ] && echo "t9 0" > "$LIVE/\$2"; shift; done ;;
    attach) echo "ATTACH \$2" >> "$LOG" ;;
    connect) cat >/dev/null; [ -e "$SPACES" ] && cat "$SPACES" ;;
esac
EOF
# Fake Herdr app command line: logs what it is asked to do.
cat > "$H/.local/bin/herdr-app" <<EOF
#!/usr/bin/env bash
# 'ls' answers like the app: tab tbNEW of space sp22bb holds terminal t1, and
# a started session (t9) shows up in the tab its label names, else in adopt:tb:t9.
if [ "\$1" = ls ]; then
    cat <<X
{
  "spaces": [
    { 
      "id": "sp11aa",
      "name": "main",
      "folder": "/h",
      "tabs": [
        {
          "id": "tb99",
          "name": "1",
          "terminals": [
            {
              "terminal": "t12",
              "pane": "pOTHER",
              "name": "other"
            }
          ]
        }
      ]
    },
    {
      "id": "sp22bb",
      "name": "Other work",
      "folder": "/h",
      "tabs": [
        {
          "id": "tbNEW",
          "name": "\$(cat "$tmp/tabname" 2>/dev/null || echo 2)",
          "terminals": [
            {
              "terminal": "t1",
              "pane": "pSHELL",
              "name": null
            }
X
    grep -q 'herdr.tab=tbNEW' "$LOG" && [ ! -e "$tmp/never" ] && printf ',{\n"terminal": "t9",\n"pane": "pNEW"\n}\n'
    echo ']}'
    grep -q 'herdr.space=' "$LOG" && ! grep -q 'herdr.tab=' "$LOG" && cat <<X
        ,{
          "id": "adopt:tb:t9",
          "name": "\$(cat "$tmp/tabname" 2>/dev/null || echo 3)",
          "terminals": [
            {
              "terminal": "t9",
              "pane": "pOWN",
              "name": "x"
            }
          ]
        }
X
    echo ']}]}'
    exit 0
fi
echo "APP \$*" >> "$LOG"
EOF
chmod +x "$H/.local/bin/hc" "$H/.local/bin/herdr-app"

ccx() {
    ( cd "$tmp/work" && env -u TMUX -u HC_TERMINAL_ID -u CLAUDE_CONFIG_DIR -u CLAUDE_ACCOUNT -u CCX_BACKEND HOME="$H" \
        CLAUDE_GUARD_CONFIG=/nonexistent CCX_NO_WARN=1 CLAUDE_ACCOUNTS_DIR="$H/.claude-accounts" CCX_HC_CORE_CHECK=0 \
        CCX_TMUX_SOCKET="ccxhctest$$" CCX_LEGACY_SOCKET="ccxhctestl$$" \
        "$@" bash "$here/bin/ccx" "${ARGS[@]}" 2>>"$tmp/stderr" )
}
run() { ARGS=("$@"); ccx; }
# ccx names the tab in the background: let that finish before the next case.
settle() { while pgrep -f "$here/bin/ccx" >/dev/null; do sleep 0.1; done; }
reset() { settle; rm -f "$LIVE"/* "$LOG"; : > "$tmp/stderr"; }
check() { # name, output, must-contain, must-not-contain
    case "$2" in *"$3"*) ;; *) echo "FAIL $1: missing '$3' in '$2'"; fails=$((fails+1)); return;; esac
    if [ -n "$4" ]; then case "$2" in *"$4"*) echo "FAIL $1: contains '$4' in '$2'"; fails=$((fails+1)); return;; esac; fi
    echo "ok   $1"
}

# 1. New name: started in hc with the account, a --session-id, and recorded.
reset; run proj -a acme --hc
out="$(cat "$LOG")"
check "new: hc run with name and cwd" "$out" "RUN run --bg --no-parent --name proj --cwd $tmp/work -- env -u TMUX " ""
check "new: not a child of the terminal ccx runs in" "${out%% -- *} " " --no-parent " ""
check "new: account handed over" "$out" "CLAUDE_CONFIG_DIR=$H/.claude-accounts/acme $here/bin/claude-guarded --session-id " "--resume"
id="$(sed -n 's/.*--session-id \([0-9a-f-]*\).*/\1/p' <<<"$out")"
check "new: recorded in the registry" "$(cat "$H/.cache/claude-vps-guard/ccx-names.tsv")" "proj	acme	$tmp/work	$id" ""
check "new: not a terminal, so no attach but a hint" "$(cat "$tmp/stderr")" "hc attach proj" ""

# 2. Live terminal of that name: no second one.
: > "$LOG"; run proj -a acme --hc
check "live: nothing started" "$(cat "$LOG")" "" "RUN"

# 2b. Live with sub-agents running: hc lists their states before its own.
echo '"records":{"a1":{"app":"claude-code","state":"working","title":"x"}},' > "$tmp/records"
: > "$LOG"; run proj -a acme --hc
check "live with sub-agents: nothing started" "$(cat "$LOG")" "" "RUN"
rm -f "$tmp/records"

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
check "no account: env -u CLAUDE_CONFIG_DIR" "$(cat "$LOG")" " -u CLAUDE_CONFIG_DIR PATH=" "CLAUDE_CONFIG_DIR=/"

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
line="cd $(printf %q "$tmp/work") && env -u TMUX -u HC_TERMINAL_ID -u CLAUDE_CONFIG_DIR -u CLAUDE_ACCOUNT -u CCX_BACKEND -u XDG_CONFIG_HOME HOME=$(printf %q "$H") CLAUDE_GUARD_CONFIG=/nonexistent CCX_NO_WARN=1 CCX_HC_PAUSE=0 CCX_TMUX_SOCKET=ccxhctest$$ CCX_LEGACY_SOCKET=ccxhctestl$$ CLAUDE_ACCOUNTS_DIR=$(printf %q "$H/.claude-accounts") bash $(printf %q "$here/bin/ccx") tty --hc --fresh"
if script -q /dev/null true </dev/null >/dev/null 2>&1; then
    out="$(script -q /dev/null bash -c "$line" </dev/null 2>&1)"          # BSD/macOS
else
    out="$(script -qec "bash -c $(printf %q "$line")" /dev/null </dev/null 2>&1)"   # util-linux
fi
check "tty: names Herdr Core and the detach key" "$out" "runs in Herdr Core, not tmux. Detach (Claude keeps running): ctrl+q" ""
check "tty: attached" "$(cat "$LOG")" "ATTACH tty" ""
check "tty: after detach, says it still runs" "$out" "detached from 'tty', still running" ""

# 16. The Herdr app only shows terminals labelled with one of its spaces, so a
#     new session gets the first space's label. The ids of tabs are not spaces.
spaces() { printf '{"id":1,"jsonrpc":"2.0","result":{"value":{"spaces":[%s]},"version":22}}\n' "$1" > "$SPACES"; }
two='{"folder":"/h","id":"sp11aa","name":"main","tabs":[{"id":"tb99","name":"x"}]},{"folder":"/h","id":"sp22bb","name":"Other work","tabs":[]}'
spaces "$two"
reset; run sp1 --hc --fresh
check "space: first space by default, before --" "$(cat "$LOG")" "--label herdr.space=sp11aa -- env" "sp22bb"
reset; ARGS=(sp2 --hc --fresh); ccx CCX_HC_SPACE="Other work"
check "space: chosen by name" "$(cat "$LOG")" "--label herdr.space=sp22bb -- env" "sp11aa"
reset; ARGS=(sp3 --hc --fresh); ccx CCX_HC_SPACE=sp22bb
check "space: chosen by id" "$(cat "$LOG")" "--label herdr.space=sp22bb -- env" "sp11aa"
reset; ARGS=(sp4 --hc --fresh); ccx CCX_HC_SPACE=none
check "space: none turns it off" "$(cat "$LOG")" "--name sp4 " "--label"
reset; ARGS=(sp5 --hc --fresh); ccx CCX_HC_SPACE=missing
check "space: unknown one still starts, unlabelled" "$(cat "$LOG")" "--name sp5 " "--label"
check "space: unknown one is said" "$(cat "$tmp/stderr")" "no space 'missing'" ""
spaces ''
reset; run sp6 --hc --fresh
check "space: app without spaces, no label" "$(cat "$LOG")" "--name sp6 " "--label"
echo '{"id":1,"jsonrpc":"2.0","error":{"code":-32601,"message":"method not found"}}' > "$SPACES"
reset; run sp7 --hc --fresh
check "space: older core without documents, no label" "$(cat "$LOG")" "--name sp7 " "--label"

# 17. In a tab of the Herdr app the session already has a tab of its own:
#     attaching here too would show it twice. Go to that tab instead.
in_tty() { # extra environment, arguments
    local l="${line/HOME=/$1 HOME=}"; l="${l% tty --hc --fresh} $2"
    if script -q /dev/null true </dev/null >/dev/null 2>&1; then script -q /dev/null bash -c "$l" </dev/null 2>&1
    else script -qec "bash -c $(printf %q "$l")" /dev/null </dev/null 2>&1; fi
}
spaces "$two"
reset; out="$(in_tty HC_TERMINAL_ID=t1 "tab1 --hc --fresh")"
check "in app: started, not attached here" "$(cat "$LOG")" "--name tab1 " "ATTACH"
check "in app: goes to the session's tab" "$(cat "$LOG")" 'APP do pane.focus {"terminal":"t9"}' ""
check "in app: says where it is" "$out" "'tab1' has its own tab in the Herdr app" ""
out="$(in_tty HC_TERMINAL_ID=t1 "tab1 --hc")"
check "in app, already live: not attached here either" "$(cat "$LOG")" "APP do pane.focus" "ATTACH"
reset; out="$(in_tty "HC_TERMINAL_ID=t1 CCX_HC_SPACE=none" "tab2 --hc --fresh")"
check "in app, session without a tab: attached here" "$(cat "$LOG")" "ATTACH tab2" "APP"
reset; out="$(in_tty "HC_TERMINAL_ID=t1 TMUX=/x,1,0" "tab3 --hc --fresh")"
check "in tmux with a leaked HC_TERMINAL_ID: attached" "$(cat "$LOG")" "ATTACH tab3" "APP"
reset; out="$(in_tty "" "tab4 --hc --fresh")"
check "outside the app: attached as before" "$(cat "$LOG")" "ATTACH tab4" "APP"

# 17b. When herdr-app here cannot find the tab (the app runs on another machine
#      and shows this core remotely), the session goes in the caller's own space,
#      read from its label in the core, if the app still has that space.
reset; echo sp22bb > "$tmp/herelabel"; out="$(in_tty HC_TERMINAL_ID=t1 "lab1 --hc --fresh")"
check "caller's space: from its label" "$(cat "$LOG")" "--label herdr.space=sp22bb -- env" "sp11aa"
reset; echo spGONE > "$tmp/herelabel"; out="$(in_tty HC_TERMINAL_ID=t1 "lab2 --hc --fresh")"
check "caller's space: a stale label falls back to the first" "$(cat "$LOG")" "--label herdr.space=sp11aa -- env" "spGONE"
reset; echo sp22bb > "$tmp/herelabel"; out="$(in_tty "HC_TERMINAL_ID=t1 CCX_HC_SPACE=main" "lab3 --hc --fresh")"
check "caller's space: a chosen space wins" "$(cat "$LOG")" "--label herdr.space=sp11aa -- env" "sp22bb"
rm -f "$tmp/herelabel"

# 18. A new session started from an idle shell in an app tab takes over that
#     tab: started in it, then the shell's pane is closed.
in_tab() { # code run in the shell before ccx, arguments, extra environment
    local l="${line/HOME=/HC_TERMINAL_ID=t1 ${3:-} HOME=}"; l="${l% tty --hc --fresh} $2"
    l="echo t1 \$\$ > $(printf %q "$LIVE/shell1"); $1 $l; true"
    if script -q /dev/null true </dev/null >/dev/null 2>&1; then script -q /dev/null bash -c "$l" </dev/null 2>&1
    else script -qec "bash -c $(printf %q "$l")" /dev/null </dev/null 2>&1; fi
}
reset; in_tab "" "here1 --hc --fresh" >/dev/null
check "tab: started in this tab and its space" "$(cat "$LOG")" "--label herdr.space=sp22bb --label herdr.tab=tbNEW -- env" "sp11aa"
check "tab: the shell's pane is closed, nothing attached" "$(cat "$LOG")" 'APP do pane.close {"pane":"pSHELL"}' "ATTACH"
reset; in_tab "sleep 5 & " "here2 --hc --fresh" >/dev/null
check "tab: a shell with a job running is kept" "$(cat "$LOG")" "--label herdr.space=sp11aa -- env" "pane.close"
check "tab: then the session gets its own tab" "$(cat "$LOG")" "APP do pane.focus" "ATTACH"
reset; in_tab "export CCX_HC_SPACE=sp22bb; " "here3 --hc --fresh" >/dev/null
check "tab: a chosen space is respected" "$(cat "$LOG")" "--label herdr.space=sp22bb -- env" "pane.close"
reset; : > "$tmp/never"; in_tab "" "here4 --hc --fresh" >/dev/null; rm -f "$tmp/never"
check "tab: session never shows up, shell kept" "$(cat "$LOG")" "herdr.tab=tbNEW" "pane.close"
reset; echo "t9 0" > "$LIVE/here5"; echo "RUN --name here5 --label herdr.space=x" > "$LOG"
in_tab "" "here5 --hc" >/dev/null
check "tab: a session already live is gone to" "$(cat "$LOG")" "APP do pane.focus" "pane.close"

# 19. The session's tab is named after it, unless the person named the tab.
reset; in_tab "" "nam1 --hc --fresh" >/dev/null
check "tab name: tab taken over" "$(cat "$LOG")" 'APP do tab.rename {"id":"tbNEW","name":"nam1"}' "tb99"
check "tab name: before the shell closes" "$(grep APP "$LOG" | tail -1)" "pane.close" ""
reset; in_tty HC_TERMINAL_ID=t1 "nam2 --hc --fresh" >/dev/null
check "tab name: own tab, gone to" "$(cat "$LOG")" 'APP do tab.rename {"id":"adopt:tb:t9","name":"nam2"}' "tbNEW"
reset; in_tty "" "nam3 --hc --fresh" >/dev/null; settle
check "tab name: own tab, started outside the app" "$(cat "$LOG")" 'APP do tab.rename {"id":"adopt:tb:t9","name":"nam3"}' ""
check "tab name: still attached there" "$(cat "$LOG")" "ATTACH nam3" ""
reset; run nam4 --hc --fresh; settle
check "tab name: started from a script" "$(cat "$LOG")" 'APP do tab.rename {"id":"adopt:tb:t9","name":"nam4"}' ""
echo "My tab 2" > "$tmp/tabname"
reset; in_tab "" "nam5 --hc --fresh" >/dev/null
check "tab name: the person's own name is kept" "$(cat "$LOG")" "pane.close" "tab.rename"
reset; in_tty HC_TERMINAL_ID=t1 "nam6 --hc --fresh" >/dev/null
check "tab name: kept on its own tab too" "$(cat "$LOG")" "pane.focus" "tab.rename"
rm -f "$tmp/tabname"

# 20. A core (re)started from inside tmux or Claude Code hands their variables to
#     every terminal. ccx typed in an app tab is then not in tmux, whatever TMUX
#     says: the tab's own program is one of its ancestors.
reset; in_tab "" "leak1 --fresh" "TMUX=/x,1,0 TMUX_PANE=%0" >/dev/null & w=$!
for _ in $(seq 40); do kill -0 "$w" 2>/dev/null || break; sleep 0.2; done
tmux -L "ccxhctest$$" kill-server 2>/dev/null; wait "$w"
check "leaked TMUX: still Herdr Core, in this tab" "$(cat "$LOG" 2>/dev/null)" "--name leak1 --cwd $tmp/work --label herdr.space=sp22bb --label herdr.tab=tbNEW" ""
check "leaked TMUX: the tab is named" "$(cat "$LOG" 2>/dev/null)" 'APP do tab.rename {"id":"tbNEW","name":"leak1"}' ""
check "leaked session variables: not passed on" "$(cat "$LOG" 2>/dev/null)" "-u CLAUDE_CODE_SESSION_ID" ""
if command -v tmux >/dev/null 2>&1; then
    # 21. A session kept in tmux, attached in an app tab: that tab is named too.
    reset; in_tab "" "tmx1 --fresh --tmux" >/dev/null & w=$!
    for _ in $(seq 50); do grep -q tab.rename "$LOG" 2>/dev/null && break; sleep 0.2; done
    check "tmux session in an app tab: tab named" "$(cat "$LOG" 2>/dev/null)" 'APP do tab.rename {"id":"tbNEW","name":"tmx1"}' "RUN"
    tmux -L "ccxhctest$$" kill-session -t =tmx1 2>/dev/null; wait "$w"
    tmux -L "ccxhctest$$" new-session -d -s tmx2 "sleep 20"
    reset; in_tab "" "tmx2" >/dev/null & w=$!
    for _ in $(seq 50); do grep -q tab.rename "$LOG" 2>/dev/null && break; sleep 0.2; done
    check "tmux session already running: tab named" "$(cat "$LOG" 2>/dev/null)" 'APP do tab.rename {"id":"tbNEW","name":"tmx2"}' "RUN"
    tmux -L "ccxhctest$$" kill-session -t =tmx2 2>/dev/null; wait "$w"
fi
rm -f "$SPACES"

# 11-15 need tmux for 'ccx save'/'up' (they read tmux too).
if command -v tmux >/dev/null 2>&1; then
    # 11. A conversation live in an hc terminal (switched there with /clear or
    #     /resume) is learnt from Claude Code's lock file by its pid, and
    #     'ccx save' lists the session with the backend 'hc'.
    reset
    sleep 60 & bg=$!
    echo "t7 $bg" > "$LIVE/proj2"
    mkdir -p "$H/.claude-accounts/acme/sessions" "$H/.claude-accounts/acme/projects/p"
    printf '{"pid":%s,"sessionId":"newsid-1111","cwd":"%s","status":"idle"}\n' "$bg" "$tmp/work" > "$H/.claude-accounts/acme/sessions/$bg.json"
    printf '{"type":"user","cwd":"%s","sessionId":"newsid-1111"}\n' "$tmp/work" > "$H/.claude-accounts/acme/projects/p/newsid-1111.jsonl"
    run save
    check "registry: follows the hc session's conversation" "$(cat "$H/.cache/claude-vps-guard/ccx-names.tsv")" "proj2	acme	$tmp/work	newsid-1111" ""
    manifest="$H/.cache/claude-vps-guard/ccx-sessions.tsv"
    check "save: hc session listed with backend hc" "$(cat "$manifest")" "proj2	acme	$tmp/work	newsid-1111	" ""
    check "save: backend column" "$(grep '^proj2' "$manifest" | cut -f6)" "hc" ""
    cp "$manifest" "$tmp/frozen.tsv"

    # 12. ccx up: a live hc session is attached through ccx --hc.
    out="$(ARGS=(up -n --from "$tmp/frozen.tsv"); ccx 2>&1)"
    check "up: live hc session attached" "$out" "proj2  (attaching, Herdr Core)" ""
    check "up: through ccx --hc" "$out" "'proj2' --hc" ""

    # 13. ccx up: a gone hc session is recreated there with its conversation.
    rm -f "$LIVE/proj2"
    out="$(ARGS=(up -n --from "$tmp/frozen.tsv"); ccx 2>&1)"
    check "up: gone hc session recreated" "$out" "-a 'acme' -c 'newsid-1111' --hc" ""

    # 14. ccx -c <id> with that conversation live in hc: attach, never a second one.
    echo "t7 $bg" > "$LIVE/proj2"; : > "$LOG"; : > "$tmp/stderr"
    run -c newsid-1111
    check "-c: live in hc, attaches there" "$(cat "$tmp/stderr")" "hc attach proj2" ""
    check "-c: nothing started" "$(cat "$LOG")" "" "RUN"

    # 15. Auto-resume of another name whose conversation runs in hc: attach there.
    printf 'other\tacme\t%s\tnewsid-1111\t%s\n' "$tmp/work" "$(date +%s)" >> "$H/.cache/claude-vps-guard/ccx-names.tsv"
    : > "$LOG"; : > "$tmp/stderr"
    run other -a acme
    check "auto-resume: conversation in hc, attaches there" "$(cat "$tmp/stderr")" "runs in Herdr Core terminal 'proj2'" ""
    check "auto-resume: nothing started" "$(cat "$LOG")" "" "RUN"
else
    echo "skip 11-15: no tmux"
fi

# --proxy hands the variables over, and never starts a session without them.
P="X_PROXY=http://127.0.0.1:1 Y_PROXY=http://h:2/*"
reset; ARGS=(px1 --hc --fresh --proxy -a acme); ccx CCX_PROXY_ENV="$P"
check "proxy: handed over" "$(cat "$LOG")" "CLAUDE_CONFIG_DIR=$H/.claude-accounts/acme $P $here/bin/claude-guarded" ""
reset; ARGS=(px2 --hc --fresh); ccx CCX_PROXY_ENV="$P"
check "proxy: not without the flag" "$(cat "$LOG")" "--name px2 " "X_PROXY"
reset; run px3 --hc --fresh --proxy
check "proxy: refused when not configured" "$(cat "$tmp/stderr")" "needs CCX_PROXY_ENV" ""
check "proxy: nothing started" "$(cat "$LOG" 2>/dev/null)" "" "RUN"
reset; ARGS=(px4 --hc --fresh --proxy); ccx CCX_PROXY_ENV="-S evil"
check "proxy: not NAME=value is refused" "$(cat "$tmp/stderr")" "is not NAME=value" ""
check "proxy: nothing started either" "$(cat "$LOG" 2>/dev/null)" "" "RUN"
reset; echo "t9 0" > "$LIVE/px5"; ARGS=(px5 --hc --proxy); ccx CCX_PROXY_ENV="$P"
check "proxy: live session, says it changes nothing" "$(cat "$tmp/stderr")" "already running, so --proxy changes nothing" ""

# In a Herdr Core terminal --hc and --proxy are on by themselves, for a new session only.
auto() { ARGS=("${@:2}"); local e; read -ra e <<<"$1"; ccx HC_TERMINAL_ID=t1 CCX_PROXY_ENV="X_PROXY=1" ${e[@]+"${e[@]}"}; }
NOTE="so --proxy is on"
reset; auto "" au1 --fresh
check "auto: in Herdr Core, behind the proxy" "$(cat "$LOG")" "X_PROXY=1 $here/bin/claude-guarded" ""
check "auto: says so" "$(cat "$tmp/stderr")" "$NOTE" ""
: > "$LOG"; : > "$tmp/stderr"; auto "" au1
check "auto: live session, nothing started" "$(cat "$LOG")" "" "RUN"
check "auto: live session, no word about the proxy" "$(cat "$tmp/stderr")" "hc attach au1" "proxy"
reset; auto "" au2 --fresh --no-proxy
check "auto: --no-proxy" "$(cat "$LOG")" "--name au2 " "X_PROXY"
reset; auto "CCX_PROXY_ENV=" au3 --fresh
check "auto: no proxy configured, starts without" "$(cat "$LOG")" "--name au3 " "X_PROXY"
check "auto: no proxy configured, not claimed" "$(cat "$tmp/stderr")" "" "$NOTE"
reset; ARGS=(up -n --from /nonexistent); ccx HC_TERMINAL_ID=t1 CCX_PROXY_ENV="X_PROXY=1" >/dev/null
check "auto: 'ccx up' still works there" "$(cat "$tmp/stderr")" "" "works on tmux sessions only"
if command -v tmux >/dev/null 2>&1; then
    T=(tmux -L "ccxhctest$$")
    for c in "--tmux|" "|CCX_BACKEND=tmux" "|TMUX=/x,1,0"; do
        reset; auto "${c#*|}" au4 --fresh ${c%%|*} >/dev/null
        check "auto: stays in tmux with '$c'" "$(cat "$LOG" 2>/dev/null)" "" "RUN"
        check "auto: option accepted with '$c'" "$(cat "$tmp/stderr")" "" "unknown option"
        "${T[@]}" kill-session -t =au4 2>/dev/null
    done
    "${T[@]}" new-session -d -s au5 "sleep 60"
    reset; auto "" au5 >/dev/null
    check "auto: a session already in tmux is not started again" "$(cat "$LOG" 2>/dev/null)" "" "RUN"
    "${T[@]}" kill-session -t =au5 2>/dev/null
fi

echo
[ "$fails" -eq 0 ] && echo "all ok" || echo "$fails failed"
exit "$fails"
