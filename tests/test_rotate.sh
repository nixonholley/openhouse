#!/usr/bin/env bash
. "$(dirname "$0")/lib.sh"
. "$OH_REPO_ROOT/bin/oh-lib.sh"
t_setup
r=$(t_repo proj); cd "$r" || exit 2; echo role > "$T_TMP/impl.md"; echo rules > "$T_TMP/RULES.md"
t_keep_tab keep
spawn() { oh-spawn --agent "$1" --role "$T_TMP/impl.md" --rules "$T_TMP/RULES.md" --model sonnet --effort medium --mode auto --still 2 --max-wait 6 >/dev/null 2>&1; }
paneof() { jq -r --arg a "$1" '.agents[]|select(.name==$a).pane' $T_STATE/team.json; }
screen() { t_screen "$(paneof "$1")"; }
log() { cat $T_STATE/rotate.log 2>/dev/null; }

spawn impl
oh-rotate impl --still 2 --settle 1 >/dev/null; assert_status "an idle agent is rotated" $? 0
assert_contains "the pane was cleared" "$(screen impl)" "CLEARED"
assert_contains "the pickup line followed the clear" "$(screen impl)" "GOT: You are proj-impl. Read $r/$T_STATE/handoffs/impl.md"
assert_eq "rotate.log has one line" "$(log | wc -l | tr -d ' ')" "1"
assert_contains "the log names the agent and the percents (unknown here)" "$(log)" "rotated impl ? -> ?"
# the percent comes from oh-context when a session is recorded
t_seed_session "s" "$r" "impl" 100000 >/dev/null
jq -nc --arg s "s" '{session_id:$s, source:"self"}' > $T_STATE/team/impl/session.json
oh-rotate impl --still 2 --settle 1 >/dev/null
assert_contains "the log carries the level, and says the window was a guess" "$(log | tail -1)" "rotated impl 10% (window assumed 1000000) -> 10% (window assumed 1000000)"
# a reading over the assumed window is tokens, not a percent: the log must not print "300000%"
t_seed_session "s" "$r" "impl" 1500000 >/dev/null
oh-rotate impl --still 2 --settle 1 >/dev/null
assert_contains "a level over the assumed window is logged as tokens, not a percent" "$(log | tail -1)" "rotated impl 1500000 tokens (window unknown) -> 1500000 tokens (window unknown)"
t_seed_session "s" "$r" "impl" 100000 >/dev/null
oh-rotate nobody 2>/dev/null; assert_status "an unknown agent" $? 2
oh-rotate 2>/dev/null; assert_status "usage" $? 64

# a /clear the UI leaves on the input line is cleared and typed again, once
printf 'retryclear' > "$OPENHOUSE_HOME/test-fake-mode"; spawn retry; rm -f "$OPENHOUSE_HOME/test-fake-mode"
oh-rotate retry --still 2 --settle 1 --max 20 >/dev/null; assert_status "a stuck /clear is retried" $? 0
assert_contains "...and cleared in the end" "$(screen retry)" "CLEARED"
assert_contains "...and the pickup line followed" "$(screen retry)" "GOT: You are proj-retry"

# only on idle: a busy pane and a dialog are never typed into
printf 'busy' > "$OPENHOUSE_HOME/test-fake-mode"; spawn busy; rm -f "$OPENHOUSE_HOME/test-fake-mode"
n=$(log | wc -l | tr -d ' ')
oh-rotate busy --still 2 --max 5 --settle 1 >/dev/null 2>&1; assert_status "a pane that never goes idle exits 1" $? 1
assert_not() { case "$2" in *"$3"*) bad "$1" ;; *) ok "$1" ;; esac; }
assert_not "nothing was sent to the busy pane" "$(screen busy)" "/compact"
assert_contains "the refusal is logged" "$(log | tail -1)" "not-idle busy"
printf 'dialog' > "$OPENHOUSE_HOME/test-fake-mode"; spawn dlg; rm -f "$OPENHOUSE_HOME/test-fake-mode"
oh-rotate dlg --still 2 --max 5 --settle 1 >/dev/null 2>&1; assert_status "a dialog exits 5" $? 5
assert_not "nothing was typed into the dialog" "$(screen dlg)" "/compact"
assert_contains "the dialog is logged" "$(log | tail -1)" "dialog dlg"

