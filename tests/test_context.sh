#!/usr/bin/env bash
# oh-context: the context level a session has used, read from opencode's own store (session_message).
. "$(dirname "$0")/lib.sh"
. "$OH_REPO_ROOT/bin/oh-lib.sh"
t_setup
r=$(t_repo proj); cd "$r" || exit 2; mkdir -p $T_STATE/team/impl $T_STATE/team/rev
# a session with 10 tokens of usage, recorded as the agent's
t_seed_session sess-impl "$r" "" 100000 >/dev/null
sid=sess-impl
jq -nc --arg s "$sid" '{session_id:$s, source:"self"}' > $T_STATE/team/impl/session.json
echo '{"agents":[{"name":"impl","model":"sonnet"},{"name":"rev","model":"opus","window":1000000}]}' > $T_STATE/team.json
assert_eq "latest reading over the default window, marked as a guess" "$(oh-context impl)" "10 (window assumed 1000000)"
assert_eq "explicit window" "$(oh-context impl --window 1000000)" "10"
echo '{"agents":[{"name":"impl","model":"claude-sonnet-5-5[1m]"}]}' > $T_STATE/team.json
assert_eq "a [1m] in the model name does not set the window (A9)" "$(oh-context impl)" "10 (window assumed 1000000)"
echo '{"agents":[{"name":"impl","model":"sonnet","window":1000000}]}' > $T_STATE/team.json
assert_eq "the window comes from team.json, still a guess" "$(oh-context impl)" "10 (window assumed 1000000)"
# a reading over the window that is only assumed is not a percent: an assumed window may be smaller than the session's
t_seed_session sess-impl "$r" "" 1500000 >/dev/null
echo '{"agents":[{"name":"impl","model":"sonnet"}]}' > $T_STATE/team.json
assert_eq "tokens over the assumed window print as tokens, never a percent" "$(oh-context impl)" "1500000 tokens (window unknown)"
assert_eq "...in --all too" "$(oh-context --all | head -1)" "impl 1500000 tokens (window unknown)"
echo '{"agents":[{"name":"impl","model":"sonnet","window":200000}]}' > $T_STATE/team.json
assert_eq "...also against a window team.json recorded (a default, not a measure)" "$(oh-context impl)" "1500000 tokens (window unknown)"
echo '{"agents":[{"name":"impl","model":"sonnet","window":2000000}]}' > $T_STATE/team.json
assert_eq "a recorded window that holds the tokens: a percent, still marked a guess" "$(oh-context impl)" "75 (window assumed 2000000)"
assert_eq "an explicit --window is the caller's own word" "$(oh-context impl --window 5000000)" "30"
echo '{"agents":[{"name":"impl","model":"sonnet","window":2000000},{"name":"rev","model":"opus","window":1000000}]}' > $T_STATE/team.json
jq -nc --arg s "$sid" '{session_id:$s, source:"self"}' > $T_STATE/team/impl/session.json
jq -nc --arg s sess-zzzz '{session_id:$s, source:"self"}' > $T_STATE/team/rev/session.json
oh-context nobody 2>/dev/null; assert_status "unknown agent" $? 2
oh-context rev 2>/dev/null; assert_status "an agent with no session record" $? 2
oh-context impl --window abc 2>/dev/null; assert_status "a bad window is refused" $? 4
oh-context impl --window 0 2>/dev/null; assert_status "a zero window is refused" $? 4
oh-context 2>/dev/null; assert_status "usage" $? 64
assert_eq "--all lists every team member, ? when unknown" "$(oh-context --all | tr '\n' ' ')" "impl 75 (window assumed 2000000) rev ? "
jq -nc --arg s sess-vanished '{session_id:$s, source:"self"}' > $T_STATE/team/impl/session.json
oh-context impl 2>/dev/null; assert_status "a record that names a vanished session is no reading" $? 2
# the window's source, for the caller (an orchestrator reading where the window came from)
jq -nc --arg s sess-impl '{session_id:$s}' > $T_STATE/team/impl/session.json
echo '{"agents":[{"name":"impl","model":"sonnet"}]}' > $T_STATE/team.json
assert_eq "--source: no window anywhere is a guess" "$(oh-context impl --source)" "guess"
echo '{"agents":[{"name":"impl","model":"sonnet","window":1000000}]}' > $T_STATE/team.json
assert_eq "--source: a recorded window is given" "$(oh-context impl --source)" "given"
cd /; t_teardown; t_done
