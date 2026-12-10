# The hub

One opencode session in the owner's work folder, the folder above every project, is the owner's entry point:

- **Set up once.** Run `oh-hub init` in the work folder (it refuses inside a repository). An agent installing openhouse
  does this for you; the hub skill in that folder offers it too, then asks you to start `opencode` again, since a
  session started before the folder was the hub is told the same by the plugin. From then on every session started in
  that folder, and only there, is the hub: the plugin's context hook tells the session (once per session) that it is
  the owner's hub and should load the hub skill (opencode loads no skill at launch: this is the equivalent of the
  Claude Code session hook). The `hub_auto_start` setting turns the note off; then start it with
  `oh-hub start` (bare, in a session, the plugin puts the plugin's `bin/` on PATH; or by install path in a terminal).
  The name belongs to the hub's folder: `oh-hub name <name>` keeps it in
  `.openhouse-hub/name`, and the hub starts from it (`<name>-2` beside another).
- **Projects span folders.** A project is its home, the repository its team works from, and any other folders it
  covers (`oh-hub add <project> --home <folder> --repo <folder>...`). The hub proposes the groups from `oh-hub discover`
  and adds only what the owner confirms. `oh-hub add <project> --repo <folder>...` adds folders to a project that exists,
  and `oh-hub drop <project> <folder>` takes one out (never the home); tasks and memory stay.
- **Renaming a project.** `oh-hub rename <project> <new name>` changes the project's name in `projects.json` and on every
  ledger line of its tasks, and moves its notes, hold, saved MCP file and recovery counts. Task ids and task files keep their
  names (an old id still resolves), and a new task takes the number after the highest `<name>-N` in the ledger or the task files,
  so a freed name never reissues an id. It is refused while the owner is away, while the project's orchestrator or any team
  session runs, while a pane the hub started for it is still coming up, and when the new name is taken or has ledger lines.
- **Teams in worktrees.** A project's team roots are its home, then each worktree of the home's repository that has a
  `.openhouse/team.json`. `oh-hub status`, `wake`, `dialog`, `run` and `recover` look in every one (an orchestrator
  registered in two roots counts once; each agent is listed with its worktree), and bypass is granted in a worktree team root exactly as in the home: the root and the home
  must both be the caller's, not links, and not writable by group or others. Every team root takes its settings from the
  home (a worktree's own `.openhouse/settings.json` is not read). The worktrees are found without running git: from
  `<home>/.git/worktrees/<name>/gitdir` and the worktree's own `.git` file, which must point at each other (relative
  paths, as git 2.48 can write them, are resolved against the file they are in).
- **An orchestrator that ended unregistered** is found too. A live session named exactly like the project, running in its
  home, counts as its orchestrator. When nothing is recorded of its conversation, `oh-hub wake` looks in opencode's own
  records (`opencode session list --format json`) for the newest session in the home or a worktree root whose title is
  `<project>-orchestrator` (a busy session is never a resume target). It resumes that session by id, never by name, and
  `oh-hub status` shows it as `stopped, not registered (resumable)`. The records are opencode's own and are not
  documented; reading them is one function each in `bin/oh-lib.sh`.
- **Handing work over.** The owner's words go to the ledger and a task file (`oh-hub task`), then to the project's
  orchestrator: a message when it runs; `oh-hub wake` when a restart stopped it, which resumes its own conversation (its
  own model) and tells it to register with the hub and bring its agents back; `oh-hub start` when there is none. An
  orchestrator already running outside openhouse is found in opencode's own session records and never doubled. Each
  start asks the owner first, and runs in the owner's local permission mode (`permission_mode_local`, the one openhouse's
  agents run in), made stricter where the project's own `.openhouse/settings.json` says so.
