#!/usr/bin/env bash
# What a CI job keeps so that a lost Android emulator can be explained afterwards. Once the whole
# device is gone, `adb` has nothing left to give: memory and the device log are written while it runs.
# The test device holds only made-up accounts. Nothing here ever turns a job red.
#   tool/ci_android_evidence.sh start    begins both records in $RUNNER_TEMP
#   tool/ci_android_evidence.sh report   a short summary; after a red run (RED=1) the details too
set -uo pipefail

dir="${RUNNER_TEMP:?}"
memory="$dir/evidence-memory.log"
device="$dir/evidence-device.log"
meminfo="${CI_MEMINFO:-/proc/meminfo}"
adb="${ANDROID_HOME:?}/platform-tools/adb"

# One line: time, free memory and swap of the runner, memory of the emulator process (MB).
sample() {
  local available swap rss
  available="$(awk '/^MemAvailable:/ {print int($2 / 1024)}' "$meminfo")"
  swap="$(awk '/^SwapFree:/ {print int($2 / 1024)}' "$meminfo")"
  rss="$(ps -eo rss=,args= | awk '/qemu-system/ && !/awk/ {sum += $1} END {print int(sum / 1024)}')"
  echo "$(date -u +%H:%M:%S) available=${available:-?} swap_free=${swap:-?} emulator=${rss:-0}"
}

start() {
  : > "$memory"
  (while true; do sample >> "$memory"; sleep "${CI_SAMPLE_SECONDS:-5}"; done) > /dev/null 2>&1 &
  echo "$!" > "$dir/evidence-sampler.pid"
  # Memory kills and process deaths are written as Info lines; the rest from Warning up.
  nohup "$adb" -s emulator-5554 logcat -v threadtime -b main -b system -b crash \
    lowmemorykiller:I ActivityManager:I '*:W' > "$device" 2>&1 &
}

report() {
  if [ ! -s "$memory" ]; then echo "no memory record"; return; fi
  echo "runner memory, lowest available (MB):"
  awk '{split($2, a, "="); if (low == "" || a[2] + 0 < low) {low = a[2] + 0; line = $0}} END {print "  " line}' "$memory"
  echo "runner memory, last sample (MB):"
  echo "  $(tail -n 1 "$memory")"
  [ "${RED:-}" = 1 ] || return 0
  echo "--- emulator process"
  pgrep -af qemu-system | cut -c1-120 || echo "  gone"
  echo "--- kernel of the runner: killed or crashed processes"
  sudo dmesg 2>/dev/null | grep -i -E "out of memory|oom-kill|oom_reaper|killed process|segfault|traps:|qemu" | tail -n 30 || echo "  nothing"
  echo "--- largest processes of the runner"
  ps -eo rss=,comm= --sort=-rss | head -n 8
  echo "--- memory, last two minutes"
  tail -n 24 "$memory"
  echo "--- device log: crashes and memory kills"
  grep -a -E "FATAL EXCEPTION|Fatal signal|lowmemorykiller|lowmemory|OutOfMemory|DEBUG +:|Watchdog|ANR in" "$device" 2>/dev/null | tail -n 60 || echo "  nothing"
  echo "--- device log: last lines"
  tail -n 60 "$device" 2>/dev/null || echo "  no device log"
}

case "${1:-}" in
  start) start ;;
  report) report ;;
  *) echo "usage: $0 start | report" >&2; exit 2 ;;
esac
