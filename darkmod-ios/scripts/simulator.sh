#!/usr/bin/env bash
set -euo pipefail
action=${1:?boot, install, launch, sample or verify}
root=${RUNNER_TEMP:?}/tdm
mkdir -p "$root/smoke"
if [[ "$action" == boot ]]; then
  xcrun simctl list runtimes -j > "$root/runtimes.json"
  runtime=$(python3 - "$root/runtimes.json" <<'PY'
import json, sys
runtimes = [r for r in json.load(open(sys.argv[1]))['runtimes'] if r['isAvailable'] and '.iOS-' in r['identifier']]
if not runtimes:
    sys.exit('No installed iOS runtime')
print(min(runtimes, key=lambda r:(not r['version'].startswith('18.'),tuple(-int(n) for n in r['version'].split('.'))))['identifier'])
PY
)
  device=$(xcrun simctl create DarkModTest com.apple.CoreSimulator.SimDeviceType.iPhone-16-Pro-Max "$runtime")
  echo "$device" > "$root/smoke/device"
  xcrun simctl boot "$device"
  exit
fi
device=$(cat "$root/smoke/device")
bundle=org.arjuk7.thedarkmod.ios
simctl_bounded() {
  python3 - "$@" <<'PYTHON'
import os, signal, subprocess, sys
seconds, *args = sys.argv[1:]
print("simctl " + args[0], flush=True, file=sys.stderr)
proc = subprocess.Popen(["xcrun", "simctl", *args], start_new_session=True)
try:
    sys.exit(proc.wait(timeout=int(seconds)))
except subprocess.TimeoutExpired:
    os.killpg(proc.pid, signal.SIGKILL)
    proc.wait()
    sys.exit("Timed out waiting for simctl " + args[0])
PYTHON
}
if [[ "$action" == install ]]; then
  if ! simctl_bounded 360 bootstatus "$device" -b || ! simctl_bounded 240 install "$device" "$root/sim/TheDarkMod.app"; then
    simctl_bounded 120 shutdown "$device" || true
    simctl_bounded 180 boot "$device"
    simctl_bounded 360 bootstatus "$device" -b
    simctl_bounded 240 install "$device" "$root/sim/TheDarkMod.app"
  fi
  exit
fi
if [[ "$action" == launch ]]; then
  guest=$(simctl_bounded 90 get_app_container "$device" "$bundle" data)
  mkdir -p "$guest/tmp"
  # The restored CI cache is a disposable local copy. Move it into the guest's source folder.
  mv "$PWD/tdm-ci-data" "$guest/tmp/training-import"
  echo "Launching the installed simulator app"
  launch_training() {
    simctl_bounded 120 launch --stdout="$root/smoke/stdout.log" --stderr="$root/smoke/stderr.log" "$device" "$bundle" --verify-import-training > "$root/launch.txt"
  }
  if ! launch_training; then
    simctl_bounded 60 terminate "$device" "$bundle" || true
    launch_training
  fi
  cat "$root/launch.txt"
  pid=$(awk -v app="$bundle:" '$1==app && $2~/^[0-9]+$/ {print $2; exit}' "$root/launch.txt")
  test -n "$pid"
  printf '%s\n' "$pid" > "$root/app-pid"
  exit
fi
guest=$(xcrun simctl get_app_container "$device" "$bundle" data)
pid=$(cat "$root/app-pid")
receipt="$guest/Documents/darkmod/training-replay.txt"
save_engine_log() {
  if [[ -f "$guest/Documents/DarkMod-last-launch.log" ]]; then
    cp "$guest/Documents/DarkMod-last-launch.log" "$root/smoke/engine.log"
  fi
}
trap save_engine_log EXIT
if [[ "$action" == sample ]]; then
  # Keep a stack from the actual loading process even if a later stage times out.
  for i in {1..30}; do
    if [[ -e "$receipt" ]] || ! kill -0 "$pid" 2>/dev/null; then exit 0; fi
    if (( i == 4 || i == 12 )); then
      /usr/bin/sample "$pid" 2 20 -file "$root/smoke/startup-$i.txt" >/dev/null 2>&1 || true
    fi
    sleep 3
  done
  /usr/bin/sample "$pid" 3 10 -file "$root/smoke/loading-stacks.txt" >/dev/null 2>&1 || true
  xcrun simctl io "$device" screenshot "$root/smoke/loading.png" || true
  exit
fi
[[ "$action" == verify ]]
for i in {1..360}; do
  if [[ -e "$receipt" ]]; then
    cp "$receipt" "$root/smoke/"
    cat "$receipt"
    xcrun simctl io "$device" screenshot "$root/smoke/training.png"
    grep -qx 'result=pass' "$receipt"
    exit
  fi
  if ! kill -0 "$pid" 2>/dev/null; then
    echo "Training app exited before writing its receipt"
    xcrun simctl spawn "$device" log show --style compact --last 12m --predicate       'eventMessage CONTAINS[c] "org.arjuk7.thedarkmod.ios" OR process == "TheDarkMod"' > "$root/smoke/simulator.log" 2>&1 || true
    reports="$HOME/Library/Developer/CoreSimulator/Devices/$device/data/Library/Logs/CrashReporter"
    if [[ -d "$reports" ]]; then
      find "$reports" -type f \( -name 'TheDarkMod*.ips' -o -name 'JetsamEvent*.ips' \) -exec cp {} "$root/smoke/" \;
    fi
    for crash in "$HOME"/Library/Logs/DiagnosticReports/TheDarkMod*.ips; do
      [[ -f "$crash" ]] && cp "$crash" "$root/smoke/"
    done
    break
  fi
  sleep 3
done
if kill -0 "$pid" 2>/dev/null; then
  /usr/bin/sample "$pid" 2 20 -file "$root/smoke/app-stacks.txt" >/dev/null 2>&1 || true
  xcrun simctl io "$device" screenshot "$root/smoke/last-frame.png" || true
fi
tail -50 "$root/smoke/stdout.log" "$root/smoke/stderr.log" || true
exit 1