# a pane that clears but never goes idle again is not sent the pickup line
printf 'clearbusy' > "$OPENHOUSE_HOME/test-fake-mode"; spawn cb; rm -f "$OPENHOUSE_HOME/test-fake-mode"
oh-rotate cb --still 2 --max 5 --settle 1 >/dev/null 2>&1; assert_status "cleared but never idle exits 1" $? 1
screencb2=$(screen cb)
# the line that holds the last CLEARED is excluded: in kitty a clear-screen-and-home splices the previous line into it
last_n=$(printf '%s\n' "$screencb2" | grep -n 'CLEARED' | tail -1 | cut -d: -f1)
after_clear=$(printf '%s\n' "$screencb2" | tail -n "$(( $(printf '%s\n' "$screencb2" | wc -l) - last_n ))")
assert_not "no pickup line after a clear that never settled" "$after_clear" "GOT: You are proj-cb"
assert_contains "it is logged" "$(log | tail -1)" "cleared-but-not-idle cb"

# only into the pane and process that were recorded: a recycled pane id, an older record and a dead opencode get nothing typed
spawn rec
setteam() { jq --arg a "$1" "(.agents[] | select(.name == \$a)) |= ($2)" $T_STATE/team.json > $T_STATE/team.json.n && mv $T_STATE/team.json.n $T_STATE/team.json; }
getteam() { jq -r --arg a "$1" ".agents[] | select(.name == \$a) | $2" $T_STATE/team.json; }
cleared() { screen rec | grep -c CLEARED; }
good=$(jq -c --arg a rec '.agents[] | select(.name == $a)' $T_STATE/team.json); c0=$(cleared); n=$(log | wc -l | tr -d ' ')
setteam rec '.pane_pid = "1"'
oh-rotate rec --still 2 --settle 1 >/dev/null 2>&1; assert_status "another pane process (a recycled id) exits 6" $? 6
assert_eq "...and nothing was typed" "$(cleared)" "$c0"
assert_contains "...and it is logged" "$(log | tail -1)" "identity rec"
setteam rec ".pane_pid = $(printf '%s' "$good" | jq -r .pane_pid | jq -R .) | .pane_started = \"Mon Jan  1 00:00:00 2001\""
oh-rotate rec --still 2 --settle 1 >/dev/null 2>&1; assert_status "another start time exits 6" $? 6
assert_eq "...and nothing was typed (start time)" "$(cleared)" "$c0"
setteam rec 'del(.pane_pid, .pane_started)'
oh-rotate rec --still 2 --settle 1 >/dev/null 2>&1; assert_status "an older record with no identity exits 6" $? 6
assert_eq "...and nothing was typed (older record)" "$(cleared)" "$c0"
setteam rec ". + {pane_pid: $(printf '%s' "$good" | jq -r .pane_pid | jq -R .), pane_started: $(printf '%s' "$good" | jq -r .pane_started | jq -R .), opencode_pid: \"99999\", opencode_started: \"Mon Jan  1 00:00:00 2001\"}"
oh-rotate rec --still 2 --settle 1 >/dev/null 2>&1; assert_status "a recorded Claude that is gone exits 6" $? 6
assert_eq "...and nothing was typed (no Claude)" "$(cleared)" "$c0"
# the registered opencode process, still alive in the pane, is rotated (the fake opencode is the pane's own process)
setteam rec ". + {opencode_pid: $(printf '%s' "$good" | jq -r .pane_pid | jq -R .), opencode_started: $(printf '%s' "$good" | jq -r .pane_started | jq -R .)}"
oh-rotate rec --still 2 --settle 1 >/dev/null 2>&1; assert_status "the recorded pane and Claude are rotated" $? 0
setteam rec '.pane_pid = "1"'
oh-self-rotate rec --still 2 --settle 1 >/dev/null 2>&1; assert_status "self-rotate forks" $? 0
t=0; while ! grep -q "not the one recorded" $T_STATE/rotate.out 2>/dev/null && [ $t -lt 20 ]; do sleep 1; t=$((t + 1)); done
assert_contains "self-rotate refuses a mismatched pane, nothing typed" "$(cat $T_STATE/rotate.out 2>/dev/null)" "not the one recorded"
rm -f $T_STATE/rotate.out

