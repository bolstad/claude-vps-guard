#!/usr/bin/env bash
# Tests for bin/ccx-statusline: inside a ccx tmux session the bar already shows
# machine and account, so the status line must not repeat them.
# Run: bash tests/test_ccx_statusline.sh
set -u
here="$(cd "$(dirname "$0")/.." && pwd)"
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
export CLAUDE_GUARD_STATE_DIR="$tmp/state"   # never write to the real cache
fails=0
json='{"model":{"display_name":"Opus"},"workspace":{"current_dir":"/tmp/proj"}}'

# Fake tmux: answers show-options from env vars set per case.
mkdir -p "$tmp/bin"
cat > "$tmp/bin/tmux" <<'T'
#!/usr/bin/env bash
case "$*" in
  *status-left*) printf '%s\n' "${FAKE_STATUS_LEFT:-}" ;;
  *@ccx_account*) printf '%s\n' "${FAKE_ACCOUNT:-}" ;;
esac
T
chmod +x "$tmp/bin/tmux"

run() { printf '%s' "$json" | env PATH="$tmp/bin:$PATH" CCX_HOST_LABEL=studio "$@" bash "$here/bin/ccx-statusline" | sed 's/\x1b\[[0-9;]*m//g'; }
check() { # name, output, must-contain, must-not-contain
    case "$2" in *"$3"*) ;; *) echo "FAIL $1: saknar '$3' i '$2'"; fails=$((fails+1)); return;; esac
    if [ -n "$4" ]; then case "$2" in *"$4"*) echo "FAIL $1: innehåller '$4' i '$2'"; fails=$((fails+1)); return;; esac; fi
    echo "ok   $1"
}

out="$(run TMUX= CLAUDE_CONFIG_DIR=/x/.claude-accounts/atdt)"
check "utanför tmux visas maskin och konto" "$out" "studio" ""
check "utanför tmux visas kontot" "$out" "atdt" ""

out="$(run TMUX=/tmp/s,1,0 FAKE_STATUS_LEFT='#[bold] studio #[default]#{@ccx_account}' FAKE_ACCOUNT=atdt CLAUDE_CONFIG_DIR=/x/.claude-accounts/atdt)"
check "i ccx-tmux visas inte maskinen" "$out" "Opus" "studio"
check "i ccx-tmux visas inte kontot" "$out" "Opus" "atdt"
check "i ccx-tmux visas katalogen" "$out" "/tmp/proj" ""

out="$(run TMUX=/tmp/s,1,0 FAKE_STATUS_LEFT='[#S]' FAKE_ACCOUNT='' CLAUDE_CONFIG_DIR=/x/.claude-accounts/atdt)"
check "i annan tmux visas maskin" "$out" "studio" ""
check "i annan tmux visas konto" "$out" "atdt" ""

# Weekly quota against the time gone of the 7-day window.
week() { # used percentage, seconds until reset
    json='{"model":{"display_name":"Opus"},"workspace":{"current_dir":"/tmp/proj"},"rate_limits":{"five_hour":{"used_percentage":99,"resets_at":1},"seven_day":{"used_percentage":'"$1"',"resets_at":'"$(( $(date +%s) + $2 ))"'}}}'
}
week 40 302400
check "under takten: 40 % efter halva veckan" "$(run TMUX=)" "week ████░┃░░░░░ 40% · pace 80%" "99%"
week 62.5 302400
check "över takten: 62,5 % efter halva veckan" "$(run TMUX=)" "week █████┃█░░░░ 63% · pace 125%" ""
check "decimaler tål svensk locale" "$(run TMUX= LC_ALL=sv_SE.UTF-8)" "pace 125%" ""
week 100 60
check "full kvot sista minuten" "$(run TMUX=)" "week ██████████┃ 100% · pace 100%" ""
week 3 604000
check "veckans första minuter: ingen takt" "$(run TMUX=)" "week ┃░░░░░░░░░░ 3%" "pace"
week 40 -60
check "passerat fönster visas inte" "$(run TMUX=)" "Opus" "week"
week 40 302400; json="$(printf '%s' "$json" | sed 's/[,{]/&\
  /g')"
