import 'dart:math';

/// Generates the vehicle ID and server password a module needs to reach a PyOVMS
/// server. The app sends them to the server and writes them to the module, so the
/// user never has to see or type them.
///
/// Both alphabets must exclude `"` and `'`: the module shell's line editor supports
/// quoting but has no escape character (see `OvmsModuleService`), and the write
/// would fail after the vehicle is already registered on the server.
class ProvisioningCredentials {
  ProvisioningCredentials._();

  static final Random _random = Random.secure();

  /// The server's limit for `VehicleCreate.vehicle_id`; it upper-cases the ID.
  static const int _maxVehicleIdLength = 32;

  /// Length of the random suffix. The ID must be unique across the *whole* server,
  /// not just this account, so a name alone is not enough.
  static const int _suffixLength = 4;

  static const String _idAlphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

  /// No quotes, no backslash, no characters that are easily confused when read.
  static const String _passwordAlphabet =
      'abcdefghijkmnopqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789-_.';

  /// Well above the server's `MIN_VEHICLE_PASSWORD_LENGTH` of 12, since it is never
  /// typed.
  static const int _passwordLength = 28;

  /// Replacements for letters outside the server's ID alphabet (ASCII letters,
  /// digits, hyphens); "Käfer" would otherwise become "K-FER". German umlauts expand
  /// as in German spelling, everything else drops to its base letter.
  static const Map<String, String> _transliterations = {
    'Ä': 'AE', 'Ö': 'OE', 'Ü': 'UE', 'ß': 'SS',
    'À': 'A', 'Á': 'A', 'Â': 'A', 'Ã': 'A', 'Å': 'A', 'Æ': 'AE',
    'Ç': 'C', 'È': 'E', 'É': 'E', 'Ê': 'E', 'Ë': 'E',
    'Ì': 'I', 'Í': 'I', 'Î': 'I', 'Ï': 'I',
    'Ñ': 'N', 'Ò': 'O', 'Ó': 'O', 'Ô': 'O', 'Õ': 'O', 'Ø': 'O',
    'Ù': 'U', 'Ú': 'U', 'Û': 'U', 'Ý': 'Y',
    'Č': 'C', 'Ć': 'C', 'Ď': 'D', 'Ě': 'E', 'Ł': 'L', 'Ń': 'N',
    'Ř': 'R', 'Š': 'S', 'Ś': 'S', 'Ť': 'T', 'Ů': 'U', 'Ž': 'Z', 'Ź': 'Z',
  };

  /// A vehicle ID derived from [name] plus a random suffix; fully random when [name]
  /// has no usable characters (e.g. a non-Latin script).
  static String vehicleId({String? name}) {
    final suffix = _randomString(_suffixLength, _idAlphabet);

    var upper = (name ?? '').toUpperCase();
    _transliterations.forEach((from, to) => upper = upper.replaceAll(from, to));

    final stem = upper
        .replaceAll(RegExp('[^A-Z0-9]+'), '-')
        .replaceAll(RegExp('-+'), '-')
        .replaceAll(RegExp(r'^-|-$'), '');

    if (stem.isEmpty) return 'OVMS-${_randomString(6, _idAlphabet)}';

    final room = _maxVehicleIdLength - suffix.length - 1;
    final head = stem.length > room ? stem.substring(0, room) : stem;
    return '$head-$suffix';
  }

  /// A server password for the module, guaranteed to satisfy
  /// [validateServerPassword]: redrawn when a draw lacks the required variety, which
  /// is rare but possible.
  static String serverPassword() {
    for (var attempt = 0; attempt < 16; attempt++) {
      final candidate = _randomString(_passwordLength, _passwordAlphabet);
      if (validateServerPassword(candidate) == null) return candidate;
    }
    // Practically unreachable; guarantees that the loop terminates.
    return '${_randomString(_passwordLength - 3, _passwordAlphabet)}aA1';
  }

  static String _randomString(int length, String alphabet) => List.generate(
        length,
        (_) => alphabet[_random.nextInt(alphabet.length)],
      ).join();

  /// Checks a vehicle ID typed by the user: letters, digits and hyphens, up to 32
  /// characters. The server would answer anything else with an uninformative 422.
  static CredentialProblem? validateVehicleId(String value) {
    final candidate = value.trim();
    if (candidate.isEmpty) return CredentialProblem.empty;
    if (candidate.length > _maxVehicleIdLength) return CredentialProblem.tooLong;
    if (!RegExp(r'^[A-Za-z0-9-]+$').hasMatch(candidate)) {
      return CredentialProblem.charset;
    }
    return null;
  }

  /// Checks a server password typed by the user:
  ///
  ///  * 12 to 64 characters, the server's limits;
  ///  * no quotes of either kind, which the module shell cannot escape (see
  ///    `OvmsModuleService`);
  ///  * three of the four character classes, the app's own rule. Not all four, so a
  ///    long passphrase without a symbol passes.
  static CredentialProblem? validateServerPassword(String value) {
    if (value.isEmpty) return CredentialProblem.empty;
    if (value.length < minServerPasswordLength) {
      return CredentialProblem.tooShort;
    }
    if (value.length > maxServerPasswordLength) return CredentialProblem.tooLong;
    if (value.contains('"') || value.contains("'")) {
      return CredentialProblem.quotes;
    }

    final classes = [
      RegExp('[a-z]'),
      RegExp('[A-Z]'),
      RegExp('[0-9]'),
      RegExp(r'[^a-zA-Z0-9]'),
    ].where((pattern) => pattern.hasMatch(value)).length;
    if (classes < 3) return CredentialProblem.tooSimple;

    return null;
  }

  /// `MIN_VEHICLE_PASSWORD_LENGTH` in the server's `app/models/api.py`.
  static const int minServerPasswordLength = 12;
  static const int maxServerPasswordLength = 64;
}

/// Why a credential the user typed cannot be used.
enum CredentialProblem { empty, tooShort, tooLong, charset, quotes, tooSimple }
