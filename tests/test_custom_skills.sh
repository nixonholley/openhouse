#!/usr/bin/env bash
# every skill that names a role, the rules or the brief template asks the one resolver (oh-resolve) for it. The list is the
# plan's S1 list, found by grep of roles/, RULES.md and brief-template over skills/ and bin/.
. "$(dirname "$0")/lib.sh"
t_setup
echo "-- every skill that names a role, the rules or the brief template asks the resolver (the plan's S1 list)"
for s in start overnight bubble-review handoff cleanup gate hub; do
  f="$OH_REPO_ROOT/.opencode/skills/$s/SKILL.md"
  assert_eq "skills/$s names no plugin file for a role, rules or brief directly" "$(grep -cE 'CLAUDE_PLUGIN_ROOT|CLAUDE_SKILL_DIR|$T_PLUGIN_DIR/(roles|rules)' "$f")" 0
  assert_contains "skills/$s asks oh-resolve" "$(cat "$f")" "oh-resolve"
done
assert_contains "the start skill passes the resolved role and rules to oh-spawn" "$(cat "$OH_REPO_ROOT/.opencode/skills/start/SKILL.md")" "oh-resolve role"
assert_contains "the bubble-review skill resolves the reviewer role" "$(cat "$OH_REPO_ROOT/.opencode/skills/bubble-review/SKILL.md")" "oh-resolve role reviewer"
assert_contains "the overnight skill resolves the brief template" "$(cat "$OH_REPO_ROOT/.opencode/skills/overnight/SKILL.md")" "oh-resolve brief"
assert_contains "the start skill resolves the brief template" "$(cat "$OH_REPO_ROOT/.opencode/skills/start/SKILL.md")" "oh-resolve brief"
assert_eq "no skill names the plugin's roles or rules folder directly" \
  "$(cd "$OH_REPO_ROOT" && grep -rnE 'CLAUDE_PLUGIN_ROOT|CLAUDE_SKILL_DIR|$T_PLUGIN_DIR/(roles|rules)' .opencode/skills | wc -l | tr -d ' ')" 0

echo "-- the hub skill's away step asks for the extra tools in one call of two questions (a question holds at most four options)"
away=$(awk '/^- \*\*Going away\.\*\*/{f=1} f&&/^- \*\*Project safety settings/{exit} f' "$OH_REPO_ROOT/.opencode/skills/hub/SKILL.md" | tr '\n' ' ' | sed 's/  */ /g')
assert_contains "one call with two multi-select questions" "$away" "one call with two multi-select questions"
assert_contains "the first question: Web and notices" "$away" "\"Web and notices\" (WebFetch, PushNotification)"
assert_contains "the second question: Workflows and design" "$away" "\"Workflows and design\" (Workflow, DesignSync, ArtifactCheck)"
assert_contains "the answer becomes --tools" "$away" "--tools <their choice, comma-separated>"
assert_eq "no question holds five options" "$(printf '%s' "$away" | grep -c 'in one multi-select question: Workflow, WebFetch')" 0

t_done
