#!/usr/bin/env bash
# The hub sees every orchestrator and team of a project: the team roots (its home, then each worktree of its repository that has a
# team.json), not only the home. A session named after the project counts as its orchestrator when it runs in the home.
. "$(dirname "$0")/lib.sh"
. "$OH_REPO_ROOT/bin/oh-lib.sh"
t_setup
t_keep_tab keep
H="$T_TMP/work"; mkdir -p "$H"; H=$(cd "$H" && pwd -P); P="$H/$T_HUB"
hub() { (cd "$H" && oh-hub "$@"); }
mk() { local d="$H/$1"; mkdir -p "$d"; git -C "$d" init -q -b main; git -C "$d" config user.email t@t; git -C "$d" config user.name t
       echo x > "$d/README"; git -C "$d" add README; git -C "$d" commit -qm init; }
live_pid() {  # live_pid <cwd>: a running process named opencode; prints its pid (for team.json entries)
  ( exec -a opencode sleep 60 ) >/dev/null 2>&1 & local p=$!; disown "$p"; t_track "$p"; sleep 0.2
  echo "$p"
}
seed() {  # seed <id> <title> <dir> <updated> <busy>: a session in opencode's store (fake list + sqlite); prints the id
  local sid="$1" title="$2" dir="$3" updated="${4:-1796855355773}" busy="${5:-0}" db sessions
  db="$OPENCODE_STATE_DIR/opencode.db"
  python3 - "$db" "$sid" "$dir" "$title" "$updated" "$busy" <<'PY'
import sqlite3, sys
db, sid, dir_, title, updated, busy = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4], int(sys.argv[5]), int(sys.argv[6])
conn = sqlite3.connect(db)
conn.execute("create table if not exists session_v2 (id text primary key, directory text, title text, updated integer, time_busy integer)")
conn.execute("insert or replace into session_v2 (id, directory, title, updated, time_busy) values (?, ?, ?, ?, ?)", (sid, dir_, title, updated, busy))
conn.commit(); conn.close()
PY
  sessions="$T_TMP/sessions.json"
  if [ -f "$sessions" ]; then
    jq -c --arg id "$sid" --arg t "$title" --arg d "$dir" --argjson u "$updated" '[.[] | select(.id != $id)] + [{id:$id, title:$t, updated:$u, created:1, projectId:"p", directory:$d}]' "$sessions" > "$sessions.tmp" && mv "$sessions.tmp" "$sessions"
  else
    jq -nc --arg id "$sid" --arg t "$title" --arg d "$dir" --argjson u "$updated" '[{id:$id, title:$t, updated:$u, created:1, projectId:"p", directory:$d}]' > "$sessions"
  fi
  export OH_FAKE_OPENCODE_SESSIONS="$sessions"
  printf '%s\n' "$sid"
}
end_session() {  # end_session <sid>: the conversation ends (nothing holds it any more)
  sqlite3 "$OPENCODE_STATE_DIR/opencode.db" "update session_v2 set time_busy=0 where id='$1'" 2>/dev/null
}
proj() { hub status app --json | jq -r "$1"; }
mk app; mk other
hub init >/dev/null; hub add app --home app >/dev/null; hub add other --home other >/dev/null
mkdir -p "$T_TMP/cl"; printf '#!/usr/bin/env bash\ncd "%s" && oh-hub self "$@"\n' "$H" > "$T_TMP/cl/opencode"; bash "$T_TMP/cl/opencode" --name hub >/dev/null
WT="$H/app-wt"; git -C "$H/app" worktree add -q "$WT" -b team; WT=$(cd "$WT" && pwd -P)
mkdir -p "$WT/$T_STATE/team/orchestrator"
kp=$(t_first_window_in keep); ki=$(oh_pane_identity "$OH_KITTY_ADDRESS" "$kp")

