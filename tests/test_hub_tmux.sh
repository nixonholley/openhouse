#!/usr/bin/env bash
# The hub in kitty: oh-hub start opens (or reattaches to) a kitty tab named after the hub, and the hub records its own pane.
. "$(dirname "$0")/lib.sh"
. "$OH_REPO_ROOT/bin/oh-lib.sh"
t_setup
t_keep_tab keep
H="$T_TMP/work"; mkdir -p "$H"; H=$(cd "$H" && pwd -P)
hub() { (cd "$H" && oh-hub "$@"); }
P="$H/$T_HUB"
tabs() { kitty @ --to "$OH_KITTY_ADDRESS" ls | jq -r '.[].tabs[].title'; }
sessions() { tabs | grep -cx "$1"; }
paneof() { kitty @ --to "$OH_KITTY_ADDRESS" ls | jq -r --arg t "$1" '[.[].tabs[] | select(.title == $t)][0].windows[0].id'; }
screen() { t_screen "$(paneof "$1")"; }
setfake() { printf '%s' "$1" > "$OPENHOUSE_HOME/test-fake-mode"; }
unsetfake() { rm -f "$OPENHOUSE_HOME/test-fake-mode"; }
waitfor() {  # waitfor <session> <text>: the pane shows it within 10 s
  local i; for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do screen "$1" 2>/dev/null | grep -qF -- "$2" && return 0; sleep 0.5; done; return 1
}
killtab() { kitty @ --to "$OH_KITTY_ADDRESS" close-tab --match "title:$1" 2>/dev/null; }

hub start >/dev/null 2>&1; assert_status "start with no hub here" $? 2
hub init >/dev/null

# ---- start: the hub in a kitty tab named after it ----
setfake idle
out=$(hub start 2>&1); assert_status "start" $? 0
unsetfake
assert_eq "...one kitty tab, named after the hub" "$(sessions hub)" "1"
waitfor hub "footer line"; assert_status "...running opencode for the hub" $? 0
assert_contains "...in the work folder" "$(oh_window_cwd "" "$(paneof hub)")" "$H"
assert_contains "...with the hub's folder as its project, for custom/" "$(screen hub)" "OH_PROJECT=$H"
assert_contains "...and not away: no marker" "$(screen hub)" "ENV2: OH_AWAY_BYPASS= OH_AWAY_HUB= OH_AWAY_MCP_ALLOW="
assert_contains "...it says how to focus it (no terminal here to focus)" "$out" "kitty @ --to $OH_KITTY_ADDRESS focus-tab --match title:hub"
hub name lead >/dev/null; setfake idle; hub start >/dev/null 2>&1; assert_status "a hub named by its folder gets a tab of that name" $? 0; unsetfake
assert_eq "...lead" "$(sessions lead)" "1"
killtab lead; rm -f "$P/name"

# ---- start again: reattach to a tab that runs the hub, never a second ----
setfake hubself; killtab hub; hub start >/dev/null 2>&1; unsetfake
pane=$(paneof hub); i=0; while [ "$(jq -r '.pane // empty' "$P/hub.json" 2>/dev/null)" != "$pane" ] && [ "$i" -lt 20 ]; do sleep 0.5; i=$((i + 1)); done
out=$(hub start 2>&1); assert_status "start while the hub runs in that tab" $? 0
assert_eq "...makes no second tab" "$(sessions hub)" "1"
assert_contains "...and says how to focus it" "$out" "focus-tab --match title:hub"
jq '.pane_pid = "1"' "$P/hub.json" > "$P/hub.json.n" && mv "$P/hub.json.n" "$P/hub.json"
hub start >/dev/null 2>&1; assert_status "a recorded pane whose process is not the pane's now (an id handed out again) is no hub to reattach to" $? 4
assert_eq "...and no second tab was made" "$(sessions hub)" "1"
killtab hub
kitty @ --to "$OH_KITTY_ADDRESS" launch --type tab --tab-title hub --title hub --cwd "$H" -- bash -c 'sleep 600' >/dev/null
hub start >/dev/null 2>"$T_TMP/err"; assert_status "a tab of that name that is not the hub is refused" $? 4
assert_contains "...and says so" "$(cat "$T_TMP/err")" "not the hub"
killtab hub
setfake hubself
kitty @ --to "$OH_KITTY_ADDRESS" launch --type tab --tab-title other --title other --cwd "$H" -- bash -c 'exec opencode' >/dev/null
unsetfake
i=0; while [ "$(jq -r '.pane // empty' "$P/hub.json")" = "" ] || ! kitty @ --to "$OH_KITTY_ADDRESS" ls | jq -r --arg p "$(jq -r .pane "$P/hub.json")" '.[].tabs[].windows[] | select(.id|tostring == $p) | .id' | grep -qx .; do sleep 0.5; i=$((i + 1)); [ "$i" -lt 20 ] || break; done
hub start >/dev/null 2>"$T_TMP/err"; assert_status "a hub that runs in another kitty tab is not started twice" $? 4
assert_contains "...it is told which, once" "$(cat "$T_TMP/err")" "in kitty tab other:"
killtab other

