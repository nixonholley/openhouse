#!/usr/bin/env bash
# every executable that needs a project, run outside any repository with no OH_PROJECT, exits 2 and writes nothing.
# The ones that do not need a project say so here: oh-slot and oh-disk work anywhere (the slot is machine-wide), and the
# SessionStart hook never fails a session, so it exits 0 and stays silent.
. "$(dirname "$0")/lib.sh"
t_setup
echo role > "$T_TMP/role.md"; echo rules > "$T_TMP/RULES.md"
out="$T_TMP/norepo"; mkdir "$out"; cd "$out"
before_home=$(find "$OPENHOUSE_HOME" | sort)
home_before=$(ls -A "$HOME" | grep -c '^\'"$T_STATE"'$')
check() {  # check <label> <expected status> <command...>
  local label="$1" want="$2"; shift 2
  "$@" </dev/null >/dev/null 2>&1; assert_status "$label outside a repo" $? "$want"
}
check "oh-manifest list" 2 oh-manifest list
check "oh-manifest add" 2 oh-manifest add dir path="$T_TMP/x"
check "oh-settings resolve" 2 oh-settings resolve overnight_ceiling_usd 50
check "oh-context" 2 oh-context impl
check "oh-context --all" 2 oh-context --all
check "oh-rotate" 2 oh-rotate impl
check "oh-self-rotate" 2 oh-self-rotate impl
check "oh-spawn" 2 oh-spawn --agent impl --role "$T_TMP/role.md" --rules "$T_TMP/RULES.md" --model m --effort low --mode auto
check "oh-spawn --self" 2 oh-spawn --self --agent orchestrator
check "oh-slot status (machine-wide)" 0 oh-slot status
check "oh-disk (no project needed)" 0 oh-disk --path "$T_TMP" --min-gb 0
# the same with OH_PROJECT naming a directory that does not exist
export OH_PROJECT="$T_TMP/nope"
check "oh-manifest list with a missing OH_PROJECT" 2 oh-manifest list
check "oh-context with a missing OH_PROJECT" 2 oh-context impl
check "oh-rotate with a missing OH_PROJECT" 2 oh-rotate impl
check "oh-settings with a missing OH_PROJECT" 2 oh-settings resolve overnight_ceiling_usd 50
check "oh-spawn with a missing OH_PROJECT" 2 oh-spawn --agent impl --role "$T_TMP/role.md" --rules "$T_TMP/RULES.md" --model m --effort low --mode auto
unset OH_PROJECT
# nothing was written anywhere
[ ! -e "$out/$T_STATE" ] && [ ! -e /$T_STATE ] && ok "no $T_STATE in the cwd or at /" || bad "a $T_STATE appeared outside a repo"
assert_eq "no $T_STATE appeared in HOME" "$(ls -A "$HOME" | grep -c "^\\$T_STATE\$")" "$home_before"
assert_eq "nothing appeared in the machine home" "$(find "$OPENHOUSE_HOME" | sort)" "$before_home"
assert_eq "nothing appeared in the cwd" "$(ls -A "$out")" ""
[ ! -e "$T_TMP/nope" ] && ok "a missing OH_PROJECT was not created" || bad "a missing OH_PROJECT was created"
cd /; t_teardown; t_done
