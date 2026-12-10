#!/usr/bin/env bash
. "$(dirname "$0")/lib.sh"
. "$OH_REPO_ROOT/bin/oh-lib.sh"
t_setup
r=$(t_repo proj); cd "$r" || exit 2; echo role > "$T_TMP/impl.md"; echo rules > "$T_TMP/RULES.md"
t_keep_tab keep
S="$r/$T_STATE"
printf 'clearbusy' > "$OPENHOUSE_HOME/test-fake-mode"
spawn() { oh-spawn --agent "$1" --role "$T_TMP/impl.md" --rules "$T_TMP/RULES.md" --model sonnet --effort medium --mode auto --still 2 --max-wait 6 >/dev/null 2>&1; }
spawn cb
rm -f "$OPENHOUSE_HOME/test-fake-mode"
sleep 1
pane=$(jq -r '.agents[]|select(.name=="cb").pane' "$S/team.json")
echo "pane=$pane"
oh-rotate cb --still 2 --max 5 --settle 1 >/dev/null 2>&1; echo "rotate rc=$?"
sleep 1
screen cb_dbg=$(t_screen "$pane")
echo "--- $screen"