check "JSON på flera rader" "$(run TMUX=)" "pace 80%" ""
json='{"model":{"display_name":"Opus"},"rate_limits":{"five_hour":{"used_percentage":23,"resets_at":9999999999}}}'
check "utan veckofönster visas inget" "$(run TMUX=)" "Opus" "week"

# The same figures are kept in a file per account, for scripts.
quota="$tmp/state/quota/atdt.json"
as_atdt() { run TMUX= CLAUDE_CONFIG_DIR=/x/.claude-accounts/atdt; }
has() { # name, python condition on q
    if python3 -c 'import json,sys,time; q=json.load(open(sys.argv[1])); sys.exit(not eval(sys.argv[2]))' "$quota" "$2" 2>/dev/null
    then echo "ok   $1"; else echo "FAIL $1: $(cat "$quota" 2>&1)"; fails=$((fails+1)); fi
}
rm -rf "$tmp/state"
as_atdt >/dev/null
[ ! -e "$quota" ] && echo "ok   utan veckofönster skrivs ingen fil" || { echo "FAIL fil utan veckofönster"; fails=$((fails+1)); }
week 62.5 302400; as_atdt >/dev/null
has "filen bär veckan" 'q["seven_day"]["used_percentage"] == 62.5 and q["seven_day"]["resets_at"] > time.time()'
has "filen bär femtimmarsfönstret" 'q["five_hour"] == {"used_percentage": 99, "resets_at": 1}'
has "filen bär konto och tid" 'q["account"] == "atdt" and abs(q["at"] - time.time()) < 60'
json='{"model":{"display_name":"Opus"},"rate_limits":{"seven_day":{"used_percentage":7,"resets_at":9999999999}}}'; as_atdt >/dev/null
has "utan femtimmarsfönster blir det null" 'q["five_hour"] is None and q["seven_day"]["used_percentage"] == 7'
[ "$(ls "$tmp/state/quota" | wc -l | tr -d ' ')" = 1 ] && echo "ok   inga temporära filer kvar" || { echo "FAIL temporära filer kvar"; fails=$((fails+1)); }
# Several sessions share an account, and an idle one redraws with old figures.
q_json() { json='{"model":{"display_name":"Opus"},"rate_limits":{"seven_day":{"used_percentage":'"$1"',"resets_at":'"$2"'}}}'; as_atdt >/dev/null; }
rm -f "$quota"; q_json 95 9999990000; q_json 93.5 9999990000
has "en vilande session sänker inte kvoten" 'q["seven_day"]["used_percentage"] == 95'
q_json 99 9999980000
has "förra veckans siffror skrivs inte över den nya" 'q["seven_day"]["used_percentage"] == 95'
q_json 95.5 9999990000
has "högre förbrukning skrivs" 'q["seven_day"]["used_percentage"] == 95.5'
q_json 2 9999999999
has "en ny vecka börjar om" 'q["seven_day"]["used_percentage"] == 2'
modes="$(python3 -c 'import os,sys; print(*(oct(os.stat(p).st_mode & 0o777)[2:] for p in sys.argv[1:]))' "$tmp/state" "$tmp/state/quota" "$quota")"
check "bara ägaren kan läsa katalogerna och filen" "$modes" "700 700 600" ""
touch "$tmp/blocked"; week 40 302400
out="$(run TMUX= CLAUDE_GUARD_STATE_DIR="$tmp/blocked" 2>&1)"
check "oskrivbar cache stör inte raden" "$out" "pace 80%" "blocked"

[ "$fails" -eq 0 ] && echo "alla ok" || { echo "$fails fel"; exit 1; }
