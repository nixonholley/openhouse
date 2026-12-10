#!/usr/bin/env bash
# Each name is spelled in one place (the rename plan's phase 1): a folder or path name only in its constant (bin/oh-lib.sh) or its
# test helper (tests/lib.sh); the plugin's name only in .opencode/plugins/openhouse/package.json, read by oh_plugin_name; the
# plugin's own code reads it from that file, never a literal that would drift. Docs (README, skills, roles, rules, evals) and
# comments are not held to this.
. "$(dirname "$0")/lib.sh"
t_setup
cd "$OH_REPO_ROOT"
# ---- the grep: what is left once the allowed places and the comments are taken away ----
NAMES='\.openhouse|openhouse-(hub|delegate)|/openhouse($|[^a-z-])|["'"'"'`]openhouse: |openhouse:[a-z]|openhouse@'
stray() {  # stray <file>...: the lines of those files that spell a name outside a comment; a constants line is allowed
  local f
  for f in "$@"; do
    sed -e 's/^[[:space:]]*#.*$//' -e 's/^[[:space:]]*\/\/.*$//' -e 's/[[:space:]]#[[:space:]].*$//' -e 's/[[:space:]]\/\/[[:space:]].*$//' "$f" \
      | grep -nE "$NAMES" | grep -vE '^[0-9]+:(OH_[A-Z_0-9]+|T_[A-Z_0-9]+)=|^[0-9]+:export const [A-Z_]+ =' | sed "s|^|$f:|"
  done
}
prod=$(stray bin/oh-*)
assert_eq "bin/ spells no folder, path or command name outside its constants" "$prod" ""
tests=$(stray tests/test_*.sh tests/bin/* | grep -v '^tests/test_names.sh:')
assert_eq "the tests spell none outside tests/lib.sh" "$tests" ""
# the plugin's own code reads the name from its package.json, never a drift-prone literal
plugin=".opencode/plugins/openhouse/index.ts"
assert_eq "the plugin reads its name from package.json" "$(grep -c 'loadPluginName' "$plugin")" "2"
assert_eq "...and no literal hub-skill id is left in it" "$(grep -c 'openhouse:[a-z]' "$plugin")" "0"
# the constants are where the grep says they are, once each
for c in OH_PREFIX OH_STATE_DIR OH_HUB_DIR OH_HOME_DIR OH_MAC_BASE OH_LINUX_BASE OH_LINUX_SLOT OH_DELEGATE_TAG OH_DELEGATE_VERSIONS OH_DELEGATE_WRITE OH_CUSTOM_DIR; do
  assert_eq "bin/oh-lib.sh defines $c once" "$(grep -c "^$c=" bin/oh-lib.sh)" "1"
done
# every name stated twice (bin/ against the test helper) agrees, and the plugin's name is the one in package.json
for pair in OH_PREFIX:T_PREFIX OH_STATE_DIR:T_STATE OH_HUB_DIR:T_HUB OH_HOME_DIR:T_HOMEDIR OH_MAC_BASE:T_MAC_BASE OH_LINUX_BASE:T_LINUX_BASE OH_LINUX_SLOT:T_LINUX_SLOT OH_DELEGATE_TAG:T_DELEGATE_TAG OH_WINDOW_DEFAULT:T_WINDOW OH_PEER_LOG:T_PEER_LOG; do
  v=$(bash -c '. "$1/bin/oh-lib.sh"; eval "printf %s \"\$$2\""' _ "$OH_REPO_ROOT" "${pair%%:*}"); w=$(eval "printf %s \"\$${pair##*:}\"")
  assert_eq "${pair%%:*} is the helper ${pair##*:}" "$v" "$w"
done
# ---- defaults.json's three window defaults are the one default window ----
for k in window_orchestrator window_builder window_reviewer; do
  assert_eq "defaults.json $k default is the one window" "$(jq -r --arg k "$k" '.[$k]' "$OH_REPO_ROOT/.opencode/plugins/openhouse/defaults.json")" "$T_WINDOW"
done
# ---- the plugin's name is read, not spelled: a plugin folder whose name is zz speaks of /zz: ----
P="$T_TMP/zz-plugin"; mkdir -p "$P/.opencode/plugins/openhouse"; cp -R "$OH_REPO_ROOT/bin" "$P/bin"
cp "$OH_REPO_ROOT/.opencode/plugins/openhouse/package.json" "$P/.opencode/plugins/openhouse/package.json"
jq '.name = "zz"' "$OH_REPO_ROOT/.opencode/plugins/openhouse/package.json" > "$P/.opencode/plugins/openhouse/package.json"
assert_eq "oh_plugin_name reads .opencode/plugins/openhouse/package.json" "$(bash -c '. "$1/bin/oh-lib.sh"; oh_plugin_name' _ "$P")" "zz"
rm "$P/.opencode/plugins/openhouse/package.json"
out=$(bash -c '. "$1/bin/oh-lib.sh"; oh_plugin_name' _ "$P" 2>&1); rc=$?
assert_status "...and an unreadable package.json is an error, not an empty name" "$rc" 2
assert_contains "...that says so" "$out" "cannot read the plugin's name"
t_done
