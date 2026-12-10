#!/usr/bin/env bash
. "$(dirname "$0")/lib.sh"
. "$OH_REPO_ROOT/bin/oh-lib.sh"
t_setup
r=$(t_repo proj); cd "$r" || exit 2; echo role > "$T_TMP/impl.md"; echo rules > "$T_TMP/RULES.md"
# the mode file (below) is how a test hands the fake opencode its behaviour: oh-spawn passes a pane only what it names,
# and a window cannot inherit a test's environment, so the harness writes the mode and the fake reads it.
# the instance starts WITHOUT the machine home (t_setup), so a pane that has it got it from oh-spawn
t_keep_tab keep
spawn() { oh-spawn --agent "$1" --role "$T_TMP/impl.md" --rules "$T_TMP/RULES.md" --model sonnet --effort medium --mode auto --still 2 --max-wait 15 "${@:2}"; }

pane=$(spawn impl --worktree "$T_TMP/proj-impl" --branch feat/x --base main --window 123456)
assert_status "spawn ok" $? 0
case "$pane" in ''|*[!0-9]*) bad "pane id" ;; *) ok "pane id" ;; esac
assert_eq "role copied" "$(cat $T_STATE/team/impl/role.md)" "role"
assert_eq "rules copied" "$(cat $T_STATE/team/impl/RULES.md)" "rules"
assert_contains "handoff skeleton" "$(cat $T_STATE/handoffs/impl.md)" "START HERE"
assert_eq "worktree on manifest" "$(oh-manifest list --kind worktree | jq -r .path)" "$T_TMP/proj-impl"
assert_eq "worktree is on its branch" "$(git -C "$T_TMP/proj-impl" rev-parse --abbrev-ref HEAD)" "feat/x"
assert_eq "kitty on manifest" "$(oh-manifest list --kind kitty | jq -r .pane)" "$pane"
assert_eq "registered" "$(jq -r .agent "$(oh_registry_dir)/$(oh_pane_key "$OH_KITTY_ADDRESS" "$pane").json")" "impl"
assert_eq "registered project" "$(jq -r .project "$(oh_registry_dir)/$(oh_pane_key "$OH_KITTY_ADDRESS" "$pane").json")" "$r"
rf="$(oh_registry_dir)/$(oh_pane_key "$OH_KITTY_ADDRESS" "$pane").json"
assert_eq "registered with the pane's process and start time" "$(jq -r '.pane_pid + "|" + .pane_started' "$rf")" "$(oh_pane_identity "$OH_KITTY_ADDRESS" "$pane" | tr '\t' '|')"
assert_eq "team.json model" "$(jq -r '.agents[0].model' $T_STATE/team.json)" "sonnet"
assert_eq "team.json window" "$(jq -r '.agents[0].window' $T_STATE/team.json)" "123456"
pane_nw=$(spawn nowin); assert_status "spawn with no --window" $? 0
assert_eq "...records no window (the default is a guess, never written)" "$(jq -r '.agents[] | select(.name == "nowin") | has("window")' $T_STATE/team.json)" "false"
# S1: a team.json that stays locked past the timeout is an error, not an agent running unrecorded
sleep 60 & lp=$!; t_track "$lp"; oh_lock_try "$r/$T_STATE/team.json.lock" "$(oh_holder_json "$lp")"
out=$(spawn locked 2>&1); rc=$?
assert_eq "a locked team.json: spawn exits 1" "$rc" "1"
assert_contains "...saying it could not record the agent" "$out" "could not record locked in team.json"
[ "$(jq -r '[.agents[] | select(.name == "locked")] | length' $T_STATE/team.json)" = 0 ] && ok "...and nothing was recorded" || bad "locked was recorded"
rm -rf "$r/$T_STATE/team.json.lock"; kill "$lp" 2>/dev/null
assert_eq "team.json pane" "$(jq -r '.agents[0].pane' $T_STATE/team.json)" "$pane"
screen=$(t_screen "$pane")
assert_eq "the pane's window is named for the agent" "$(oh_window_title "" "$pane")" "impl"
assert_contains "model recorded, run by the owner's opencode.json" "$(jq -r '.agents[]|select(.name=="impl").model' $T_STATE/team.json)" "sonnet"
assert_contains "mode recorded" "$(jq -r '.agents[]|select(.name=="impl").mode' $T_STATE/team.json)" "auto"
assert_contains "machine home handed to the pane (A3)" "$screen" "OPENHOUSE_HOME=$OPENHOUSE_HOME"
assert_contains "the delete guard comes first in the pane's PATH" "$screen" "PATH0=$OH_REPO_ROOT/bin/guard"
assert_contains "agent and project handed to the pane" "$screen" "OH_AGENT=impl OH_PROJECT=$r"
assert_contains "pickup line sent once idle" "$screen" "Read $r/$T_STATE/handoffs/impl.md"
assert_contains "pickup line names the orchestrator" "$screen" "Report to proj-orchestrator"
for banned in oh-spawn oh-rotate oh-self-rotate oh-push oh-cleanup "oh-gate " "oh-slot run" "oh-slot acquire" oh-remote-sync "Bash(git" "oh-manifest"; do
  case "$screen" in *"ARGV: $banned"*) bad "a pane command must not contain $banned" ;; *) ok "a pane command does not contain $banned" ;; esac