# ---- a team registered in a worktree of the home is seen ----
assert_eq "no team anywhere: none" "$(proj '.projects[0].orchestrator.state')" "none"
CP=$(live_pid "$WT")
jq -nc --arg k "$OH_KITTY_ADDRESS" --arg kp "$kp" --arg p "${ki%%$'\t'*}" --arg s "${ki#*$'\t'}" --arg c "$CP" --arg cs "$(oh_lstart "$CP")" \
  '{agents:[{name:"orchestrator", pane:$kp, socket:$k, pane_pid:$p, pane_started:$s, opencode_pid:$c, opencode_started:$cs, name_full:"app-orchestrator"},
            {name:"impl", pane:$kp, socket:$k, pane_pid:$p, pane_started:$s}]}' > "$WT/$T_STATE/team.json"
assert_eq "an orchestrator registered in a worktree of the home runs" "$(proj '.projects[0].orchestrator.state')" "running"
assert_eq "...its agents are listed, each with its worktree" "$(proj '.projects[0].agents | map([.name, .worktree] | join("@")) | join(",")')" "impl@$WT"
assert_contains "...the plain status names it" "$(hub status app)" "running"
# status reads each team root's levels once per project (the home and the worktree: two), not once for the orchestrator and again for the agents
CB="$T_TMP/ctxbin"; rm -rf "$CB"; mkdir -p "$CB"; cp -R "$OH_REPO_ROOT/bin/." "$CB/"; t_plugin_beside "$CB"; mv "$CB/oh-context" "$CB/oh-context.real"
printf '#!/bin/bash\necho "$OH_PROJECT" >> "%s/ctx.calls"\nexec "%s/oh-context.real" "$@"\n' "$T_TMP" "$CB" > "$CB/oh-context"; chmod +x "$CB/oh-context"
: > "$T_TMP/ctx.calls"; (cd "$H" && "$CB/oh-hub" status app --json >/dev/null)
assert_eq "oh-context ran once for each team root in one status call" "$(sort "$T_TMP/ctx.calls" | uniq -c | awk '{print $1}' | tr '\n' ' ')" "1 1 "
assert_eq "...for the home and the worktree" "$(wc -l < "$T_TMP/ctx.calls" | tr -d ' ')" "2"
# an orchestrator whose tokens exceed the window that is only assumed shows as unknown, never as a percent over 100
t_seed_session "sess-big" "$WT" orchestrator 1500000 >/dev/null
jq -nc '{session_id:"sess-big", source:"spawned"}' > "$WT/$T_STATE/team/orchestrator/session.json"
assert_eq "the status carries no context number when the window is unknown" "$(proj '.projects[0].orchestrator | has("context")')" "false"
assert_eq "...it says the window is unknown, with the tokens" "$(proj '.projects[0].orchestrator | [.context_unknown, .context_tokens] | map(tostring) | join(" ")')" "true 1500000"
assert_eq "...and no context in the whole status is over 100" "$(hub status app --json | jq '[.. | .context? | numbers | select(. > 100)] | length')" "0"
rm "$WT/$T_STATE/team/orchestrator/session.json"
mkdir -p "$H/app/$T_STATE"
jq -c '{agents: [.agents[] | select(.name == "orchestrator")]}' "$WT/$T_STATE/team.json" > "$H/app/$T_STATE/team.json"
assert_eq "registered in both roots (same process): it counts once, as running" "$(proj '.projects[0].orchestrator.state')" "running"
assert_eq "...and is not listed among the agents" "$(proj '.projects[0].agents | map(.name) | sort | join(",")')" "impl"
rm "$H/app/$T_STATE/team.json"
assert_eq "a team in a worktree of another project's home is not this project's" "$(hub status other --json | jq -r '.projects[0].orchestrator.state')" "none"
hub dialog app impl >/dev/null 2>"$T_TMP/d.err"; rc=$?
case "$(cat "$T_TMP/d.err")" in *"no agent named"*) bad "an agent in a worktree's team is not found by dialog" ;; *) ok "an agent in a worktree's team is found by oh-hub dialog (exit $rc)" ;; esac
hub dialog app nobody >/dev/null 2>"$T_TMP/d.err"; assert_status "...and one on no team is not" $? 2
kill "$CP" 2>/dev/null; sleep 0.3
assert_eq "its opencode gone: stopped" "$(proj '.projects[0].orchestrator.state')" "stopped"

