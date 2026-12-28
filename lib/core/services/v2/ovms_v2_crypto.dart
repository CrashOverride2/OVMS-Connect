import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// Cryptography of the OVMS V2 protocol's only protection scheme (`0`).
///
/// RC4 and MD5 are fixed by the wire format, in the module
/// (`ovms_server_v2.cpp`) and the server (`app/protocols/v2/crypto.py`). TLS
/// (port 6870) is optional; the RC4 layer carries authentication either way.

/// The 64 characters handshake tokens are drawn from. It is the base64
/// alphabet, but a token is not base64: it is sent as literal text.
const String v2TokenAlphabet =
    'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';

/// Length of a handshake token on both sides (`OVMS_PROTOCOL_V2_TOKENSIZE`).
const int v2TokenSize = 22;

/// Keystream bytes discarded when an [OvmsV2Rc4] is created, as RC4's early
/// keystream is biased. Both peers must discard the same amount, or everything
/// after the handshake is garbage.
const int _rc4PrimeBytes = 1024;

/// A stateful RC4 keystream, one instance per direction.
///
/// The state must advance over the whole connection: the protocol encrypts one
/// continuous stream. Bytes fed out of order, twice or not at all desynchronise
/// it for good, and only a new connection helps.
class OvmsV2Rc4 {
  /// Builds the cipher from [key] and discards [_rc4PrimeBytes] of keystream.
  OvmsV2Rc4(List<int> key) {
    if (key.isEmpty) {
      throw ArgumentError.value(key, 'key', 'RC4 key must not be empty');
    }
    for (var i = 0; i < 256; i++) {
      _state[i] = i;
    }
    var j = 0;
    for (var i = 0; i < 256; i++) {
      j = (j + _state[i] + (key[i % key.length] & 0xff)) & 0xff;
      final tmp = _state[i];
      _state[i] = _state[j];
      _state[j] = tmp;
    }
    // The discarded plaintext is irrelevant: RC4's state advances independently
    // of it.
    _skip(_rc4PrimeBytes);
  }

  final Uint8List _state = Uint8List(256);
  int _x = 0;
  int _y = 0;

  /// Encrypts or decrypts [data] at the stream's current position (RC4 is
  /// symmetric).
  Uint8List process(List<int> data) {
    final out = Uint8List(data.length);
    for (var i = 0; i < data.length; i++) {
      _x = (_x + 1) & 0xff;
      _y = (_y + _state[_x]) & 0xff;
      final tmp = _state[_x];
      _state[_x] = _state[_y];
      _state[_y] = tmp;
      out[i] = data[i] ^ _state[(_state[_x] + _state[_y]) & 0xff];
    }
    return out;
  }

  void _skip(int count) {
    for (var i = 0; i < count; i++) {
      _x = (_x + 1) & 0xff;
      _y = (_y + _state[_x]) & 0xff;
      final tmp = _state[_x];
      _state[_x] = _state[_y];
      _state[_y] = tmp;
    }
  }
}

/// `HMAC-MD5(key: password, message: data)` as raw digest bytes, both operands
/// UTF-8. Keys the RC4 ciphers; the handshake carries [v2HmacBase64].
List<int> v2Hmac(String password, String data) =>
    Hmac(md5, utf8.encode(password)).convert(utf8.encode(data)).bytes;

/// [v2Hmac] as standard base64, the handshake's digest field.
String v2HmacBase64(String password, String data) =>
    base64.encode(v2Hmac(password, data));

/// Generates a fresh 22-character handshake token.
///
/// [random] lets tests pin a token; the default is [Random.secure].
String generateV2Token([Random? random]) {
  final rng = random ?? Random.secure();
  final buffer = StringBuffer();
  for (var i = 0; i < v2TokenSize; i++) {
    buffer.write(v2TokenAlphabet[rng.nextInt(v2TokenAlphabet.length)]);
  }
  return buffer.toString();
}

/// Derives the RC4 session key from the two handshake tokens.
///
/// The server token comes first. Swapped, the connection still authenticates
/// but then decrypts to noise, and nothing reports it until a message fails to
/// parse.
List<int> v2SessionKey({
  required String password,
  required String serverToken,
  required String clientToken,
}) =>
    v2Hmac(password, '$serverToken$clientToken');
