import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show visibleForTesting;

/// The SIM PIN, wherever the firmware spells it out, replaced by `****`. All of
/// these reach a screen and from there a share sheet; the rest of the line stays.
///
/// Written in clear on both firmware lines (`ovms_cellular.cpp`):
///  * `cellular status`, `module summary`: `Error: Wrong PIN (1234) entered`;
///  * the `modem.wrongpincode` alert and push: `Wrong pin code (1234) entered!`,
///    `Wrong pin code (1234) previously entered! Did not re-enter it..`;
///  * the log: `Wrong PIN code (1234) previously entered.. Will not re-enter until
///    changed!` (warn), `Using PIN code "1234"` (info);
///  * the debug command trace (`tx-cmd:` / `mux-tx:`): `AT+CPIN="1234"`.
///
/// NOT masked: the same command in `DevelopmentHexDump`, whose columns of a few
/// bytes no pattern can follow. Matching is lazy up to the closing words, so a PIN
/// containing `)` is covered whole.
String maskModemPin(String text) {
  var out = text;
  for (final pattern in _pinPatterns) {
    out = out.replaceAllMapped(pattern, (m) => '${m[1]}****${m[2]}');
  }
  return out;
}

/// KEEP IN SYNC with `pinPatternSources` in
/// `ios/NotificationServiceExtension/NotificationService.swift`, which masks a push
/// before iOS shows it; `test/modem_pin_test.dart` compares the two.
final List<RegExp> _pinPatterns = [
  RegExp(r'(Wrong PIN(?: code)? \()[^\r\n]*?(\) (?:previously )?entered)',
      caseSensitive: false),
  RegExp(r'(Using PIN code ")[^"\r\n]*(")'),
  RegExp(r'(AT\+CPIN=")[^"\r\n]*(")'),
];

/// [maskModemPin] over a log file's bytes before sharing. Returns the same bytes
/// when there is nothing to mask. Read as Latin-1, which maps every byte both ways,
/// so a broken UTF-8 sequence (a line cut by log rotation) survives untouched.
Uint8List maskModemPinBytes(Uint8List bytes) {
  final text = latin1.decode(bytes);
  final masked = maskModemPin(text);
  return masked == text ? bytes : Uint8List.fromList(latin1.encode(masked));
}

/// The patterns of [maskModemPin], for the test comparing them with the iOS
/// extension's copy.
@visibleForTesting
List<RegExp> get modemPinPatterns => List.unmodifiable(_pinPatterns);
