#!/usr/bin/env python3
"""Builds the printable getting-started guides from the in-app Markdown.

`assets/docs/getting_started_<locale>.md` is the single source for the app's
`GettingStartedScreen` (rendered by `SimpleMarkdown`) and for the PDF.

The Markdown subset must match `simple_markdown.dart`: headings, paragraphs,
bullets, numbered steps, blockquote callouts, `**bold**`, `*italic*`,
`` `code` `` and `[[directive]]` lines. Anything else is treated as plain text.

Requires WeasyPrint (`pip install weasyprint` or `brew install weasyprint`).

    python3 tool/build_getting_started_pdf.py            # every locale
    python3 tool/build_getting_started_pdf.py de         # just one
"""

from __future__ import annotations

import html
import re
import shutil
import subprocess
import sys
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
DOCS = REPO / "assets" / "docs"
OUT = REPO / "build" / "docs"

# What a `[[directive]]` line becomes in print: the name of the app's button.
DIRECTIVES = {
    "de": {
        "action:register": "Im Browser: <strong>Konto anlegen</strong>",
        "action:login": "In der App: <strong>Anmelden</strong>",
        "action:setup": "In der App: <strong>Neues Modul einrichten</strong>",
    },
    "en": {
        "action:register": "In the browser: <strong>Create an account</strong>",
        "action:login": "In the app: <strong>Sign in</strong>",
        "action:setup": "In the app: <strong>Set up a new module</strong>",
    },
    "es": {
        "action:register": "En el navegador: <strong>Crear una cuenta</strong>",
        "action:login": "En la app: <strong>Iniciar sesión</strong>",
        "action:setup": "En la app: <strong>Configurar un módulo nuevo</strong>",
    },
    "fr": {
        "action:register": "Dans le navigateur : <strong>Créer un compte</strong>",
        "action:login": "Dans l'application : <strong>Se connecter</strong>",
        "action:setup": "Dans l'application : <strong>Configurer un nouveau module</strong>",
    },
}

CSS = """
@page { size: A4; margin: 20mm 18mm; }
body { font-family: "Helvetica Neue", Helvetica, Arial, sans-serif;
       font-size: 10.5pt; line-height: 1.5; color: #1a1a1a; }
h1 { font-size: 20pt; margin: 0 0 4mm; }
h2 { font-size: 13pt; margin: 8mm 0 2mm; padding-top: 2mm;
     border-top: 0.4pt solid #d8d8d8; break-after: avoid; }
h3 { font-size: 11pt; margin: 5mm 0 2mm; break-after: avoid; }
p  { margin: 0 0 3mm; }
ul, ol { margin: 0 0 3mm; padding-left: 6mm; }
li { margin-bottom: 1.5mm; }
code { font-family: "SFMono-Regular", Menlo, Consolas, monospace;
       font-size: 9.5pt; background: #f0f0f0; padding: 0 1mm;
       border-radius: 1mm; }
blockquote { margin: 0 0 3mm; padding: 3mm 4mm; background: #f4f6f8;
             border-left: 1mm solid #4a7fb5; }
blockquote p:last-child { margin-bottom: 0; }
.directive { margin: 0 0 4mm; padding: 3mm 4mm; border: 0.6pt solid #4a7fb5;
             border-radius: 1.5mm; background: #eef4fa; }
"""

# Bold first, so that `**x**` is not read as an empty italic. Nothing nests.
INLINE = re.compile(r"\*\*(.+?)\*\*|\*(.+?)\*|`(.+?)`")


def inline(text: str) -> str:
    """Bold, italic and inline code, on escaped text. Not nested, same as the app."""
    out, index = [], 0
    for match in INLINE.finditer(text):
        out.append(html.escape(text[index:match.start()]))
        if match.group(1) is not None:
            out.append(f"<strong>{html.escape(match.group(1))}</strong>")
        elif match.group(2) is not None:
            out.append(f"<em>{html.escape(match.group(2))}</em>")
        else:
            out.append(f"<code>{html.escape(match.group(3))}</code>")
        index = match.end()
    out.append(html.escape(text[index:]))
    return "".join(out)


