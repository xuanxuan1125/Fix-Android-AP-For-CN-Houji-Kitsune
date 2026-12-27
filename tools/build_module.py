# SPDX-License-Identifier: GPL-3.0-only
"""Build the Kitsune package with fixed ZIP paths, modes and timestamps."""
from pathlib import Path
import argparse
from zipfile import ZipFile, ZipInfo, ZIP_DEFLATED

ROOT = Path(__file__).resolve().parents[1]
STAMP = (2026, 12, 26, 0, 0, 0)


def payload():
    paths = [ROOT / "LICENSE", ROOT / "NOTICE.md"]
    paths += sorted((ROOT / "module").iterdir())
    for path in paths:
        if not path.is_file() or path.is_symlink():
            raise ValueError(f"Only regular files belong in the Kitsune root: {path}")
        if path.name not in ("LICENSE", "NOTICE.md", "module.prop", "skip_mount") and path.suffix != ".sh":
            raise ValueError(f"Unexpected Kitsune payload: {path}")
        data = path.read_bytes().replace(b"\r\n", b"\n")
        data.decode("utf-8")
        if b"\r" in data or data.startswith(b"\xef\xbb\xbf"):
            raise ValueError(f"Invalid text encoding: {path}")
        if path.name == "skip_mount":
            if data.strip():
                raise ValueError("skip_mount must be blank")
            data = b""
        yield path.name, data


def build(destination):
    destination = Path(destination)
    entries = dict(payload())
    required = {"LICENSE", "NOTICE.md", "module.prop", "skip_mount", "customize.sh", "service.sh", "six-mode.sh", "probe.sh", "action.sh"}
    if missing := required.difference(entries):
        raise ValueError(f"Missing files: {sorted(missing)}")
    if set(entries).intersection({"post-fs-data.sh", "system.prop", "sepolicy.rule"}):
        raise ValueError("This module must use only documented late-start activation")
    if b"id=fabhotspot_houji_v030\n" not in entries["module.prop"]:
        raise ValueError("Unexpected module ID")

    destination.parent.mkdir(parents=True, exist_ok=True)
    with ZipFile(destination, "w") as archive:
        for name, data in entries.items():
            member = ZipInfo(name, STAMP)
            member.create_system = 3
            member.external_attr = (0o100755 if name.endswith(".sh") else 0o100644) << 16
            archive.writestr(member, data, compress_type=ZIP_DEFLATED)
    return destination


if __name__ == "__main__":
    args = argparse.ArgumentParser(description=__doc__)
    args.add_argument("output", type=Path)
    build(args.parse_args().output)
