#!/usr/bin/env bash
# Starts the Android emulator or iOS simulator a CI job tests on. A device that does not come up is
# the machine, not the app: it is started once more and the log says so. Only this start is ever
# repeated; a test that failed never is.
#   tool/ci_start_device.sh android <avd name>   emulator-5554; log in $RUNNER_TEMP/emulator.log
#   CI_EMULATOR_VERBOSE=1 adds the emulator's own detail to its log file; what is printed leaves it out.
#   tool/ci_start_device.sh ios                  newest iPhone; writes udid=... to $GITHUB_OUTPUT
# Each step ends with `|| return 1`: `set -e` does not hold inside a function that `if` calls.
set -euo pipefail

pause="${CI_DEVICE_PAUSE:-10}"

boot_android() {
  # One place for avdmanager and the emulator: their defaults differ on the runner.
  export ANDROID_AVD_HOME="$HOME/.android/avd"
  mkdir -p "$ANDROID_AVD_HOME" || return 1
  local tools_bin="$ANDROID_HOME/cmdline-tools/latest/bin" image="system-images;android-35;google_apis;x86_64"
  # Not a pipe: `yes` ends with SIGPIPE, which pipefail counts as a failure.
  "$tools_bin/sdkmanager" --install "platform-tools" "emulator" "$image" > /dev/null < <(yes) || return 1
  echo no | "$tools_bin/avdmanager" create avd --force --name "$name" --package "$image" --device pixel_6 || return 1
  # The shell stays as the parent: how a lost emulator ended is only known to it.
  nohup bash -c 'ulimit -c unlimited 2>/dev/null; "$@"; code=$?; echo "$(date -u +%H:%M:%S) emulator process ended with code $code (above 128: signal number + 128)"' \
    emulator-parent "$ANDROID_HOME/emulator/emulator" -avd "$name" -port 5554 -no-window -no-audio -no-boot-anim \
    -no-snapshot -gpu swiftshader_indirect -memory 4096 -cores 4 -camera-back none -camera-front none ${CI_EMULATOR_VERBOSE:+-verbose} > "$RUNNER_TEMP/emulator.log" 2>&1 &
  local adb="$ANDROID_HOME/platform-tools/adb"
  timeout 300 "$adb" -s emulator-5554 wait-for-device || return 1
  timeout 600 bash -c "until [ \"\$('$adb' -s emulator-5554 shell getprop sys.boot_completed | tr -d '\r')\" = 1 ]; do sleep 5; done" || return 1
  "$adb" -s emulator-5554 shell input keyevent 82 || return 1
}

reset_android() {
  if [ -f "$RUNNER_TEMP/emulator.log" ]; then sed '/^DEBUG /d' "$RUNNER_TEMP/emulator.log" | tail -n 60; fi
  # Nothing to stop is fine here.
  "$ANDROID_HOME/platform-tools/adb" -s emulator-5554 emu kill || echo "no emulator answered"
  sleep "$pause"
  pkill -9 -f -- "-avd $name" || echo "no emulator process left"
}

newest_iphone() {
  xcrun simctl list devices available --json | python3 -c '
import json, re, sys
best = None
for runtime, devices in json.load(sys.stdin)["devices"].items():
    found = re.search(r"SimRuntime\.iOS-(\d+)-(\d+)", runtime)
    for device in devices if found else []:
        if device.get("isAvailable") and "SimDeviceType.iPhone" in device.get("deviceTypeIdentifier", ""):
            # A numbered phone first: by name alone a folding or "Air" model would be picked.
            number = re.search(r"iPhone (\d+)", device["name"])
            key = (int(found.group(1)), int(found.group(2)),
                   int(number.group(1)) if number else 0, device["name"])
            if best is None or key > best[0]:
                best = (key, device["udid"])
if best:
    print(best[1])
    print(best[0], file=sys.stderr)
'
}

# macOS has no `timeout`; the alarm survives `exec`.
within() { perl -e 'alarm shift; exec @ARGV or die' "$@"; }

boot_ios() {
  udid="$(newest_iphone)" || return 1
  [ -n "$udid" ] || { echo "no iPhone simulator on this runner"; return 1; }
  within 300 xcrun simctl boot "$udid" || return 1
  within 600 xcrun simctl bootstatus "$udid" -b || return 1
}

reset_ios() {
  if [ -n "${udid:-}" ]; then
    xcrun simctl shutdown "$udid" || echo "the simulator was not running"
    xcrun simctl erase "$udid" || echo "the simulator could not be erased"
  fi
  sleep "$pause"
}

case "${1:-}" in
  android) name="${2:?avd name}" ;;
  ios) udid="" ;;
  *) echo "usage: $0 android <avd name> | ios" >&2; exit 2 ;;
esac

if ! "boot_$1"; then
  echo "::warning::the device did not come up: the machine, not the app. Starting it once more."
  "reset_$1"
  if ! "boot_$1"; then
    echo "::error::the device did not come up twice: the machine, not the app. No test ran."
    exit 1
  fi
fi

if [ "$1" = ios ]; then echo "udid=$udid" >> "$GITHUB_OUTPUT"; fi
