# Changelog

All notable changes to this project are documented here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and the project uses
[semantic versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [1.16.2] - 2026-12-27

### Fixed

- With several sessions on one account, an idle one overwrote the quota file with the figures of its
  last response. A lower figure for the same week, or one from an earlier week, is now ignored.

## [1.16.1] - 2026-12-27

### Security

- When the state directory did not exist yet, the quota file of 1.16.0 created it readable by other
  users on the machine. It is now created for the owner only, as everywhere else.

## [1.16.0] - 2026-12-27

### Added

- `ccx-statusline` keeps the weekly and 5-hour quota it was handed in
  `~/.cache/claude-vps-guard/quota/<account>.json`, with the time they were seen, so a script can
  pace itself on what the status line shows.

## [1.15.2] - 2026-12-26

### Fixed

- After Herdr Core was restarted from inside a tmux session, every new terminal inherited `TMUX`, so
  ccx in a Herdr tab took itself to be in tmux: sessions started in tmux instead of Herdr Core, and
  their tabs kept a number for a name. ccx now ignores a `TMUX` that is not its own.
- A session started in Herdr Core no longer inherits the variables of the Claude Code session the
  core happened to be restarted from.
- A tmux session attached in a tab of the Herdr app (`--tmux`, or already running) names that tab.

## [1.15.1] - 2026-12-21

### Fixed

- A session started from a tab in the Herdr app landed in the app's first space when the app ran on
  another machine (viewing this machine's Herdr Core remotely), because `herdr-app` here could not
  find the tab. ccx now uses the space label of the hc terminal it is run in, if the app still has
  that space, before falling back to the first.

## [1.15.0] - 2026-12-13

### Changed

- Run in a Herdr Core terminal (a tab in the Herdr app), ccx starts the session there without `--hc`,
  and behind the proxy without `--proxy` when `CCX_PROXY_ENV` is set. Sessions that already run,
  in tmux too, are attached as they are. Inside tmux nothing changes.

### Added

- `--tmux` and `--no-proxy` turn those defaults off for one call. `CCX_BACKEND=tmux` keeps every
  session in tmux.

## [1.14.0] - 2026-12-13

### Added

- `ccx-statusline` shows the weekly quota against the time gone of the 7-day window, as a bar with a
  marker for now, and the pace: the share of the quota the week so far allows that is already used.

## [1.13.1] - 2026-12-12

Security audit of 1.13.0. No remote attack was found; the fixes are about odd input, misspelt options
and shared machines. Re-run `./install.sh` to get them, including the stricter file modes.

### Security

- `install.sh` and `uninstall.sh` deleted `bin` and `lib` under `PREFIX` (uninstall: all of `PREFIX`)
  whatever else was there, so `PREFIX=/usr/local` or `PREFIX=~/.local` removed other programs. They
  now refuse when the directories hold anything that is not ours, and `PURGE=1` only deletes config
  and state directories named after the project.
- An option ccx does not know is refused. `ccx work --porxy` used to start the session without the
  proxy and without a word. `--proxy` on a command it has no effect on (`up`, `ls`) is refused too,
  and attaching to a conversation that already runs elsewhere now says that `--proxy` changed nothing.
- `claude-guard resume|kill` accept one process id only. `kill -1` meant every process you own.
  `kill all` leaves a process alone that is no longer paused, since its id may have been reused.
- An account name with a quote in it, or such a path in `CLAUDE_CONFIG_DIR`, could run as shell code
  when the tmux session was created.
- `-a` takes a name, not a path: `-a ..` ran Claude Code with your home directory as its config.
- `ccx up --from` skips rows with control characters, option-like names or invalid accounts and ids;
  the command is typed into a shell, where a control character could end it early.
- The mailer refuses an unknown `SMTP_SECURITY` (such as `tls`) instead of sending the password
  unencrypted.
- The config and state directories are readable by you only, since they hold directories, command
  lines and alert settings.

### Fixed

- `ccx <name> -a`, `-c` or `--from` without a value hung at full CPU.
- A session resumed in a directory with `#(` or `#{` in its name started in the home directory.
- The README's `ccx up` app logged to a fixed name in the shared `/tmp`.

### Changed

- The README starts with what the tools are used for, lists every setting and has a Security section.

### Added

- `tests/test_security.sh`.

## [1.13.0] - 2026-12-12

### Added

- `ccx <name> --proxy` starts the session with the variables in `CCX_PROXY_ENV` (`guard.conf`) in
  its environment, for example `HTTPS_PROXY`, in tmux and with `--hc`. Without `CCX_PROXY_ENV` it is
  refused instead of starting a session that bypasses the proxy. A session that is already running
  is attached unchanged, and ccx says so.

## [1.12.1] - 2026-12-12

### Fixed

- `ccx <name> --hc` took a live Herdr Core session for a finished one while it had sub-agents
  running, and tried to start another instead of attaching.

## [1.12.0] - 2026-12-12

### Added

- `ccx <name> --hc` names the session's tab in the Herdr app after the session, also when it goes or
  attaches to one that is already live. A tab you have named yourself keeps its name.

## [1.11.0] - 2026-12-12

### Changed

- `ccx <name> --hc` typed in a tab of the Herdr app starts a new session in that tab, in place of
  the shell, instead of in a tab of its own. The shell is kept, and the app goes to the session's
  own tab as in 1.10.2, when the shell has jobs running, `CCX_HC_SPACE` is set, or the session is
  already live.

## [1.10.2] - 2026-12-12

### Fixed

- `ccx <name> --hc` in a tab of the Herdr app showed the session twice: in the tab of its own and
  attached in the current tab. ccx now goes to the session's tab and leaves the current one to its
  shell. A session without a tab (`CCX_HC_SPACE=none`) is attached as before.

## [1.10.1] - 2026-12-12

### Fixed

- `ccx <name> --hc` from inside another Herdr Core terminal no longer makes the new session a child
  of that terminal, which ended the session when the parent's program ended.

## [1.10.0] - 2026-12-12

### Added

- `ccx <name> --hc` puts a new session in the Herdr app's first space (`herdr.space` label), so the
  app shows it in a tab of its own. Before, the session ran but the app hid it. `CCX_HC_SPACE`
  picks another space by name or id, and `CCX_HC_SPACE=none` leaves the session out. Without the
  app, spaces or a core that stores documents, sessions start unlabelled as before. Note that
  closing the tab, pane or space in the app ends the session.

## [1.9.0] - 2026-12-10

### Added

- `ccx save` lists Herdr Core sessions too, with a sixth column `hc`, and `ccx up` brings them back:
  a live one is attached through `ccx <name> --hc`, a gone one (crash, restart) is recreated in
  Herdr Core with `-c <id> --hc`.
- The name registry follows `/clear` and `/resume` inside Herdr Core sessions. Claude Code's lock
  file has no tmux field there, so it is matched by pid to the program of an hc terminal.
- `ccx -c <id>` and auto-resume attach to the Herdr Core terminal when the conversation already
  runs there, instead of refusing or starting a second one.

### Changed

- ccx asks Herdr Core only when a core is already running (a `herdr-core hold` process), so neither
  a ccx call nor the minute save job ever starts one as a side effect.

## [1.8.1] - 2026-12-10

### Changed

- `ccx --hc` in a terminal says that the session runs in Herdr Core and which key detaches it
  (read from `detach_key` in Herdr Core's `config.toml`, default `ctrl+\`), since Herdr Core shows
  nothing of its own once attached. After a detach it says the session is still running and how to
  get back in. `CCX_HC_PAUSE=0` skips the one-second pause after the first line.

## [1.8.0] - 2026-12-10

### Added

- `ccx <name> --hc` (or `CCX_BACKEND=hc`) runs the session as a terminal in Herdr Core (`hc`)
  instead of tmux, so the Herdr apps (iOS among them) can follow and take it over. Account,
  auto-resume, `--fresh`, `-r` and `-c` work as with tmux; a live hc terminal of that name is
  attached instead of starting another. The account and `PATH` are handed to the terminal
  explicitly, since it starts from the core's environment. Names are rewritten to what hc allows
  (`a-z 0-9 - _`, at most 32). `ccx ls`, `save`, `up` and `doctor` stay tmux-only, and the
  tmux-only commands refuse `--hc`.
- `tests/test_ccx_hc.sh`, with a fake `hc`.

## [1.7.0] - 2026-11-07

### Added

- Auto-resume. `ccx <name> -a <account>` with no tmux session of that name resumes the
  conversation that name last ran under that account, in its directory, instead of starting a
  blank one (without `-a`, under whichever account it ran). ccx keeps a registry,
  `ccx-names.tsv` in the state directory: a new session gets its id up front through
  `claude --session-id <uuid>`, and every `ccx` call also records the conversations live in tmux
  right now, from Claude Code's lock files, so `/clear` and `/resume` inside a session are
  followed. The ten newest ids per name and account are kept, so a blank session that never got a
  message does not hide the one before it. A conversation already open in another tmux pane is
  attached; a missing conversation file gives a blank one. The saved session lists and snapshots
  are searched too. `--fresh`/`-f` or `CCX_AUTO_RESUME=0` turns it off.
- `tests/test_ccx_autoresume.sh`, on a real tmux with throwaway sockets and a fake `claude`.

## [1.6.1] - 2026-10-24

### Fixed
- `ccx-statusline` no longer repeats the machine name and account inside a ccx tmux session,
  where the tmux status bar already shows both. The machine is left out when tmux's
  `status-left` carries `CCX_HOST_LABEL`, the account when the session has `@ccx_account`.
  Outside tmux, and in tmux sessions ccx did not set up, both are still shown.
  Tested in `tests/test_ccx_statusline.sh`.

## [1.6.0] - 2026-10-23

### Added

- The account next to the machine name. The `ccx` tmux status bar and `ccx-statusline` show which
  account a session runs as (the `CLAUDE_CONFIG_DIR` name, or a grey `default`), each account in a
  colour derived from its name. `CCX_ACCOUNT_COLORS="name=colour ..."` in `guard.conf` overrides
  the colours. Running sessions get the label the next time `ccx` attaches to the server.

## [1.5.0] - 2026-10-22

### Added

- `ccx <name> -a <account>` asks before creating an account that does not exist yet. It lists the
  existing accounts under `CLAUDE_ACCOUNTS_DIR` and creates the new directory only after a `y`; a
  typo such as `carnabhy` for `carnaby` used to create a new, empty account without a word and
  start a fresh login in it. Not interactive: nothing is started unless `--new-account` is given.
  Reattaching to a running session is unaffected.

### Fixed

- `ccx -c <session-id>` resumes under the account the conversation belongs to. An inherited
  `CLAUDE_CONFIG_DIR` (inside tmux: the server's global environment) won over the account `-c`
  looked up, so Claude Code found no conversation and the pane closed at once.
- An explicit `-a` now wins over an inherited `CLAUDE_CONFIG_DIR`. Inside a `ccx` session that
  variable is always set, so `ccx other -a <account>` started from there quietly ran under the
  calling session's account.

## [1.4.0] - 2026-10-19

### Added

- Scrolling in `ccx` sessions. `ccx`'s own tmux server now has the mouse on, PgUp/PgDn bound and
  50 000 lines of history per pane, where stock tmux has the mouse off and 2 000 lines, so neither
  the wheel nor PgUp reached Claude Code's earlier output. In a normal pane the wheel and PgUp enter
  copy-mode; in alternate screen (Claude Code's `"tui": "fullscreen"`, `less`, `vim`) they go to
  the program. The history limit is set before the session's first pane is created, so it applies
  to new sessions straight away. `CCX_TMUX_SCROLL=off` and `CCX_TMUX_HISTORY=0` opt out. The
  shared default server is left alone.

## [1.3.0] - 2026-10-19

### Added

- The machine name in the tmux status bar and window titles. `ccx` puts `CCX_HOST_LABEL` (default
  `hostname -s`) first in `status-left` of its own tmux server, in a colour derived from the label
  (or `CCX_HOST_COLOR`), and titles windows `<host>: <session>`, so a session reached over ssh can
  no longer be mistaken for a local one. Set the label in `guard.conf` when the hostname is not
  what you call the machine. Applied when a session is created or attached on the `ccx` server; the
  shared default server is left alone.
- `ccx-statusline`, a status line for Claude Code that shows the same machine name and colour
  outside tmux too (plain terminal, ssh, IDE), followed by the model and directory. Linked into
  `~/.local/bin` by the installer; enable it with
  `"statusLine": {"type": "command", "command": "~/.local/bin/ccx-statusline"}` in `settings.json`.

## [1.2.0] - 2026-10-17

### Added

- `ccx --version` (`-V`): print the version of the installed copy. The version is a constant in
  `bin/ccx`, bumped together with the changelog on each release, because `git describe` only works
  inside a clone and an installed copy could not otherwise tell which version it is. Copies older
  than 1.2.0 do not recognise the flag.
- Daily snapshots of the session list in `~/.cache/claude-vps-guard/snapshots/`, one file a day
  holding every session seen that day (newest row wins per name), pruned after 30 days
  (`CCX_SNAPSHOT_KEEP_DAYS`). `ccx snapshots` lists them and `ccx up --from YYYY-MM-DD` restores from
  a day's file.
- The list from before a restart is copied to `snapshots/ccx-sessions.before-restart-<date>.tsv`
  before the first save after the restart replaces it.
- A warning before a session is started from scratch after a restart. If the saved list is older
  than the last boot, nothing is running and saved sessions are not, `ccx` asks whether to run
  `ccx up`, continue, or quit (default). Only in a terminal and only after a restart; `ccx up` passes
  `--no-warn` to its own tabs, and `CCX_WARN=never` disables it.

### Fixed

- `ccx save` replaced `<list>.prev` on every run, because the timestamp column differs each time, so
  `.prev` was only ever the list from a minute ago. It now changes only when the sessions do.

## [1.1.1] - 2026-10-16

### Fixed

- The directory probe behind `ccx doctor` and the pre-flight check before creating a session put the
  path inside single quotes in a shell command, so a directory with an apostrophe in its name (or
  anything else a quote can break out of) was reported as "NO ACCESS" even though it was readable,
  and the stray quote was interpreted by the shell. The path is now quoted properly. `sq()`, the
  quoting helper, is written so that it also works on the bash 3.2 that ships with macOS, which
  mangles the backslashes of the usual inline form.
- The same probe passes the command through `tmux run-shell`, which expands tmux formats in its
  argument, so a `#(command)` in a directory name was run by tmux itself. `#` is now escaped as
  `##` (tmux's own escape for a literal `#`). `new-session -c` and `-s` do not run commands from
  formats and needed no change.

## [1.1.0] - 2026-10-16

### Added

- `ccx up [--windows] [-n]`: reopen every session in one sweep on macOS with Ghostty 1.3 or later,
  which exposes AppleScript. One tab per session in a new window (`--windows` for a window each,
  `CCX_OPEN_MODE=windows` to make that the default, `-n` to only print the plan). A session that
  is still running in tmux is attached to; a lost one is recreated with `claude --resume <id>` in
  its old directory and account; sessions that already have a client attached are skipped.
  Every tab runs `ccx` itself through the user's own shell (`exec ccx ...` as initial input), so
  the tmux server is born inside Ghostty and inherits its access to external volumes, and the tab
  closes when `ccx` ends.
- `ccx save [file]`: record every running session - name, account, working directory and Claude
  Code conversation id - in `~/.cache/claude-vps-guard/ccx-sessions.tsv`, or in `<file>`. With a
  server alive the whole list is rewritten; with no server running the previous list is kept, which
  is the list needed after a crash or reboot. Quiet unless run in a terminal, so it suits a
  scheduled job.
- `ccx up --from <file>`: restore from a list saved earlier, for ending sessions on purpose while a
  save job keeps rewriting the default list.
- `ccx doctor [directory]`: report whether each tmux server can read a directory.
- `docs/platforms.md`: why a long-lived tmux server can lose access to external volumes on macOS,
  and why that shows up as a misleading "low max file descriptors" crash.
- `docs/blog.html`: a longer write-up, "Built to survive the machine it runs on", covering the
  problem, the two layers of protection, and the use cases the tool was actually built for. Linked
  from the README; served as a static page by GitHub Pages alongside the README-as-index site.
- `docs/platforms.md`: documented why the per-session cap disables swap (`MemorySwapMax=0`) rather
  than just capping RAM - without it, hitting `MemoryMax` triggers reclaim-via-swap before any OOM
  kill, which turns a contained memory limit into host-wide disk I/O contention while the session
  thrashes, and can exhaust the swap headroom the watchdog's own `SWAP_FLOOR_MB` rule depends on.
- `ccx -c`/`--continue <session-id>`: the one-step version of `ccx resumable` + `ccx <name> -a
  <account> -r`. Looks up which directory and account a specific session id belongs to (across
  every account, same lookup `resumable` uses) and builds a new tmux session there running `claude
  --resume <session-id>`, named after the target directory and deduped against whatever tmux
  sessions already exist so several `-c` calls in a row do not pile into the same session. If that
  id is already `active` rather than `resumable`, it does not start a duplicate conversation -
  it jumps straight to the tmux pane already holding it (via the `tmux` target Claude Code records
  in `sessions/<pid>.json` when launched inside one), or reports the live pid if that pane is not
  reachable through tmux. An explicit name (`ccx work -c <id>`) reattaches to an existing tmux
  session of that name first, same as `-a` and `-r`.
- `ccx resumable [N|all]`: list Claude Code conversations you can resume, newest first, across
  the default account *and* every `-a` account under `CLAUDE_ACCOUNTS_DIR`. Reads each session's
  own recorded working directory instead of decoding it back out of the encoded project directory
  name, which is ambiguous the moment a real path contains a dash (`~/.claude/projects` turns every
  `/` into `-`). Pairs with `ccx <name> -a <account> -r`: this finds which directory and account a
  dropped session needs, that one rebuilds it. Solves the same problem as `-r` above, one level up -
  `-r` resumes a session once you already know where it lived; `resumable` is how you find that out
  after a reboot wipes every tmux session at once. Each row also reports `STATUS` and `NAME`,
  cross-checked against Claude Code's own `sessions/<pid>.json` lock files: `active (busy|idle)`
  when a live process still holds that conversation (a `kill -0` check on the recorded pid, since a
  crashed process leaves its lock file behind looking identical to a running one), `resumable` when
  it only exists on disk. `NAME` is the name Claude Code derives for a run and only exists while
  that process is up, so it reads `-` for anything not currently active.
- `ccx <name> -r`/`--resume`: build the same tmux session, memory cap and
  account as usual, but hand Claude Code `--resume` instead of starting a
  blank conversation. For picking sessions back up after a reboot wipes tmux
  but leaves Claude Code's own conversation history on disk. Only takes
  effect when a new session is actually created; reattaching to a session
  that is still running ignores it, same as `-a`.

### Changed

- **`ccx` now runs its sessions on its own tmux server** (socket `ccx`, `CCX_TMUX_SOCKET` to
  override) instead of the shared default one, so a default server that has lost its macOS
  permissions can no longer take new sessions down with it. Sessions that are still on the default
  server keep working: `ccx ls` lists both servers with a new `SERVER` column, and `ccx <name>`,
  `ccx -c <id>` and `ccx up` find them there (`CCX_LEGACY_SOCKET` to override, mainly for tests).
  Upgrading needs no action; existing sessions simply live on until they end.
- New sessions are created detached and then attached, and the tmux server sets the window title to
  the session name, so several Ghostty windows or tabs can be told apart.
- `ccx` puts `~/.local/bin`, `/opt/homebrew/bin` and `/usr/local/bin` on `PATH` itself, so it also
  works from launchd jobs and AppleScript-launched windows that start with a minimal `PATH`.

### Fixed

- Before creating a session `ccx` now checks that the tmux server can read the target directory. If
  it cannot, it says so and what to do, instead of letting Claude Code crash with the misleading
  `low max file descriptors` message.
- **`make install` built a stale copy of the installer instead of running it.**
  With no makefile in the tree, the target `install` matched make's built-in
  `%: %.sh` rule, whose recipe is `cat $< >$@` followed by `chmod a+x $@`. The
  result was an executable file named `install`, byte-identical to `install.sh`
  at that moment and silently out of date from the next edit onwards, sitting in
  the repository root looking exactly like a real installer. Added a makefile
  with phony `install`, `uninstall` and `help` targets, so `make install` runs
  the installer. Environment variables such as `NO_SERVICE=1` and `PREFIX` pass
  through unchanged.

## [1.0.0] - 2026-08-04

First tagged release. Everything below was developed between 2026-07-18 and
2026-08-04 and is bundled here as the initial version.

### Added

- `ccx`: start or reattach to a named tmux session running Claude Code, memory
  capped where the platform allows it. Several names give several parallel
  sessions, and a dropped connection becomes a reattach rather than lost work.
- `ccx ls`: list Claude sessions with memory used, windows, account and creation
  time per session.
- `claude-guard`: inspect the watchdog, list and release paused processes,
  control the service.
- `claude-memwatch`: user service that samples available memory every 10 seconds
  and `SIGSTOP`s the largest candidate before the system reaches OOM. Only
  processes matching a whitelist can be paused; sshd, tmux and the shell never
  match, and the watchdog never pauses itself.
- Per-session memory cap on Linux via a systemd scope with `MemoryMax`, so a
  runaway session is OOM killed inside its own cgroup instead of taking the host
  with it.
- Multi-account support: `ccx <name> -a <account>` points that session's Claude
  Code at its own config directory (`~/.claude-accounts/<account>` by default),
  so several Anthropic accounts stay logged in side by side without
  re-authenticating. The account is recorded in the tmux session's own
  environment, so a plain `ccx <name>` reattaches with the same account.
- `install.sh` and `uninstall.sh`, with `PREFIX`, `BINDIR`, `CC_COMMAND_NAME`
  and `NO_SERVICE` as knobs. Service registration through systemd on Linux and
  launchd on macOS.
- Optional alerts: a bundled SMTP sender, or any command given as `NOTIFY_CMD`.
- `docs/platforms.md` covering the Linux and macOS differences, and the README
  published as a GitHub Pages site.

### Fixed

- **`-a <account>` was silently ignored whenever a tmux server was already
  running.** A new tmux session does not inherit the calling shell's
  environment: it starts from the tmux *server's* environment, refreshed only
  for the variables listed in `update-environment`. `CLAUDE_CONFIG_DIR` is not
  one of those, so exporting it before `new-session` reached the session only
  when that same call also happened to start the server. On any host with a
  session already up, every later `ccx <name> -a <account>` quietly ran under
  whichever account the server was started with. The variable is now handed to
  the command explicitly with `env(1)` and recorded with `tmux set-environment`,
  which also makes the `ACCOUNT` column in `ccx ls` report the real account
  instead of `-`.
- Candidate matching on macOS: read the untruncated `comm` and recognise
  framework Python, which the truncated name missed.
- Reinstalling over a running watchdog restarts the service instead of relying
  on `systemctl enable --now`, which does nothing when the unit is already
  running and would otherwise leave the old code in memory under a unit file
  claiming otherwise.
- `claude-guard`'s help block derives where it ends rather than hardcoding a
  line number.

### Changed

- The session command is named `ccx`, not the shorter `cc`, because `cc` is the
  traditional name of the C compiler: shadowing it in a directory ahead of
  `/usr/bin` on `PATH` would send builds to tmux. `CC_COMMAND_NAME=cc` opts into
  the short name anyway, and the installer warns when the chosen name already
  resolves elsewhere.
- **`SWAP_FLOOR_MB` is forced to `0` on macOS and the swap rule is disabled
  there.** macOS grows its swap file on demand, so free swap stays inside a
  narrow band instead of falling under pressure. Any floor at or above that band
  makes the rule permanently true. Measured before it was disabled:
  `SWAP_FLOOR_MB=1024` on a 16G Mac produced 4453 spurious pauses, all logged as
  `low-mem`, some with 8G still available. A value set anyway is now reported as
  ignored rather than dropped silently. The setting works as intended on Linux.

[Unreleased]: https://github.com/bolstad/claude-vps-guard/compare/v1.15.0...HEAD
[1.15.0]: https://github.com/bolstad/claude-vps-guard/compare/v1.14.0...v1.15.0
[1.14.0]: https://github.com/bolstad/claude-vps-guard/compare/v1.13.1...v1.14.0
[1.13.1]: https://github.com/bolstad/claude-vps-guard/compare/v1.13.0...v1.13.1
[1.13.0]: https://github.com/bolstad/claude-vps-guard/compare/v1.12.1...v1.13.0
[1.12.1]: https://github.com/bolstad/claude-vps-guard/compare/v1.12.0...v1.12.1
[1.12.0]: https://github.com/bolstad/claude-vps-guard/compare/v1.11.0...v1.12.0
[1.11.0]: https://github.com/bolstad/claude-vps-guard/compare/v1.10.2...v1.11.0
[1.10.2]: https://github.com/bolstad/claude-vps-guard/compare/v1.10.1...v1.10.2
[1.10.1]: https://github.com/bolstad/claude-vps-guard/compare/v1.10.0...v1.10.1
[1.10.0]: https://github.com/bolstad/claude-vps-guard/compare/v1.9.0...v1.10.0
[1.9.0]: https://github.com/bolstad/claude-vps-guard/compare/v1.8.1...v1.9.0
[1.8.1]: https://github.com/bolstad/claude-vps-guard/compare/v1.8.0...v1.8.1
[1.8.0]: https://github.com/bolstad/claude-vps-guard/compare/v1.7.0...v1.8.0
[1.7.0]: https://github.com/bolstad/claude-vps-guard/compare/v1.6.1...v1.7.0
[1.6.1]: https://github.com/bolstad/claude-vps-guard/compare/v1.6.0...v1.6.1
[1.6.0]: https://github.com/bolstad/claude-vps-guard/compare/v1.5.0...v1.6.0
[1.5.0]: https://github.com/bolstad/claude-vps-guard/compare/v1.4.0...v1.5.0
[1.4.0]: https://github.com/bolstad/claude-vps-guard/compare/v1.3.0...v1.4.0
[1.3.0]: https://github.com/bolstad/claude-vps-guard/compare/v1.2.0...v1.3.0
[1.2.0]: https://github.com/bolstad/claude-vps-guard/compare/v1.1.1...v1.2.0
[1.1.1]: https://github.com/bolstad/claude-vps-guard/compare/v1.1.0...v1.1.1
[1.1.0]: https://github.com/bolstad/claude-vps-guard/compare/v1.0.0...v1.1.0
[1.0.0]: https://github.com/bolstad/claude-vps-guard/releases/tag/v1.0.0
