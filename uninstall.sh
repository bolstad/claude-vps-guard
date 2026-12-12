#!/usr/bin/env bash
# uninstall.sh - remove claude-vps-guard for the current user.
#
# Stops and unregisters the watchdog, removes the installed files and the
# command links. Config and logs are left in place unless PURGE=1.
set -euo pipefail

PREFIX="${PREFIX:-$HOME/.local/share/claude-vps-guard}"
BINDIR="${BINDIR:-$HOME/.local/bin}"
CC_COMMAND_NAME="${CC_COMMAND_NAME:-ccx}"
CONFIG_DIR="${CLAUDE_GUARD_CONFIG_DIR:-$HOME/.config/claude-vps-guard}"
STATE_DIR="${CLAUDE_GUARD_STATE_DIR:-$HOME/.cache/claude-vps-guard}"

say() { printf '%s\n' "$*"; }

# own_dir <dir> <names...>: true unless <dir> holds anything besides <names>. bin/
# and lib/ under PREFIX are deleted whole, which PREFIX=/usr/local or
# PREFIX=~/.local would turn into deleting everybody else's programs.
own_dir() {
    local dir="$1" f n; shift
    for f in "$dir"/* "$dir"/.[!.]*; do
        [ -e "$f" ] || [ -L "$f" ] || continue
        case "${f##*/}" in ._*) continue ;; esac   # macOS metadata
        for n in "$@" .DS_Store __pycache__; do [ "${f##*/}" = "$n" ] && continue 2; done
        echo "error: $f is not part of claude-vps-guard, so $dir is left alone" >&2
        return 1
    done
}
prefix_is_ours() {
    case "$PREFIX" in /*) ;; *) echo "error: PREFIX must be an absolute path: $PREFIX" >&2; return 1 ;; esac
    own_dir "$PREFIX/bin" cc ccx ccx-statusline claude-guard claude-guarded claude-memwatch &&
        own_dir "$PREFIX/lib" common.sh notify-mail.py
}

prefix_is_ours || exit 1

# Only touch a unit that actually belongs to this installation. A unit of the
# same name pointing somewhere else was put there by someone else, and removing
# it would leave that setup running with no unit file behind it.
belongs_to_prefix() {
    [ -f "$1" ] && grep -qF -- "$PREFIX/" "$1"
}

case "$(uname -s)" in
    Linux)
        unit="$HOME/.config/systemd/user/claude-memwatch.service"
        if ! command -v systemctl >/dev/null 2>&1; then
            say "systemctl not found - nothing to unregister"
        elif belongs_to_prefix "$unit"; then
            systemctl --user disable --now claude-memwatch.service 2>/dev/null || true
            rm -f "$unit"
            systemctl --user daemon-reload 2>/dev/null || true
            say "watchdog unregistered"
        else
            say "left $unit alone - it does not point into $PREFIX"
        fi
        ;;
    Darwin)
        label=io.github.claude-vps-guard.memwatch
        plist="$HOME/Library/LaunchAgents/$label.plist"
        if belongs_to_prefix "$plist"; then
            launchctl bootout "gui/$(id -u)/$label" 2>/dev/null || true
            rm -f "$plist"
            say "watchdog unregistered"
        else
            say "left $plist alone - it does not point into $PREFIX"
        fi
        ;;
esac

# Only remove links that point into this installation. 'cc' and 'ccx' are both
# swept so an installation made under the other default is cleaned up too; the
# readlink check keeps unrelated commands of the same name safe.
for link in "$BINDIR/$CC_COMMAND_NAME" "$BINDIR/cc" "$BINDIR/ccx" "$BINDIR/claude-guard" "$BINDIR/ccx-statusline"; do
    [ -L "$link" ] || continue
    case "$(readlink "$link")" in
        "$PREFIX"/*) rm -f "$link" ;;
    esac
done
rm -rf "$PREFIX/bin" "$PREFIX/lib"
rm -f "$PREFIX/.DS_Store"
rmdir "$PREFIX" 2>/dev/null || [ ! -d "$PREFIX" ] || say "left $PREFIX, it holds other files"
say "files removed from $PREFIX"

if [ "${PURGE:-0}" = "1" ]; then
    for dir in "$CONFIG_DIR" "$STATE_DIR"; do
        case "$(basename "$dir")" in
            *claude-vps-guard*) rm -rf "$dir"; say "purged $dir" ;;
            *) say "left $dir: not a directory of its own, remove the files yourself" ;;
        esac
    done
else
    say "config kept in $CONFIG_DIR, state kept in $STATE_DIR (PURGE=1 removes them)"
fi

say "note: processes paused by the watchdog stay frozen - resume them before uninstalling"