done

spawn x --mode yolo >/dev/null 2>&1; assert_status "unknown mode refused" $? 4
oh-spawn --agent x --role "$T_TMP/impl.md" --rules "$T_TMP/RULES.md" --model m --effort low --mode bypassPermissions >/dev/null 2>&1
assert_status "bypassPermissions refused" $? 4
spawn x --worktree "$T_TMP/proj-x" --branch -evil --base main >/dev/null 2>&1; assert_status "branch starting with - refused" $? 4
spawn x --worktree "$T_TMP/proj-x" --branch b --base -evil >/dev/null 2>&1; assert_status "base starting with - refused" $? 4
[ ! -e "$T_TMP/proj-x" ] && ok "refusals created nothing" || bad "a refused spawn created a worktree"
mkdir "$T_TMP/taken"
spawn y --worktree "$T_TMP/taken" --branch b --base main >/dev/null 2>&1; assert_status "existing unlisted path refused" $? 4
spawn "../evil" >/dev/null 2>&1; assert_status "bad agent name refused" $? 4
for loc in C en_US.UTF-8; do   # and é, ß and a fullwidth letter, in a model, an effort or a branch
  (export LC_ALL=$loc; spawn x --model sonné >/dev/null 2>&1); assert_status "a non-ASCII model is refused under $loc" $? 4
  (export LC_ALL=$loc; spawn x --effort ｈigh >/dev/null 2>&1); assert_status "a non-ASCII effort is refused under $loc" $? 4
  (export LC_ALL=$loc; spawn x --worktree "$T_TMP/proj-loc" --branch feat/é --base main >/dev/null 2>&1); assert_status "a non-ASCII branch is refused under $loc" $? 4
  (export LC_ALL=$loc; spawn x --worktree "$T_TMP/proj-loc" --branch b --base maiß >/dev/null 2>&1); assert_status "a non-ASCII base is refused under $loc" $? 4
done
[ ! -e "$T_TMP/proj-loc" ] && ok "and none of them made a worktree" || bad "a non-ASCII refusal made a worktree"
for loc in C en_US.UTF-8; do   # bash 3.2's [a-z] takes capitals in en_US.UTF-8, so the rule is checked under both
  (export LC_ALL=$loc; spawn Upper >/dev/null 2>&1); assert_status "a capital in an agent name is refused under $loc" $? 4
done
[ ! -e "$r/$T_STATE/evil" ] && [ -z "$(t_window_titles | grep evil)" ] && ok "a refused name wrote and started nothing" || bad "a refused agent name left state behind"
spawn z --no-claude cat >/dev/null 2>&1; assert_status "no --no-claude (A21)" $? 64

# a dialog is never answered: stop with exit 5 and nothing typed
printf 'dialog' > "$OPENHOUSE_HOME/test-fake-mode"
pane=$(spawn dlg 2>/dev/null); assert_status "a dialog stops the spawn" $? 5
assert_eq "no pickup line typed into a dialog" "$(oh_pane_text "$(jq -r '.agents[]|select(.name=="dlg").pane' $T_STATE/team.json)" | grep -c 'Read .*handoffs')" "0"
rm -f "$OPENHOUSE_HOME/test-fake-mode"

# model and effort are not options to claude
spawn m1 --model -x >/dev/null 2>&1; assert_status "a model starting with - refused" $? 4
oh-spawn --agent m2 --role "$T_TMP/impl.md" --rules "$T_TMP/RULES.md" --model sonnet --effort --dangerous --mode auto >/dev/null 2>&1; assert_status "an effort starting with - refused" $? 4

# the manifest is written before the registry, so a failed registry write still leaves the pane cleanable
mkdir -p "$(oh_registry_dir)"; chmod 555 "$(oh_registry_dir)"
spawn late >/dev/null 2>&1; late_rc=$?
chmod 755 "$(oh_registry_dir)"
[ "$late_rc" -ne 0 ] && ok "a failed registry write fails the spawn" || bad "a failed registry write was ignored"
assert_eq "...and the pane is on the manifest" "$(oh-manifest list --kind kitty | jq -r 'select(.agent=="late")|.agent')" "late"

