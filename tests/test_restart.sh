#!/usr/bin/env bash
# After a restart (the machine's, or kitty's): an agent whose recorded process is gone reads as not running, its last
# level kept, and comes back from its own record with oh-spawn --respawn, resuming from its handoff.
. "$(dirname "$0")/lib.sh"
. "$OH_REPO_ROOT/bin/oh-lib.sh"
t_setup
r=$(t_repo proj); cd "$r" || exit 2; echo role > "$T_TMP/impl.md"; echo rules > "$T_TMP/RULES.md"
t_keep_tab keep
spawn() { oh-spawn --agent "$1" --role "$T_TMP/impl.md" --rules "$T_TMP/RULES.md" --model sonnet --effort medium --mode auto --still 2 --max-wait 15 "${@:2}"; }
S="$r/$T_STATE"
addteam() { jq --argjson a "$1" '.agents += [$a]' "$S/team.json" > "$S/team.json.t" && mv "$S/team.json.t" "$S/team.json"; }
me_started=$(oh_lstart $$)

pane=$(spawn impl --worktree "$T_TMP/proj-impl" --branch feat/x --base main --window 123456); assert_status "spawn impl" $? 0
pane2=$(spawn rev); assert_status "spawn rev, no worktree" $? 0
t_seed_session "sess-restart-impl" "$r" "impl" 240000 >/dev/null
jq -nc --arg s "sess-restart-impl" '{session_id:$s, source:"self"}' > "$S/team/impl/session.json"

# ---- the one check: is the agent still running as recorded? ----
oh_team_agent_is "$r" impl; assert_status "a spawned agent runs as recorded" $? 0
oh_team_agent_is "$r" nobody; assert_status "an agent not on the team" $? 3
addteam '{"name":"old","pane":"%3"}'
oh_team_agent_is "$r" old; assert_status "a record without identity proves nothing" $? 3
# its process alive, but no kitty answers at the recorded address: nothing can be told
addteam "$(jq -nc --arg p "$$" --arg s "$me_started" '{name:"ghost", pane:"9", socket:"unix:/nonexistent/kitty.sock", pane_pid:$p, pane_started:$s}')"
oh_team_agent_is "$r" ghost; assert_status "a live process kitty cannot vouch for: cannot tell" $? 2
# the orchestrator's pane is the owner's shell, which outlives it: its own Claude is what counts
addteam "$(jq -nc --arg p "$$" --arg s "$me_started" --arg k "$OH_KITTY_ADDRESS" '{name:"orchestrator", pane:"0", socket:$k, pane_pid:$p, pane_started:$s, opencode_pid:"99999", opencode_started:"Mon Jan  1 00:00:00 2001"}')"
oh_team_agent_is "$r" orchestrator; assert_status "an orchestrator whose Claude is gone is not running" $? 1

before=$(oh-context impl)
case "$before" in *"not running"*) bad "a running agent is marked: $before" ;; *) ok "a running agent is not marked" ;; esac

# ---- the restart: the agents' processes are gone ----
kitty @ --to "$OH_KITTY_ADDRESS" close-window --match "id:$pane"; kitty @ --to "$OH_KITTY_ADDRESS" close-window --match "id:$pane2"; sleep 1
oh_team_agent_is "$r" impl; assert_status "its process gone: not running" $? 1
assert_eq "oh-context keeps the last level and marks it" "$(oh-context impl)" "$before (not running)"
all=$(oh-context --all)
assert_contains "--all marks it too" "$all" "impl $before (not running)"
assert_contains "...and an agent with no level" "$all" "rev ? (not running)"
assert_contains "...and the orchestrator whose Claude is gone" "$all" "orchestrator ? (not running)"
assert_contains "...and lists the one it cannot tell about" "$all" "ghost ?"
case "$all" in *"ghost ? (not running)"*) bad "ghost was marked although kitty could not answer" ;; *) ok "ghost unmarked" ;; esac

# ---- refusals ----
oh-spawn --respawn nobody >/dev/null 2>&1; assert_status "respawn of an agent not on the team" $? 2
oh-spawn --respawn impl --model opus >/dev/null 2>&1; assert_status "--respawn takes nothing but --still and --max-wait" $? 64
oh-spawn --respawn orchestrator >/dev/null 2>"$T_TMP/o.err"; assert_status "the orchestrator is never respawned" $? 4
assert_contains "...it is told to register again" "$(cat "$T_TMP/o.err")" "oh-spawn --self"
oh-spawn --respawn ghost >/dev/null 2>&1; assert_status "an agent that cannot be told about is not respawned" $? 4
oh-spawn --respawn old >/dev/null 2>&1; assert_status "an agent with no recorded identity is not respawned" $? 4

