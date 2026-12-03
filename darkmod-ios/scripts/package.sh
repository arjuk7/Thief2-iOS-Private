#!/usr/bin/env bash
set -euo pipefail
app=${1:?supply TheDarkMod.app}
out=${2:?supply output directory}
mkdir -p "$out"
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
mkdir "$stage/Payload"
ditto "$app" "$stage/Payload/TheDarkMod.app"
guest="$stage/Payload/TheDarkMod.app"
exe="$guest/TheDarkMod"
test "$(xcrun lipo -archs "$exe")" = arm64
python3 - "$exe" <<'PYTHON'
from pathlib import Path
import sys
binary = Path(sys.argv[1]).read_bytes()
# Missions instantiate these through the entity registry, rather than C++ calls.
for name in ['CTarget_AddObjectives', 'CTarget_ChangeLockState', 'idSecurityCamera', 'idTarget_EndLevel']:
    if (name + '\0').encode() not in binary:
        raise SystemExit(f'Mission entity missing from device executable: {name}')
PYTHON
xcrun vtool -show-build "$exe" | grep -Eq 'platform IOS$'
test "$(plutil -extract CFBundleIdentifier raw "$guest/Info.plist")" = org.arjuk7.thedarkmod.ios
unzip -tq "$guest/z_tdm_ios.pk4"
test "$(find "$guest/glyphs" -name '*.png' | wc -l | tr -d ' ')" -eq 17
codesign --force --sign - "$guest"
codesign --verify --strict "$guest"
(cd "$stage" && /usr/bin/zip -qr "$out/TheDarkMod-iPhone.ipa" Payload)
unzip -tq "$out/TheDarkMod-iPhone.ipa"
(cd "$out" && shasum -a 256 TheDarkMod-iPhone.ipa > TheDarkMod-iPhone.ipa.sha256)
