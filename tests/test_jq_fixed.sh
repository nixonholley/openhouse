#!/usr/bin/env bash
# The grant functions take their jq from one resolver (oh_jq_fixed): a jq that root owns, at one of three fixed paths, with every
# folder above it root's too. Nothing a session controls (PATH, the environment, a jq in its own folder) can stand in for it, and with
# none the away grants refuse.
. "$(dirname "$0")/lib.sh"
. "$OH_REPO_ROOT/bin/oh-lib.sh"
t_setup
REAL=""; for c in /usr/bin/jq /usr/local/bin/jq /opt/homebrew/bin/jq; do oh_path_trusted "$c" file 0 loose && REAL=$c && break; done
[ -n "$REAL" ] || { echo "  SKIP no root-owned jq on this machine: the resolver has nothing to find"; t_done; exit 0; }

# ---- the resolver ----
assert_eq "nothing is resolved when the library loads: OH_JQ is empty and not done" "$(env OH_JQ=/tmp/evil OH_JQ_DONE=1 /bin/bash -p -c ". '$OH_REPO_ROOT/bin/oh-lib.sh'; echo \"[\$OH_JQ] \$OH_JQ_DONE\"")" "[] 0"
assert_eq "...whatever the environment held, even under bash -p" "$(env OH_JQ=/tmp/evil OH_JQ_DONE=1 /bin/bash -p -c ". '$OH_REPO_ROOT/bin/oh-lib.sh'; oh_jq_resolve; echo \"\$OH_JQ \$OH_JQ_DONE\"")" "$REAL 1"
oh_jq_resolve
assert_eq "oh_jq_resolve sets OH_JQ to the resolver's answer" "$OH_JQ" "$(oh_jq_fixed)"
assert_eq "...a root-owned jq, found" "$(oh_path_trusted "$OH_JQ" file 0 loose && echo yes)" "yes"
OH_JQ=/changed; oh_jq_resolve; assert_eq "...once: a later call leaves it" "$OH_JQ" "/changed"; OH_JQ=$(oh_jq_fixed)
mkdir -p "$T_TMP/ujq"; chmod 755 "$T_TMP/ujq"; cp "$REAL" "$T_TMP/ujq/jq"; chmod 755 "$T_TMP/ujq/jq"
UB=$(t_jq_bin ub "$T_TMP/ujq/jq"); r=$(. "$UB/oh-lib.sh"; oh_jq_resolve; echo "[$OH_JQ]"); assert_eq "a jq the user owns, at a candidate path, is refused" "$r" "[]"
UB2=$(t_jq_bin ub2 "/nonexistent/a /nonexistent/b $REAL"); r=$(. "$UB2/oh-lib.sh"; oh_jq_resolve; echo "[$OH_JQ]"); assert_eq "...the next candidate that is root's is taken" "$r" "[$REAL]"
assert_eq "the three paths are the ones the plan names" "$(grep '^oh_jq_candidates() { echo ' "$OH_REPO_ROOT/bin/oh-lib.sh")" "oh_jq_candidates() { echo '/usr/bin/jq /usr/local/bin/jq /opt/homebrew/bin/jq'; }"
mkdir -p "$T_TMP/ujq2/sub"; chmod 777 "$T_TMP/ujq2"; cp "$REAL" "$T_TMP/ujq2/sub/jq"
UB3=$(t_jq_bin ub3 "$T_TMP/ujq2/sub/jq"); r=$(. "$UB3/oh-lib.sh"; oh_jq_resolve; echo "[$OH_JQ]"); assert_eq "a jq in a folder the user controls is refused" "$r" "[]"

# ---- no root-owned jq: the away grants refuse ----
NB=$(t_jq_bin nb "/nonexistent/a /nonexistent/b /nonexistent/c")
proj=$(t_repo proj); hub="$T_TMP/hub"; mkdir -p "$hub/$T_HUB" "$proj/$T_STATE"
DG="$T_TMP/dg/area"; mkdir -p "$DG" "$T_TMP/fh/$T_HUB"; chmod 755 "$T_TMP/dg" "$DG" "$T_TMP/fh" "$T_TMP/fh/$T_HUB"
printf '{"projects":[]}\n' > "$T_TMP/fh/$T_HUB/projects.json"; printf '{"name":"hub"}\n' > "$T_TMP/fh/$T_HUB/hub.json"; chmod 644 "$T_TMP/fh/$T_HUB/projects.json" "$T_TMP/fh/$T_HUB/hub.json"
printf "$T_DELEGATE_LINE5"'\nhub=%s\nuntil=%s\nmcp=\nhosts=\nallow=\ntools=\npeers=\nhook=on\n' "$(cd "$T_TMP/fh" && pwd -P)" "$(( $(date +%s) + 3600 ))" > "$DG/delegate"; chmod 644 "$DG/delegate"
mine_with() {  # mine_with <oh-lib.sh>: oh_delegate_mine on the fixture, in a shell of its own: "<status> <reason>"
  ( . "$1"; oh_delegate_now() { oh_delegate_read "$DG/delegate" "$(id -u)"; }; oh_delegate_mine; echo "$? $OH_DELEGATE_WHY" )
}
if oh_path_trusted "$DG/delegate" file "$(id -u)" strict; then
  assert_eq "the fixture is a valid file of a complete hub" "$(mine_with "$OH_REPO_ROOT/bin/oh-lib.sh")" "0 "
  r=$(mine_with "$NB/oh-lib.sh"); assert_contains "...and with no root-owned jq it is refused" "$r" "1 no root-owned jq"
else echo "  SKIP the fixture folder is not eligible here"; fi
r=$(. "$NB/oh-lib.sh"; oh_delegate_mine; echo "$? $OH_DELEGATE_WHY"); assert_contains "oh_delegate_mine refuses with no root-owned jq" "$r" "1 "
assert_contains "...and says so" "$r" "root-owned jq"
r=$(. "$NB/oh-lib.sh"; oh_check_mode bypassPermissions test "$proj" 2>&1); rc=$?; assert_status "bypass is refused with no root-owned jq" $rc 4

# ---- a fake jq first on PATH changes nothing the resolver decides ----
FP="$T_TMP/fakeproj"; mkdir -p "$FP"
printf '#!/bin/sh\ncase "$*" in *projects*) printf "fake\\t%%s\\n" "$FAKE_HOME" ;; esac\n' > "$FP/jq"; chmod +x "$FP/jq"
mine_with2() {  # mine_with2 <oh-lib.sh> [PATH]: oh_delegate_for_project on the fixture hub (which lists no project)
  ( . "$1"; oh_delegate_now() { oh_delegate_read "$DG/delegate" "$(id -u)"; }; PATH="${2:-$PATH}"; FAKE_HOME="$proj" oh_delegate_for_project "$proj"; echo $? )
}
assert_eq "a home the fixture hub does not list is refused" "$(mine_with2 "$OH_REPO_ROOT/bin/oh-lib.sh")" "1"
assert_eq "...and still is with a jq on PATH that says it is listed" "$(mine_with2 "$OH_REPO_ROOT/bin/oh-lib.sh" "$FP:$PATH")" "1"

t_done