# the identity is checked again just before each send: a pane that changed during the wait for an idle prompt gets nothing
spawn mid; mpane=$(paneof mid)
( oh-rotate mid --still 4 --settle 1 --max 30 >/dev/null 2>&1; echo $? > "$T_TMP/mid.rc" ) & midjob=$!
sleep 1; setteam mid '.pane_pid = "1"'; wait "$midjob"
assert_eq "an identity that changed during the wait exits 6" "$(cat "$T_TMP/mid.rc")" "6"
assert_eq "...and nothing was typed" "$(t_screen "$mpane" | grep -c CLEARED)" "0"
assert_contains "...and it is logged" "$(log | tail -1)" "identity mid"

# ...also between the clear and its pickup line, and before the retried /clear
printf 'idle' > "$OPENHOUSE_HOME/test-fake-mode"; spawn mid2; rm -f "$OPENHOUSE_HOME/test-fake-mode"; m2=$(paneof mid2)
( oh-rotate mid2 --still 2 --settle 5 --max 30 >/dev/null 2>&1; echo $? > "$T_TMP/mid2.rc" ) & job=$!
t=0; until t_screen "$m2" | grep -q CLEARED || [ $t -ge 100 ]; do sleep 0.2; t=$((t + 1)); done
setteam mid2 '.pane_pid = "1"'; wait "$job"
assert_eq "an identity that changed after the clear exits 6" "$(cat "$T_TMP/mid2.rc")" "6"
assert_not "...and the pickup line was not typed after the clear" "$(t_screen "$m2" | sed -n '/^CLEARED/,$p')" "GOT: You are"
printf 'retryclear' > "$OPENHOUSE_HOME/test-fake-mode"; spawn mid3; rm -f "$OPENHOUSE_HOME/test-fake-mode"; m3=$(paneof mid3)
( oh-rotate mid3 --still 2 --settle 5 --max 30 >/dev/null 2>&1; echo $? > "$T_TMP/mid3.rc" ) & job=$!
t=0; until t_screen "$m3" | grep -q '❯.*/compact' || [ $t -ge 100 ]; do sleep 0.2; t=$((t + 1)); done
setteam mid3 '.pane_pid = "1"'; wait "$job"
assert_eq "an identity that changed before the retried /clear exits 6" "$(cat "$T_TMP/mid3.rc")" "6"
assert_eq "...and no second /clear was typed" "$(t_screen "$m3" | grep -c CLEARED)" "0"

# a tracked .openhouse is refused
echo x > $T_STATE/leak; git add -f $T_STATE/leak
oh-rotate impl --still 2 --settle 1 >/dev/null 2>&1; assert_status "tracked $T_STATE refused" $? 3
oh-self-rotate impl --still 2 --settle 1 >/dev/null 2>&1; assert_status "self-rotate refuses a tracked $T_STATE before forking" $? 3
[ -e $T_STATE/rotate.out ] && bad "self-rotate wrote rotate.out into a tracked $T_STATE" || ok "...and wrote nothing"
git rm -qf --cached $T_STATE/leak

# oh-self-rotate returns at once and the rotation finishes detached
spawn selfy
t0=$(date +%s)
oh-self-rotate selfy --still 2 --settle 1; assert_status "self-rotate returns" $? 0
t1=$(date +%s); [ $((t1 - t0)) -le 2 ] && ok "self-rotate returned within 2 s" || bad "self-rotate took $((t1 - t0)) s"
for i in $(seq 1 25); do case "$(log)" in *"rotated selfy"*) break ;; esac; sleep 1; done
assert_contains "the detached rotation cleared the pane" "$(screen selfy)" "CLEARED"
assert_eq "...and sent the pickup line a second time" "$(screen selfy | grep -c "GOT: You are proj-selfy")" "2"
assert_contains "...and logged it" "$(log)" "rotated selfy"
# a fresh repo: self-rotate sets .openhouse up through oh_ensure_state, so it is excluded and a `git add -A` cannot track it
fresh=$(t_repo fresh); (cd "$fresh" && oh-self-rotate nobody --still 1 --settle 1 >/dev/null 2>&1)
grep -qx '/'"$T_STATE"'/' "$fresh/.git/info/exclude" && ok "self-rotate excludes $T_STATE in a fresh repo" || bad "self-rotate left $T_STATE unexcluded in a fresh repo"
[ -z "$(git -C "$fresh" status --porcelain)" ] && ok "...so the repo stays clean" || bad "the fresh repo shows untracked files: $(git -C "$fresh" status --porcelain)"
cd /; t_teardown; t_done
