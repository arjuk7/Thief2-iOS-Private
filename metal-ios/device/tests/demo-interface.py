"""Extract interface and optional mission files for QA from the public Thief II demo."""
import hashlib
import struct
import subprocess
import sys
import tempfile
import urllib.request
from pathlib import Path

# Installer mirrored in the Thief Missions demo collection. Keep game data
# in runner temp, outside the app bundle and all uploaded CI artifacts.
url = "https://www.thiefmissions.com/demos/thief2demo.exe"
sha = "9d5c7581f1f629a33ee89b1973216298dec5db9f5a0672b8d70c05a2a8c4e317"
with urllib.request.urlopen(url, timeout=90) as response:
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

    if len(sys.argv) == 3:
        game = Path(sys.argv[2])
        game.mkdir()
        allowed = {".cfg", ".crf", ".mis", ".gam", ".bnd", ".osm", ".res", ".bin"}
        for entry in entries:
            parts = entry.lower().replace("\\", "/").strip("/").split("/")
            if len(parts) != 2 or parts[0] != "thf2demo" or Path(parts[1]).suffix not in allowed:
                continue
            with (game / parts[1]).open("wb") as out:
                subprocess.run(["/usr/bin/tar", "-xOf", cabinet, entry], stdout=out, check=True)
        for required in ("miss11.mis", "dark.gam", "obj.crf", "fam.crf"):
            assert (game / required).stat().st_size > 0, required

        # The prerelease demo overrides AI body dimensions with the 1.0 table.
        # The retail engine requires 1.1 and has defaults for an absent table.
        # Drop just its directory entry from the runner's temporary gamesys.
        gamesys = game / "dark.gam"
        blob = bytearray(gamesys.read_bytes())
        toc, = struct.unpack_from("<I", blob)
        count, = struct.unpack_from("<I", blob, toc)
        table = toc + 4
        assert table + count * 20 == len(blob)
        matches = []
        for i in range(count):
            pos = table + i * 20
            label, offset, size = struct.unpack_from("<12sII", blob, pos)
            if label.split(b"\0")[0] == b"AICRTSZ":
                assert size == 64 and struct.unpack_from("<II", blob, offset + 12) == (1, 0)
                matches.append(pos)
        pos, = matches
        del blob[pos:pos+20]
        struct.pack_into("<I", blob, toc, count-1)
        gamesys.write_bytes(blob)
        print("Demo QA uses retail default AI body dimensions; original mission data retained.")