# ---- wake resumes from the root the orchestrator was found in ----
jq -nc '{session_id:"sess-wt", source:"spawned"}' > "$WT/$T_STATE/team/orchestrator/session.json"
wp=$(hub wake app --mode auto --still 2 --max-wait 15 2>"$T_TMP/wake.err"); assert_status "wake of a worktree orchestrator" $? 0
screen=$(t_screen "$wp")
assert_contains "...resumes the session recorded in the worktree" "$screen" "ARGV: sess-wt"
assert_eq "...in the worktree it was found in" "$(oh_window_cwd "" "$wp")" "$WT"
kitty @ --to "$OH_KITTY_ADDRESS" close-window --match "id:$wp" 2>/dev/null; rm -f "$P/panes/app.json"

# ---- a session named after the project, in the home, is its orchestrator ----
rm -rf "$WT/$T_STATE/team.json"
assert_eq "no team.json and no session: none" "$(proj '.projects[0].orchestrator.state')" "none"
LP=$(seed "sess-live-home" app "$H/app" 1796855355773 1)
assert_eq "a live session named just <project>, running in the home, counts" "$(proj '.projects[0].orchestrator.state')" "unregistered"
end_session "$LP"; sleep 0.3
LP=$(seed "sess-live-other" app "$H/other" 1796855355773 1)
assert_eq "...one named <project> in another folder does not" "$(proj '.projects[0].orchestrator.state')" "none"
end_session "$LP"; sleep 0.3
LP=$(seed "sess-live-builder" app-builder "$H/app" 1796855355773 1)
assert_eq "...and a home session with another name does not" "$(proj '.projects[0].orchestrator.state')" "none"
end_session "$LP"

