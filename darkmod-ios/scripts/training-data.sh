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
echo "7ae4be6d8d45c7ed0e1a911e2dd6e8df3c0bf5247d7f37f2ae408c822bf035f7  $tmp/installer.zip" | sha256sum -c -
unzip -q "$tmp/installer.zip" -d "$tmp"
curl --fail --location --retry 3 "$base/tdm_installer.ini" -o "$tmp/tdm_installer.ini"
curl --fail --location --retry 3 "$base/release/release214_from_release213/manifest.iniz" -o "$tmp/official-release.iniz"
chmod +x "$tmp/tdm_installer.linux64"
(cd "$tmp" && timeout 55m xvfb-run -a ./tdm_installer.linux64 --unattended --skip-config-download --version release214) || {
    tail -60 "$tmp"/tdm_installer_*.log || true; exit 1;
}
mv "$tmp"/tdm_*.pk4 "$data"
mkdir -p "$data/fms/training_mission"
mv "$tmp/fms/training_mission/training_mission.pk4" "$data/fms/training_mission/"
test -s "$data/tdm_gui01.pk4"
python3 - "$data" "$tmp/official-release.iniz" <<'PY'
from pathlib import Path
from zipfile import ZipFile
import hashlib
import re
import sys
with ZipFile(sys.argv[2]) as manifest:
    content = manifest.read('data.ini')
assert hashlib.blake2s(content).hexdigest() == '660658cbd7385f3c943e5482513f70e0ff42a86ad4725beea94c28b67b7aed43'
root = Path(sys.argv[1])
members = {}
for package, name, digest in re.findall(r'^\[File (.+?)\|\|(.+?)\]\ncontentsHash=(\w+)', content.decode(), re.M):
    if (package.startswith("tdm_") and package.endswith(".pk4")) or package == "fms/training_mission/training_mission.pk4":
        members.setdefault(package, {})[name] = digest
for package, expected in members.items():
    with ZipFile(root/package) as pack:
        assert set(expected) == set(pack.namelist()), package
        for name, digest in expected.items():
            assert hashlib.blake2s(pack.read(name)).hexdigest() == digest, (package, name)
print(f"Verified {sum(map(len, members.values()))} release file hashes", flush=True)
with ZipFile(root/'fms/training_mission/training_mission.pk4') as archive:
    for ext in ['map', 'proc', 'cm']:
        assert archive.getinfo('maps/training_mission.' + ext).file_size > 1000
    assert archive.testzip() is None
print(f'{len(list(root.glob("tdm_*.pk4")))} base packages and a verified Training Mission')
PY
