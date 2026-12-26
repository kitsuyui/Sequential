#!/usr/bin/python3 -I
"""Verify the vendored source trees before invoking the build system."""

import hashlib
from pathlib import Path

# Snapshots from gideonmay/Sequential b0a32085fa1e1074ada757949307fef0b5904b40.
# The XADMaster pin includes Sequential's macOS file reference changes.
# See README.md for the scope of the local patch.
PINS = {
    "UniversalDetector": "bf94458dac96c0894d170a7318ea6d7448c0e04ec114bcd0b17e5ca15aac48ea",
    "XADMaster": "479dce6ba44a1d01e6888f1e661fc02fac4d0ec173c3c2063a72f046e7d613dc",
}


def files(folder):
    for path in sorted(folder.iterdir()):
        if path.is_symlink():
            raise SystemExit(f"Unexpected symlink in dependencies: {path}")
        if path.name == ".DS_Store" and path.is_file():
            continue
        if path.is_dir():
            if folder.suffix == ".xcodeproj" and path.name in ("xcuserdata", "project.xcworkspace"):
                continue
            yield from files(path)
        elif path.is_file():
            yield path
        else:
            raise SystemExit(f"Unexpected file type: {path}")


def fingerprint(folder):
    digest = hashlib.sha256()
    for path in files(folder):
        digest.update(path.relative_to(folder).as_posix().encode("utf-8") + b"\0")
        digest.update(hashlib.sha256(path.read_bytes()).digest())
    return digest.hexdigest()


def verify(root):
    if root.is_symlink() or {p.name for p in root.iterdir() if p.name != ".DS_Store"} != set(PINS):
        raise SystemExit("Unexpected dependency layout")
    for name, expected in PINS.items():
        folder = root / name
        if folder.is_symlink() or not folder.is_dir() or fingerprint(folder) != expected:
            raise SystemExit(f"{name}: dependency differs from pinned source")
        print(f"{name}: verified")


if __name__ == "__main__":
    verify(Path(__file__).resolve().parents[1] / "Dependencies")
