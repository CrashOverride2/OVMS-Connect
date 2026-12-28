#!/usr/bin/env python3
"""
Turn the Material Symbols Rounded *variable* font into the static instance the
app ships.

Why: the upstream variable font is ~13.8 MB, and ~12.2 MB of that is the `gvar`
table — the deltas that let a renderer move along the FILL/GRAD/opsz/wght axes.
Nothing in this app sets `fontVariations`, so every glyph is drawn at the
default position and all of those deltas ship as dead weight. Pinning the axes
drops `gvar`, `fvar`, `avar` and `HVAR` and leaves the outlines untouched:
identical 3972 codepoints, identical advance widths, 1.5 MB.

This is not a subset. The icon picker offers the whole font, so nothing may be
removed by codepoint — see `vehicleMapIcons` for the separate, unrelated reason
the MaterialIcons font can be tree-shaken.

Usage:
    pip install fonttools
    python3 tool/instance_material_symbols_font.py path/to/MaterialSymbolsRounded[FILL,GRAD,opsz,wght].ttf

The variable original is deliberately not kept in the repo (it is four times the
size of everything else combined). Download it from
https://github.com/google/material-design-icons/tree/master/variablefont when a
newer glyph set is wanted, run this, then regenerate the Dart glyph list with
tool/generate_material_symbols_data.py.
"""

from __future__ import annotations

import subprocess
import sys
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
OUTPUT_PATH = REPO_ROOT / "assets/fonts/MaterialSymbolsRounded-Regular.ttf"

# The default position of every axis. Changing a value changes the look of every
# icon in the app.
AXES = {"FILL": 0, "GRAD": 0, "opsz": 24, "wght": 400}


def main() -> int:
    if len(sys.argv) != 2:
        print(__doc__)
        return 2

    source = Path(sys.argv[1])
    if not source.is_file():
        print(f"error: no such file: {source}")
        return 1

    subprocess.run(
        [
            sys.executable,
            "-m",
            "fontTools.varLib.instancer",
            str(source),
            *(f"{axis}={value}" for axis, value in AXES.items()),
            "-o",
            str(OUTPUT_PATH),
        ],
        check=True,
    )

    before = source.stat().st_size
    after = OUTPUT_PATH.stat().st_size
    print(
        f"\n{OUTPUT_PATH.relative_to(REPO_ROOT)}: "
        f"{before / 1e6:.1f} MB -> {after / 1e6:.1f} MB"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
