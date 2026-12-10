#!/usr/bin/env bash
# What the rules, roles and skills tell an agent about the slot: queue with --wait, never retry by hand.
. "$(dirname "$0")/lib.sh"
t_setup
for f in rules/RULES.md .opencode/skills/gate/SKILL.md .opencode/skills/start/SKILL.md .opencode/skills/overnight/SKILL.md .opencode/skills/bubble-review/SKILL.md roles/implementer.md roles/fixer.md roles/reviewer.md; do
  grep -q 'oh-slot run --wait' "$OH_REPO_ROOT/$f" && ok "$f says oh-slot run --wait" || bad "$f does not say oh-slot run --wait"
done
grep -q 'oh-slot run <label>' "$OH_REPO_ROOT/rules/RULES.md" && bad "RULES still gives the form without --wait" || ok "RULES gives only the queueing form"
# no line gives the form without --wait: `oh-slot run <word> --`
for f in rules/RULES.md .opencode/skills/gate/SKILL.md .opencode/skills/start/SKILL.md .opencode/skills/overnight/SKILL.md .opencode/skills/bubble-review/SKILL.md roles/implementer.md roles/fixer.md roles/reviewer.md; do
  hits=$(grep -nE 'oh-slot run (<[a-z]+>|[a-z]+) --' "$OH_REPO_ROOT/$f")
  [ -z "$hits" ] && ok "$f: no oh-slot run without --wait" || bad "$f: $hits"
done
cd /; t_done
