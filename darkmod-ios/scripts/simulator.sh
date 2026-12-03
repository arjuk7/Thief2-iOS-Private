#!/usr/bin/env bash
set -euo pipefail
action=${1:?boot or run}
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
python3 - "$device" <<'PY'
import subprocess, sys
subprocess.run(['xcrun','simctl','bootstatus',sys.argv[1],'-b'],check=True,timeout=360)
PY
xcrun simctl install "$device" "$root/sim/TheDarkMod.app"
guest=$(xcrun simctl get_app_container "$device" "$bundle" data)
mkdir -p "$guest/tmp"
cp -cR "$PWD/tdm-ci-data" "$guest/tmp/training-import" || { echo "Staging official data failed"; exit 1; }
xcrun simctl launch --stdout="$root/smoke/stdout.log" --stderr="$root/smoke/stderr.log" "$device" "$bundle" --verify-import-training
receipt="$guest/Documents/darkmod/training-replay.txt"
for i in {1..180}; do
  if [[ -e "$receipt" ]]; then
    cp "$receipt" "$root/smoke/"
    cat "$receipt"
    xcrun simctl io "$device" screenshot "$root/smoke/training.png"
    grep -qx 'result=pass' "$receipt"
    exit
  fi
  sleep 3
done
tail -50 "$root/smoke/stdout.log" "$root/smoke/stderr.log" || true
exit 1
