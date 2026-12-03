#!/usr/bin/env bash
set -euo pipefail
action=${1:?boot, launch, sample or verify}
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
if [[ "$action" == launch ]]; then
  python3 - "$device" <<'PY'
import subprocess, sys
subprocess.run(['xcrun','simctl','bootstatus',sys.argv[1],'-b'],check=True,timeout=360)
PY
  xcrun simctl install "$device" "$root/sim/TheDarkMod.app"
  guest=$(xcrun simctl get_app_container "$device" "$bundle" data)
  mkdir -p "$guest/tmp"
  # The restored CI cache is a disposable local copy. Move it into the guest's source folder.
  mv "$PWD/tdm-ci-data" "$guest/tmp/training-import"
  launch=$(xcrun simctl launch --stdout="$root/smoke/stdout.log" --stderr="$root/smoke/stderr.log" "$device" "$bundle" --verify-import-training)
  echo "$launch"
  pid=${launch##*: }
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
for i in {1..180}; do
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