def to_html(source: str, directives: dict[str, str]) -> str:
    """Renders the guide subset.

    Text is accumulated per block and marked up once at its end, because
    emphasis can span source lines.
    """
    blocks: list[str] = []
    paragraph: list[str] = []
    quote: list[str] = []
    item: list[str] = []
    # None, "ul" or "ol"; a list stays open until a non-item line closes it.
    list_kind: str | None = None

    def flush_paragraph() -> None:
        if paragraph:
            blocks.append(f"<p>{inline(' '.join(paragraph))}</p>")
            paragraph.clear()

    def flush_quote() -> None:
        if quote:
            blocks.append(
                f"<blockquote><p>{inline(' '.join(quote))}</p></blockquote>")
            quote.clear()

    def flush_item() -> None:
        if item:
            blocks.append(f"<li>{inline(' '.join(item))}</li>")
            item.clear()

    def close_list() -> None:
        nonlocal list_kind
        flush_item()
        if list_kind:
            blocks.append(f"</{list_kind}>")
            list_kind = None

    for raw in source.splitlines():
        line = raw.strip()

        # A callout wrapped across several source lines is one callout.
        if line.startswith("> "):
            flush_paragraph()
            close_list()
            quote.append(line[2:])
            continue
        flush_quote()

        if not line:
            flush_paragraph()
            close_list()
            continue

        directive = re.fullmatch(r"\[\[(\w[\w:-]*)\]\]", line)
        if directive:
            flush_paragraph()
            close_list()
            replacement = directives.get(directive.group(1))
            if replacement:
                blocks.append(f'<div class="directive">{replacement}</div>')
            continue

        if line.startswith("#"):
            flush_paragraph()
            close_list()
            level = len(line) - len(line.lstrip("#"))
            blocks.append(f"<h{level}>{inline(line[level:].strip())}</h{level}>")
            continue

        bullet = re.fullmatch(r"[-*]\s+(.*)", line)
        numbered = re.fullmatch(r"\d+\.\s+(.*)", line)
        if bullet or numbered:
            flush_paragraph()
            flush_item()
            wanted = "ul" if bullet else "ol"
            if list_kind != wanted:
                close_list()
                blocks.append(f"<{wanted}>")
                list_kind = wanted
            item.append((bullet or numbered).group(1))
            continue

        # An indented line under an open list item continues it.
        if list_kind and item and raw[:1].isspace():
            item.append(line)
            continue

        paragraph.append(line)

    flush_paragraph()
    flush_quote()
    close_list()

    body = "\n".join(blocks)
    return f"<!doctype html><meta charset='utf-8'><style>{CSS}</style>{body}"


def render_pdf(document: str, target: Path) -> None:
    """Renders [document] with WeasyPrint, however it happens to be installed.

    Homebrew installs only a command in its own virtualenv, pip the module and
    not always the command, so both are tried.
    """
    try:
        from weasyprint import HTML
    except ImportError:
        pass
    else:
        HTML(string=document, base_url=str(REPO)).write_pdf(target)
        return

    executable = shutil.which("weasyprint")
    if not executable:
        raise SystemExit(
            "WeasyPrint not found. Install it with `brew install weasyprint` "
            "or `pip install weasyprint`.")
    subprocess.run(
        [executable, "--base-url", str(REPO), "-", str(target)],
        input=document.encode("utf-8"),
        check=True,
    )


def build(locale: str) -> Path:
    source = (DOCS / f"getting_started_{locale}.md").read_text(encoding="utf-8")
    document = to_html(source, DIRECTIVES.get(locale, {}))

    OUT.mkdir(parents=True, exist_ok=True)
    target = OUT / f"getting_started_{locale}.pdf"
    render_pdf(document, target)
    return target


def main(argv: list[str]) -> int:
    locales = argv[1:] or sorted(
        path.stem.removeprefix("getting_started_")
        for path in DOCS.glob("getting_started_*.md")
    )
    for locale in locales:
        path = build(locale)
        print(f"{path.relative_to(REPO)}  ({path.stat().st_size // 1024} KB)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
