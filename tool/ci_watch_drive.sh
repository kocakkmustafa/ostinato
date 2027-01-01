#!/usr/bin/env bash
# Runs the iPhone screen tests and ends a start that hangs. Seen twice: the app was built, then
# nothing for the rest of the job, no test started. If no test line follows the build within the
# limit, what the simulator and the app do is printed and the run is ended. It is started once more,
# on an emptied simulator, only when no test can have begun. A test that failed is never run again.
#   tool/ci_watch_drive.sh <simulator udid> <log file> <command...>
set -euo pipefail
set -m # the command gets its own process group, so that all of it can be ended

udid="${1:?udid}" log="${2:?log file}"
shift 2
limit="${CI_WATCH_LIMIT:-300}" # seconds from the build to the first test; a good run needs about 70
poll="${CI_WATCH_POLL:-5}"
start_device="$(dirname "$0")/ci_start_device.sh"

# macOS has no `timeout`; the alarm survives `exec`.
within() { perl -e 'alarm shift; exec @ARGV or die' "$@"; }

built() { grep -q 'Xcode build done' "$log" 2>/dev/null; }
test_seen() { grep -q -E 'flutter: [0-9]+:[0-9]+ \+[0-9]+' "$log" 2>/dev/null; }
# Wider than `test_seen`, on purpose: after any of these a test may be running.
may_have_begun() { grep -q -E '^flutter: |VMServiceFlutterDriver: (Attempting to resume|Connected)' "$log" 2>/dev/null; }

job=""
stop() {
  [ -n "$job" ] || return 0
  kill -TERM -- "-$job" 2>/dev/null || true
  sleep "$poll"
  kill -KILL -- "-$job" 2>/dev/null || true
  wait "$job" 2>/dev/null || true
  job=""
}
trap stop EXIT
trap 'exit 130' INT TERM

# Each part has its own time limit: the simulator itself may be what hangs.
show() {
  echo "--- processes on this machine"
  ps -Ao pid,ppid,etime,command | grep -E 'simctl|xcodebuild|flutter_tools|Runner\.app' | grep -v grep | cut -c1-240 || echo "none"
  echo "--- booted simulators"
  within 60 xcrun simctl list devices booted || echo "simctl did not answer"
  echo "--- the app in the simulator (no line: not running)"
  within 60 xcrun simctl spawn "$udid" launchctl list | grep -i ostinato || echo "no app process, or no answer"
  echo "--- simulator log of the app and about it, last lines"
  within 120 xcrun simctl spawn "$udid" log show --last 8m --style compact \
    --predicate 'process == "Runner" OR eventMessage CONTAINS "com.yulalab.ostinato"' | tail -n 120 || echo "no simulator log"
  echo "--- crash reports of the app"
  find "$HOME/Library/Logs/DiagnosticReports" -name 'Runner*' -exec head -n 40 {} + 2>/dev/null || echo "none"
  within 60 xcrun simctl io "$udid" screenshot "$(dirname "$log")/$1.png" || echo "no picture of the screen"
}

# 0 or the command's own code: it ended by itself. 124: the start hung.
run() {
  : > "$log"
  (set -o pipefail; "${command[@]}" 2>&1 | tee "$log") &
  job=$!
  local built_at=""
  while kill -0 "$job" 2>/dev/null && ! test_seen; do
    if [ -z "$built_at" ]; then
      if built; then built_at=$SECONDS; fi
    elif [ $((SECONDS - built_at)) -ge "$limit" ]; then
      return 124
    fi
    sleep "$poll"
  done
  local code=0
  wait "$job" || code=$?
  job=""
  return "$code"
}

command=("$@")
for attempt in 1 2; do
  hung=0
  code=0
  # `run` returns 124 for a hang; a command of its own can end with 124 too, so look at `job`.
  run || code=$?
  if [ -n "$job" ]; then hung=1; fi
  if [ "$hung" = 0 ]; then exit "$code"; fi

  echo "::warning::no test began ${limit} s after the build (attempt $attempt): the start hung."
  show "hang-$attempt"
  retry=1
  if may_have_begun; then retry=0; fi
  stop
  cp "$log" "${log%.log}-hung-$attempt.log"
  if [ "$retry" = 0 ]; then
    echo "::error::the app was reached, so a test may have begun. Nothing is run again."
    exit 1
  fi
  if [ "$attempt" = 2 ]; then break; fi
  echo "Starting once more on an emptied simulator."
  within 120 xcrun simctl shutdown "$udid" || echo "the simulator could not be shut down"
  within 120 xcrun simctl erase "$udid" || echo "the simulator could not be erased"
  GITHUB_OUTPUT=/dev/null "$start_device" ios
done
echo "::error::the start hung twice. No test ran."
exit 1
