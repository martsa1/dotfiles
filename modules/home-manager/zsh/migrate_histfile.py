"""Merge a legacy zsh history file into the current one, then delete the legacy file.

Usage: migrate_histfile.py OLD NEW. A no-op when OLD is absent, so its absence
is the "already migrated" marker. OLD is only removed after NEW is durably replaced.
"""

import fcntl
import os
import re
import sys
import tempfile
from pathlib import Path

STAMP = re.compile(rb"^: (\d+):\d+;")
ATTEMPTS = 5


def read(path: Path) -> bytes:
    return path.read_bytes() if path.exists() else b""


def entries(data: bytes) -> list[bytes]:
    out: list[bytes] = []
    lines = data.split(b"\n")
    if lines[-1] == b"":
        lines.pop()
    for line in lines:
        if out and out[-1].endswith(b"\\"):  # zsh continuation of a multi-line command
            out[-1] += b"\n" + line
        else:
            out.append(line)
    if out and out[-1].endswith(b"\\"):  # truncated mid-command
        out[-1] = out[-1][:-1]
    return [e for e in out if e]


def stamp(entry: bytes) -> int:
    m = STAMP.match(entry)
    return int(m.group(1)) if m else 0


def merge(old: bytes, new: bytes) -> bytes:
    seen: set[bytes] = set()
    merged = []
    for e in entries(old) + entries(new):
        if STAMP.match(e):
            if e in seen:
                continue
            seen.add(e)
        merged.append(e)
    merged.sort(key=stamp)
    return b"\n".join(merged) + b"\n"


def fsync(fd: int) -> None:
    if hasattr(fcntl, "F_FULLFSYNC"):
        fcntl.fcntl(fd, fcntl.F_FULLFSYNC)
    else:
        os.fsync(fd)


def replace(dest: Path, data: bytes) -> None:
    fd, tmp = tempfile.mkstemp(dir=dest.parent, prefix=f"{dest.name}.")
    try:
        with os.fdopen(fd, "wb") as f:
            f.write(data)
            f.flush()
            fsync(f.fileno())
        os.replace(tmp, dest)
    except BaseException:
        Path(tmp).unlink(missing_ok=True)
        raise
    dfd = os.open(dest.parent, os.O_RDONLY)
    try:
        fsync(dfd)
    finally:
        os.close(dfd)


def main(old: Path, new: Path) -> None:
    new = new.resolve()
    # Live shells may append to either file meanwhile; retry until neither moved.
    for _ in range(ATTEMPTS):
        if not old.exists():
            return
        old_data, new_data = read(old), read(new)
        merged = merge(old_data, new_data)
        if read(new) != new_data:
            continue
        replace(new, merged)
        if read(old) == old_data:
            old.unlink()
            return
    sys.exit(f"{old}: still changing after {ATTEMPTS} attempts; left in place")


if __name__ == "__main__":
    main(Path(sys.argv[1]), Path(sys.argv[2]))
