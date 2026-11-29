"""Extract only the interface archive for QA from the public Thief II demo."""
import hashlib
import subprocess
import sys
import tempfile
import urllib.request
from pathlib import Path

# Installer mirrored in the Thief Missions demo collection. Keep game data
# in runner temp, outside the app bundle and all uploaded CI artifacts.
url = "https://www.thiefmissions.com/demos/thief2demo.exe"
sha = "9d5c7581f1f629a33ee89b1973216298dec5db9f5a0672b8d70c05a2a8c4e317"
with urllib.request.urlopen(url, timeout=45) as response:
    installer = response.read(136880530)
if len(installer) != 136880529 or hashlib.sha256(installer).hexdigest() != sha:
    sys.exit("Unexpected demo download")
cab_start = installer.index(b"MSCF\0\0\0\0")
with tempfile.TemporaryDirectory() as temp:
    cabinet = Path(temp) / "demo.cab"
    cabinet.write_bytes(installer[cab_start:])
    entries = subprocess.check_output(["/usr/bin/tar", "-tf", cabinet], text=True).splitlines()
    match, = [entry for entry in entries if entry.lower().replace("\\", "/").endswith("/intrface.crf")]
    with Path(sys.argv[1]).open("wb") as out:
        subprocess.run(["/usr/bin/tar", "-xOf", cabinet, match], stdout=out, check=True)