# a pane whose process cannot be read is never registered: no file without identity
mkdir -p "$T_TMP/shim"; REALKITTY=$(command -v kitty)
printf '#!/bin/sh\ncase "$*" in *ls*) exit 1 ;; esac\nexec %s "$@"\n' "$REALKITTY" > "$T_TMP/shim/kitty"; chmod +x "$T_TMP/shim/kitty"
ghost=$(kitty @ --to "$OH_KITTY_ADDRESS" launch --type tab --tab-title ghost --title ghost --cwd "$r" -- bash -c 'sleep 30')
(cd "$r" && PATH="$T_TMP/shim:$PATH" KITTY_WINDOW_ID="$ghost" KITTY_LISTEN_ON="$OH_KITTY_ADDRESS" oh-spawn --self --agent ghostly --window 1 >/dev/null 2>&1); assert_status "--self on a pane whose process cannot be read fails" $? 1
[ -e "$(oh_registry_dir)/$(oh_pane_key "$OH_KITTY_ADDRESS" "$ghost").json" ] && bad "a registry file without identity was written" || ok "...and no registry file was written"

# the pane's own process is opencode: a spawned pane runs opencode, not a shell that happens to run the command
fpane=$(spawn fk 2>/dev/null)
fpid=$(oh_pane_pid "$OH_KITTY_ADDRESS" "$fpane"); oh_is_opencode "$fpid" && ok "a spawned pane's own process is opencode" || bad "the pane's process is $(ps -o args= -p "$fpid"), not opencode"

# an agent that is not an orchestrator records no session file: oh-spawn passes no session to the pane, and only --self registers one
printf 'hook' > "$OPENHOUSE_HOME/test-fake-mode"; hpane=$(spawn hk 2>/dev/null); rm -f "$OPENHOUSE_HOME/test-fake-mode"
sleep 1
[ -e $T_STATE/team/hk/session.json ] && bad "a spawned agent's pane wrote a session file" || ok "a spawned agent records no session file"

# --self runs inside a Claude session: a stand-in whose argv reads as one (an interpreter running a script named opencode)
mkdir -p "$T_TMP/cl"; printf '#!/usr/bin/env bash\noh-spawn "$@"; echo rc=$? >>"$SELF_OUT"; sleep 30\n' > "$T_TMP/cl/opencode"
noclaude=$(kitty @ --to "$OH_KITTY_ADDRESS" launch --type tab --tab-title noclaude --title noclaude --cwd "$r" --env "OPENHOUSE_HOME=$OPENHOUSE_HOME" -- bash -c "oh-spawn --self --agent orchestrator --window 1 >$T_TMP/noclaude.out 2>&1; echo rc=\$? >>$T_TMP/noclaude.out; sleep 30")
sleep 2
assert_contains "--self outside a Claude session is refused" "$(cat "$T_TMP/noclaude.out")" "rc=1"
[ -e "$(oh_registry_dir)/$(oh_pane_key "$OH_KITTY_ADDRESS" "$noclaude").json" ] && bad "--self registered without a Claude ancestor" || ok "...and nothing was registered for it"

