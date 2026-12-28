#!/usr/bin/env python3
"""Generate THIRD_PARTY_NOTICES.md from the resolved pub dependency graph.

Run from the repository root after any change to `pubspec.lock`:

    python3 tool/generate_third_party_notices.py

The table is read from the packages: SPDX id from the text of each `LICENSE`
file, notice from its copyright line, URL from its `pubspec.yaml`. The
hand-written sections (fonts, map data, native SDKs) live in the `hdr` template
below and must be edited there.
"""
import json, os, re, subprocess, sys
from collections import defaultdict

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
os.chdir(REPO)

deps = json.loads(subprocess.run(
    ['flutter', 'pub', 'deps', '--json'],
    capture_output=True, text=True, check=True).stdout)
cfg = json.load(open('.dart_tool/package_config.json'))

roots = {}
for p in cfg['packages']:
    r = p['rootUri']
    r = r[7:] if r.startswith('file://') else os.path.normpath(os.path.join('.dart_tool', r))
    roots[p['name']] = r

byname = {p['name']: p for p in deps['packages']}
root = byname[deps['root']]

seen, stack = set(), list(root['directDependencies'])
while stack:
    n = stack.pop()
    if n in seen:
        continue
    seen.add(n)
    stack.extend(byname.get(n, {}).get('dependencies', []))
runtime = seen


def classify(t):
    tl = t.lower()
    if t.startswith('vulkan-validation-layers'):
        return 'BSD-3-Clause (+ bundled third-party)'
    if 'mozilla public license' in tl:
        return 'MPL-2.0'
    if 'apache license' in tl and 'version 2.0' in tl:
        return 'Apache-2.0'
    if 'redistribution and use in source and binary forms' in tl:
        return 'BSD-3-Clause' if 'neither the name' in tl else 'BSD-2-Clause'
    if 'permission is hereby granted, free of charge' in tl:
        return 'MIT'
    return 'UNKNOWN'


# Packages whose LICENSE file holds more than one licence and whose own one is
# not the one classify() ranks first. mqtt5_client is MIT, followed by the
# BSD-3-Clause notice of the Observable code it bundles.
LICENSE_OVERRIDES = {
    'mqtt5_client': 'MIT (+ bundled BSD-3-Clause)',
}


# A real notice states a year; without that this would match the boilerplate in
# the Apache-2.0 and MPL-2.0 bodies.
NOTICE = re.compile(r'^copyright\s*(\(c\)|©)?\s*,?\s*\d{4}', re.I)


def copyright_of(t):
    out = []
    for ln in t.splitlines()[:60]:
        s = re.sub(r'^\s*(//|#|/\*|\*)\s*', '', ln).strip().rstrip('.')
        if NOTICE.match(s):
            s = re.sub(r'\s+', ' ', s)
            s = re.sub(r'\.?\s*All rights reserved$', '', s, flags=re.I)
            if s not in out:
                out.append(s)
        if len(out) >= 2:
            break
    return '; '.join(out)


def homepage_of(r):
    try:
        text = open(os.path.join(r, 'pubspec.yaml'), errors='replace').read()
        # The address may stand on the next line, after a YAML block indicator such as `>-`.
        m = re.search(r'^(?:repository|homepage):\s*(?:[>|][-+0-9]*\s*\n\s+)?(\S+)', text, re.MULTILINE)
        if m:
            return m.group(1).strip('"\'')
    except OSError:
        pass
    return ''


rows = []
for name in sorted(set(byname) - {deps['root']}):
    pkg = byname[name]
    r = roots.get(name)
    lic, cr, url = 'UNKNOWN', '', ''
    if r and os.path.isdir(r):
        url = homepage_of(r)
        f = next((x for x in sorted(os.listdir(r))
                  if x.upper().startswith(('LICENSE', 'COPYING'))), None)
        if f:
            t = open(os.path.join(r, f), errors='replace').read()
            lic, cr = classify(t), copyright_of(t)
            lic = LICENSE_OVERRIDES.get(name, lic)
    if pkg.get('source') == 'sdk':
        # SDK-internal packages carry no LICENSE; the Flutter SDK's own
        # BSD-3-Clause covers them.
        lic = lic if lic != 'UNKNOWN' else 'BSD-3-Clause'
        cr = cr or 'Copyright 2014 The Flutter Authors'
        url = url or 'https://github.com/flutter/flutter'
    rows.append({
        'name': name, 'version': pkg.get('version', ''), 'license': lic,
        'copyright': cr, 'url': url,
        'scope': 'runtime' if name in runtime else 'dev/test',
    })

counts = defaultdict(int)
for x in rows:
    counts[x['license']] += 1

