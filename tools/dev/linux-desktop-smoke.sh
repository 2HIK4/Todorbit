#!/usr/bin/env bash
# Invoked by TDAT under a disposable Xvfb and D-Bus session.
set -euo pipefail
output="$1"
profile="$(mktemp -d)"
export XDG_DATA_HOME="$profile/data"
export XDG_CONFIG_HOME="$profile/config"
export XDG_CACHE_HOME="$profile/cache"
export XDG_STATE_HOME="$profile/state"
export XDG_RUNTIME_DIR="$profile/runtime"
# Xvfb has no hardware GPU. Use the non-LLVM Mesa software driver so the
# smoke run can check application shutdown independently of LLVMpipe teardown.
export LIBGL_ALWAYS_SOFTWARE=1
export GALLIUM_DRIVER=softpipe
export DRAW_USE_LLVM=0
mkdir -m 0700 "$XDG_RUNTIME_DIR"
app_pid=
wm_pid=
cleanup() {
  for pid in "$app_pid" "$wm_pid"; do
    if [[ -n "$pid" ]] && jobs -pr | grep -Fxq "$pid"; then kill "$pid" || true; fi
  done
  wait || true
  rm -rf -- "$profile"
}
trap cleanup EXIT
openbox > "$output/window-manager.log" 2>&1 &
wm_pid=$!

poll() {
  for _ in {1..50}; do
    if "$@"; then return; fi
    sleep 0.3
  done
  echo "Timed out: $*" >&2
  return 1
}

find_window() {
  window="$(xdotool search --onlyvisible --all --pid "$app_pid" --name '^Todorbit$' 2>/dev/null | head -n 1)"
  [[ -n "$window" ]]
}

launch() {
  /usr/bin/todorbit >> "$output/application.log" 2>&1 &
  app_pid=$!
  poll find_window
  timeout 5 xdotool windowactivate --sync "$window"
}

stop() {
  xdotool key alt+F4
  poll process_stopped
  wait "$app_pid"
  app_pid=
}

process_stopped() { ! kill -0 "$app_pid" 2>/dev/null; }

db="$XDG_DATA_HOME/TodoPilot/life_manager.sqlite"
task_title='Linux package smoke task'
edited_title='Linux package smoke task edited'

task_saved() {
  [[ -f "$db" ]] &&
    [[ "$(sqlite3 -readonly "$db" "SELECT count(*) FROM tasks WHERE title = '$1';")" == 1 ]]
}

# The fixed viewport shows one task in All Tasks at this position.
open_only_task() {
  xdotool key ctrl+2
  sleep 2
  xdotool mousemove --window "$window" 400 220 click 1
  sleep 2
}

window_size_is() {
  xdotool getwindowgeometry "$window" | grep -Fq "Geometry: $1"
}

printf 'Launching the installed app\n'
launch
test -f "$db"
timeout 10 /usr/bin/todorbit
test "$(xdotool search --onlyvisible --name '^Todorbit$' | wc -l)" -eq 1

timeout 10 scrot --focused --overwrite "$output/today.png"
xdotool key ctrl+3
sleep 1
timeout 10 scrot --focused --overwrite "$output/calendar.png"
xdotool key ctrl+2
sleep 1
xdotool key ctrl+n
sleep 1
xdotool type "$task_title"
xdotool key ctrl+s
poll task_saved "$task_title"

task_id="$(sqlite3 -readonly "$db" "SELECT id FROM tasks WHERE title = '$task_title';")"
printf 'Created task. Editing its title\n'
open_only_task
timeout 10 scrot --focused --overwrite "$output/task.png"
# The fixed viewport starts with the default side panel. Focus its title field.
width="$(xdotool getwindowgeometry --shell "$window" | awk -F= '$1 == "WIDTH" { print $2 }')"
xdotool mousemove --window "$window" "$((width - 210))" 105 click 1
xdotool key ctrl+a
xdotool type "$edited_title"
xdotool key ctrl+s
poll task_saved "$edited_title"
[[ "$(sqlite3 -readonly "$db" "SELECT id FROM tasks WHERE title = '$edited_title';")" == "$task_id" ]]
printf 'Edited the same task. Resizing and closing the window\n'
xdotool windowsize "$window" 1200 760
poll window_size_is 1200x760
stop
test -s "$XDG_STATE_HOME/todorbit/window.ini"

printf 'Reopening the isolated profile\n'
launch
poll window_size_is 1200x760
poll task_saved "$edited_title"
[[ "$(sqlite3 -readonly "$db" 'PRAGMA quick_check;')" == ok ]]
open_only_task
timeout 10 scrot --focused --overwrite "$output/reopened.png"
stop