- **Starting it: `oh-hub start`** (bare, in a session, the plugin puts `bin/` on PATH, or by install path in a terminal:
  `<installPath>/bin/oh-hub start`, where `<installPath>` is the repository for a local checkout or the plugin's cache folder
  for a global install, `find ~/.cache/opencode -maxdepth 6 -path '*openhouse/bin/oh-hub' | head -1`). It runs in the work folder:
  it opens the hub in a tmux session named after it, running
  `opencode` for the hub, and attaches; when that session already runs the hub it only attaches, and it never starts a
  second one. Inside tmux it starts nothing and prints the lines to start the hub beside your session. At every start the
  hub records its own pane (`oh-hub self`), as an orchestrator does with `oh-spawn --self`. OpenCode has no flag to
  load a skill at launch: the hub's first message is the load instruction, read by the hub's own session when it starts
  (the plugin's context hook).
- **A window that reads wrong is set by the hub.** `oh-hub window <project> <agent>[@<team root>] <tokens>` records the agent's real
  context window in its team.json entry (a name used in two team roots of the project needs the root, as `oh-hub dialog` does) and
  prints it. Only the hub runs it: while the owner is away every marked session but the hub's is refused; with the owner here any
  session may, as with `oh-hub self`.
- **The hub's away start as items.** `oh-hub away-args` prints what the start line of `oh-hub away` runs, one item per line: `env NAME=value` for each launch variable, then `arg <item>` for each opencode argument. It needs a valid delegate file for this user and this hub folder and exits 4 otherwise (format and example in [Away mode](away-mode.md)).
- **The hub rotates like an orchestrator.** At `rotate_at_percent` (the same level every session uses) the hub updates
  its handoff, `.openhouse-hub/memory/hub-handoff.md`, and runs `oh-hub rotate`: it waits until its pane is idle, checks
  it is still the recorded pane and process, types `/compact`, then its pickup line. `oh-hub context` shows its level. The
  handoff template and the pickup line are `rules/hub-handoff.md` and `rules/hub-pickup.md`; a file of the same name
  under `custom/` overrides them (see [Customise](customise.md)). A hub started outside tmux cannot rotate.
- **Through the hub.** The orchestrator registers with `oh-spawn --self --hub <hub>`, so every pickup line, after each
  rotation too, says the owner talks through the hub. It sends its questions, plan, blockers and results there; the hub
  shows them word for word and carries the answer back. The ledger records each task's state; a plan, a question and a
  blocker wait on the owner. The message channel is the pane: opencode has no session-to-session message tool, so a line
  is typed into the target session's own tmux pane.
- **Nothing stuck, nothing unseen.** A start that stops at a question on its screen is kept: once the owner answers it,
  `oh-hub continue` (or the screen's Continue) sends the line, and never while the start's own line is still on its way.
  A dialog waiting on any orchestrator's or agent's screen is shown to the owner.
- **opencode's session records.** Naming itself and finding orchestrators outside openhouse read
  `opencode session list --format json` and the state db (`~/.local/share/opencode/opencode.db`): titles, busy times and
  context tokens. Without them the hub names nothing (the person types a name) and finds only orchestrators openhouse
  registered; nothing else changes.
- **The screen.** `/hub-screen` opens a TUI pane (a solid-js TUI plugin, `tui.tsx`): what waits on the owner, then each
  project's orchestrator, agents, tasks and folders, with Resume and Continue buttons, and a button for each option of a dialog waiting on a session. It reads `oh-hub` only while shown. **Unverified:** it has not been run in a live opencode session; only its own tests decide what is on screen.
- **Hands off the code.** The hub never reviews, builds, tests, commits or pushes. In the hub's session the plugin's permission hook refuses an edit inside the work folder (apart from `.openhouse-hub/memory`) or inside a project's folder, and a git command that changes a repository; quoted text and heredocs are the owner's words, never a command (best effort for shell).

## Overnight and cleanup through the hub

`/openhouse:overnight` and `/openhouse:cleanup` can only be started by a person typing them. The hub types them for the owner: `oh-hub run <project> overnight <task id>` and `oh-hub run <project> cleanup <task id> [--disk]`. Only these two skills, only a line `oh-hub` builds, only into the project's running, registered orchestrator, and only after the owner's yes for that one run. It refuses a task that waits on the owner, a task already in an overnight run, and a second run while one is being typed. The task then shows as `overnight` or `cleanup`, open and not waiting on the owner.

## Dialogs through the hub

A permission prompt or another dialog on an orchestrator's or agent's screen is shown to the owner with its options (`oh-hub dialog <project> [<agent>]`). The owner can answer it from the hub: `oh-hub answer <project> [<agent>] --choice <1-9|esc> --seen <fingerprint>`, which presses the one key (or, for a menu with no numbers, moves the cursor and presses Enter as the last key of that choice) after checking that the dialog is still the one the owner saw. The hub never offers the options that need the owner's own words, "Type something" and "Chat about this": those are answered in the pane. An option that saves a permission rule ("always allow...") is marked as such when it is shown. Every answer is logged to `.openhouse-hub/answers.jsonl`, not to the task ledger, because a dialog belongs to no task. Limits: two identical dialogs in a row share a fingerprint, and the screen's one-press-at-a-time lock is what stops a repeat; multi-select and multi-question dialogs are untested.
