"""Build a disposable mission install from the project's official release archives."""
from collections import defaultdict
from concurrent.futures import ThreadPoolExecutor, wait, FIRST_COMPLETED
from contextlib import ExitStack
from hashlib import blake2s
from pathlib import Path
from tempfile import TemporaryDirectory
from urllib.parse import quote, urljoin

import configparser
import re
import subprocess
import sys
import zipfile

BASE = "https://update.thedarkmod.com/zipsync/"
VERSION = "release214"
RELEASE_HASH = "660658cbd7385f3c943e5482513f70e0ff42a86ad4725beea94c28b67b7aed43"
MISSION = "fms/training_mission/training_mission.pk4"

def fetch(url, dest):
    subprocess.run(["curl", "--fail", "--silent", "--show-error", "--location",
                    "--retry", "4", "--connect-timeout", "20", "--max-time", "900",
                    url, "-o", str(dest)], check=True)

def entries(data):
    for m in re.finditer(r"^\[File ([^|\r\n]+)\|\|([^\r\n]+)\]\r?\n([^\[]*)", data, re.M):
        fields = dict(line.split("=", 1) for line in m[3].splitlines() if "=" in line)
        yield m[1], m[2], fields

def make_plan(tmp):
    ini = tmp / "installer.ini"
    fetch(urljoin(BASE, "tdm_installer.ini"), ini)
    config = configparser.ConfigParser(interpolation=None, strict=False)
    config.read(ini)
    wanted = defaultdict(list)
    sources = {}
    expected = {}
    version = VERSION
    while version and (version == VERSION or len(sources) < len(wanted)):
        cfg = config["Version " + version]
        url = cfg["manifesturl"].replace("${MIRROR}/", BASE)
        if not url.startswith(BASE):
            raise ValueError("Unexpected official manifest URL")
        meta = tmp / (version + ".zip")
        fetch(url, meta)
        with zipfile.ZipFile(meta) as archive:
            raw = archive.read("data.ini")
        if version == VERSION:
            if blake2s(raw).hexdigest() != RELEASE_HASH:
                raise ValueError("Official 2.14 manifest checksum mismatch")
            for pack, name, row in entries(raw.decode()):
                if re.fullmatch(r"tdm_[\w.-]+\.pk4", pack) or pack == MISSION:
                    key = row["contentsHash"]
                    wanted[key].append((pack, name))
                    expected[pack, name] = key
        for pack, name, row in entries(raw.decode()):
            key = row["contentsHash"]
            if key not in wanted or key in sources or row["byterange"] == "0-0":
                continue
            origin = row["package"] or pack
            if ".." in Path(origin).parts or origin.startswith(("/", "http:","https:")):
                raise ValueError("Unexpected release package path")
            sources[key] = (urljoin(url, quote(origin)), name, int(row["byterange"].split("-")[0]))
        print(f"{version}: located {len(sources)}/{len(wanted)} distinct file contents", flush=True)
        version = cfg.get("depends", "")
    if set(wanted) != set(sources) or len(expected) != 25936:
        raise ValueError(f"Missing verified sources for {len(set(wanted)-set(sources))} contents")
    groups = defaultdict(list)
    for key, (url, name, offset) in sources.items():
        groups[url].append((key, offset, name))
    return groups, wanted, expected

def materialize(root, tmp, groups, wanted, expected):
    root.mkdir(parents=True, exist_ok=True)
    urls = iter(sorted(groups))
    written = 0
    with ExitStack() as stack, ThreadPoolExecutor(max_workers=4) as pool:
        outputs = {}
        for package in sorted({p for p, _ in expected}):
            path = root / package
            path.parent.mkdir(parents=True, exist_ok=True)
            outputs[package] = stack.enter_context(zipfile.ZipFile(path, "w", zipfile.ZIP_DEFLATED, compresslevel=1))
        pending = {}
        def submit():
            url = next(urls, None)
            if url:
                filename = tmp / (blake2s(url.encode()).hexdigest() + ".pk4")
                pending[pool.submit(fetch, url, filename)] = (url, filename)
        for _ in range(4):
            submit()
        while pending:
            for done in wait(pending, return_when=FIRST_COMPLETED).done:
                url, file = pending.pop(done)
                done.result()
                with zipfile.ZipFile(file) as archive:
                    by_offset = {entry.header_offset: entry for entry in archive.infolist()}
                    for key, offset, name in groups[url]:
                        data = archive.read(by_offset[offset])
                        if blake2s(data).hexdigest() != key:
                            raise ValueError(f"Content mismatch: {url} {name}")
                        for package, member in wanted[key]:
                            outputs[package].writestr(member, data)
                            written += 1
                file.unlink()
                submit()
    if written != len(expected):
        raise ValueError(f"Incomplete data set: {written}")
    print(f"Installed {written} verified files across {len(outputs)} archives", flush=True)

if __name__ == "__main__":
    with TemporaryDirectory() as directory:
        tmp = Path(directory)
        groups, wanted, expected = make_plan(tmp)
        print(f"Resolved {len(groups)} official source packages", flush=True)
        if sys.argv[1] != "--check-plan":
            materialize(Path(sys.argv[1]), tmp, groups, wanted, expected)
