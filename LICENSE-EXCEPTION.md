# App Store Distribution Exception

OVMS Connect is licensed under the GNU General Public License, version 3
(see [LICENSE](LICENSE)). The following is an **additional permission** granted
under section 7 of that license. It does not replace the GPL and it does not
take anything away from it — it only removes the obstacle that would otherwise
make it impossible to distribute this program through Apple's App Store.

## Why this exists

GPLv3 section 10 forbids imposing "any further restrictions" on the rights it
grants, and section 6 requires Installation Information for User Products.
Apple's App Store terms of service impose exactly such further restrictions on
recipients: the number of Apple-branded devices on which a copy may be
installed is limited, recipients may not redistribute their copy, and Apple
applies its own code-signing and digital rights management to every copy it
distributes. Without an explicit exception, uploading a GPLv3 program to the
App Store would therefore be a licence violation — this is the conflict that
led to VLC being withdrawn from the store in 2011.

## The permission

> **Additional permission under GNU GPL version 3 section 7**
>
> As a special exception, the copyright holders of OVMS Connect give you
> permission to convey the Program, or a work based on the Program, through the
> Apple App Store, Apple TestFlight, the Google Play Store, or any comparable
> curated digital distribution platform operated by Apple Inc. or Google LLC,
> notwithstanding the restrictions that such a platform imposes on recipients
> through its terms of service — in particular restrictions on the number of
> devices on which the work may be installed, restrictions on redistribution by
> the recipient, and the application of code-signing or digital rights
> management technology to the copies the platform distributes.
>
> This permission specifically extends to:
>
> 1. accepting and complying with the platform operator's developer agreement
>    and distribution terms as a condition of that conveyance;
> 2. signing the work with a code-signing key issued by or held on behalf of
>    the platform operator, and not conveying the corresponding private key or
>    the Installation Information described in section 6 of the GPL, to the
>    extent that the platform operator's terms or technical measures make
>    conveying them impossible;
> 3. the platform operator applying its own technical measures to the copies it
>    distributes.
>
> This permission applies **only** to conveyance through such a platform. It
> does not apply to any other form of conveyance, and it does not otherwise
> limit or modify the rights and obligations of the GNU General Public License.
> In particular, the complete corresponding source code of every version
> conveyed under this permission must still be made available to its recipients
> under the terms of the GNU General Public License, version 3, together with
> this exception.
>
> If you modify this Program, you may extend this exception to your version of
> the Program, but you are not obliged to do so. If you do not wish to do so,
> delete this exception statement from your version.

## Notice to include in derived works

A work that carries this exception should reproduce the following notice in its
own licence header or `README`:

```
OVMS Connect
Copyright (C) 2025-2026 Carsten Schmiemann and contributors

This program is free software: you can redistribute it and/or modify it under
the terms of the GNU General Public License, version 3, as published by the
Free Software Foundation.

In addition, as a special exception, you have permission to convey this program
through the Apple App Store and comparable curated distribution platforms; see
LICENSE-EXCEPTION.md for the exact terms of that permission.

This program is distributed in the hope that it will be useful, but WITHOUT ANY
WARRANTY; without even the implied warranty of MERCHANTABILITY or FITNESS FOR A
PARTICULAR PURPOSE. See the GNU General Public License for more details.

You should have received a copy of the GNU General Public License along with
this program. If not, see <https://www.gnu.org/licenses/>.
```

## Who can grant this

An additional permission under GPLv3 section 7 can only be granted by the
copyright holders of the code it covers. For OVMS Connect that is currently:

| Holder | Contribution | Agreed to this exception |
| --- | --- | --- |
| Carsten Schmiemann | everything else | yes (grantor) |
| Phillipp Stengel | two commits of June 2025: styling, metric display and command console | yes |

Both copyright holders have agreed, so the exception covers the whole work.

To keep it that way, require every future contributor to agree to it — a
`Signed-off-by` DCO line on each commit, or a short contributor agreement in
`CONTRIBUTING.md`, is enough. Without that, code from a contributor who has not
agreed is not covered, and the app could not be distributed through the App
Store until they do.

Note also that the third-party dependencies bundled with this app (all
BSD-2/3-Clause, MIT, Apache-2.0 or MPL-2.0 — see
[THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)) impose no obstacle here: none
of them is copyleft, so App Store distribution has never been restricted by
them.