# ---- an orchestrator that ended unregistered is resumed from opencode's own store ----
# Nothing is recorded (no team.json entry, no session.json): a session in the home or a worktree root, titled
# <project>-orchestrator there, is the conversation. The newest such session across the roots is the candidate.
mk res; hub add res --home res >/dev/null
RT="$H/res-wt"; git -C "$H/res" worktree add -q "$RT" -b rteam; RT=$(cd "$RT" && pwd -P); mkdir -p "$RT/$T_STATE"; echo '{"agents":[]}' > "$RT/$T_STATE/team.json"
HOME_RES="$H/res"
rs() { hub status res --json | jq -r "$1"; }
assert_eq "no session: none" "$(rs '.projects[0].orchestrator.state')" "none"
hub wake res >/dev/null 2>"$T_TMP/w.err"; assert_status "...and wake has nothing to resume" $? 2
seed aaaa1111-0000-0000-0000-000000000001 res-orchestrator "$HOME_RES" 1000 0 >/dev/null
assert_eq "a session titled <project>-orchestrator in the home is resumable" "$(rs '.projects[0].orchestrator.state')" "resumable"
assert_eq "...with its session id" "$(rs '.projects[0].orchestrator.session_id')" "aaaa1111-0000-0000-0000-000000000001"
assert_contains "...the plain status says so" "$(hub status res)" "stopped, not registered (resumable)"
seed bbbb2222-0000-0000-0000-000000000002 res-orchestrator "$HOME_RES" 2000 0 >/dev/null
assert_eq "the newest session in the home wins" "$(rs '.projects[0].orchestrator.session_id')" "bbbb2222-0000-0000-0000-000000000002"
seed cccc3333-0000-0000-0000-000000000003 res-builder "$HOME_RES" 3000 0 >/dev/null
assert_eq "a newer session with another title is not taken" "$(rs '.projects[0].orchestrator.session_id')" "bbbb2222-0000-0000-0000-000000000002"
seed dddd4444-0000-0000-0000-000000000004 res-orchestrator "$H/elsewhere" 4000 0 >/dev/null
assert_eq "...nor one that lives in a folder that is no team root" "$(rs '.projects[0].orchestrator.session_id')" "bbbb2222-0000-0000-0000-000000000002"
seed eeee5555-0000-0000-0000-000000000005 res-orchestrator "$RT" 5000 0 >/dev/null
assert_eq "a session in a worktree root counts, and its newer match wins" "$(rs '.projects[0].orchestrator.session_id')" "eeee5555-0000-0000-0000-000000000005"
seed eeee5555-0000-0000-0000-000000000005 res-orchestrator "$RT" 1500 0 >/dev/null
assert_eq "...and an older one there loses to the home's" "$(rs '.projects[0].orchestrator.session_id')" "bbbb2222-0000-0000-0000-000000000002"
assert_eq "the home's conversation is the one recorded" "$(rs '.projects[0].orchestrator.session_id')" "bbbb2222-0000-0000-0000-000000000002"
# wake
wp=$(umask 077; hub wake res --mode auto --still 2 --max-wait 15 2>"$T_TMP/w.err"); assert_status "wake resumes it" $? 0
screen=$(t_screen "$wp")
assert_contains "...the session has the caller's umask (077), not the hub's 022" "$screen" "UMASK: 0077"
assert_contains "...by session id" "$screen" "ARGV: bbbb2222-0000-0000-0000-000000000002"
assert_contains "...named <project>-orchestrator" "$screen" "You are res-orchestrator"
assert_contains "...the wake line carries --agent orchestrator" "$screen" "oh-spawn --self --agent orchestrator"
assert_eq "...in the root whose session it was" "$(oh_window_cwd "" "$wp")" "$HOME_RES"
hub wake res --still 2 --max-wait 15 >/dev/null 2>&1; assert_status "a second wake while the first is coming up is refused" $? 4
kitty @ --to "$OH_KITTY_ADDRESS" close-window --match "id:$wp" 2>/dev/null; rm -f "$P/panes/res.json"
sqlite3 "$OPENCODE_STATE_DIR/opencode.db" "update session_v2 set time_busy=1 where id='bbbb2222-0000-0000-0000-000000000002'"
hub wake res --still 2 --max-wait 15 >/dev/null 2>"$T_TMP/w.err"; assert_status "a live session already holding that conversation refuses the wake" $? 4
assert_contains "...and says so" "$(cat "$T_TMP/w.err")" "already open in a live session"
sqlite3 "$OPENCODE_STATE_DIR/opencode.db" "update session_v2 set time_busy=0 where id='bbbb2222-0000-0000-0000-000000000002'"

# ---- two different orchestrators: a stale one in the home, a live one in a worktree. The live one is the orchestrator ----
mk two; hub add two --home two >/dev/null
T2="$H/two-wt"; git -C "$H/two" worktree add -q "$T2" -b two-team; T2=$(cd "$T2" && pwd -P); mkdir -p "$T2/$T_STATE/team/orchestrator" "$H/two/$T_STATE/team/orchestrator"
T3="$H/two-wt3"; git -C "$H/two" worktree add -q "$T3" -b two-team3; T3=$(cd "$T3" && pwd -P); mkdir -p "$T3/$T_STATE"
DEAD=$( ( exec -a opencode sleep 0.1 ) >/dev/null 2>&1 & echo $! ); sleep 0.4
jq -nc --arg k "$OH_KITTY_ADDRESS" --arg kp "$kp" --arg p "${ki%%$'\t'*}" --arg c "$DEAD" \
  '{agents:[{name:"orchestrator", pane:$kp, socket:$k, pane_pid:$p, pane_started:"Mon Jan  1 00:00:00 2001", opencode_pid:$c, opencode_started:"Mon Jan  1 00:00:00 2001", name_full:"two-orchestrator"}]}' > "$H/two/$T_STATE/team.json"
