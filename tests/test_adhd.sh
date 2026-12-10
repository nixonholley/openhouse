#!/usr/bin/env bash
# The optional i-have-adhd output style: used when Claude Code lists it as enabled, never installed or switched on.
. "$(dirname "$0")/lib.sh"
. "$OH_REPO_ROOT/bin/oh-lib.sh"
t_setup
export OH_FAKE_PLUGIN_LIST="$T_TMP/plugins.tsv" OH_FAKE_PLUGIN_CALLS="$T_TMP/calls"
plug() {  # plug <dir>: an installed copy of the plugin with its skill file
  mkdir -p "$1/skills/i-have-adhd"; echo "rules" > "$1/skills/i-have-adhd/SKILL.md"
}
list() { printf 'ID         VERSION  SOURCE\n%s\n' "$1" > "$OH_FAKE_PLUGIN_LIST"; }
A="$T_TMP/cache/i-have-adhd/0.3.0"; plug "$A"
before=$(find "$OPENCODE_CONFIG_DIR" | sort)

list "i-have-adhd  local  $A"
assert_eq "enabled: its SKILL.md" "$(oh-adhd)" "$A/skills/i-have-adhd/SKILL.md"
assert_status "...exit 0" $? 0
assert_eq "it asks opencode one thing: plugin list" "$(cat "$T_TMP/calls")" "plugin list"
list "i-have-adhd@someone-else  local  $A"
assert_eq "from another marketplace: found" "$(oh-adhd)" "$A/skills/i-have-adhd/SKILL.md"
list "not-i-have-adhd@x  local  $A"
oh-adhd >/dev/null 2>&1; assert_status "another plugin's name is not it" $? 1
B="$T_TMP/cache/other copy/0.2.0"; plug "$B"
list "not-i-have-adhd  local  $A
$T_PLUGIN  local  /x"
assert_eq "a listing that names no i-have-adhd: none" "$(oh-adhd)" ""
list "i-have-adhd  local  $B"
assert_eq "the path is read from the row (a space in it)" "$(oh-adhd)" "$B/skills/i-have-adhd/SKILL.md"
list "i-have-adhd  local  $T_TMP/gone"
oh-adhd >/dev/null 2>&1; assert_status "a row whose file is missing: none" $? 1
list "i-have-adhd"
oh-adhd >/dev/null 2>&1; assert_status "no source column: none" $? 1
list "i-have-adhd  local  $A"
env PATH="$(getconf PATH)" sh -c "command -v opencode" >/dev/null 2>&1 && bad "an opencode on the system PATH spoils the next check" || ok "no opencode on the system PATH"
out=$(env PATH="$OH_REPO_ROOT/bin:$(getconf PATH)" "$OH_REPO_ROOT/bin/oh-adhd" 2>&1); rc=$?
assert_status "no opencode at all: none" $rc 1; assert_eq "...quietly" "$out" ""
# the always-on flag: the plugin applies itself to every session already, so it is not loaded twice
touch "$OPENCODE_CONFIG_DIR/.i-have-adhd-always"
out=$(oh-adhd 2>"$T_TMP/err"); rc=$?; assert_eq "always on: nothing" "$out" ""; assert_status "...exit 1" $rc 1
assert_contains "...and says why" "$(cat "$T_TMP/err")" "always on"
rm "$OPENCODE_CONFIG_DIR/.i-have-adhd-always"
assert_eq "it wrote nothing in the opencode config dir (no flag, ever)" "$(find "$OPENCODE_CONFIG_DIR" | sort)" "$before"

# the orchestrator's own pickup line reads it again after every clear; a spawned agent's never does
r=$(t_repo proj); mkdir -p "$r/$T_STATE"
echo '{"agents":[{"name":"orchestrator","opencode_pid":"1","opencode_started":"x","name_full":"orch"},{"name":"impl","pane":"%1"}]}' > "$r/$T_STATE/team.json"
assert_eq "the --self line names the style to follow" "$(oh_pickup_line proj "$r" orchestrator)" \
  "You are orch. Read $r/$T_STATE/handoffs/orchestrator.md from the top: its START HERE block is your prompt. Read $A/skills/i-have-adhd/SKILL.md and follow it for every message to the owner."
case "$(oh_pickup_line proj "$r" impl)" in *i-have-adhd*) bad "a spawned agent's line names the style" ;; *) ok "a spawned agent's line does not" ;; esac
list "not-i-have-adhd  local  $A"
assert_eq "not enabled: the short line alone" "$(oh_pickup_line proj "$r" orchestrator)" \
  "You are orch. Read $r/$T_STATE/handoffs/orchestrator.md from the top: its START HERE block is your prompt."
Q="$T_TMP/quo\"te"; plug "$Q"
list "i-have-adhd  local  $Q"
out=$(oh_pickup_line proj "$r" orchestrator 2>"$T_TMP/err")
assert_eq "a path with a quote is not typed: the short line" "$out" \
  "You are orch. Read $r/$T_STATE/handoffs/orchestrator.md from the top: its START HERE block is your prompt."
assert_eq "...and one line on stderr" "$(grep -c 'not one openhouse will type' "$T_TMP/err")" "1"
cd /; t_teardown; t_done
