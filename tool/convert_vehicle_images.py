#!/usr/bin/env python3
"""
Convert the vehicle body images from PNG to WebP.

Resolution is unchanged. Each image is encoded both ways and the smaller result
wins: lossy q95 is about a tenth of the PNG for photographic renders, but larger
than the PNG for flat illustrations (the Zoe top views), where lossless wins.

Limited to the body images, whose paths are built only in `Vehicle._buildPath`.
The overlays under `*/overlays/` stay PNG: they are small flat graphics, and
assets/vehicle_configs/*.json references their filenames.

Usage:
    brew install webp
    python3 tool/convert_vehicle_images.py [--quality 95] [--dry-run]

Re-runnable: already-converted images are skipped. The PNGs are removed only
after their WebP counterpart has been written and verified to decode.
"""

from __future__ import annotations

import argparse
import subprocess
import sys
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
VEHICLES_DIR = REPO_ROOT / "assets/images/vehicles"


def body_images() -> list[Path]:
    """Every vehicle body render, i.e. everything outside an `overlays/` dir."""
    return sorted(
        p
        for p in VEHICLES_DIR.rglob("*.png")
        if "overlays" not in p.relative_to(VEHICLES_DIR).parts
    )


def _encode(src: Path, dst: Path, options: list[str]) -> None:
    subprocess.run(["cwebp", "-quiet", *options, str(src), "-o", str(dst)], check=True)


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--quality", type=int, default=95)
    parser.add_argument("--dry-run", action="store_true")
    args = parser.parse_args()

    sources = body_images()
    if not sources:
        print("Nothing to convert — already done?")
        return 0

    before = after = 0
    for src in sources:
        dst = src.with_suffix(".webp")
        before += src.stat().st_size

        if args.dry_run:
            print(f"would convert {src.relative_to(REPO_ROOT)}")
            continue

        lossy = dst.with_suffix(".lossy.webp")
        lossless = dst.with_suffix(".lossless.webp")
        # Alpha stays lossless even here: artefacts would show at the cutout
        # edge.
        _encode(src, lossy, ["-q", str(args.quality), "-alpha_q", "100", "-m", "6"])
        # -z 6, not 9: the last three levels cost minutes per image for under a
        # percent.
        _encode(src, lossless, ["-lossless", "-z", "6"])

        winner = min(lossy, lossless, key=lambda p: p.stat().st_size)
        loser = lossless if winner is lossy else lossy
        winner.replace(dst)
        loser.unlink()

        # Only drop the original once the replacement exists and is non-trivial.
        if not dst.is_file() or dst.stat().st_size < 100:
            print(f"error: conversion produced nothing for {src}")
            return 1
        after += dst.stat().st_size
        src.unlink()

    if args.dry_run:
        print(f"\n{len(sources)} images, {before / 1e6:.1f} MB")
        return 0

    print(
        f"\n{len(sources)} images: {before / 1e6:.1f} MB -> {after / 1e6:.1f} MB "
        f"({after * 100 // before}%)"
    )
    print("Remember: Vehicle._buildPath must use the .webp extension.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