jq -nc '{session_id:"sess-home-old", source:"spawned"}' > "$H/two/$T_STATE/team/orchestrator/session.json"
TP=$(live_pid "$T2")
jq -nc --arg k "$OH_KITTY_ADDRESS" --arg kp "$kp" --arg p "${ki%%$'\t'*}" --arg s "${ki#*$'\t'}" --arg c "$TP" --arg cs "$(oh_lstart "$TP")" \
  '{agents:[{name:"orchestrator", pane:$kp, socket:$k, pane_pid:$p, pane_started:$s, opencode_pid:$c, opencode_started:$cs, name_full:"two-orchestrator"},
            {name:"impl", pane:$kp, socket:$k, pane_pid:$p, pane_started:$s}]}' > "$T2/$T_STATE/team.json"
jq -nc --arg k "$OH_KITTY_ADDRESS" --arg kp "$kp" --arg p "${ki%%$'\t'*}" --arg s "${ki#*$'\t'}" \
  '{agents:[{name:"orchestrator", pane:$kp, socket:$k, pane_pid:$p, pane_started:$s}]}' > "$T3/$T_STATE/team.json"
ts() { hub status two --json | jq -r "$1"; }
assert_eq "a live orchestrator in a worktree wins over a stale one in the home: running" "$(ts '.projects[0].orchestrator.state')" "running"
assert_eq "...the agents are the impl alone, plus the spawned agent that only shares the orchestrator's name in a third root" "$(ts '.projects[0].agents | map([.name, (.worktree | sub(".*/"; ""))] | join("@")) | join(",")')" "impl@two-wt,orchestrator@two-wt3"
hub wake two --mode auto --still 2 --max-wait 15 >/dev/null 2>"$T_TMP/w2.err"; assert_status "wake refuses: the live orchestrator is running" $? 4
assert_contains "...saying so" "$(cat "$T_TMP/w2.err")" "running"
assert_eq "...and no pane was started for it" "$(ls "$P/panes" 2>/dev/null | grep -c '^two\.json$')" "0"
kill "$TP" 2>/dev/null

# ---- an agent name used in two team roots of one project: told apart by the root ----
mk dup; hub add dup --home dup >/dev/null
DW="$H/dup-wt"; git -C "$H/dup" worktree add -q "$DW" -b dup-team; DW=$(cd "$DW" && pwd -P); mkdir -p "$DW/$T_STATE" "$H/dup/$T_STATE"
pb=$(t_window keep twin 'sleep 600'); pbi=$(oh_pane_identity "$OH_KITTY_ADDRESS" "$pb")
for pair in "$H/dup:$kp:${ki%%$'\t'*}:${ki#*$'\t'}" "$DW:$pb:${pbi%%$'\t'*}:${pbi#*$'\t'}"; do
  IFS=: read -r droot dpane dpp dps <<< "$pair"
  jq -nc --arg k "$OH_KITTY_ADDRESS" --arg p "$dpane" --arg pp "$dpp" --arg ps "$dps" '{agents:[{name:"impl", pane:$p, socket:$k, pane_pid:$pp, pane_started:$ps}]}' > "$droot/$T_STATE/team.json"
