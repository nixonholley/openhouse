#!/usr/bin/env bash
# The docs: the README keeps its promise line and lists every knob in one place, pitches delegate mode, says
# what away mode's allowances are and that an away agent can rewrite future roles and rules in custom/; RULES.md holds the one line
# for contributors. Held by grep so that a later edit cannot drop one silently.
. "$(dirname "$0")/lib.sh"
t_setup
echo "-- the docs: the promise, the knobs, the delegate pitch, what an away agent can change"
RD=$(cat "$OH_REPO_ROOT/README.md" "$OH_REPO_ROOT/docs/hub.md" "$OH_REPO_ROOT/docs/away-mode.md" "$OH_REPO_ROOT/docs/customise.md" | tr '\n' ' ' | sed 's/  */ /g')
assert_contains "the promise line, word for word" "$RD" "Ask the assistant to customise anything: roles, rules, skills' behaviour, options. The one exception is loosening delegate (away) mode, which takes one sudo paste from you."
assert_eq "...once at the top of the README" "$(tr '\n' ' ' < "$OH_REPO_ROOT/README.md" | sed 's/  */ /g' | grep -o "Ask the assistant to customise anything: roles, rules, skills' behaviour, options. The one exception is loosening delegate (away) mode, which takes one sudo paste from you." | wc -l | tr -d ' ')" 1
assert_eq "...and once in docs/customise.md" "$(tr '\n' ' ' < "$OH_REPO_ROOT/docs/customise.md" | sed 's/  */ /g' | grep -o "Ask the assistant to customise anything: roles, rules, skills' behaviour, options. The one exception is loosening delegate (away) mode, which takes one sudo paste from you." | wc -l | tr -d ' ')" 1
sec=$(awk '/^# Customise openhouse/{f=1;next} /^## /{f=0} f' "$OH_REPO_ROOT/docs/customise.md")
[ -n "$sec" ] && ok "docs/customise.md has a Customise openhouse section" || bad "docs/customise.md has a Customise openhouse section"
for k in $(jq -r 'keys[]' "$T_PLUGIN_DIR/defaults.json"); do
  assert_contains "the Customise section lists the option $k" "$sec" "$k"
done
for w in 'custom/' '--role' '--rules' '--remote-allow' '--allow' 'root-owned' 'plugin cache' 'oh-resolve'; do
  assert_contains "the Customise section mentions $w" "$sec" "$w"
