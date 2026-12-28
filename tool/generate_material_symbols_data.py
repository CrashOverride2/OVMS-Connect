#!/usr/bin/env python3
"""
Generate a Dart list of Material Symbols glyphs from the bundled font asset.

Requires:
    pip install fonttools

The generated file is written to lib/core/utils/material_symbols_data.dart and
captures all glyph names/codepoints available in the shipped
MaterialSymbolsRounded-Regular.ttf font.

That font is the static instance produced by
tool/instance_material_symbols_font.py. Instancing does not touch the character
map, so the glyph list it yields is the same one the variable original did.
"""

from __future__ import annotations

from pathlib import Path

from fontTools.ttLib import TTFont


REPO_ROOT = Path(__file__).resolve().parent.parent
FONT_PATH = REPO_ROOT / "assets/fonts/MaterialSymbolsRounded-Regular.ttf"
OUTPUT_PATH = REPO_ROOT / "lib/core/utils/material_symbols_data.dart"


def main() -> None:
    font = TTFont(str(FONT_PATH))
    cmap = font["cmap"].getBestCmap()

    # Only keep private-use-area glyphs; other entries are punctuation/spacing.
    entries = [(name, codepoint) for codepoint, name in cmap.items() if 0xE000 <= codepoint <= 0xF8FF]
    # Sort deterministically by name, then codepoint.
    entries.sort(key=lambda item: (item[0], item[1]))

    # Build a unique mapping for quick lookup (first codepoint wins).
    unique_codepoints = {}
    for name, codepoint in entries:
        unique_codepoints.setdefault(name, codepoint)

    with OUTPUT_PATH.open("w", encoding="utf-8") as dart_file:
        dart_file.write(
            "// GENERATED CODE - DO NOT MODIFY BY HAND.\n"
            "// Generated with tool/generate_material_symbols_data.py\n"
            "// Source font: assets/fonts/MaterialSymbolsRounded-Regular.ttf\n\n"
            "class MaterialSymbolGlyph {\n"
            "  final String name;\n"
            "  final int codepoint;\n"
            "  const MaterialSymbolGlyph(this.name, this.codepoint);\n"
            "}\n\n"
            "// Full list of glyphs available in the Material Symbols font.\n"
            "const List<MaterialSymbolGlyph> materialSymbolGlyphs = [\n"
        )

        for name, codepoint in entries:
            safe_name = name.replace("\\", "\\\\").replace("'", "\\'")
            dart_file.write(f"  MaterialSymbolGlyph('{safe_name}', 0x{codepoint:04x}),\n")

        dart_file.write(
            "];\n\n"
            "// Fast lookup by icon name (first occurrence of duplicate names wins).\n"
            "const Map<String, int> materialSymbolCodepoints = {\n"
        )

        for name, codepoint in sorted(unique_codepoints.items(), key=lambda item: item[0]):
            safe_name = name.replace("\\", "\\\\").replace("'", "\\'")
            dart_file.write(f"  '{safe_name}': 0x{codepoint:04x},\n")

        dart_file.write("};\n")

    print(f"Wrote {len(entries)} glyphs to {OUTPUT_PATH}")


if __name__ == "__main__":
    main()
