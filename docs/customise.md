# Customise openhouse

The principle, stated once: setup-specific behaviour is configuration, never a code change. Anything specific to one machine, project or person is met by an option, a file in `custom/` or an allowance in the delegate file, not by editing the plugin. Anything that loosens away mode is root-owned: it lives in the delegate file only you can write.

Ask the assistant to customise anything: roles, rules, skills' behaviour, options. The one exception is loosening delegate (away) mode, which takes one sudo paste from you. This part is what the assistant reads when you ask.

**Where each change goes**

- **A role, the rules or the brief template: `custom/`.** The plugin cache holds the installed plugin as a copy that is replaced by the next plugin update, so an edit inside it is lost; Claude never edits it (and an away session is refused if it tries). A file under `<project>/.openhouse/custom/` (this project) or `${OPENHOUSE_HOME:-~/.openhouse}/custom/` (you, every project) takes the place of the plugin's file of the same path, the project's before yours before the plugin's:
  - `custom/roles/<role>.md` replaces `roles/<role>.md` (`implementer`, `fixer`, `reviewer`, `architect`, `product`), and `custom/roles/<new name>.md` adds a role of your own;
  - `custom/rules/RULES.md` replaces `rules/RULES.md`, which every skill and every agent reads first;
  - `custom/rules/brief-template.md` replaces `rules/brief-template.md`.
  - `custom/rules/hub-pickup.md` and `custom/rules/hub-handoff.md` replace the hub's pickup line (one line of plain text; `{plugin}`, `{name}` and `{handoff}` are filled in) and its handoff template. While you are away the hub reads neither: an away agent may write in `custom/`, and what is typed into the hub after a `/compact` is read as yours, so the plugin's own files are used until `oh-hub back`.
  - One resolver decides this for every skill: `oh-resolve role <name>`, `oh-resolve rules` and `oh-resolve brief` print the file to read, and a note on stderr says when a custom file is used or ignored. A custom file that is a link, that you do not own or that group or others can write is ignored with that note. `custom/` sits inside `.openhouse/`, which git never tracks, so the project's files stay on this machine. A role file is copied into the team's folder when an agent is spawned, so a change reaches agents spawned afterwards. The project level follows `oh_project_root`, which honours `OH_PROJECT`; the away hub's start line sets `OH_PROJECT=<the hub's folder>`, so for the hub `<hub folder>/.openhouse/custom/` is read (and a repository's `custom/` when the hub folder sits inside a repository), then your own `custom/`, then the plugin's.
- **A skill's behaviour.** A skill's own text is the plugin's, and an update replaces it. Everything a skill does is bound by the rules it reads first, so a change in how skills behave goes into `custom/rules/RULES.md` (or a role); a fact about one project goes in that project's `AGENTS.md`.
- **Roles and rules for a team you spawn by hand.** `oh-spawn --role <file> --rules <file>` takes any two files: point them at your own copies.
- **Options.** The plugin options below, set in opencode's `plugins` array (`.opencode/plugins/openhouse/defaults.json` holds the defaults; `opencode plugin add` writes the package's own options into the user's `opencode.json`).
- **Project safety settings.** `<project>/.openhouse/settings.json` may tighten `permission_mode`, `overnight_ceiling_usd` and `allow_attribution`, never loosen them. A file that still sets `files_per_commit`, which no longer exists, is ignored with a note.
- **What away mode allows.** `oh-hub away --until <time> [--mcp-allow <list>] [--remote-allow <hosts>] [--tools <list>] [--peers <session names>]` prints the lines that write the delegate file (`--allow` is reserved and refuses; see [Customising what away mode allows](away-mode.md#customising-what-away-mode-allows)). When you ask the assistant to loosen away mode, it prints those lines for you to paste and never edit anything to get round it.

**Every plugin option** (`defaults.json`, resolved by the plugin's `index.ts` and saved to `~/.openhouse/options.json`)

| Option | What it does | Default |
|---|---|---|
| `commit_style` | Commit subject style: conventional (type(scope): summary) or free | `conventional` |
| `allow_attribution` | Allow AI attribution trailers in commits: when off, gates refuse commits carrying Co-Authored-By or similar trailers | `false` |
| `model_orchestrator` | Orchestrator model: model alias for the orchestrator session (the pane is started without a model flag; the record keeps it) | `opus` |
| `model_builder` | Implementer/fixer model: model alias for builder agents | `sonnet` |
| `model_reviewer` | Reviewer/architect/product model: model alias for reviewing agents | `opus` |
| `effort_builder` | Builder effort: reasoning effort for builder agents | `medium` |
| `effort_reviewer` | Reviewer effort: reasoning effort for reviewing agents | `high` |
| `window_orchestrator` | Orchestrator context window (tokens): used when opencode's own reading of the window is missing; never inferred from a model name | `1000000` |
| `window_builder` | Builder context window (tokens): same | `1000000` |
| `window_reviewer` | Reviewer context window (tokens): same | `1000000` |
| `permission_mode_local` | Agents' permission mode on this machine: bypassPermissions is never used locally, except while the hub is in delegate mode (the owner is away): that needs this set to auto | `auto` |
| `remote_hosts` | Known remote hosts (comma-separated ssh names): ssh host names openhouse may run overnight work on | `empty` |
| `dedicated_hosts` | Remote hosts dedicated to agents (bypass allowed): comma-separated ssh names where bypass permissions may be used, asked again each time | `empty` |
| `rotate_at_percent` | Context level that triggers a handoff: percent of the context window at which an agent hands off and is cleared | `50` |
| `overnight_ceiling_usd` | Spending ceiling per overnight run (USD): a project may only lower this | `50` |
| `heartbeat_minutes` | Overnight heartbeat interval (minutes): how often the orchestrator checks context, disk, queue and spend | `30` |
| `hub_auto_start` | Hub: a plain opencode started in the hub's folder is told it is the hub and loads the hub skill, which takes one model turn; when off, start it with `oh-hub start` (bare, in a session; `<installPath>/bin/oh-hub start` in a terminal) | `true` |
| `hub_max_starts_per_day` | Hub: sessions started or woken per day while away: delegate mode: the most sessions the hub starts or wakes in 24 hours before it keeps the rest for you. A guideline the hub passes to oh-hub recover, not a guard | `10` |
| `away_mcp_allow` | Away: MCP servers an away hub may use: comma-separated MCP server names, or mcp__<server>__<tool>, loaded for the hub started by oh-hub away (none by default). Allowing a server allows its write tools too | `empty` |
| `min_free_gb` | Free disk (GB) below which cleanup runs: below this, sessions get a low-disk warning and cleanup runs | `20` |

## Optional: i-have-adhd

[i-have-adhd](https://github.com/ayghri/i-have-adhd) shapes output for an ADHD reader. It is not a dependency: when it
is installed and enabled, the orchestrator reads its rules at the start and after every rotation and follows them in
every message to the owner; when it is not, nothing changes. openhouse never installs, enables or switches it on.

The plugin checks `opencode plugin list` for a plugin of that name and reads its SKILL.md when it finds one; it prints the
path, or fails silently.

In any other session, `/i-have-adhd` turns it on. Its INSTALL.md also describes an always-on mode; with that on, the
plugin applies itself everywhere and openhouse does not load it a second time.
