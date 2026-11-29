"""Exercise the actual menu and mission presentation in both ES modes on a fresh simulator."""
import os
import re
from pathlib import Path
import shutil
import subprocess
import sys
import time

udid, demo = sys.argv[1:]
bundle = "local.private.darkengine.thief2"
sim = ["xcrun", "simctl"]
data = Path(subprocess.check_output(sim + ["get_app_container", udid, bundle, "data"], text=True).strip())
temp = Path(os.environ["RUNNER_TEMP"])
docs = data / "Documents"
game = data / "Library" / "LiveContainer" / "Documents" / "Thief2"
shutil.copytree(demo, game)
(docs / "Thief2").symlink_to(game, target_is_directory=True)
# Retail profile detection requires a MISS8 marker; the actual mission opened is miss11.
os.link(game / "miss11.mis", game / "miss8.mis")
(game / "darkinst.cfg").write_text("resname_base .\nload_path .\nscript_module_path .\nlanguage english\n")
base_cfg = (game / "cam.cfg").read_bytes()
log = docs / "Thief2-last-launch.log"
for mode in ("original", "enhanced"):
    for stage in ("menu", "mission"):
        opts = "\nskip_intro\n"
        diagnostic = data / "tmp" / f"{mode}-{stage}.log"
        env = dict(os.environ, SIMCTL_CHILD_THIEF_TEST_RENDERER=mode,
                   SIMCTL_CHILD_DARK_DIAGNOSTICS_PATH=str(diagnostic))
        capture = data / "tmp" / f"{mode}-world.ppm"
        launch_args = ["skip_intro"]
        if stage == "mission":
            # The demo has one playable level. Use the engine's documented
            # direct mission entry point, then verify the game's own frame and the display.
            launch_args.append("quickstart=miss11.mis")
            env.update(SIMCTL_CHILD_DARK_RENDER_CAPTURE=str(capture), SIMCTL_CHILD_DARK_RENDER_CAPTURE_FRAME="2" if mode == "enhanced" else "5")
        (game / "cam.cfg").write_bytes(base_cfg + opts.encode())
        log.unlink(missing_ok=True)
        subprocess.run(sim + ["launch", "--terminate-running-process", udid, bundle, *launch_args], env=env, check=True)
        # Software ES can take tens of seconds per shadowed world frame.
        deadline = time.monotonic() + (360 if (mode, stage) == ("enhanced", "mission") else 160)
        while time.monotonic() < deadline:
            time.sleep(4)
            content = log.read_text(errors="replace") if log.is_file() else ""
            if diagnostic.exists():
                errors = [line for line in diagnostic.read_text(errors="replace").splitlines()
                          if "] ERROR " in line and any(name in line for name in
                              ("file-variable", "mission-data", "chunk-reader", "world-reader"))]
                if errors:
                    raise SystemExit(f"{mode} {stage}: " + "\n".join(errors[:8]))
            if "[iphone GL] drawable framebuffer=" not in content:
                continue
            if stage == "mission":
                if "OpenGL: picture taken" not in content or not capture.exists():
                    continue
                if mode == "enhanced" and not re.search(r"\[iphone shadows\].*casterLights=[1-9]\d* models=[1-9]\d* creatures=\d+ triangles=[1-9]", content):
                    continue
                if mode == "enhanced":
                    print(next(line for line in content.splitlines() if re.search(r"casterLights=[1-9]", line)), flush=True)
                print(next(line for line in content.splitlines() if "OpenGL: picture taken" in line), flush=True)
                subprocess.run([str(temp / "visible-frame"), str(capture), stage], check=True)
            screen = temp / f"{mode}-{stage}.png"
            subprocess.run(sim + ["io", udid, "screenshot", str(screen)], check=True)
            if subprocess.run([str(temp / "visible-frame"), str(screen), stage]).returncode == 0:
                print(f"PASS: {mode} {stage}", flush=True)
                break
        else:
            screen = temp / f"{mode}-{stage}-failure.png"
            subprocess.run(sim + ["io", udid, "screenshot", str(screen)])
            if screen.exists():
                subprocess.run([str(temp / "visible-frame"), str(screen), "menu"])
            (temp / f"frames-{mode}-{stage}.log").write_text(content)
            print(content[:4200], content[-7000:], flush=True)
            raise SystemExit(f"No visible {mode} {stage} frame")
        subprocess.run(sim + ["terminate", udid, bundle], check=True)
