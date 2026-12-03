#!/usr/bin/env bash
# Prepare a disposable test install from the official release. Only PK4s enter the CI cache.
set -euo pipefail
data=${1:?supply test data directory}
mkdir -p "$data"
data=$(cd "$data" && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
[[ -z "$(ls -A "$tmp")" ]]
base=https://update.thedarkmod.com/zipsync
curl --fail --location --retry 3 "$base/tdm_installer.linux64.zip" -o "$tmp/installer.zip"
unzip -q "$tmp/installer.zip" -d "$tmp"
curl --fail --location --retry 3 "$base/tdm_installer.ini" -o "$tmp/tdm_installer.ini"
sed -i 's#url=http://#url=https://#g' "$tmp/tdm_installer.ini"
chmod +x "$tmp/tdm_installer.linux64"
(cd "$tmp" && timeout 55m xvfb-run -a ./tdm_installer.linux64 --unattended --skip-config-download --version release214) || {
    tail -60 "$tmp/tdm_installer.log"; exit 1;
}
mv "$tmp"/tdm_*.pk4 "$data"
mkdir -p "$data/fms/training_mission"
mv "$tmp/fms/training_mission/training_mission.pk4" "$data/fms/training_mission/"
test -s "$data/tdm_gui01.pk4"
python3 - "$data" <<'PY'
from pathlib import Path
from zipfile import ZipFile
import sys
root = Path(sys.argv[1])
with ZipFile(root/'fms/training_mission/training_mission.pk4') as archive:
    for ext in ['map', 'proc', 'cm']:
        assert archive.getinfo('maps/training_mission.' + ext).file_size > 1000
    assert archive.testzip() is None
print(f'{len(list(root.glob("tdm_*.pk4")))} base packages and a verified Training Mission')
PY
