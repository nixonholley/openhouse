# State and restarts

## State

- `<project>/.openhouse/`: handoffs, team, manifest, settings, trash; excluded through the repo's `info/exclude`, never tracked.
- `${OPENHOUSE_HOME:-~/.openhouse}` (per user): the registry of running teams, the slot and the queue, the pane registry, and the saved options file (`options.json`) the plugin writes.
- `<project>/.openhouse/custom/` and `${OPENHOUSE_HOME:-~/.openhouse}/custom/`: your own roles, rules and brief template, which an update of the plugin never replaces ([Customise openhouse](customise.md#customise-openhouse)).
- The machine's heavy-job slot: one for every user, so two people's jobs queue instead of starving each other. An
  administrator makes it once, from lines `oh-slot setup` prints (`oh-slot setup <group>` on Linux): `slot/` and
  `slot/queue/` under `/Library/Application Support/openhouse` on macOS or `/var/lib/openhouse` on Linux, owned by root,
  mode exactly 2775, under folders only root can write. openhouse never runs sudo. Until that folder passes every check,
  each user has a slot of their own, and `oh-slot status` says why. `oh-slot run --wait [<seconds>] <label> -- <command>`
  and `oh-slot acquire <label> --pid <pid> --wait [<seconds>]` queue in the order they asked; without `--wait` the
  answer is 75 at once, also while others wait. `OH_SLOT_LOCAL=1` opts out of the machine slot for one process and
  can never name another folder. The slot is coordination, not a security boundary: a user can file fake tickets and
  delay the others.
- `<work folder>/.openhouse-hub/`: the hub's projects, task ledger and task files, its notes per project; outside every
  repository. Delegate mode adds `hub.json` (which opencode is the hub), `away.json` (which the plugin reads: `until`,
  `hook` and `mcpAllow`), `decisions/<task id>.md`, `answers.jsonl` (dialogs answered through the hub), `recovery.jsonl` and
  `recovery-state.json`, `hung-state.json` and `holds/<project>`.
- `/Library/Application Support/openhouse/delegate.d/<uid>` (macOS) or `/etc/openhouse/delegate.d/<uid>` (Linux): the
  user's own root-owned delegate file, one for each user and the only record that gates bypass; openhouse never writes it.
- **Renamed from hivehouse.** Nothing migrates the old name's files: an existing `.hivehouse-hub/` folder, a `.hivehouse/` project, `~/.hivehouse/options.json` or a root-owned `hivehouse-delegate` file is not read or moved; re-create the hub, the away file and the plugin (see the CHANGELOG).
- No MCP config is written for away sessions. Earlier versions wrote `.openhouse/team/<agent>/away-mcp.json`,
  `.openhouse-hub/away-mcp.json` and `.openhouse-hub/panes/<project>-mcp.json` (they may hold server secrets); the next
  start, registration or `oh-hub away` removes a stale one.

## After a restart

A restart of the machine or of kitty takes the team's windows with it. `oh-context --all` then marks each session
"(not running)", keeping its last level. The orchestrator registers itself again with `oh-spawn --self --agent
orchestrator`, then runs `oh-spawn --respawn <agent>` for each agent so marked: the agent starts again from its own
record (model, effort, permission mode, worktree and branch from `team.json`, role and rules from
`.openhouse/team/<agent>/`) and is sent back to its handoff. A running agent, one whose state cannot be told, and the
orchestrator itself are never respawned. An agent recorded in bypass is refused (exit 4) once away has ended: add
`--mode <a stricter mode>` (the owner's `permission_mode_local`). `--resume` brings the agent back in its own recorded
conversation instead of from its handoff, when no live session already holds that conversation (`opencode session list`
and the state db say so).
A respawn uses the kitty instance the agent was recorded on (`socket` in `team.json`), whatever instance the caller's own `OH_KITTY_ADDRESS` names. When the record holds no socket, the caller's instance is used. When it holds an address that is not a `unix:` address of an existing instance, it says so and uses the caller's instance.

An agent the orchestrator has ended for good is taken off the team with `oh-spawn --close <agent>`: its record leaves `team.json`, the pane
registry and the manifest, so nothing lists it as "(not running)" again; its worktree, branch and handoff stay. It is refused while the
agent's pane is live (end the agent first), for a record that proves nothing, for the orchestrator and for a name that is not on the team.

With a hub, `oh-hub status` shows which orchestrators a restart stopped; `oh-hub wake <project>` (or the screen's Resume)
resumes each one's own conversation in kitty and tells it to do the above.
