import 'package:ovms_connect/core/providers/app_settings_provider.dart';

/// The unit mode for what the user wants to read, shared by the setup wizard and
/// `OvmsDataProvider`.
///
/// Never returns [UnitSystem.imperial] ("as received, already converted"): no
/// transport delivers that. MQTT and the direct link publish each metric in its
/// declared unit (km, km/h, °C) whatever the module's `units.distance` says, and
/// `decodeV2` normalises V2, the one stream that converts. So imperial is always
/// [UnitSystem.imperialConverted], the app's own conversion.
UnitSystem unitSystemFor({required bool wantsImperial}) =>
    wantsImperial ? UnitSystem.imperialConverted : UnitSystem.metric;

/// The temperature half of [unitSystemFor]: no transport delivers Fahrenheit, not
/// even V2.
TemperatureUnit temperatureUnitFor({required bool wantsFahrenheit}) =>
    wantsFahrenheit
        ? TemperatureUnit.fahrenheitConverted
        : TemperatureUnit.celsius;

/// Whether [system] shows miles, through either mechanism. Ask this in a prefill
/// instead of comparing with [UnitSystem.imperial], which misses converted ones.
bool showsImperial(UnitSystem system) => system != UnitSystem.metric;

/// Whether [unit] shows Fahrenheit, through either mechanism.
bool showsFahrenheit(TemperatureUnit unit) => unit != TemperatureUnit.celsius;