# register-self (F1): the orchestrator's own pane, no window, no claude, and never on the manifest
tmux_o=$(kitty @ --to "$OH_KITTY_ADDRESS" launch --type tab --tab-title orch --title orch --cwd "$r" --env "OPENHOUSE_HOME=$OPENHOUSE_HOME" --env "SELF_OUT=$T_TMP/self.out" -- bash -c "bash $T_TMP/cl/opencode --self --agent orchestrator --window 200000 >$T_TMP/self.out 2>&1")
sleep 2
k=$(oh_pane_key "$OH_KITTY_ADDRESS" "$tmux_o")
assert_eq "self: registered" "$(jq -r .agent "$(oh_registry_dir)/$k.json")" "orchestrator"
assert_eq "self: registered with the pane's identity" "$(jq -r '.pane_pid + "|" + .pane_started' "$(oh_registry_dir)/$k.json")" "$(oh_pane_identity "$OH_KITTY_ADDRESS" "$tmux_o" | tr '\t' '|')"
assert_eq "self: the opencode process is recorded in the registry and team.json alike" "$(jq -r '.opencode_pid + "|" + .opencode_started' "$(oh_registry_dir)/$k.json")" "$(jq -r '.agents[]|select(.name=="orchestrator")|.opencode_pid + "|" + .opencode_started' $T_STATE/team.json)"
cpid=$(jq -r .opencode_pid "$(oh_registry_dir)/$k.json"); oh_opencode_is "$cpid" "$(jq -r .opencode_started "$(oh_registry_dir)/$k.json")" && ok "...and it is that live opencode process" || bad "the recorded opencode process is not live opencode"
assert_eq "a spawned agent records no opencode process (its pane lives as long as its command)" "$(jq -r 'select(.agent=="impl")|.opencode_pid // "none"' "$rf")" "none"
assert_eq "self: team.json" "$(jq -r '.agents[]|select(.name=="orchestrator")|.pane' $T_STATE/team.json)" "$tmux_o"
assert_eq "self: window" "$(jq -r '.agents[]|select(.name=="orchestrator")|.window' $T_STATE/team.json)" "200000"
assert_eq "self: not on the manifest (cleanup would kill the owner's pane)" "$(oh-manifest list --kind kitty | jq -r --arg p "$tmux_o" 'select(.pane==$p)|.pane')" ""
oh_send_keys "$tmux_o" "" C-c 2>/dev/null
n1=$(jq '.agents|length' $T_STATE/team.json)
tmux_o2=$(kitty @ --to "$OH_KITTY_ADDRESS" launch --type tab --tab-title orch2 --title orch2 --cwd "$r" --env "OPENHOUSE_HOME=$OPENHOUSE_HOME" --env "SELF_OUT=$T_TMP/self2.out" -- bash -c "bash $T_TMP/cl/opencode --self --agent orchestrator --window 200000 >$T_TMP/self2.out 2>&1")
sleep 2
assert_eq "self: idempotent per agent (one orchestrator entry)" "$(jq '[.agents[]|select(.name=="orchestrator")]|length' $T_STATE/team.json)" "1"
assert_eq "self: second call moves the entry to the calling pane" "$(jq -r '.agents[]|select(.name=="orchestrator")|.pane' $T_STATE/team.json)" "$tmux_o2"
oh-spawn --self --agent orchestrator --window 1 >/dev/null 2>&1; assert_status "self outside kitty refused" $? 2
oh-spawn --self --agent orchestrator --window 1 --model m >/dev/null 2>&1; assert_status "self takes no spawn arguments" $? 64
# --self for a name that belongs to a spawned pane is refused (it would re-point a managed agent at the caller)
kitty @ --to "$OH_KITTY_ADDRESS" launch --type tab --tab-title orchx --title orchx --cwd "$r" --env "OPENHOUSE_HOME=$OPENHOUSE_HOME" -- bash -c "oh-spawn --self --agent impl --window 1 >$T_TMP/selfx.out 2>&1; echo rc=\$? >>$T_TMP/selfx.out; sleep 30" >/dev/null
sleep 2
assert_contains "self refused for a managed agent's name" "$(cat "$T_TMP/selfx.out")" "rc=4"
assert_eq "...and impl's pane is unchanged" "$(jq -r '.agents[]|select(.name=="impl").pane' $T_STATE/team.json)" "$(oh-manifest list --kind kitty | jq -r 'select(.agent=="impl")|.pane')"
# with no --session an agent goes beside the pane that spawns it, when that pane is on the instance it is spawned on
assert_eq "outside kitty: the project's own tab" "$(jq -r '.agents[]|select(.name=="impl").session' $T_STATE/team.json)" "oh-$(oh_project_key "$r")"
orchpane=$(kitty @ --to "$OH_KITTY_ADDRESS" launch --type tab --tab-title myorch --title myorch --cwd "$r" -- bash -c 'sleep 600')
KITTY_LISTEN_ON="$OH_KITTY_ADDRESS" KITTY_WINDOW_ID="$orchpane" spawn beside >/dev/null; assert_status "spawn from inside a pane" $? 0
assert_eq "...lands in that pane's own tab" "$(oh_window_tab "" "$(jq -r '.agents[]|select(.name=="beside").pane' $T_STATE/team.json)")" "myorch"
assert_eq "...and team.json says so" "$(jq -r '.agents[]|select(.name=="beside").session' $T_STATE/team.json)" "myorch"
KITTY_LISTEN_ON="unix:/nonexistent/other-server.sock" KITTY_WINDOW_ID="$orchpane" spawn elsewhere >/dev/null; assert_status "spawn from a pane on another instance" $? 0
assert_eq "...goes to the project's own tab" "$(jq -r '.agents[]|select(.name=="elsewhere").session' $T_STATE/team.json)" "oh-$(oh_project_key "$r")"
KITTY_LISTEN_ON="$OH_KITTY_ADDRESS" KITTY_WINDOW_ID="$orchpane" spawn named --session chosen >/dev/null; assert_status "spawn with --session from inside a pane" $? 0
assert_eq "...--session still wins" "$(jq -r '.agents[]|select(.name=="named").session' $T_STATE/team.json)" "chosen"
cd /; t_teardown; t_done
