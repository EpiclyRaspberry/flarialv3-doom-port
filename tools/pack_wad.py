#!/usr/bin/env python3
"""
WAD Chunk Splitter & Plugin Packager for DOOM Flarial V3 (Pure AngelScript).

Flarial V3 enforces a 4 MiB (4,194,304 bytes) cap per entry in meta.json's
`resources` map, with no limit on the number of entries and full binary safety.
This helper splits any IWAD/PWAD (e.g., DOOM.WAD, DOOM2.WAD) into <= 4 MiB
binary chunks under `<plugin_dir>/assets/wad_<i>.bin` and updates `meta.json`.

Usage:
    python3 tools/pack_wad.py DOOM.WAD doom-v3
    python3 tools/pack_wad.py DOOM.WAD doom-v3 --install "/path/to/flarial/plugins/doom"
"""

import argparse
import json
import os
import shutil
import struct
import sys
from pathlib import Path

CHUNK_SIZE = 4 * 1024 * 1024  # 4 MiB (exact Flarial V3 MaxResourceBytes)


def inspect_wad(wad_path: Path) -> tuple[str, int, int]:
    size = wad_path.stat().st_size
    if size < 12:
        raise ValueError(f"WAD file too small ({size} bytes): {wad_path}")
    with wad_path.open("rb") as f:
        sig, numlumps, infotableofs = struct.unpack("<4sii", f.read(12))
    sig_str = sig.decode("ascii", errors="replace")
    if sig_str not in ("IWAD", "PWAD"):
        raise ValueError(f"Invalid WAD signature '{sig_str}' in {wad_path}")
    return sig_str, numlumps, size


def split_wad(wad_path: Path, plugin_dir: Path) -> dict[str, str]:
    sig, numlumps, total_size = inspect_wad(wad_path)
    assets_dir = plugin_dir / "assets"
    assets_dir.mkdir(parents=True, exist_ok=True)

    # Remove stale wad_*.bin chunks
    for old in assets_dir.glob("wad_*.bin"):
        old.unlink()

    resources: dict[str, str] = {}
    chunk_index = 0
    with wad_path.open("rb") as f:
        while True:
            data = f.read(CHUNK_SIZE)
            if not data:
                break
            rel_path = f"assets/wad_{chunk_index}.bin"
            out_path = plugin_dir / rel_path
            out_path.write_bytes(data)
            resources[f"wad_{chunk_index}"] = rel_path
            chunk_index += 1

    print(
        f"Packed {wad_path.name} ({sig}, {numlumps} lumps, {total_size:,} bytes) "
        f"into {chunk_index} chunks in {assets_dir}"
    )
    return resources


def update_meta_json(plugin_dir: Path, wad_resources: dict[str, str]) -> None:
    meta_path = plugin_dir / "meta.json"
    if meta_path.exists():
        meta = json.loads(meta_path.read_text(encoding="utf-8"))
    else:
        meta = {
            "id": "doom.v3",
            "pluginName": "DOOM",
            "pluginVersion": "1.0.0",
            "pluginAuthor": "Flarial DOOM Port",
            "pluginDescription": "Full pure-AngelScript DOOM engine port for Flarial V3.",
        }

    existing_res = meta.get("resources", {})
    # Keep non-wad resources (e.g., tables) and replace wad_* entries
    new_res = {k: v for k, v in existing_res.items() if not k.startswith("wad_")}
    new_res.update(wad_resources)
    meta["resources"] = new_res

    meta_path.write_text(json.dumps(meta, indent=4) + "\n", encoding="utf-8")
    print(f"Updated {meta_path} ({len(new_res)} resource entries)")


def install_plugin(plugin_dir: Path, dest_dir: Path) -> None:
    if dest_dir.exists():
        shutil.rmtree(dest_dir)
    shutil.copytree(plugin_dir, dest_dir)
    print(f"Installed plugin to {dest_dir}")


def main() -> int:
    parser = argparse.ArgumentParser(description="Split a DOOM WAD into <=4 MiB Flarial V3 resource chunks.")
    parser.add_argument("wad", type=Path, help="Path to DOOM.WAD / DOOM2.WAD / IWAD file")
    parser.add_argument("plugin_dir", type=Path, help="Target plugin directory (e.g. doom-v3)")
    parser.add_argument(
        "--install",
        type=Path,
        default=None,
        help="Optional Flarial plugins destination directory to copy the full plugin into",
    )
    args = parser.parse_args()

    if not args.wad.is_file():
        print(f"Error: WAD file not found: {args.wad}", file=sys.stderr)
        return 1

    args.plugin_dir.mkdir(parents=True, exist_ok=True)
    wad_res = split_wad(args.wad, args.plugin_dir)
    update_meta_json(args.plugin_dir, wad_res)

    if args.install is not None:
        install_plugin(args.plugin_dir, args.install)

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
