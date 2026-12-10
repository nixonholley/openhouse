#!/usr/bin/env bash
# The name agents report to: the --self orchestrator's session name, read live from opencode's own session title.
. "$(dirname "$0")/lib.sh"
. "$OH_REPO_ROOT/bin/oh-lib.sh"
t_setup
r=$(t_repo proj); cd "$r" || exit 2; mkdir -p $T_STATE; echo role > "$T_TMP/impl.md"; echo rules > "$T_TMP/RULES.md"
env -u OPENHOUSE_HOME tmux -S "$OH_TMUX_SOCKET" new-session -d -s keep 'sleep 600'
# an opencode stand-in (an interpreter running a script named opencode) that stays alive
mkdir -p "$T_TMP/cl"; printf '#!/usr/bin/env bash\nexec -a "$0" sleep 600\n' > "$T_TMP/cl/opencode"
bash "$T_TMP/cl/opencode" & cpid=$!; t_track "$cpid"; sleep 0.3
record() { t_seed_session sess-live "$r" "$1" 0 >/dev/null; }
team() {  # team [name_full]: the --self orchestrator's entry, naming the stand-in
  jq -nc --arg c "$cpid" --arg s "$(oh_lstart "$cpid")" --arg f "${1:-}" --arg sid "sess-live" \
    '{agents:[{name:"orchestrator", pane:"%0", opencode_pid:$c, opencode_started:$s, session_id:$sid} + (if $f != "" then {name_full:$f} else {} end)]}' > $T_STATE/team.json
}

team; record "myproj-orchestrator"
assert_eq "the session's own name" "$(oh_orchestrator_name "$r")" "myproj-orchestrator"
record "renamed (2).v_x"
assert_eq "a later rename is followed" "$(oh_orchestrator_name "$r")" "renamed (2).v_x"
team "at-self"
record 'has"quote'
assert_eq "a name with a quote is not typed: the recorded one" "$(oh_orchestrator_name "$r" 2>"$T_TMP/err")" "at-self"
assert_contains "...and says so" "$(cat "$T_TMP/err")" "not one openhouse will type"
record "$(printf 'two\nlines')"
assert_eq "a name with a newline is not typed" "$(oh_orchestrator_name "$r" 2>/dev/null)" "at-self"
record "$(printf 'x%.0s' $(seq 1 65))"
assert_eq "a name over 64 is not typed" "$(oh_orchestrator_name "$r" 2>/dev/null)" "at-self"
for loc in C en_US.UTF-8; do
  record "orchestré"; assert_eq "a non-ASCII name is not typed under $loc" "$(LC_ALL=$loc oh_orchestrator_name "$r" 2>/dev/null)" "at-self"
done
# the session the team entry names is not in opencode's store: the recorded name, quietly
jq -nc --arg c "$cpid" --arg s "$(oh_lstart "$cpid")" '{agents:[{name:"orchestrator", pane:"%0", opencode_pid:$c, opencode_started:$s, session_id:"sess-gone", name_full:"at-self"}]}' > $T_STATE/team.json
assert_eq "a session that does not exist: the recorded name, quietly" "$(oh_orchestrator_name "$r" 2>"$T_TMP/err")" "at-self"
assert_eq "...nothing on stderr" "$(cat "$T_TMP/err")" ""
rm -f "$OPENCODE_STATE_DIR/opencode.db"
team
assert_eq "nothing recorded anywhere: <project>-orchestrator" "$(oh_orchestrator_name "$r")" "proj-orchestrator"
team 'bad"full'
assert_eq "a recorded name that is not typable is not typed either" "$(oh_orchestrator_name "$r" 2>/dev/null)" "proj-orchestrator"
rm $T_STATE/team.json
assert_eq "no team: <project>-orchestrator" "$(oh_orchestrator_name "$r")" "proj-orchestrator"
# an opencode process that is gone is not asked, even if the team entry survives it
mkdir -p "$T_TMP/cl2"
printf '#!/usr/bin/env bash\nexec -a "$0" sleep 600\n' > "$T_TMP/cl2/opencode"
bash "$T_TMP/cl2/opencode" & gone=$!; t_track "$gone"; sleep 0.3; gs=$(oh_lstart "$gone"); kill "$gone"; wait "$gone" 2>/dev/null
t_seed_session sess-gone "$r" "ghost" 0 >/dev/null
jq -nc --arg c "$gone" --arg s "$gs" --arg sid "sess-gone" '{agents:[{name:"orchestrator", opencode_pid:$c, opencode_started:$s, name_full:"at-self", session_id:$sid}]}' > $T_STATE/team.json
assert_eq "the orchestrator's opencode is gone: the recorded name" "$(oh_orchestrator_name "$r")" "at-self"

