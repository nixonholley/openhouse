#!/usr/bin/env bash
# oh-spawn --respawn <n> --resume: the agent's recorded session is resumed (opencode --session <id>) when the session is
# still there and no live session holds it; otherwise today's respawn. The typed line is the short restart line, not the
# pickup line.
. "$(dirname "$0")/lib.sh"
. "$OH_REPO_ROOT/bin/oh-lib.sh"
t_setup
r=$(t_repo proj); cd "$r" || exit 2; echo role > "$T_TMP/impl.md"; echo rules > "$T_TMP/RULES.md"
env -u OPENHOUSE_HOME tmux -S "$OH_TMUX_SOCKET" new-session -d -s keep 'sleep 600'
S="$r/$T_STATE"
spawn() { oh-spawn --agent "$1" --role "$T_TMP/impl.md" --rules "$T_TMP/RULES.md" --model sonnet --effort medium --mode auto --still 2 --max-wait 15; }
respawn() { oh-spawn --respawn "$@" --still 2 --max-wait 15; }
pane() { jq -r '.agents[]|select(.name=="impl").pane' "$S/team.json"; }
stop() { oh_tmux kill-pane -t "$(pane)"; sleep 1; }
screen() { oh_tmux capture-pane -p -J -S - -t "$1"; }
setsession() { jq -nc --arg s "$1" '{session_id:$s, source:"self"}' > "$S/team/impl/session.json"; }
HANDOFF="$S/handoffs/impl.md"

spawn impl >/dev/null; assert_status "spawn impl" $? 0
stop
t_seed_session sess-abc-123 "$r" "impl" 0 >/dev/null
setsession sess-abc-123
p="$HANDOFF"; echo "# impl handoff\n\n## START HERE\n\nmid-task\n" > "$HANDOFF"

# --resume with a valid, unheld session: resumed, typed the short line, not the pickup line
np=$(respawn impl --resume); assert_status "--resume with a recorded session" $? 0
sc=$(screen "$np")
assert_contains "the launch carries the session id, not the pickup line" "$sc" "ARGV: --session"
assert_contains "...and the recorded session id" "$sc" "ARGV: sess-abc-123"
assert_contains "the short restart line was typed" "$sc" "GOT: You were restarted by openhouse after your session stopped responding. Carry on where you were; your handoff is $HANDOFF."
case "$sc" in *"You are proj-impl. Read"*) bad "the pickup line was typed too" ;; *) ok "...not the pickup line" ;; esac
case "$sc" in *"ARGV: --resume"*) bad "an opencode flag that does not exist" ;; *) ok "no --resume flag" ;; esac
assert_eq "it is registered again" "$(pane)" "$np"
oh_team_agent_is "$r" impl; assert_status "...and runs as recorded" $? 0
stop

# --resume falls back to today's respawn: no record
stop; rm -f "$S/team/impl/session.json"
np=$(respawn impl --resume); assert_status "no session record" $? 0
sc=$(screen "$np"); case "$sc" in *"ARGV: --session"*) bad "resumed with no session" ;; *) ok "no record: started without --session" ;; esac
assert_contains "...and typed the pickup line" "$sc" "GOT: You are proj-impl. Read $HANDOFF"
stop

# --resume with a session that does not exist: today's respawn
stop; setsession sess-missing-999
np=$(respawn impl --resume); assert_status "a session that does not exist" $? 0
sc=$(screen "$np"); case "$sc" in *"ARGV: --session"*) bad "resumed a vanished session" ;; *) ok "a vanished session: started without --session" ;; esac
stop

# --resume with a path-like id: today's respawn
stop; setsession '../../x'
np=$(respawn impl --resume); assert_status "a path-like id" $? 0
sc=$(screen "$np"); case "$sc" in *"ARGV: --session"*) bad "resumed a path-like id" ;; *) ok "a path-like id: started without --session" ;; esac
stop

# --resume with a broken record: today's respawn
stop; printf 'not json' > "$S/team/impl/session.json"
np=$(respawn impl --resume); assert_status "a broken record" $? 0
sc=$(screen "$np"); case "$sc" in *"ARGV: --session"*) bad "resumed from a broken record" ;; *) ok "a broken record: started without --session" ;; esac
stop

# --resume with a held session: today's respawn, no second process on one conversation
t_seed_session sess-held "$r" "impl" 0 1 >/dev/null
setsession sess-held
np=$(respawn impl --resume); assert_status "a held session is not resumed" $? 0
sc=$(screen "$np"); case "$sc" in *"ARGV: --session"*) bad "opened a second process on a held session" ;; *) ok "...started without --session" ;; esac
assert_contains "...and typed the pickup line" "$sc" "GOT: You are proj-impl. Read $HANDOFF"
stop

# --resume is for --respawn only
oh-spawn --agent impl --role "$T_TMP/impl.md" --rules "$T_TMP/RULES.md" --model sonnet --effort medium --mode auto --resume >/dev/null 2>&1; assert_status "--resume without --respawn" $? 64
oh-spawn --self --agent x --resume >/dev/null 2>&1; assert_status "--resume with --self" $? 64
oh-spawn --respawn impl --mode >/dev/null 2>&1; assert_status "--mode with no value" $? 64
cd /; t_teardown; t_done