hdr = f"""# Third-Party Notices

OVMS Connect is distributed under the GNU General Public License, version 3,
with the additional permission described in
[LICENSE-EXCEPTION.md](LICENSE-EXCEPTION.md). It bundles the third-party
components listed below. **None of them is copyleft**, so all of them are
one-way compatible with the GPLv3 outbound licence.

This file is generated from the resolved dependency graph — regenerate it with
`tool/generate_third_party_notices.py` after any change to `pubspec.lock`.

> Apache-2.0 section 4(a) and the BSD/MIT notice clauses require that the
> licence text reaches the user, not just this summary. The app satisfies that
> through the **Open-Source Licences** entry on the About screen, which renders
> Flutter's `LicensePage`: the build embeds every dependency's `LICENSE` file
> verbatim and the page displays them in full.

## Summary

| Licence | Packages |
| --- | ---: |
"""
for k, v in sorted(counts.items(), key=lambda kv: (-kv[1], kv[0])):
    hdr += f'| {k} | {v} |\n'
hdr += f'| **Total** | **{len(rows)}** |\n'

hdr += """
### Compatibility notes

- **Apache-2.0** is one-way compatible with GPL **version 3** only — it is not
  compatible with GPLv2. This is one reason the project is GPL-3.0-only rather
  than GPL-2.0-or-later.
- **MPL-2.0** (`dbus`, `gtk`, `gsettings`, `geoclue`) is GPL-compatible through
  its own section 3.3. All four are Linux-desktop transitive dependencies and
  are not compiled into the Android or iOS builds.
- **BSD-2/3-Clause** and **MIT** impose only notice retention.

## Fonts

| Font | Licence | Copyright |
| --- | --- | --- |
| Material Symbols Rounded | Apache-2.0 | Copyright 2022 Google LLC |
| Roboto Mono | Apache-2.0 | Copyright 2015 Google Inc. |
| Droid Sans Mono | Apache-2.0 | Copyright 2008 The Android Open Source Project |

`assets/fonts/MaterialSymbolsRounded-Regular.ttf` is a static instance of
Google's variable original, produced by `tool/instance_material_symbols_font.py`.
Instancing is a modification under Apache-2.0 section 4(b); the tool that
performs it is in the repository and the derived file is noted here.

The commercially licensed **Comic Code** font that earlier releases bundled has
been removed. Do not reintroduce a font without an open licence.

## Map data and styles

| Component | Licence | Attribution |
| --- | --- | --- |
| Protomaps basemaps style (`assets/styles/protomaps-light.json`) | BSD-3-Clause | Copyright Protomaps LLC |
| Basemap vector tiles | ODbL 1.0 | © OpenStreetMap contributors |
| Sprites and glyphs (`protomaps.github.io`, fetched at runtime) | BSD-3-Clause | Copyright Protomaps LLC |
| OSM raster fallback tiles | ODbL 1.0 | © OpenStreetMap contributors |

The ODbL attribution is carried in the style's `sources.protomaps.attribution`
field and rendered by MapLibre. It must stay there.

## Native SDKs

These are linked at build time and are not part of this repository.

| SDK | Platform | Licence |
| --- | --- | --- |
| MapLibre Native (`org.maplibre.gl:android-sdk-opengl`, pod `MapLibre`) | Android, iOS | BSD-2-Clause |
| Firebase iOS SDK (`Firebase/Messaging`) | iOS | Apache-2.0 |
| Firebase Android SDK / Google Play services | Android | **Proprietary** — Google APIs Terms of Service |
| AndroidX (`work-runtime-ktx`, `glance-appwidget`) | Android | Apache-2.0 |
| `com.android.tools:desugar_jdk_libs` | Android | GPL-2.0-with-Classpath-Exception |

> **Google Play services is proprietary.** It is pulled in by
> `firebase_messaging` for push notifications. This is not a GPL violation for
> the app itself — the app is not a derivative work of it — but it does mean
> F-Droid will not build or distribute the default flavour. The `unifiedpush`
> dependency already present is the intended basis for a Play-services-free
> build flavour.

## Packages

`runtime` packages ship in the app; `dev/test` packages are build- and
test-time only and are not distributed.

| Package | Version | Licence | Scope | Copyright |
| --- | --- | --- | --- | --- |
"""

body = ''
for x in rows:
    name = f"[{x['name']}]({x['url']})" if x['url'] else x['name']
    body += (f"| {name} | {x['version']} | {x['license']} | {x['scope']} | "
             f"{x['copyright'] or '—'} |\n")

open('THIRD_PARTY_NOTICES.md', 'w').write(hdr + body)
print(f"wrote THIRD_PARTY_NOTICES.md: {len(rows)} packages")
for k, v in sorted(counts.items(), key=lambda kv: -kv[1]):
    print(f'  {v:4} {k}')
print('no copyright:', [x['name'] for x in rows if not x['copyright']][:10])