# spawn and rotate: the pickup line and the handoff skeleton name it, read when each is sent
team "at-self"; record "myproj-orchestrator"
spawn() { oh-spawn --agent "$1" --role "$T_TMP/impl.md" --rules "$T_TMP/RULES.md" --model sonnet --effort medium --mode auto --still 2 --max-wait 15 >/dev/null; }
spawn impl; assert_status "spawn" $? 0
pane=$(jq -r '.agents[]|select(.name=="impl").pane' $T_STATE/team.json)
assert_contains "the pickup line names the orchestrator's session" "$(oh_tmux capture-pane -p -J -S - -t "$pane")" "Report to myproj-orchestrator."
assert_contains "...and so does the handoff skeleton" "$(cat $T_STATE/handoffs/impl.md)" "Report only to myproj-orchestrator."
record "myproj-orch-2"
oh-rotate impl --still 2 --settle 1 >/dev/null; assert_status "rotate" $? 0
assert_contains "a rename before a rotation is followed" "$(oh_tmux capture-pane -p -J -S - -t "$pane")" "Report to myproj-orch-2."

# the orchestrator's own pickup line (oh-self-rotate): its own name, its handoff, and no report, wait or role dir
own=$(oh_pickup_line proj "$r" orchestrator)
assert_eq "the --self entry's line" "$own" "You are myproj-orch-2. Read $r/$T_STATE/handoffs/orchestrator.md from the top: its START HERE block is your prompt."
for w in "Report" "Wait" "$T_STATE/team/"; do
  case "$own" in *"$w"*) bad "the --self entry's line names $w" ;; *) ok "the --self entry's line has no $w" ;; esac
done
assert_contains "a spawned agent's line is unchanged" "$(oh_pickup_line proj "$r" impl)" "holds your role and the rules. Report to myproj-orch-2. Wait for its first message before any work."
# oh-self-rotate of the --self entry types the short line: impl's pane stands in for the orchestrator's own (a Claude there)
jq '.agents |= map(if .name == "impl" then . + {opencode_pid: .pane_pid, opencode_started: .pane_started} else select(.name != "orchestrator") end)' $T_STATE/team.json > "$T_TMP/t.json" && mv "$T_TMP/t.json" $T_STATE/team.json
oh-self-rotate impl --still 2 --settle 1; assert_status "oh-self-rotate returns at once" $? 0
for i in $(seq 1 40); do grep -q "rotated impl" $T_STATE/rotate.log 2>/dev/null && [ "$(grep -c 'rotated impl' $T_STATE/rotate.log)" -ge 2 ] && break; sleep 0.5; done
assert_contains "...and the orchestrator gets its own short line" "$(oh_tmux capture-pane -p -J -S - -t "$pane")" "GOT: You are proj-orchestrator. Read $r/$T_STATE/handoffs/impl.md from the top: its START HERE block is your prompt."

