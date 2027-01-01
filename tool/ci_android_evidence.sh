#!/usr/bin/env bash
# What a CI job keeps so that a lost Android emulator can be explained afterwards. Once the whole
# device is gone, `adb` has nothing left to give: memory and the device log are written while it runs.
# The test device holds only made-up accounts. Nothing here ever turns a job red.
#   tool/ci_android_evidence.sh start    begins both records in $RUNNER_TEMP
#   tool/ci_android_evidence.sh report   a short summary; after a red run (RED=1) the details too.
# `report` also gathers the named records in $RUNNER_TEMP/emulator-evidence for the job to upload.
set -uo pipefail

dir="${RUNNER_TEMP:?}"
memory="$dir/evidence-memory.log"
device="$dir/evidence-device.log"
meminfo="${CI_MEMINFO:-/proc/meminfo}"
loadavg="${CI_LOADAVG:-/proc/loadavg}"
adb="${ANDROID_HOME:?}/platform-tools/adb"
out="$dir/emulator-evidence"
# Where the emulator leaves its own crash reports: looked for, not assumed.
crash_dirs="${CI_CRASH_DIRS:-${ANDROID_TMP:-/tmp/android-$(id -un)} $HOME/.android}"

# One line: time, free memory and swap of the runner, memory of the emulator process (MB),
# then free disk (MB) and the load of the last minute.
sample() {
  local available swap rss disk load
  available="$(awk '/^MemAvailable:/ {print int($2 / 1024)}' "$meminfo")"
  swap="$(awk '/^SwapFree:/ {print int($2 / 1024)}' "$meminfo")"
  rss="$(ps -eo rss=,args= | awk '/qemu-system/ && !/awk/ {sum += $1} END {print int(sum / 1024)}')"
  disk="$(df -Pm "$dir" | awk 'NR == 2 {print $4}')"
  load="$(awk '{print $1}' "$loadavg" 2>/dev/null)"
  echo "$(date -u +%H:%M:%S) available=${available:-?} swap_free=${swap:-?} emulator=${rss:-0} disk_free=${disk:-?} load=${load:-?}"
}

# A crashed emulator that wrote no report of its own: where it stopped, as text. The core holds
# memory: it stays outside the uploaded folder and goes away with the machine. Its name carries the
# path of the program that crashed ("!" for "/"): there is more than one emulator program.
backtraces() {
  local core program found=
  for core in "$dir"/core.*; do
    [ -f "$core" ] || continue
    found=1
    for _ in $(seq 60); do pgrep -f qemu-system > /dev/null || break; sleep 2; done # still being written
    program="${core##*/core.}"
    program="${program%.*}"
    program="${program//\!//}"
    echo "  $program ($(wc -c < "$core") bytes of core)"
    if ! command -v gdb > /dev/null; then
      { sudo apt-get update -q && sudo apt-get install -y -q gdb; } > /dev/null 2>&1
    fi
    if ! command -v gdb > /dev/null; then echo "  no gdb on this machine"; return; fi
    [ -f "$program" ] || program=
    timeout 300 gdb -q -batch -ex "set print frame-arguments none" -ex bt ${program:+"$program"} -c "$core" 2>&1 |
      grep -E "^#|^Program terminated|core file may not match" | head -n 60
  done
  [ -n "$found" ] || echo "  no core in $dir; the kernel writes them as: $(cat /proc/sys/kernel/core_pattern 2>/dev/null)"
}

start() {
  : > "$memory"
  echo "$dir/core.%E.%p" | sudo tee /proc/sys/kernel/core_pattern > /dev/null 2>&1
  (while true; do sample >> "$memory"; sleep "${CI_SAMPLE_SECONDS:-5}"; done) > /dev/null 2>&1 &
  echo "$!" > "$dir/evidence-sampler.pid"
  # Memory kills and process deaths are written as Info lines; the rest from Warning up.
  nohup "$adb" -s emulator-5554 logcat -v threadtime -b main -b system -b crash \
    lowmemorykiller:I ActivityManager:I '*:W' > "$device" 2>&1 &
}

kernel_lines() {
  local log
  # "nothing" must not stand for a log nobody could read.
  if ! log="$(sudo dmesg 2>/dev/null)"; then echo "  the kernel log could not be read"; return; fi
  grep -i -E "out of memory|oom-kill|oom_reaper|killed process|segfault|traps:|qemu" <<< "$log" | tail -n 30 || echo "  nothing"
}

crash_reports() {
  local found
  # Dumps first: the limit must not cut them off.
  # shellcheck disable=SC2086
  found="$({
    find $crash_dirs -type f -name '*.dmp'
    find $crash_dirs -type f -path '*emu-crash*' ! -name '*.dmp'
  } 2>/dev/null | head -n 20)"
  if [ -z "$found" ]; then echo "  none found in: $crash_dirs"; return; fi
  echo "$found" | while read -r file; do echo "  $file ($(wc -c < "$file") bytes)"; done
  echo "$found" | grep '\.dmp$' | while read -r file; do python3 "$(dirname "$0")/ci_crash_summary.py" "$file"; done
}

# Only these files are uploaded: no dump, no environment.
gather() {
  mkdir -p "$out"
  for file in "$memory" "$device" "$dir/emulator.log" "$dir/flutter-logcat.log"; do
    if [ -f "$file" ]; then cp "$file" "$out/"; fi
  done
  kernel_lines > "$out/kernel.txt"
  ps -eo rss=,comm= --sort=-rss | head -n 8 > "$out/processes.txt"
  crash_reports > "$out/crash-reports.txt"
  backtraces > "$out/backtrace.txt"
}

report() {
  gather
  if [ ! -s "$memory" ]; then echo "no memory record"; return; fi
  echo "runner memory, lowest available (MB):"
  awk '{split($2, a, "="); if (low == "" || a[2] + 0 < low) {low = a[2] + 0; line = $0}} END {print "  " line}' "$memory"
  echo "runner memory, last sample (MB):"
  echo "  $(tail -n 1 "$memory")"
  [ "${RED:-}" = 1 ] || return 0
  echo "--- emulator process"
  pgrep -af qemu-system | cut -c1-120 || echo "  gone"
  echo "--- kernel of the runner: killed or crashed processes"
  cat "$out/kernel.txt"
  echo "--- crash reports of the emulator"
  cat "$out/crash-reports.txt"
  echo "--- where the crashed emulator stopped"
  cat "$out/backtrace.txt"
  echo "--- largest processes of the runner"
  cat "$out/processes.txt"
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