done
assert_contains "the guide says an edit in the plugin cache is lost" "$(printf '%s' "$sec" | tr '\n' ' ' | sed 's/  */ /g')" "replaced by the next plugin update"
assert_contains "the guide says to print the sudo lines to loosen away mode" "$(printf '%s' "$sec" | tr '\n' ' ' | sed 's/  */ /g')" "never edit anything to get round it"
assert_contains "the hub's project level follows OH_PROJECT" "$(printf '%s' "$sec" | tr '\n' ' ' | sed 's/  */ /g')" "The project level follows \`oh_project_root\`, which honours \`OH_PROJECT\`; the away hub's start line sets \`OH_PROJECT=<the hub's folder>\`"
assert_contains "the principle: setup-specific behaviour is configuration, never code" "$(printf '%s' "$sec" | tr '\n' ' ' | sed 's/  */ /g')" "never a code change"
grep -qE '^#+ Delegate mode$|^## Delegate mode' "$OH_REPO_ROOT/README.md" && ok "the README has a Delegate mode pitch near the top" || bad "the README has a Delegate mode pitch near the top"
pitchline=$(grep -nE '^## Delegate mode$' "$OH_REPO_ROOT/README.md" | head -1 | cut -d: -f1); firstsec=$(grep -nE '^## Install$' "$OH_REPO_ROOT/README.md" | head -1 | cut -d: -f1)
[ -n "$pitchline" ] && [ -n "$firstsec" ] && [ "$pitchline" -lt "$firstsec" ] && ok "...above the install steps" || bad "...above the install steps"
pitch=$(awk '/^## Delegate mode$/{f=1;next} /^## /{f=0} f' "$OH_REPO_ROOT/README.md" | tr '\n' ' ' | sed 's/  */ /g')
assert_contains "the pitch: relay mode stays the default" "$pitch" "relay mode"
assert_contains "the pitch: it keeps pushes, deploys and spending for the owner" "$pitch" "pushes, deploys and spending"
grep -qE '^#+ Customising what away mode allows' "$OH_REPO_ROOT/docs/away-mode.md" && ok "the delegate section has Customising what away mode allows" || bad "the delegate section has Customising what away mode allows"
away=$(awk '/^#+ Customising what away mode allows/{f=1;next} /^#+ /{f=0} f' "$OH_REPO_ROOT/docs/away-mode.md" | tr '\n' ' ' | sed 's/  */ /g')
for w in '--remote-allow' '--allow' 'sudo' 'by hand' 'settings'; do assert_contains "Customising what away mode allows mentions $w" "$away" "$w"; done
assert_contains "the delegate file's version 5 is described" "$RD" "Line 1 is \`$T_DELEGATE_LINE5\`"
assert_contains "...with its allowance lines" "$RD" "\`hosts=<list>\`"
assert_contains "...and the tools line" "$RD" "\`tools=<list>\`"
assert_contains "...and the peers line" "$RD" "\`peers=<list>\`"
assert_contains "the docs say hook=off turns the plugin's checks off, after the call and the launch variables are read" "$RD" "allows every tool call and makes none of its checks"
assert_contains "...and the hook line" "$RD" "\`hook=on\` or \`hook=off\` (line 9"
assert_contains "...and a version 4 file is still read, with the hook on" "$RD" "version 4 file (0.5.4, the first eight lines) is still read, with the hook on"
assert_contains "--no-hook is in the switching-on usage line" "$(grep '^\*\*Switching it on and off.\*\*' "$OH_REPO_ROOT/docs/away-mode.md")" "[--no-hook]"
assert_contains "the docs say what hook=off turns off" "$RD" "makes none of its checks"
assert_contains "...and what stays" "$RD" "bypass launches still need the valid delegate file"
assert_contains "...and that the owner's own guard has to check" "$RD" "the owner's own guard has to"
assert_contains "the switching-on usage line names --tools" "$(grep '^\*\*Switching it on and off.\*\*' "$OH_REPO_ROOT/docs/away-mode.md")" "[--tools <list>]"
assert_contains "...and version 1 is still read" "$RD" "is still read, with no hosts"
assert_contains "...and a file is exactly the lines of its version" "$RD" "exactly the lines of its version (four for version 1, six for version 2, seven for version 3, eight for version 4, nine for version 5, whose line 9 must be exactly \`hook=on\` or \`hook=off\`)"
assert_eq "...and no longer says the file is exactly four lines" "$(printf '%s' "$RD" | grep -c 'exactly those four lines')" 0
for w in 'refuses to print (exit 4, "allow= is reserved; no command is allowable in this version")' 'Not enforced in this port' 'oh-hub status --json'; do
  assert_contains "Customising what away mode allows says: $w" "$away" "$w"
done
assert_contains "oh-hub start with no arguments is refused for every away session" "$RD" "\`oh-hub start\` with no arguments (it starts or attaches a hub) is refused for every away session, the hub included"
assert_contains "rotate, self and context are the hub's own" "$RD" "\`oh-hub rotate\`, \`oh-hub self\` and \`oh-hub context\` are refused for every away session except the hub's own"
assert_contains "the hub reads no custom file while away" "$RD" "gives the plugin's own file and never a custom one"
assert_contains "N2: an away agent can rewrite future roles and rules in custom/" "$RD" "an away agent can rewrite its own team's, and another project's, future roles and rules in custom/"
assert_contains "N2: ...and says no grant is loosened by it" "$RD" "away grants come only from the root-owned delegate file"
assert_eq "...and not said a second time" "$(printf '%s' "$RD" | grep -o 'sessions on other machines stay' | wc -l | tr -d ' ')" "1"

echo "-- rules/RULES.md: one line for contributors and agents"
RU=$(tr '\n' ' ' < "$OH_REPO_ROOT/rules/RULES.md" | sed 's/  */ /g')
assert_contains "a need specific to one setup is met by an option or a root-owned allowance" "$RU" "A need specific to one setup is met by an option or a root-owned allowance, not by code that names that setup."

t_done
