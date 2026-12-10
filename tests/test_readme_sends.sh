#!/usr/bin/env bash
# The README says what openhouse runs and sends, right after the delegate mode section, and the plugin's description is the same text in package.json
# and in the README's own description of itself.
. "$(dirname "$0")/lib.sh"
t_setup
R="$OH_REPO_ROOT/README.md"
heads=$(grep -n '^## ' "$R" | sed 's/^[0-9]*://' | tr '\n' '|')
case "$heads" in *"## Delegate mode|## What openhouse runs and sends|## Requirements"*) ok "the section sits between Delegate mode and Requirements" ;; *) bad "the section is not right after Delegate mode: $heads" ;; esac
sec=$(sed -n '/^## What openhouse runs and sends$/,/^## Requirements$/p' "$R")
for w in "makes no network calls of its own" "sends nothing to us" "types into their windows" "Git worktrees and cleanup" "Bypass, only in delegate mode" "7 days at most" "docs/rm-guard.md" "Pushes only on your word" "never forced" "ssh, scp and rsync to your own machines" "remote_hosts" "Local files" "is not yet verified" "copies no MCP config" "\`--no-hook\`" "While that hook is on" "copies four things" "as a git bundle" "memory files" "one secret file you name" "start-agent" "opencode plugin list" "The programs it starts" '`opencode --version`'; do
  assert_contains "the section says: $w" "$sec" "$w"
done
[ -f "$OH_REPO_ROOT/docs/rm-guard.md" ] && ok "the page the section links to exists" || bad "docs/rm-guard.md is missing"
EM=$(printf '\xe2\x80\x94'); EN=$(printf '\xe2\x80\x93')   # written as bytes so that this file holds neither character
case "$sec" in *"$EM"*|*"$EN"*) bad "the section has an em or en dash" ;; *) ok "the section has no em or en dash" ;; esac
D=$(jq -r .description "$T_PLUGIN_DIR/package.json")
assert_contains "plugin package.json's description names the plugin and its one job" "$D" "OpenCode"
assert_contains "...and the kitty teams it runs" "$D" "kitty"
assert_contains "the README's own opening says it is an OpenCode plugin" "$(sed -n '1,12p' "$R" | tr '\n' ' ')" "An OpenCode plugin"
cd /; t_teardown; t_done