# ---- respawn: from its own record, into its worktree, back to its handoff ----
printf '# impl handoff\n\n## START HERE\n\nmid-task: keep going\n' > "$S/handoffs/impl.md"
np=$(LC_ALL=C oh-spawn --respawn impl --still 2 --max-wait 15 2>"$T_TMP/respawn.err"); assert_status "respawn of a stopped agent" $? 0
[ -n "$np" ] && [ "$np" != "$pane" ] && ok "it has a new pane" || bad "no new pane: '$np'"
stderr=$(cat "$T_TMP/respawn.err")
[ -z "$stderr" ] && ok "nothing on stderr" || bad "stderr: $stderr"
assert_eq "team.json names the new pane" "$(jq -r '.agents[]|select(.name=="impl").pane' "$S/team.json")" "$np"
assert_eq "...one entry for it" "$(jq '[.agents[]|select(.name=="impl")] | length' "$S/team.json")" "1"
assert_eq "...its recorded settings" "$(jq -r '.agents[]|select(.name=="impl") | [.model,.effort,.mode,.window,.worktree,.branch] | map(tostring) | join("|")' "$S/team.json")" "sonnet|medium|auto|123456|$T_TMP/proj-impl|feat/x"
assert_eq "the handoff is kept" "$(tail -1 "$S/handoffs/impl.md")" "mid-task: keep going"
assert_eq "its role is kept" "$(cat "$S/team/impl/role.md")" "role"
assert_eq "it starts in its worktree" "$(oh_window_cwd "" "$np")" "$(cd "$T_TMP/proj-impl" && pwd -P)"
screen=$(t_screen "$np")
case "$screen" in *"ARGV: --model"*|*"ARGV: --effort"*|*"ARGV: --resume"*) bad "the launch carries flags opencode does not have (or a resume it did not record)" ;; *) ok "the pane launches opencode with no model flags; the model is in team.json" ;; esac
assert_contains "and is sent its pickup line" "$screen" "GOT: You are proj-impl. Read $r/$T_STATE/handoffs/impl.md"
oh_team_agent_is "$r" impl; assert_status "it runs as recorded again" $? 0
case "$(oh-context impl)" in *"not running"*) bad "still marked after the respawn" ;; *) ok "no longer marked" ;; esac
oh-spawn --respawn impl --still 2 --max-wait 15 >/dev/null 2>&1; assert_status "a running agent is not respawned" $? 4
np2=$(oh-spawn --respawn rev --still 2 --max-wait 15 2>/dev/null); assert_status "an agent without a worktree is respawned" $? 0
assert_eq "...in the project" "$(oh_window_cwd "" "$np2")" "$(cd "$r" && pwd -P)"
assert_eq "the worktree is still the one openhouse made" "$(oh-manifest list --kind worktree | jq -r .path)" "$T_TMP/proj-impl"
# ---- a respawn goes to the kitty instance the agent was recorded on, not the caller's ----
SOCK2="$T_TMP/second.sock"; env -u OPENHOUSE_HOME kitty --detach --start-as=hidden --listen-on unix:"$SOCK2" >/dev/null 2>&1
for i in $(seq 1 40); do kitty @ --to "unix:$SOCK2" ls >/dev/null 2>&1 && break; sleep 0.5; done
p3=$(OH_KITTY_ADDRESS="unix:$SOCK2" spawn sec); assert_status "an agent spawned on a second kitty instance" $? 0
assert_eq "...is recorded there" "$(jq -r '.agents[] | select(.name == "sec") | .socket' "$S/team.json")" "unix:$SOCK2"
kitty @ --to "unix:$SOCK2" close-window --match "id:$p3"; sleep 1
np3=$(oh-spawn --respawn sec --still 2 --max-wait 15 2>"$T_TMP/respawn3.err"); assert_status "respawned by a caller whose own instance is another one" $? 0
assert_eq "...its window is on the recorded instance" "$(kitty @ --to "unix:$SOCK2" ls | jq -r '.[].tabs[].windows[] | select(.title == "sec") | .title' | grep -c '^sec$')" "1"
assert_eq "...and not on the caller's" "$(t_window_titles | grep -c '^sec$')" "0"
assert_eq "...the record still names the recorded instance" "$(jq -r '.agents[] | select(.name == "sec") | .socket' "$S/team.json")" "unix:$SOCK2"
assert_contains "...its pane is told that instance" "$(kitty @ --to "unix:$SOCK2" get-text --ansi --extent all --match "id:$np3" | oh_pane_clean)" "OH_KITTY_ADDRESS=unix:$SOCK2"
pkill -f 'listen-on unix:'"$SOCK2" 2>/dev/null
# a recorded socket that is not there (its server is gone), or no absolute path (here a relative path that IS a live socket): the caller's server is used, and it is said
mkdir -p rel; env -u OPENHOUSE_HOME kitty --detach --start-as=hidden --listen-on unix:rel/kitty.sock >/dev/null 2>&1
for i in $(seq 1 40); do kitty @ --to "unix:rel/kitty.sock" ls >/dev/null 2>&1 && break; sleep 0.5; done
for bad_sock in "unix:$T_TMP/gone.sock" "unix:rel/kitty.sock"; do
  jq --arg s "$bad_sock" '(.agents[] | select(.name == "rev") | .socket) = $s | (.agents[] | select(.name == "rev") | .pane_pid) = "999999"' "$S/team.json" > "$S/team.json.t" && mv "$S/team.json.t" "$S/team.json"
  oh-spawn --respawn rev --still 2 --max-wait 15 >/dev/null 2>"$T_TMP/respawn4.err"; assert_status "a recorded socket of $bad_sock: respawned on the caller's server" $? 0
  assert_contains "...and says so" "$(cat "$T_TMP/respawn4.err")" "respawning on the caller's kitty"
  assert_eq "...the record names the caller's server again" "$(jq -r '.agents[] | select(.name == "rev") | .socket' "$S/team.json")" "$OH_KITTY_ADDRESS"
done
assert_eq "...nothing was opened on the relative-path instance" "$(kitty @ --to "unix:rel/kitty.sock" ls | jq -r '.[].tabs[].windows[].title' | grep -c '^rev$')" "0"
pkill -f 'listen-on unix:rel/kitty.sock' 2>/dev/null
cd /; t_teardown; t_done
