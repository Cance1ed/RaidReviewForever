"""Build only the reviewed, CN-tested add-on payload. No network access."""

import hashlib
import io
import json
from pathlib import Path
import re
import sys
from zipfile import ZipFile, ZipInfo

NAME = "RaidReviewForever"
TOC = NAME + ".toc"


def require(ok, message):
    if not ok:
        raise ValueError(message)


def payload(root, version):
    require(re.fullmatch(r"(?:0|[1-9][0-9]*)\.(?:0|[1-9][0-9]*)\.(?:0|[1-9][0-9]*)", version),
            "expected a numeric X.Y.Z version")
    source = root / NAME
    require(source.is_dir() and not source.is_symlink(), "no installable add-on directory")
    files = {}
    for path in source.iterdir():
        require(path.is_file() and not path.is_symlink(), "only regular top-level files allowed")
        require(path.name == TOC or re.fullmatch(r"[A-Za-z][A-Za-z0-9_]*\.lua", path.name),
                "only the named TOC and Lua sources are allowed")
        raw = path.read_bytes()
        require(raw.strip() and b"\0" not in raw, "empty or binary file")
        raw.decode("utf-8")
        files[path.name] = raw
    require(TOC in files, "missing add-on TOC")
    lines = [s.strip() for s in files[TOC].decode("utf-8-sig").splitlines()]
    versions = [s for s in lines if s.lower().startswith("## version:")]
    require(versions == ["## Version: " + version], "TOC version mismatch")
    modules = [s for s in lines if s and not s.startswith("#")]
    require(modules and len(set(s.lower() for s in modules)) == len(modules)
            and set(modules) == set(files) - {TOC}, "TOC must list every Lua file exactly once")
    return {NAME + "/" + n: files[n] for n in sorted(files)}


def build(root, version):
    contents = payload(root, version)
    buffer = io.BytesIO()
    with ZipFile(buffer, "w") as archive:
        for name, data in contents.items():
            entry = ZipInfo(name)  # Stable timestamp, no compression or host-specific metadata.
            entry.create_system = 3
            entry.external_attr = 0o100644 << 16
            archive.writestr(entry, data)
    with ZipFile(buffer) as archive:
        require(archive.namelist() == list(contents) and archive.testzip() is None,
                "invalid package layout or CRC")
        for name, raw in contents.items():
            require(archive.read(name) == raw, "archive content mismatch")
    return buffer.getvalue()


def validated(root, version):
    data = build(root, version)
    digest = hashlib.sha256(data).hexdigest()
    record = json.loads((root / "release.json").read_text(encoding="utf-8"))
    require(record["version"] == version and record["region"] == "CN"
            and record["client_verified"] is True, "missing CN live-client validation")
    require(record.get("track") == "forever-live", "expected the CN Forever live client")
    build_id = re.fullmatch(r"1\.([0-9]{1,2})\.([0-9]{1,2})\.[1-9][0-9]*", record.get("build", ""))
    require(build_id, "missing client build")
    interface = 10000 + int(build_id[1]) * 100 + int(build_id[2])
    require(record.get("interface") == interface, "client build and interface disagree")
    with ZipFile(io.BytesIO(data)) as archive:
        lines = archive.read(NAME + "/" + TOC).decode("utf-8-sig").splitlines()
    headers = [line.strip() for line in lines if line.strip().lower().startswith("## interface:")]
    require(headers == [f"## Interface: {interface}"], "TOC differs from verified client")
    require(record["sha256"] == digest, "package differs from tested bytes")
    return data, digest


if __name__ == "__main__":
    root = Path(__file__).resolve().parents[1]
    version = sys.argv[1]
    data, digest = validated(root, version)
    out = root / "dist"
    out.mkdir(exist_ok=False)
    package = out / f"{NAME}-{version}.zip"
    package.write_bytes(data)
    print(digest)