# ---- inside kitty already: no nesting, the line to start it there ----
out=$(cd "$H" && KITTY_LISTEN_ON=unix:"$T_TMP/x" oh-hub start 2>&1); assert_status "start inside kitty" $? 0
assert_eq "...starts nothing" "$(sessions hub)" "0"
assert_contains "...says how to start it there" "$out" "launch --type tab --tab-title hub"
assert_contains "...and to focus it" "$out" "focus-tab --match title:hub"
assert_contains "...the line neutralizes the away marker for the hub it starts" "$out" "--env OH_AWAY_BYPASS="
out=$(hub 2>&1); assert_contains "the usage lists oh-hub start with no arguments" "$out" "oh-hub start  "

# ---- self: the hub records its own pane ----
setfake hubself; hub start >/dev/null 2>&1; unsetfake
pane=$(paneof hub)
i=0; while [ "$(jq -r '.pane // empty' "$P/hub.json" 2>/dev/null)" != "$pane" ] && [ "$i" -lt 20 ]; do sleep 0.5; i=$((i + 1)); done
 ppid=$(oh_pane_pid "" "$pane")
assert_eq "self records the pane" "$(jq -r .pane "$P/hub.json")" "$pane"
assert_eq "...and the instance's address" "$(jq -r .socket "$P/hub.json")" "$OH_KITTY_ADDRESS"
assert_eq "...the pane's process" "$(jq -r .pane_pid "$P/hub.json")" "$ppid"
assert_eq "...and when it started" "$(jq -r .pane_started "$P/hub.json")" "$(oh_lstart "$ppid")"
[ -n "$(jq -r '.opencode_pid // empty' "$P/hub.json")" ] && [ -n "$(jq -r '.opencode_started // empty' "$P/hub.json")" ] && ok "...and the opencode process, as before" || bad "no opencode pid"
assert_eq "...the name too" "$(jq -r .name "$P/hub.json")" "hub"
killtab hub
mkdir -p "$T_TMP/cl"; printf '#!/usr/bin/env bash\ncd "%s" && oh-hub self "$@"\n' "$H" > "$T_TMP/cl/opencode"
out=$(bash "$T_TMP/cl/opencode" --name hub 2>&1 >/dev/null); assert_status "self outside kitty" $? 0
assert_contains "...says so, with the line that starts the hub" "$out" "oh-hub start"
assert_contains "...as a path that works in the owner's own terminal" "$out" "$OH_REPO_ROOT/bin/oh-hub start"
assert_eq "...says it once" "$(printf '%s\n' "$out" | grep -c 'oh-hub start')" "1"
assert_eq "...and records no pane (a stale one is dropped)" "$(jq -r '.pane // "none"' "$P/hub.json")" "none"
setfake hubself; hub start >/dev/null 2>&1; unsetfake; pane=$(paneof hub)
i=0; while [ "$(jq -r '.pane // empty' "$P/hub.json" 2>/dev/null)" != "$pane" ] && [ "$i" -lt 20 ]; do sleep 0.5; i=$((i + 1)); done
# the hub that started in that pane is, for this test, an earlier one: its record no longer names a live process, so the next opencode may take the hub
jq '.opencode_started = "Mon Jan  1 00:00:00 2001"' "$P/hub.json" > "$P/hub.json.n" && mv "$P/hub.json.n" "$P/hub.json"
out=$(KITTY_WINDOW_ID="$pane" KITTY_LISTEN_ON=unix:/tmp/fake.sock bash "$T_TMP/cl/opencode" --name hub 2>&1 >/dev/null); assert_status "self from a window of another instance" $? 0
assert_eq "...records no pane: the address is the one KITTY_LISTEN_ON names" "$(jq -r '.pane // "none"' "$P/hub.json")" "none"
assert_contains "...and says it is a kitty instance openhouse does not use" "$out" "kitty instance openhouse does not use"
case "$out" in *"not in a kitty window"*) bad "...and not that it is no kitty window at all" ;; *) ok "...and not that it is no kitty window at all" ;; esac
killtab hub
out=$(KITTY_WINDOW_ID=99 bash "$T_TMP/cl/opencode" --name hub 2>&1 >/dev/null); assert_status "a window id this instance does not have" $? 0
assert_contains "...is no window to record" "$out" "oh-hub start"
assert_eq "...nothing recorded" "$(jq -r '.pane // "none"' "$P/hub.json")" "none"

# ---- the hub's handoff: written from the template when absent, kept when there ----
rm -f "$P/memory/hub-handoff.md"; bash "$T_TMP/cl/opencode" --name hub >/dev/null 2>&1
assert_contains "self writes the handoff from the template when it is absent" "$(cat "$P/memory/hub-handoff.md" 2>/dev/null)" "## START HERE"
printf '# mine\n\n## START HERE\nkeep me\n' > "$P/memory/hub-handoff.md"; bash "$T_TMP/cl/opencode" --name hub >/dev/null 2>&1
assert_contains "...and keeps one that is there" "$(cat "$P/memory/hub-handoff.md")" "keep me"

t_done