done
ds() { hub status dup --json | jq -r "$1"; }
assert_eq "the name is listed once per root, each with its root" "$(ds '.projects[0].agents | map(.worktree) | sort | join(",")')" "$(printf '%s\n%s' "$H/dup" "$DW" | sort | tr '\n' ',' | sed 's/,$//')"
assert_eq "...and a ref that tells them apart" "$(ds '.projects[0].agents | map(.ref) | sort | join(",")')" "$(printf '%s\n%s' "impl@$H/dup" "impl@$DW" | sort | tr '\n' ',' | sed 's/,$//')"
assert_eq "a name used once keeps its bare name as the ref" "$(hub status app --json | jq -r '.projects[0].agents[0].ref')" "$(hub status app --json | jq -r '.projects[0].agents[0].name')"
hub dialog dup impl >/dev/null 2>"$T_TMP/amb.err"; assert_status "a dialog for the ambiguous name is refused" $? 4
assert_contains "...naming each root" "$(cat "$T_TMP/amb.err")" "impl@$DW"
assert_contains "...both of them" "$(cat "$T_TMP/amb.err")" "impl@$H/dup"
hub dialog dup "impl@$DW" >/dev/null 2>"$T_TMP/d1.err"
assert_contains "a dialog for name@root reads that root's pane" "$(cat "$T_TMP/d1.err")" "pane $pb"
hub dialog dup "impl@$H/dup" >/dev/null 2>"$T_TMP/d2.err"
assert_contains "...and the other root's pane for the other" "$(cat "$T_TMP/d2.err")" "pane $kp"
hub dialog dup "impl@$H/nowhere" >/dev/null 2>"$T_TMP/d3.err"; assert_status "a root the name is not in is not found" $? 2
kitty @ --to "$OH_KITTY_ADDRESS" close-window --match "id:$pb" 2>/dev/null; sleep 0.5
assert_contains "the plain status names the root of a stopped one of two same-named agents" "$(hub status dup)" "impl@$DW stopped"

# ---- oh-hub run reaches an orchestrator registered only in a worktree: its pane is read from that root's team.json ----
mk wr; hub add wr --home wr >/dev/null
WR="$H/wr-wt"; git -C "$H/wr" worktree add -q "$WR" -b wr-team; WR=$(cd "$WR" && pwd -P); mkdir -p "$WR/$T_STATE/team/orchestrator"
SB="$T_TMP/b.sock"
env -u OPENHOUSE_HOME kitty --detach --start-as=hidden --listen-on unix:"$SB" >/dev/null 2>&1
for i in $(seq 1 40); do kitty @ --to "unix:$SB" ls >/dev/null 2>&1 && break; sleep 0.5; done
WRPANE=$(kitty @ --to "unix:$SB" launch --type tab --tab-title wrb --title wrb --cwd "$WR" --env OH_FAKE_OPENCODE=idle -- bash -c 'exec opencode') || WRPANE=""
( exec -a opencode sleep 300 ) >/dev/null 2>&1 & WRC=$!; disown "$WRC"; t_track "$WRC"; sleep 0.3
wi=$(oh_pane_identity "unix:$SB" "$WRPANE")
jq -nc --arg k "unix:$SB" --arg p "$WRPANE" --arg pp "${wi%%$'\t'*}" --arg ps "${wi#*$'\t'}" --arg c "$WRC" --arg cs "$(oh_lstart "$WRC")" \
  '{agents:[{name:"orchestrator", pane:$p, socket:$k, pane_pid:$pp, pane_started:$ps, opencode_pid:$c, opencode_started:$cs, name_full:"wr-orchestrator"}]}' > "$WR/$T_STATE/team.json"
jq -nc '{session_id:"sess-wr", source:"spawned"}' > "$WR/$T_STATE/team/orchestrator/session.json"
wt1=$(hub task wr --text "Work the queue"); wt1=${wt1%%$'\t'*}
rp=$(hub run wr overnight "$wt1" --still 2 --max-wait 15 2>"$T_TMP/r.err"); assert_status "run overnight for an orchestrator registered in a worktree" $? 0
assert_eq "...typed into its pane, on its own instance" "$rp" "$WRPANE"
assert_contains "...the fixed line" "$(kitty @ --to "unix:$SB" get-text --ansi --extent all --match "id:$WRPANE" | oh_pane_clean)" "GOT: /$T_PLUGIN:overnight Task $wt1"
t_done
