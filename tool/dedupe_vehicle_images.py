#!/usr/bin/env python3
"""
Collapse byte-identical vehicle images onto one copy each.

The duplicates are `top` views: most models have one for every colour and some
share it across models, but there is no rule (energica has two), so they are
found by content. One file per group is kept (the lexicographically first, for a
stable result) and the rest become entries in a generated alias map that
`Vehicle._buildPath` resolves through. The paths callers ask for do not change.

Re-runnable: the map is regenerated from whatever is on disk.

Usage:
    python3 tool/dedupe_vehicle_images.py [--dry-run]
"""

from __future__ import annotations

import argparse
import collections
import hashlib
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
VEHICLES_DIR = REPO_ROOT / "assets/images/vehicles"
OUTPUT_PATH = REPO_ROOT / "lib/core/models/vehicle_image_aliases.dart"


def body_images() -> list[Path]:
    """Every vehicle body render, i.e. everything outside an `overlays/` dir."""
    return sorted(
        p
        for p in VEHICLES_DIR.rglob("*.webp")
        if "overlays" not in p.relative_to(VEHICLES_DIR).parts
    )


def key_for(path: Path) -> str:
    """`model/name` — what _buildPath composes, minus base path and extension."""
    return str(path.relative_to(VEHICLES_DIR).with_suffix(""))


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--dry-run", action="store_true")
    args = parser.parse_args()

    by_digest: dict[str, list[Path]] = collections.defaultdict(list)
    for image in body_images():
        by_digest[hashlib.sha256(image.read_bytes()).hexdigest()].append(image)

    # {redundant key: kept key}, ordered by key for a stable diff.
    aliases: dict[str, str] = {}
    freed = 0
    for group in by_digest.values():
        if len(group) < 2:
            continue
        canonical, *redundant = sorted(group)
        for image in redundant:
            aliases[key_for(image)] = key_for(canonical)
            freed += image.stat().st_size
            if not args.dry_run:
                image.unlink()

    if args.dry_run:
        print(f"{len(aliases)} duplicates, {freed / 1e6:.1f} MB")
        return 0

    lines = [
        "// GENERATED CODE - DO NOT MODIFY BY HAND.",
        "// Generated with tool/dedupe_vehicle_images.py",
        "",
        "/// Vehicle images byte-identical to another one, mapped to the copy in the bundle.",
        "///",
        "/// Keys and values are `model/name`, as [Vehicle._buildPath] composes them. All are",
        "/// `top` views, a schematic that rarely varies with the paint colour. Rerun the",
        "/// tool after adding or replacing an image.",
        "const Map<String, String> vehicleImageAliases = {",
    ]
    for redundant_key in sorted(aliases):
        lines.append(f"  '{redundant_key}': '{aliases[redundant_key]}',")
    lines.append("};")
    OUTPUT_PATH.write_text("\n".join(lines) + "\n", encoding="utf-8")

    print(f"{len(aliases)} aliases, {freed / 1e6:.1f} MB freed")
    print(f"Wrote {OUTPUT_PATH.relative_to(REPO_ROOT)}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