# --self records the name: --name, else the session's own, else none
# a fake opencode that seeds a scratch session named $SELF_NAME (as opencode does), then runs oh-spawn --self below itself
rm -f $T_STATE/team.json; mkdir -p "$T_TMP/cl2"
cat > "$T_TMP/cl2/opencode" << 'FAKE'
#!/usr/bin/env bash
python3 - "$OPENCODE_STATE_DIR/opencode.db" "sess-self" "$PWD" "$SELF_NAME" <<'PY'
import json, sqlite3, sys
db, sid, dir_, title = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4]
conn = sqlite3.connect(db)
conn.execute("create table if not exists session_v2 (id text primary key, directory text, title text, updated integer, time_busy integer)")
conn.execute("create table if not exists session_message (id text primary key, session_id text, type text, seq integer, data text)")
conn.execute("insert or replace into session_v2 (id, directory, title, updated, time_busy) values (?, ?, ?, 1796855355773, 0)", (sid, dir_, title))
conn.commit(); conn.close()
PY
jq -nc --arg id "sess-self" --arg t "$SELF_NAME" --arg d "$PWD" '[{id:$id, title:$t, updated:1796855355773, created:1796853368068, projectId:"p", directory:$d}]' > "$OPENCODE_STATE_DIR/sessions.json"
OH_FAKE_OPENCODE_SESSIONS="$OPENCODE_STATE_DIR/sessions.json" oh-spawn "$@"
echo rc=$? >> "$SELF_OUT"; sleep 30
FAKE
chmod +x "$T_TMP/cl2/opencode"
selfrun() { local o="$1"; shift; oh_tmux new-session -d -c "$r" -e "OPENHOUSE_HOME=$OPENHOUSE_HOME" -e "OPENCODE_STATE_DIR=$OPENCODE_STATE_DIR" -e "SELF_OUT=$o" -e "SELF_NAME=$SELF_NAME" "bash $T_TMP/cl2/opencode $(printf '%q ' "$@") >>$o 2>&1"; sleep 2; }
SELF_NAME="owner-orch" selfrun "$T_TMP/s1.out" --self --agent orchestrator
assert_contains "--self ran" "$(cat "$T_TMP/s1.out")" "rc=0"
assert_eq "--self records the session's own name" "$(jq -r '.agents[]|select(.name=="orchestrator").name_full' $T_STATE/team.json)" "owner-orch"
SELF_NAME="owner-orch" selfrun "$T_TMP/s2.out" --self --agent orchestrator --name "given name"
assert_eq "--name is recorded instead" "$(jq -r '.agents[]|select(.name=="orchestrator").name_full' $T_STATE/team.json)" "given name"
SELF_NAME='bad"name' selfrun "$T_TMP/s3.out" --self --agent orchestrator
assert_eq "a session name that is not typable is not recorded" "$(jq -r '.agents[]|select(.name=="orchestrator").name_full // "none"' $T_STATE/team.json)" "none"
SELF_NAME="x" selfrun "$T_TMP/s4.out" --self --agent orchestrator --name 'bad"name'
assert_contains "a --name that is not typable is refused" "$(cat "$T_TMP/s4.out")" "rc=4"
oh-spawn --agent x --role "$T_TMP/impl.md" --rules "$T_TMP/RULES.md" --model m --effort low --mode auto --name n >/dev/null 2>&1
assert_status "--name without --self is a usage error" $? 64
# --hub: an orchestrator working through the owner's hub records it, and its pickup line names it every time, so a
# rotation (oh-self-rotate, which clears it) does not lose who the owner talks through
SELF_NAME="owner-orch" selfrun "$T_TMP/s5.out" --self --agent orchestrator --hub hub
assert_contains "--self --hub ran" "$(cat "$T_TMP/s5.out")" "rc=0"
assert_eq "--hub is recorded" "$(jq -r '.agents[]|select(.name=="orchestrator").hub' $T_STATE/team.json)" "hub"
assert_contains "the orchestrator's pickup line names the hub" "$(oh_pickup_line proj "$r" orchestrator)" "The owner talks to you only through hub:"
SELF_NAME="owner-orch" selfrun "$T_TMP/s6.out" --self --agent orchestrator --hub 'bad"hub'
assert_contains "a --hub that is not typable is refused" "$(cat "$T_TMP/s6.out")" "rc=4"
SELF_NAME="owner-orch" selfrun "$T_TMP/s7.out" --self --agent orchestrator
assert_eq "registering again without --hub keeps it (a restart's re-register must not lose it)" "$(jq -r '.agents[]|select(.name=="orchestrator").hub // "none"' $T_STATE/team.json)" "hub"
SELF_NAME="owner-orch" selfrun "$T_TMP/s8.out" --self --agent orchestrator --no-hub
assert_eq "--no-hub drops it" "$(jq -r '.agents[]|select(.name=="orchestrator").hub // "none"' $T_STATE/team.json)" "none"
case "$(oh_pickup_line proj "$r" orchestrator)" in *"through"*) bad "a line names a hub nobody recorded" ;; *) ok "...and its line names none" ;; esac
oh-spawn --agent x --role "$T_TMP/impl.md" --rules "$T_TMP/RULES.md" --model m --effort low --mode auto --hub h >/dev/null 2>&1
assert_status "--hub without --self is a usage error" $? 64
cd /; t_teardown; t_done
