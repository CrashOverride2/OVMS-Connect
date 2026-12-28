// Locale resolution for the OVMS config parameter catalog. The texts are firmware
// reference documentation, several hundred per language, and so kept out of the
// ARB files.
//
// Ids: "modem" for a param, "modem/apn" for an instance. A key whose firmware
// lines differ has one text per line, "<param>/<key>@original" and "…@fork".
// Unknown locales and missing entries fall back to English.

import 'ovms_param_texts_de.dart';
import 'ovms_param_texts_en.dart';
import 'ovms_param_texts_es.dart';
import 'ovms_param_texts_fr.dart';

class OvmsParamTexts {
  static const Map<String, Map<String, String>> _byLocale = {
    'en': ovmsParamTextsEn,
    'de': ovmsParamTextsDe,
    'es': ovmsParamTextsEs,
    'fr': ovmsParamTextsFr,
  };

  /// Description of a config param (namespace), e.g. "modem".
  static String param(String localeCode, String name) =>
      _lookup(localeCode, name);

  /// Description of a single instance, e.g. "modem" / "apn". [line] picks the
  /// firmware line's own text where there is one.
  static String instance(String localeCode, String paramName, String key,
      {String? line}) {
    final id = '$paramName/$key';
    if (line != null) {
      final own = _lookup(localeCode, '$id@$line');
      if (own.isNotEmpty) return own;
    }
    return _lookup(localeCode, id);
  }

  static String _lookup(String localeCode, String id) {
    final map = _byLocale[localeCode];
    final value = map?[id];
    if (value != null) return value;
    return ovmsParamTextsEn[id] ?? '';
  }
}
