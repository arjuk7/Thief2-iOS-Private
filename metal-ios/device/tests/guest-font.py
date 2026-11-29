"""Launch the actual simulator game and compare bytes locked by its GUI font resource."""
import os
import subprocess
import sys
import time
import uuid
import zipfile
import zlib
from pathlib import Path

device = sys.argv[1]
bundle = "local.private.darkengine.thief2"
marker = b"synthetic interface resource test"
sim = ["xcrun", "simctl"]
data = Path(subprocess.check_output(sim + ["get_app_container", device, bundle, "data"], text=True).strip())
docs = data / "Documents"
link = docs / "Thief2"
subprocess.run(sim + ["terminate", device, bundle], check=True)
# Only replace the empty directory made in this newly installed simulator app.
link.rmdir()
log = docs / "Thief2-last-launch.log"
layouts = ["ordinary-retail", "localized-comment", "root-stored", "loose-localized", "default-font"]
reference = Path(sys.argv[2]) if len(sys.argv) > 2 else None
if reference:
    layouts.append("demo-interface")
for layout in layouts:
    game = (data / "Library" / "Application Support" / "LiveContainer" / "Data" /
            "Application" / str(uuid.uuid4()) / "Documents" / "Thief2")
    if layout == "ordinary-retail":
        game = link
    res = game / "RES"
    res.mkdir(parents=True)
    if game != link:
        link.symlink_to(os.path.relpath(game, link.parent), target_is_directory=True)
    assert link.resolve() == game.resolve()
    (game / "CAM.CFG").write_text("game dark\ninclude_path .\n")
    (game / "DARK.CFG").write_text("gui_font intrface\\smalfont\nresname_base Z:\\old\\install\\res\n")
    (game / "MISS8.MIS").write_bytes(b"fixture for profile detection only")
    expected = marker
    if layout == "demo-interface":
        (res / "INTRFACE.CRF").write_bytes(reference.read_bytes())
        (game / "DARK.CFG").write_text("gui_font intrface\\smalfont\nresname_base .\\RES\n")
        with zipfile.ZipFile(reference) as z:
            expected = z.read("SMALFONT.FON")
    elif layout == "default-font":
        with zipfile.ZipFile(res / "intrface.crf", "w") as z:
            z.writestr("menu/readme.txt", b"no interface font in this archive")
        with zipfile.ZipFile(res / "default.crf", "w") as z:
            z.writestr("font.fon", marker, zipfile.ZIP_DEFLATED)
    elif layout == "loose-localized":
        directory = res / "Intrface" / "English"
        directory.mkdir(parents=True)
        (directory / "SMALFONT.FON").write_bytes(marker)
    else:
        archive = res / "INTRFACE.CRF" if layout != "root-stored" else game / "INTRFACE.CRF"
        with zipfile.ZipFile(archive, "w") as z:
            if layout == "localized-comment":
                z.comment = b"install metadata with embedded PK\x05\x06"
                z.writestr("INTRFACE/ENGLISH/SMALFONT.FON", marker, zipfile.ZIP_DEFLATED)
            else:
                compression = zipfile.ZIP_STORED if layout == "root-stored" else zipfile.ZIP_DEFLATED
                z.writestr("SMALFONT.FON", marker, compression)
    log.unlink(missing_ok=True)
    env = dict(os.environ, SIMCTL_CHILD_THIEF_VERIFY_ARCHIVE_FONT=f"{len(expected)}/{zlib.crc32(expected):08x}")
    subprocess.run(sim + ["launch", "--terminate-running-process", device, bundle], env=env, check=True)
    content = ""
    for _ in range(60):
        content = log.read_text(errors="replace") if log.exists() else ""
        if "[iphone resource test]" in content or "[iphone font] no match" in content or "Missing or unreadable" in content:
            break
        time.sleep(1)
    print(layout, content, flush=True)
    (Path(os.environ["RUNNER_TEMP"]) / f"guest-font-{layout}.log").write_text(content)
    if "[iphone resource test] PASS" not in content:
        raise SystemExit(f"{layout}: the GUI resource manager did not return the fixture bytes")
    if game == link:
        link.rename(data / "tmp" / "ordinary-retail-tested")
    else:
        link.unlink()
