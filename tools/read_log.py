#!/usr/bin/env python3
"""Reads and pretty-prints Flarial V3 DOOM's persisted script-store log."""

import argparse
import json
import os
import sys
from pathlib import Path


def default_log_path() -> Path:
    appdata = os.environ.get("APPDATA")
    if appdata:
        return Path(appdata) / "flarial" / "script-store" / "doom-v3" / "doom_log.json"
    return Path.home() / ".flarial" / "script-store" / "doom-v3" / "doom_log.json"


def unwrap(val):
    if isinstance(val, dict) and "v" in val:
        return val["v"]
    return val


def main() -> int:
    parser = argparse.ArgumentParser(description="Read Flarial V3 DOOM's persisted script-store log.")
    parser.add_argument(
        "--path",
        type=Path,
        default=default_log_path(),
        help="Path to doom_log.json (defaults to %%APPDATA%%\\flarial\\script-store\\doom-v3\\doom_log.json on Windows)",
    )
    args = parser.parse_args()

    if not args.path.is_file():
        print(f"Log file not found: {args.path}", file=sys.stderr)
        return 1

    data = json.loads(args.path.read_text(encoding="utf-8"))
    recs = data.get("records", [])
    recs.sort(key=lambda r: int(unwrap(r.get("fields", {}).get("seq", 0))))
    for r in recs:
        f = r.get("fields", {})
        seq = int(unwrap(f.get("seq", 0)))
        t = float(unwrap(f.get("t", 0.0)))
        tic = int(unwrap(f.get("tic", 0)))
        lvl = str(unwrap(f.get("lvl", "")))
        tag = str(unwrap(f.get("tag", "")))
        msg = str(unwrap(f.get("msg", "")))
        print(f"[{seq:4d} t={t:7.2f} tic={tic:5d}] {lvl:5s} ({tag}) {msg}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
