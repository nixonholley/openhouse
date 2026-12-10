# openhouse

An OpenCode plugin that runs a software task with a team of OpenCode sessions in kitty: an orchestrator, the agents the task needs, reviews and gates before anything lands, context rotation, unattended overnight runs, and cleanup afterwards. A hub tab in your work folder hands each task to its project's orchestrator and carries your words both ways.

Skills are instructions; every mechanical action is a tested bash executable in `bin/`.

Ask the assistant to customise anything: roles, rules, skills' behaviour, options. The one exception is loosening delegate (away) mode, which takes one sudo paste from you. See [Customise openhouse](docs/customise.md#customise-openhouse).

## Delegate mode

The default is relay mode: every start, wake and answer waits for you. Delegate mode is the mode the hub runs while you are away: it decides internal work inside your projects and keeps the teams running, and it keeps pushes, deploys and spending for you. It is on only while a file only you can write says so, for at most 7 days. Details, and what it guards and does not, are in [Delegate mode (away)](docs/away-mode.md#delegate-mode-away); what you can allow it to do is in [Customising what away mode allows](docs/away-mode.md#customising-what-away-mode-allows).

## What openhouse runs and sends

openhouse is bash scripts and a few OpenCode plugins. Apart from the push and the ssh below, it makes no network calls of its own, and it sends nothing to us. (The OpenCode sessions it starts talk to the model providers they are configured with.)

**The plugin.** `.opencode/plugins/openhouse/index.ts` is a server plugin that does six jobs: it prepends the plugin's `bin/guard` directory to the PATH of every shell command (the guard refuses rm/find/rsync on protected folders, see [docs/rm-guard.md](docs/rm-guard.md)); in a session started in the hub's folder it instructs the session once per session that it is the owner's hub and should load the hub skill (opencode loads no skill at launch: this is the equivalent of the Claude Code session hook); in a registered agent session it warns when the context usage crosses `rotate_at_percent`, telling the session to update its handoff and rotate (opencode has no stop hook, so the context hook is the injection point); it enforces the away and hub guards at the permission layer (a push, a publish, an upload, an unlisted MCP server, a child agent, a write to OpenCode's or openhouse's own configuration, or a git-write command outside the team is denied); it tells a session once when free disk is below `min_free_gb`GB; and it resolves the options (defaults, then the global opencode config, then the nearest project config) and writes them to `~/.openhouse/options.json` for the `oh-*` executables. `.opencode/plugins/openhouse/tui.tsx` is the optional hub screen (`/hub-screen`); it is not yet verified in a live opencode session.

Then everything else it does outside its own files:

- **It starts OpenCode sessions in kitty and types into their windows.** Only into windows it started or recorded as part of a team. It waits until the window is idle and never types over a dialog. It types the first line of a started or woken session, `/compact` and the pickup line after a context rotation, and the keys for the option you chose in a dialog (a digit, Escape, or arrows and Enter). It answers a dialog only after you chose, and never in delegate mode.
- **Git worktrees and cleanup.** A team agent can get its own git worktree and branch in your repository. Cleanup removes only what its manifest recorded: temporary folders, files it moves to `.openhouse/trash`, and the processes and panes it started.
- **Bypass, only in delegate mode.** While you're away, only while a file that only you can write allows it (7 days at most), the hub starts and wakes team sessions with `opencode --auto`. A permission hook in those sessions refuses pushes, publishing, uploads and changes to OpenCode's own settings and openhouse's plugin and skills, unless you started away with `--no-hook` (for a machine whose own guard does this), which turns that hook off for your away sessions. The owner's Chrome switch (`--chrome`) is not passed to the hub's own start line, and never is without the grant. In the default relay mode, and on remote hosts, openhouse starts nothing in bypass.
- **No MCP server config for those sessions.** Away sessions start with every MCP server opencode is configured with, and openhouse copies no MCP config and writes no MCP file. While that hook is on, it refuses calls to servers you did not allow.
- **Pushes only on your word.** `oh-push` pushes one commit by its full hash to a remote you name, fast-forward only, never forced; it reads the remote first (`git ls-remote`, `git fetch`). Agents are not pre-approved to run it, the team's rules say only the orchestrator runs it and only when you say so, and it refuses in delegate mode.
- **ssh, scp and rsync to your own machines.** For an overnight run on a host you listed in the `remote_hosts` option, `oh-remote-sync` copies four things to it: the git branches you name (as a git bundle), the project files you list, your memory files (every `*.md` in the memory folder), and one secret file you name (into the project's `.openhouse/tmp`, mode 600). The listed files replace what is there. A memory file or the secret file that differs there is never overwritten. Its `start-agent` step starts an opencode session on the host. Every call asks for your permission, and it refuses in delegate mode.
- **Local files.** It reads opencode's own records (its session list and, under `~/.local/share/opencode/opencode.db`, sessions and messages: session titles, busy times and context tokens). It keeps its state as files in your project's `.openhouse/`, the hub's `.openhouse-hub/` and `~/.openhouse`. Everything else it does is in `bin/`.
- **The programs it starts.** `kitty` (tabs, windows, and typing into them, as above), `opencode` (the sessions it starts, `opencode --version` and `opencode plugin list` to read which plugins are installed, locally and on a remote host you listed), `git` (worktrees, status, and the push above), `jq` (reading and writing its own JSON files), `ssh`, `scp` and `rsync` (only to the `remote_hosts` you set, as above, and, in away sessions, read-only ssh to the `--remote-allow` hosts), and standard system tools such as `ps`, `df`, `du`, `perl`, `shasum`, `awk` and `sed`. Nothing else is downloaded, installed or run from the network. What leaves the machine: the OpenCode sessions' own traffic to the model providers they are configured with, a push you ask for to the remote you name, the `remote_hosts` copy above, in away sessions what the permission hook lets through (above), and, only when you ask for a second opinion, the diff the Codex CLI sends to OpenAI. Agents it starts are pre-approved for six of its own commands (`oh-slot status` and `release`, `oh-context`, `oh-gate-verify`, `oh-settings resolve`, `oh-disk`) and nothing else. A reviewer runs a second opinion (the Codex CLI, if you have it, or an opencode subagent) only when you ask for one.

## Requirements

- kitty (a recent one; the runtime drives it with `kitty @ launch`, `ls`, `get-text`, `send-text` and `close-window`), with remote control enabled in `kitty.conf` (`allow_remote_control socket-only` plus a `listen_on` line) so openhouse can reach the instance. oh-spawn hands each window its environment that way
- git ≥ 2.31; ≥ 2.38 for `oh-gate-verify commits` to count a merge's own files exactly (`merge-tree --write-tree`;
  before it a merge is counted by `--cc`, which is near and not exact)
- bash (the macOS 3.2 is enough), jq, perl and shasum (both ship with macOS)
- ssh and rsync, for remote runs
- OpenCode ≥ 1.x (a plugin built on the opencode plugin API: the `plugins` array in opencode's config, `ctx.shell.hook`, `ctx.session.hook` and `ctx.permission.hook`; built and tested against the v2 shape)

The idle check reads the opencode terminal UI (the prompt box and the dialog wording), checked against v2; the text it
looks for is in one place, `OH_DIALOG_TEXT` and the pane helpers in `bin/oh-lib.sh`; update it there when a release
changes the screen. **This is unverified against a live opencode session:** the patterns are best-effort, and the status
and rotation flows have not been run end to end against a real opencode. The hub screen (`tui.tsx`) is unverified.

`oh-*` executables are on the PATH inside OpenCode sessions where the plugin is enabled (the plugin prepends the plugin's `bin/` directory to every shell command's PATH). To run one by hand, call it by its install path. For a local checkout that is the repository itself (`<repo>/bin/oh-slot status`); for a global install (`opencode plugin add github:nixonholley/openhouse`) the install path is the plugin's folder in opencode's plugin cache, find it with

```
find ~/.cache/opencode -path '*openhouse/bin/oh-hub' | head -1
```

(`opencode plugin list` shows the plugin's id and version, not the path.) The cache path can change with the next plugin
update, so re-run the find after `opencode plugin update`.

## Install

```
opencode plugin add github:nixonholley/openhouse
```

Then open a session and check: `opencode plugin list` (the plugin's id and version show up).

The plugin package includes its skills (in its `.opencode/skills/`), but opencode discovers them from a `.opencode/skills/` folder in a project or the global skills directory (`~/.config/opencode/skills/`), not from the plugin package. To load `/openhouse:*` in any project, copy the skills there once: from the repository, or from the installed package:

```
cp -r <this repository>/.opencode/skills/. ~/.config/opencode/skills/
# or, for a global install:
# cp -r $(find ~/.cache/opencode -path '*openhouse/.opencode/skills' -maxdepth 9 | head -1)/. ~/.config/opencode/skills/
```

(If you work inside this repository, local discovery loads the skills already; running from the repo leaves this step alone.)

## For an agent installing this

A person may hand you this repository's link and say "install this". Do these steps in order; each says how to check it.
Where a step says **ask**, ask the person and wait: never decide it for them.

1. **Check what it needs.** Run each and compare with Requirements above:
   `kitty --version`, `git --version`, `jq --version`, `perl -v`, `shasum --version`, `opencode --version`.
   If one is missing or too old, tell the person which, and how they would add it (on macOS: `brew install kitty jq`).
   **Ask** before installing anything yourself.
2. **Install the plugin** with the command under Install. Check it is there and enabled:
   `opencode plugin list | grep openhouse`. It must print the version in `.opencode/plugins/openhouse/package.json`.
3. **Settings.** The plugin's options live in `.opencode/plugins/openhouse/defaults.json` (models, efforts, permission mode,
   rotation level, overnight ceiling, `hub_auto_start`); each has a default, so nothing must be set. **Ask** whether the
   person wants any changed; opencode's `plugins` array in `opencode.json` changes them. An unsaved option prints its default and needs no action.
4. **The hub (optional).** **Ask** whether they want one, and which folder is their work folder: the one that holds
   their projects, never a project itself. On their yes, set it up there:
   `cd <folder> && <installPath>/bin/oh-hub init`, with the `installPath` from the install section above
   (the repository for a local checkout; for a global install, the cache folder the find prints) (it refuses inside a repository). Then tell them to run
   `oh-hub start` in that folder, bare, in a session, or `<installPath>/bin/oh-hub start` in a terminal: it opens the hub in a
   kitty tab named `hub`, which opens the hub and offers to group their folders into projects. You cannot start that session for
   them: it is theirs.
5. **Tell the person what they got:** `/openhouse:start <task>` runs a team on a task inside a project; `oh-hub start`
   (bare, in a session; `<installPath>/bin/oh-hub start` in a terminal) in the work folder opens the hub. Nothing runs until they ask.

Never: start agents or sessions the person did not ask for, start a session in `bypassPermissions` (openhouse does it only while the owner is away, through the owner's delegate file and `--auto`), install the
optional i-have-adhd plugin unasked, or push anything.

## Skills

| Skill | Who runs it | What it does |
|---|---|---|
| `/openhouse:hub` | owner | the hub: hand tasks to each project's orchestrator, wake them, report back (loads itself in the hub's folder) |
| `/openhouse:start` | owner | plan, approve and run a team on a task |
| `/openhouse:overnight` | owner | queue and run unattended, here or on a remote host |
| `/openhouse:gate` | orchestrator, builders | run the gate into a log and verify every step |
| `/openhouse:bubble-review` | reviewer | review a diff by depth, nine bubble categories |
| `/openhouse:handoff` | any agent | write the handoff and START HERE block |
| `/openhouse:cleanup` | owner | remove what the manifest recorded |
| `/openhouse:review-plan`, `/openhouse:doc-updater` | any | moved-in skills |

## Docs

- [The hub](docs/hub.md): the work folder's session, projects, handing tasks over, overnight runs and dialogs.
- [Delegate mode (away)](docs/away-mode.md): what the hub does while you are away, what it guards and what you can allow.
- [Customise openhouse](docs/customise.md): roles, rules, options, and the optional i-have-adhd plugin.
- [State and restarts](docs/state-and-restarts.md): where openhouse keeps its files and what to do after a restart.
- [The delete guard](docs/rm-guard.md): the `rm`, `find` and `rsync` guards that refuse to delete a root folder, and what they do not stop.
- [Development](docs/development.md): running the tests.
- [Security](SECURITY.md): the supported version and how to report a vulnerability privately.
