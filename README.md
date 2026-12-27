# claude-vps-guard

Run many long-lived [Claude Code](https://claude.com/claude-code) sessions on one machine without
losing the machine or the sessions: memory caps and a watchdog against runaway processes, and named
sessions that survive dropped connections, crashed terminals and reboots.

A single Claude Code session can grow to several gigabytes. On a small VPS that ends with the
kernel OOM killer picking a victim more or less at random, which in practice means losing sshd,
the web server, or every other session at once. This package puts two independent limits in the
way, and gives every session a name and a stable home (tmux, or Herdr Core if you want to follow it
from your phone), so a lost connection is a reattach rather than lost work.

Works on Linux and macOS. Bash 3.2 compatible, so the stock macOS shell is enough.

Longer write-up: [Built to survive the machine it runs on](docs/blog.html).

## What people use it for

| You want to | Use |
| --- | --- |
| Run Claude Code on a small VPS without the OOM killer taking sshd or the web server with it | `./install.sh`, then `ccx` instead of `claude`. [Protection](#two-layers-of-protection) |
| Start something over ssh, close the laptop and pick it up later | `ccx work`, detach with `Ctrl-b d`, `ccx work` again. [Use](#use) |
| Keep several sessions going at once and see what each one costs in memory | `ccx work`, `ccx review`, `ccx ls` |
| Stay logged in to several Claude accounts side by side (clients, private and work) | `ccx work -a acme`. [Multiple accounts](#multiple-accounts) |
| Carry on with the same conversation after a reboot or crash | `ccx work` again, or `ccx -c <id>` for any other. [Resuming](#resuming-after-a-reboot) |
| Get a dozen sessions back on screen after the terminal died (macOS and Ghostty) | `ccx up`. [Reopening everything](#reopening-everything-in-one-sweep) |
| Follow and answer a session from your phone | `ccx work --hc`. [Herdr Core](#herdr-core-instead-of-tmux) |
| Send a session's traffic through a proxy, to log or filter it | `ccx work --proxy`. [Proxy](#starting-a-session-behind-a-proxy) |
| Tell at a glance which machine and account a session runs on | The tmux status bar, and `ccx-statusline` outside tmux |

It is not a sandbox: a session has the same access to your files and network as `claude` started by
hand. See [Security](#security) for what it protects and what it does not.

## What you get

| Command | Purpose |
| --- | --- |
| `ccx` | Start or reattach to a named tmux session running Claude Code, memory capped where the platform allows it. `-a <account>` runs it under a separate, persistent login; `-r` resumes the previous conversation instead of starting a blank one. A name whose tmux session is gone picks up the conversation it last ran on its own (`--fresh` for a blank one). |
| `ccx -c <session-id>` | Continue one specific Claude Code conversation by id: finds its directory and account automatically, or jumps to its tmux pane if it is already running. |
| `ccx <name> --hc` | The same session, account and auto-resume, but as a terminal in [Herdr Core](https://herdr.dev) instead of tmux, so the Herdr apps (iOS among them) can follow and take it over. |
| `ccx <name> --proxy` | The same session, started with the proxy variables from `guard.conf` in its environment. |
| `ccx <name> --tmux`, `--no-proxy` | Turn off `--hc` and `--proxy`, which are on by themselves in a Herdr Core terminal. |
| `ccx ls` | List Claude sessions with memory used per session. |
| `ccx resumable` | List Claude Code conversations you can resume, across every account, newest first - flags which ones already have a live process attached. |
| `ccx up` | macOS + Ghostty: reopen every session in one sweep, one tab per session. Attaches to the ones still alive in tmux and recreates the lost ones with `claude --resume`. |
| `ccx save [file]` | Save the list of running sessions (name, account, directory, conversation id) that `ccx up` restores from. |
| `ccx --version` | Print the version of the installed copy, so you can tell which machines have been upgraded. |
| `ccx snapshots` | List the daily snapshots of the session list, the safety net if the list itself gets replaced. |
| `ccx doctor` | Check that the tmux server can read a directory; explains the misleading "low max file descriptors" crash on macOS. |
| `ccx-statusline` | Machine, account, model, directory and weekly quota pace in Claude Code's own status line. |
| `claude-guard` | Inspect the watchdog, see and release paused processes, control the service. |

### Two layers of protection

1. **Per-session cap.** On Linux each session runs in its own systemd scope with `MemoryMax`
   (default 3G) and swap disabled for that scope. A runaway session is OOM killed inside its own
   cgroup instead of thrashing the host's swap first; the host and every other session survive.
2. **Watchdog.** A user service samples memory every 10 seconds and `SIGSTOP`s the largest
   offender before the system reaches OOM. Freezing does not free RAM, but it stops the growth,
   and it is reversible: `claude-guard resume <pid>`.

Only processes matching a whitelist can be paused (`claude`, `node`, `python`, browsers used by
tooling). Infrastructure such as sshd, tmux and the shell never matches, and the watchdog never
pauses itself.

## Install

```sh
git clone https://github.com/bolstad/claude-vps-guard.git
cd claude-vps-guard
./install.sh          # or: make install
```

The installer copies the tools to `~/.local/share/claude-vps-guard`, links `ccx`,
`claude-guard` and `ccx-statusline` into `~/.local/bin`, writes a default config to
`~/.config/claude-vps-guard/guard.conf`, and registers the watchdog with systemd (Linux) or
launchd (macOS).

Requirements: `bash`, `tmux`, `awk`, `ps`, and Claude Code on `PATH`. Python 3 only if you want
the bundled SMTP alerts.

Useful variables:

```sh
PREFIX=~/apps/claude-vps-guard ./install.sh  # install elsewhere, in a directory of its own
BINDIR=~/bin ./install.sh                    # link the commands elsewhere
CC_COMMAND_NAME=cc ./install.sh              # shorter name, clashes with the C compiler
NO_SERVICE=1 ./install.sh                    # files only, no watchdog service
```

The session command is deliberately named `ccx` rather than the shorter `cc`, which is the
traditional name of the C compiler: if `~/.local/bin` precedes `/usr/bin` on your `PATH`, builds
that invoke `cc` would reach this tool instead. `CC_COMMAND_NAME=cc` opts into the short name
anyway; the installer warns when the chosen name already resolves to something else.

On Linux, enable lingering so the watchdog keeps running when no one is logged in:

```sh
sudo loginctl enable-linger "$USER"
```

Remove everything with `./uninstall.sh` (`PURGE=1` also drops config and logs). Both scripts replace
or delete `bin` and `lib` under `PREFIX`, and refuse to when other programs live there, as under
`/usr/local` or `~/.local`.

## Upgrade

The installer copies files rather than linking to the clone, so pulling new commits changes
nothing until you install again:

```sh
git pull
./install.sh          # also restarts the watchdog so it runs the new code
```

Worth doing deliberately, because an out-of-date install fails quietly rather than loudly: the
commands keep working, just with the old behaviour. `ccx --version` prints which version an installed
copy is, to compare with the latest tag; copies installed before 1.2.0 have no such flag, so a
`ccx --version` that is not recognised means the copy is older than that. `claude-guard config` prints the effective
paths and settings, so you can at least confirm which files are in play and compare them against
the clone.

`NO_SERVICE=1 ./install.sh` updates the files without touching the running watchdog, which is the
safer choice mid-session, but the service then keeps the old code until the next
`claude-guard restart`.

Changes are listed in [CHANGELOG.md](CHANGELOG.md).

## Use

```sh
ccx                # session "claude"
ccx review         # a second, parallel session named "review"
ccx ls             # sessions with memory per session
ccx resumable      # Claude Code conversations you can resume, across every account
ccx up             # reopen every session in Ghostty, one tab each (macOS)
ccx save           # write the session list that 'ccx up' restores from

claude-guard              # memory, candidates, paused processes
claude-guard list         # paused processes only
claude-guard resume 4711  # unfreeze
claude-guard resume all
claude-guard kill 4711    # when memory is still critical
claude-guard log 100      # watchdog log
claude-guard config       # effective settings and paths
claude-guard restart      # restart the watchdog service
```

Detach from a session with `Ctrl-b d`; `ccx <name>` reattaches. A `claude -p` run from cron is
untouched by any of this.

### When `resume` looks like it did not work

A session that is a background job of a terminal cannot be revived from outside that terminal.
`resume` does send `SIGCONT` and the process does start running, but the moment it touches the
terminal that another job holds in the foreground, the kernel stops it again with `SIGTTIN` or
`SIGTTOU`. Within seconds it is back in state `T`, which looks exactly like the watchdog freezing
it a second time.

Tell the two apart in the log: a watchdog pause always writes a `PAUSED` line and a marker file
under `~/.cache/claude-vps-guard/paused/`, job control writes neither. To actually use such a
session again, bring it to the foreground with `fg` in its own terminal.

The same mechanism makes `SIGTERM` useless on those processes. They wake, try to write their
shutdown output to the terminal, get stopped, and never process the signal. `claude-guard kill`
sends `SIGKILL`, which cannot be blocked or deferred, and is the way to clear an abandoned
session.

### Multiple accounts

`ccx <name> -a <account>` runs that session's Claude Code against its own config directory
(`~/.claude-accounts/<account>` by default), so two or more Anthropic accounts can stay logged in
side by side without re-authenticating - the same trick as `CLAUDE_CONFIG_DIR`, wired into
sessions instead of shell aliases:

```sh
ccx work -a acme       # first run: confirm the new account, log in, saved under ~/.claude-accounts/acme
ccx personal -a other  # a second account, fully independent
ccx work                # later: reattaches to "work", still the "acme" account
ccx ls                  # SESSION, MEMORY, WINDOWS, ACCOUNT, SERVER, CREATED
```

The account only needs to be given when a session is first created; it is stored in that tmux
session's own environment, so plain `ccx <name>` reattaches with the same account already active.
Set `CLAUDE_CONFIG_DIR` yourself before calling `ccx` (without `-a`, which wins over it) to point
at an arbitrary directory instead, or `CLAUDE_ACCOUNTS_DIR` to change where per-account directories
are created.

An account that does not exist yet is not created silently: `ccx` lists the existing accounts and
asks before creating it, so a typo in `-a` cannot leave a new, empty account behind. Pass
`--new-account` to create one without the question (required when not interactive).

### Resuming after a reboot

`ccx <name> -a <account>` does this on its own. ccx remembers which conversation each session
name (and account) last ran, in `~/.cache/claude-vps-guard/ccx-names.tsv`: a new session is started
with `claude --session-id <uuid>`, so the id is known from the first second, and every `ccx` call
also records the conversations live in tmux at that moment, which catches `/clear` and `/resume`
inside a session. When the name has no tmux session any more, ccx resumes the newest remembered
conversation that still exists on disk, in the directory and under the account it ran in. With
`-a` only that account's conversations count. One already open in another tmux pane is attached
instead of started twice.

```sh
ccx work -a acme          # session gone? resumes what "work" last ran under acme
ccx work -a acme --fresh  # a blank conversation instead
```

`CCX_AUTO_RESUME=0` turns it off. Nothing remembered, or the conversation file is gone: a blank
conversation, as before. The rest of this section covers conversations from before the registry
existed, or picking another one than the last.

A reboot kills every tmux session, but Claude Code's own conversation history on disk survives it.
`ccx <name> -r` rebuilds the same session, memory cap and account as usual, but hands Claude Code
`--resume` instead of starting a blank conversation:

```sh
ccx work -r          # new "work" session, running 'claude --resume'
```

`-r` only takes effect when a new tmux session is actually created; reattaching to a session that
is still running ignores it, same as `-a`.

The catch is knowing *which* directory and account each dropped session was running under - a
reboot leaves no tmux to remind you. `ccx resumable` answers that by reading Claude Code's own
conversation history directly (`~/.claude/projects` for the default account, plus
`<CLAUDE_ACCOUNTS_DIR>/*/projects` for every `-a` account), newest first:

```sh
ccx resumable       # last 30 conversations, across every account
ccx resumable 100   # last 100
ccx resumable all   # everything
```

```
TIME              ACCOUNT      STATUS         NAME                 SESSION                                PATH
2026-08-15 19:51  -            resumable      -                    f1c49de2-4654-45d8-aaaf-cb2baf940bff   /home/me/claude-vps-guard
2026-08-15 19:51  acme         active (busy)  some-project-7d      44b6663b-7fa9-406c-9559-e57fe093752d   /home/me/some-project
```

`ACCOUNT` is `-` for the default account, matching the `ACCOUNT` column in `ccx ls`.

`STATUS` and `NAME` come from Claude Code's own `sessions/<pid>.json` lock file, which only exists
for the life of a running process - so `NAME` (a name Claude Code derives when it starts) is only
known while that process is up, and reads `-` for anything dormant on disk. A `pid` with a lock
file is checked for being alive before it counts as `active`; a crashed or `kill -9`'d process
leaves its lock file behind exactly like a live one, so the check is what actually tells the two
apart, not just the file's presence:

- **`active (busy|idle)`** already has a Claude Code process running - somewhere with a live PID,
  possibly in a tmux pane `ccx` never created (or in one from before a rename). Reattach to it
  rather than starting a second `--resume` of the same conversation; `ccx ls` finds the tmux side
  of it if the pane is still around.
- **`resumable`** exists only in Claude Code's history on disk. Pick a row and resume it with:

```sh
cd /home/me/some-project
ccx work -a acme -r   # drop '-a' for a '-' (default account) row
```

Or skip the `cd` and the account bookkeeping entirely and hand `ccx` the session id straight from the
`resumable` list:

```sh
ccx -c f1c49de2-4654-45d8-aaaf-cb2baf940bff
```

`-c`/`--continue <session-id>` looks the id up itself - directory, account, everything - and builds a
new tmux session there, named after the target directory (`claude-vps-guard`, deduped against
whatever tmux sessions already exist), running `claude --resume` for that exact conversation. Give it
an explicit name to control that instead (`ccx work -c <id>`), with the same caveat as `-a` and `-r`:
an existing tmux session of that name is reattached as-is, ignoring `-c`.

If the id turns out to be `active` rather than `resumable`, `-c` does not start a second, duplicate
conversation - it jumps straight to the tmux pane that already has it (found through the same
`sessions/<pid>.json` lock file `resumable` reads `STATUS` from), or says so if that process is not
reachable through tmux.

### Reopening everything in one sweep

tmux keeps the sessions alive when the terminal dies, but reattaching a dozen of them means opening
a dozen windows and typing a dozen commands. On macOS with [Ghostty](https://ghostty.org) 1.3 or
later (the version that added AppleScript support), `ccx up` does it in one go:

```sh
ccx up              # one tab per session, in a new Ghostty window
ccx up --windows    # a window per session instead (CCX_OPEN_MODE=windows makes it the default)
ccx up -n           # dry run: show what would be done
```

For each session on the list it either attaches to the tmux session if it is still running, or
recreates it with `claude --resume <id>` in its old directory and under its old account. Sessions
that already have a client attached are skipped, so it is safe to run twice. Each tab is the
tab title `ccx` sets to `<host>: <session>`.

The status bar of `ccx`'s tmux server starts with the machine name in a colour of its own, so a
session on another machine (over ssh) cannot be mistaken for a local one. The name is `hostname -s`
unless `CCX_HOST_LABEL` is set in `guard.conf`; `CCX_HOST_COLOR` overrides the colour. Right after
it comes the account the session runs as (`-a`), also in a colour of its own: the name of its
`CLAUDE_CONFIG_DIR`, or a grey `default` without one. Account colours are derived from the name, so
they are the same on every machine; `CCX_ACCOUNT_COLORS="acme=160 home=99"` overrides them.

Outside tmux, `ccx-statusline` shows the same name and colour in Claude Code's own status line,
followed by the account, model and directory. Add to `~/.claude/settings.json` (and each account's):

```json
"statusLine": {"type": "command", "command": "~/.local/bin/ccx-statusline"}
```

Last comes the weekly quota, when Claude Code reports one (claude.ai subscriptions, after the
session's first response):

```
week ████░┃░░░░░ 40% · pace 80%
```

The blocks are the quota used and the line is how far into the 7-day window you are. Pace is the
first divided by the second: here half the week is gone and 40% is used, so 80% of what the week so
far allows. Above 100% (yellow, red above 120%) the quota runs out before it resets.

Scripts can read the same figures, and those of the 5-hour window, in
`~/.cache/claude-vps-guard/quota/<account>.json`. The file is written when a session draws its status
line, so check `at` (Unix time) before trusting it.

The list comes from `ccx save`, which records every running session - name, account, working
directory and Claude Code conversation id - in `~/.cache/claude-vps-guard/ccx-sessions.tsv`. `ccx
up` saves first, so after Ghostty dies it can restore straight from the live tmux server. The
list matters when the server itself is gone, after a crash or a reboot: a save with no server
running keeps the previous list instead of overwriting it with nothing.

While a server is alive, every save rewrites the whole list, so a session you ended with `/exit`
drops out at the next save. To end sessions on purpose and bring them back later, save to a file of
your own first and restore from it:

```sh
ccx save ~/ccx-before-update.tsv
# ... end the sessions, update, reboot ...
ccx up --from ~/ccx-before-update.tsv
```

### Daily snapshots and the restart warning

The default list is rewritten on every save, so on its own it is only as good as the last minute.
Two things keep an earlier picture around:

- **Daily snapshots.** Every save also updates one file a day in
  `~/.cache/claude-vps-guard/snapshots/` holding every session seen that day (the newest row wins
  per name), so a session ended on purpose in the afternoon is still in the morning's picture.
  They are kept 30 days (`CCX_SNAPSHOT_KEEP_DAYS`). `ccx snapshots` lists them, and
  `ccx up --from 2026-10-16` restores from that day's file.
- **A copy of the list from before a restart.** The first session started after a reboot would make
  the next save rewrite the list with just that session, so the old list is copied to
  `snapshots/ccx-sessions.before-restart-<date>.tsv` before anything replaces it.

When you start a session from scratch after a restart, with nothing running and saved sessions that
are not, `ccx` stops and asks instead of silently going ahead:

```
ccx: this computer restarted after the session list was saved (2026-10-16 19:46),
     and 9 saved session(s) are not running:
       work                   acme      /home/me/some-project
       ...
     Starting a new session now replaces that list within a minute.
     A copy is kept in ~/.cache/claude-vps-guard/snapshots.
     [u] run ccx up and restore them   [c] continue with this session   [q] quit (default q):
```

`u` runs `ccx up`, `c` carries on with the session you asked for (the old list is copied first), and
Enter or `q` quits without starting anything. The question is only asked in a terminal, and only when
the list is older than the last boot; `ccx up` starts its own tabs with `--no-warn`, and
`CCX_WARN=never` turns the question off.

To keep the default list fresh without thinking about it, run `ccx save` on a schedule. On macOS a
launchd agent does it:

```xml
<!-- ~/Library/LaunchAgents/ccx-save.plist -->
<plist version="1.0"><dict>
  <key>Label</key><string>ccx-save</string>
  <key>ProgramArguments</key><array>
    <string>/Users/you/.local/bin/ccx</string><string>save</string>
  </array>
  <key>StartInterval</key><integer>60</integer>
  <key>RunAtLoad</key><true/>
</dict></plist>
```

```sh
launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/ccx-save.plist
```

When Ghostty is not running there is no terminal to type `ccx up` into, so wrap it in a tiny app
you can start from Spotlight or the Dock:

```sh
osacompile -o ~/Applications/ccx-up.app -e 'do shell script "$HOME/.local/bin/ccx up > $HOME/Library/Logs/ccx-up.log 2>&1 &"'
```

The first run asks macOS whether the app may control Ghostty (Automation permission).

`ccx up` is macOS and Ghostty only. `ccx save` and `ccx doctor` work wherever `ccx` does.

### One tmux server of its own

`ccx` runs its sessions on its own tmux server (socket `ccx`, override with `CCX_TMUX_SOCKET`)
rather than the shared default one. On macOS a long-lived default server can lose its access to
external volumes, and from then on every session it starts crashes at once with Claude Code's
`error: An unknown error occurred, possibly due to low max file descriptors`, whatever the
`ulimit`. See [docs/platforms.md](docs/platforms.md#macos-tmux-and-external-volumes) for the cause.
Sessions that are still on the default server keep working: `ccx ls` lists both (the `SERVER`
column) and `ccx <name>` and `ccx up` attach to them. `ccx doctor [directory]` tells you whether a
server can read a directory.

That server is also set up for scrolling back through long answers, which a stock tmux does not
allow: the mouse wheel and PgUp/PgDn work, and each pane keeps 50 000 lines of history instead of
2 000. In a normal pane the wheel and PgUp enter copy-mode (`q` or scrolling back to the bottom
leaves it); when Claude Code runs in alternate screen (`"tui": "fullscreen"`), or in `less` and
`vim`, they go to the program instead. With the mouse on, a plain drag selects in tmux; hold Option
(macOS) or Shift (most Linux terminals) to select in the terminal as before. `CCX_TMUX_SCROLL=off`
leaves the mouse and key bindings alone and `CCX_TMUX_HISTORY=0` the history limit, for when your
own `~/.tmux.conf` should decide. The larger history applies to panes created after it is set.

### Starting a session behind a proxy

`ccx <name> --proxy` adds the variables in `CCX_PROXY_ENV` to the new session's environment. Set it
in `guard.conf`, as `NAME=value` pairs separated by spaces:

```bash
CCX_PROXY_ENV="HTTPS_PROXY=http://127.0.0.1:3128 HTTP_PROXY=http://127.0.0.1:3128"
```

It works in tmux and with `--hc`, and only when the session starts: one that already runs is attached
unchanged, and ccx says so. `ccx up` recreates sessions without it. If `CCX_PROXY_ENV` is not set, or
the option is misspelt, nothing is started.

The variables are all ccx sets. Claude Code and most command line tools follow them, but a program
that ignores them still connects directly, so use a firewall when the traffic *must* take the proxy.
Keep passwords out of `CCX_PROXY_ENV`: they would be visible in the process list.

In a Herdr Core terminal `--proxy` is on by itself once `CCX_PROXY_ENV` is set, and ccx says so when it
starts the session. `--no-proxy` turns it off for that call.

### Herdr Core instead of tmux

Run in a Herdr Core terminal, such as a tab in the Herdr app, `ccx <name>` starts the session there
without `--hc`. `ccx <name> --tmux` uses tmux for that call, and `CCX_BACKEND=tmux` does for every call. A
session of that name that already runs in tmux is attached there instead of being started again.

`ccx <name> --hc` (or `CCX_BACKEND=hc` for every call) starts the session as a terminal in
[Herdr Core](https://herdr.dev) (`hc`) instead of on ccx's tmux server, so the Herdr apps, the iOS
app among them, can watch and take it over. `-a`, auto-resume, `--fresh`, `-r` and `-c` work as
with tmux, and a live hc terminal of that name is attached instead of starting another (from a
script, or ssh without a terminal, ccx prints the `hc attach` line instead). Once attached, Herdr Core
shows nothing of its own, so ccx first says that the session runs there and which key detaches it.
Herdr Core's detach key is `ctrl+\`, which a Swedish or other non-US Mac keyboard cannot type; set
another in `~/.config/herdr-core/config.toml`, for example `detach_key = "ctrl+q"` (only ctrl chords
are accepted, and `ctrl+_` is Claude Code's undo). The account and `PATH`
are handed to the terminal explicitly, because it starts from the Herdr Core server's environment.

The Herdr app only shows terminals that belong to one of its spaces, so a new session is put in a
tab of its own in the space of the terminal ccx is run in, read from that terminal's label in Herdr
Core, which also works when the app runs on another machine. Outside one, it goes in the app's
first space. `CCX_HC_SPACE` picks another space by name or id, and
`CCX_HC_SPACE=none` leaves the session out of the app (`hc ls` still lists it). Closing the tab,
pane or space in the app ends the session; detach instead. A session started from inside another hc
terminal is independent of it (`--no-parent`) and keeps running when that terminal ends. Run in a
tab of the app, a new session takes over that tab and its shell closes, so the tab closes too when
Claude Code ends. If the shell has jobs running, or the session already has a tab of its own, the
shell is kept and the app goes to the session's tab. The tab is named after the session, unless you
have named it yourself. Without the app or any space, nothing
changes.

hc names allow only `a-z 0-9 - _`, at most 32 characters, so `Work.Site` becomes `work-site` and
ccx says so. `ccx save` lists hc sessions too, with a sixth column `hc`, and `ccx up` attaches to
them (hc cannot tell whether a window already shows one, so a tab is always opened) or, after a
crash or restart, recreates them in Herdr Core with their conversation. `/clear` and `/resume`
inside an hc session are followed like in tmux: Claude Code's lock file carries its pid, which is
the program of the hc terminal. `ccx -c <id>` and auto-resume attach to the hc terminal when the
conversation already runs there. `ccx ls` and `ccx doctor` read tmux only; use `hc ls`. `ccx save`
and `ccx up` take no `--hc`, so with `CCX_BACKEND=hc` in your environment run them as
`CCX_BACKEND=tmux ccx up`; they still cover the hc sessions. ccx asks
Herdr Core only when a core is already running (a `herdr-core hold` process), so neither a ccx call
nor the minute save job ever starts one.

On macOS, start the Herdr Core server locally (`hc server start` in a terminal on the machine),
not over ssh: a server started over ssh cannot reach the login keychain, and Claude Code then
starts logged out. Herdr Core keeps its state in `~/.local/state/herdr-core`; if that is on an
external volume, launchd refuses the service (exit 78) and the server only lives as long as the
terminal that started it.

## Configuration

Everything lives in `~/.config/claude-vps-guard/guard.conf`; environment variables override it.
See [`config/guard.conf.example`](config/guard.conf.example) for the annotated defaults.

| Setting | Default | Meaning |
| --- | --- | --- |
| `INTERVAL` | `10` | Seconds between checks. |
| `FLOOR_MB` | `900` | Pause the largest candidate below this much available memory. |
| `CRIT_MB` | `450` | Emergency: pause up to three at once. |
| `PROC_HARD_MB` | `2800` | Pause any single process above this, regardless of free memory. |
| `SWAP_FLOOR_MB` | `400` | Treat low free swap as pressure, when swap exists. Linux only, see below. |
| `CLAUDE_MEMORY_MAX` | `3G` | Per-session cap (Linux only). |
| `CLAUDE_ACCOUNTS_DIR` | `~/.claude-accounts` | Where `ccx -a <account>` keeps per-account config dirs. |
| `DRY_RUN` | `0` | `1` logs intended actions without pausing or notifying. |
| `CAND_RE` | see example | Command names eligible for pausing. |
| `NOTIFY_COOLDOWN` | `60` | Minimum seconds between alerts. |
| `NOTIFY_CMD` | unset | Command for alerts, see [Alerts](#alerts). |
| `CCX_PROXY_ENV` | unset | What `ccx --proxy` adds to a session's environment. |
| `CCX_HOST_LABEL`, `CCX_HOST_COLOR` | `hostname -s`, derived | Machine name and colour in the status bar. |
| `CCX_ACCOUNT_COLORS` | derived | Account colours, as `name=colour` pairs. |
| `CCX_TMUX_SCROLL`, `CCX_TMUX_HISTORY` | `on`, `50000` | Mouse and PgUp/PgDn scrolling, and lines kept per pane. |

These are set in the environment of the shell you call `ccx` from:

| Variable | Default | Meaning |
| --- | --- | --- |
| `CCX_BACKEND` | `hc` in a Herdr Core terminal, else `tmux` | `hc` starts every session in Herdr Core, `tmux` every session in tmux. |
| `CCX_HC_SPACE` | the caller's, else the first | Space in the Herdr app for new sessions, `none` to leave them out. |
| `CCX_AUTO_RESUME` | `1` | `0` starts a blank conversation unless told otherwise. |
| `CCX_OPEN_MODE` | `tabs` | `windows` makes `ccx up` open a window per session. |
| `CCX_SNAPSHOT_KEEP_DAYS` | `30` | Days the daily snapshots are kept. |
| `CCX_WARN` | `boot` | `never` turns off the question after a restart. |
| `CCX_TMUX_SOCKET` | `ccx` | Name of ccx's own tmux server. |

The defaults are sized for a small VPS. On a machine with more RAM, scale the thresholds up:
on a 32G workstation something like `FLOOR_MB=2048`, `CRIT_MB=1024`, `PROC_HARD_MB=8192`.
`claude-guard restart` picks up the new values.

**`SWAP_FLOOR_MB` does nothing on macOS; the swap rule is disabled there.** macOS grows its swap
file on demand, so free swap stays inside a narrow band instead of falling under pressure, and any
floor at or above that band would make the rule permanently true, freezing a process every tick
with plenty of RAM free. Measured before it was disabled: `SWAP_FLOOR_MB=1024` on a 16G Mac
produced 4453 spurious pauses, all logged as `low-mem`, some with 8G available. The value is now
forced to `0` on macOS, and a value set anyway is reported as ignored rather than dropped
silently. On Linux the setting works as intended and the default is fine. Details in
[docs/platforms.md](docs/platforms.md).

Tune on a quiet machine with `DRY_RUN=1` first:

```sh
DRY_RUN=1 MAX_TICKS=5 ~/.local/share/claude-vps-guard/bin/claude-memwatch
claude-guard log
```

### Alerts

Every pause is written to `~/.cache/claude-vps-guard/logs/memwatch.log`. For alerts that reach
you elsewhere, either configure the bundled SMTP sender (copy `config/mail.env.example` to
`~/.config/claude-vps-guard/mail.env`, `chmod 600`), or point `NOTIFY_CMD` at any command that
takes a subject argument and a body on stdin:

```sh
NOTIFY_CMD="$HOME/bin/webhook-alert.sh"
```

An alert holds the first 80 characters of each paused command line. `SMTP_SECURITY` is `starttls`
(default), `ssl` or `none`; `none` sends the password unencrypted, and any other value is refused.

## Security

**What it protects against:** one process of yours using up the machine's memory. The cap is
enforced by the kernel on Linux; the watchdog acts on your own processes only. Nothing runs as root.

**What it does not do:** limit what Claude Code may read, write, run or connect to. Accounts (`-a`)
separate logins, not access: every session runs as you and can read the other accounts' files.

**What it stores:** no passwords or tokens of its own, apart from `mail.env` if you fill it in.
`~/.cache/claude-vps-guard` holds session names, directories, conversation ids and, for paused
processes, full command lines, which can include a prompt given to `claude -p`. That directory and
`~/.config/claude-vps-guard` are readable by you only (since 1.13.1, applied by the installer).

**What it trusts:** `guard.conf` is shell code that every command runs, so keep it writable by you
only. Session lists given to `ccx up --from` are checked row by row, but a list still decides which
directories and conversations are opened.

The tests run in throwaway homes and tmux servers and never touch your sessions:

```sh
for t in tests/*.sh; do bash "$t"; done
```

Found a vulnerability? Open an [issue](https://github.com/bolstad/claude-vps-guard/issues) that says so
without the details, and you will get a way to send them.

## Platform differences

macOS has no per-process equivalent of cgroup memory limits, so sessions there start uncapped and
the watchdog is the only guard. Details in [docs/platforms.md](docs/platforms.md).

## License

MIT. See [LICENSE](LICENSE).
