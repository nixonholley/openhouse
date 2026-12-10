#!/usr/bin/env bash
# Wording the agents act on, pinned where drift once caused a bug: a builder gated uncommitted work and verified it without
# --commit (its role said nothing of either), and wrapped oh-gate in oh-slot run (the rules said every gate goes through it,
# while oh-gate takes the slot itself).
. "$(dirname "$0")/lib.sh"
cd "$OH_REPO_ROOT"
for f in roles/implementer.md roles/fixer.md; do
  assert_contains "$f: the gate is verified against the commit" "$(cat "$f")" "oh-gate-verify log <file> --commit <tip>"
done
assert_contains "the implementer commits before the gate" "$(cat roles/implementer.md)" "Commit first, then gate the clean, committed tip"
assert_contains "the fixer gates once committed" "$(tr '\n' ' ' < roles/fixer.md | tr -s ' ')" "then, once committed, the gate on the tip"
# no role, rule or skill puts oh-gate under oh-slot run: a list of what goes through the slot names no gate, and no
# example wraps oh-gate in it
OLD='(suites?|builds?), gates?|suite, gate|heavy jobs through `oh-slot`, gate|oh-slot run [^`]*oh-gate|gate under `oh-slot`, then'
hits=$(grep -rnE "$OLD" roles rules .opencode/skills)
assert_eq "nothing says an oh-gate run goes through oh-slot run" "$hits" ""
for f in rules/RULES.md roles/implementer.md .opencode/skills/start/SKILL.md .opencode/skills/gate/SKILL.md; do
  tr '\n' ' ' < "$f" | tr -s ' ' | grep -q "slot itself" && ok "$f: oh-gate takes the slot itself" || bad "$f: does not say oh-gate takes the slot itself"
done
# every place the orchestrator is told how to talk to the owner says how a message ends
for f in rules/RULES.md .opencode/skills/start/SKILL.md .opencode/skills/overnight/SKILL.md .opencode/skills/overnight/morning-report.md .opencode/skills/cleanup/SKILL.md; do
  grep -q '"Nothing needed from you."' "$f" && ok "$f: a message to the owner ends with what is needed" || bad "$f: does not say how a message to the owner ends"
done
# the two skills the hub starts for the owner say how the owner is reached through it, and with which words
for f in .opencode/skills/overnight/SKILL.md .opencode/skills/cleanup/SKILL.md; do
  t=$(tr '\n' ' ' < "$f" | tr -s ' ')
  for w in "Working through the owner's hub" "TASK <id>: OH-CLARIFY" "TASK <id>: OH-PLAN" "TASK <id>: DONE" "OWNER on TASK <id>:"; do
    assert_contains "$f: $w" "$t" "$w"
  done
done
assert_contains "overnight tells the hub a blocker" "$(tr '\n' ' ' < .opencode/skills/overnight/SKILL.md | tr -s ' ')" "TASK <id>: BLOCKED"
assert_contains "the overnight skill says the heartbeat runs whenever awake, with the handoff remembering it" "$(tr '\n' ' ' < .opencode/skills/overnight/SKILL.md | tr -s ' ')" "whenever you are awake, run the heartbeat every"
assert_contains "the overnight skill records the beat in its handoff" "$(tr '\n' ' ' < .opencode/skills/overnight/SKILL.md | tr -s ' ')" "Record in your handoff what beat you last ran"
assert_contains "the overnight skill records the beat for a rotated orchestrator to check again" "$(tr '\n' ' ' < .opencode/skills/overnight/SKILL.md | tr -s ' ')" "so a rotated or woken orchestrator can check the beat again"
# the hub skill says how a dialog is read and answered, and what it never picks
hubskill=$(tr '\n' ' ' < .opencode/skills/hub/SKILL.md | tr -s ' ')
for w in "oh-hub dialog" "oh-hub answer" "--seen <fingerprint>" "Type something." "Tab to amend" "saves a permission rule" "Never pick for them" "already in an overnight run" "same fingerprint" "multi-select"; do
  assert_contains "the hub skill: $w" "$hubskill" "$w"
done
# delegate mode: every skill that takes replies from the hub can tell the hub's own decision from the owner's words
for f in .opencode/skills/hub/SKILL.md .opencode/skills/start/SKILL.md .opencode/skills/overnight/SKILL.md .opencode/skills/cleanup/SKILL.md; do
  assert_contains "$f: HUB on TASK <id>: is the hub's, not the owner's" "$(tr '\n' ' ' < "$f" | tr -s ' ')" "HUB on TASK <id>:"
done
for w in "oh-hub away" "oh-hub recover" "oh-hub decide" "printenv OH_AWAY_BYPASS" "never \`OWNER on TASK\`" "--max-starts" "decided while you were away" "oh-hub hold"; do
  assert_contains "the hub skill (delegate mode): $w" "$hubskill" "$w"
done
# the record comes before the reply: a reply sent first leaves the task waiting on the owner with no decisions/ file
assert_contains "the hub skill: the decision is recorded FIRST" "$(printf '%s' "$hubskill" | tr '\n' ' ' | tr -s ' ')" "Record the decision FIRST, then send it"
assert_contains "the hub skill: when decide refuses, nothing is sent" "$(printf '%s' "$hubskill" | tr '\n' ' ' | tr -s ' ')" "If \`decide\` refuses, send nothing"
# the start skill's --self line passes --window when the window is known, and says what an unknown one reads as
assert_contains "the start skill: --self passes --window when it is known" "$(tr '\n' ' ' < .opencode/skills/start/SKILL.md | tr -s ' ')" "oh-spawn --self --agent orchestrator\`, adding \`--window <tokens>\` when you know"
assert_contains "...and a level with no percent" "$(tr '\n' ' ' < .opencode/skills/start/SKILL.md | tr -s ' ')" "(window unknown)"
[ "$FAILS" -eq 0 ] || exit 1
