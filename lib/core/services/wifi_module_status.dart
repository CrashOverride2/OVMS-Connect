import 'dart:convert';

import 'package:ovms_connect/core/services/module_shell.dart';

/// The module's wifi modes, as `esp32wifi_mode_names[]` prints them.
enum WifiModuleMode { off, client, ap, apClient, scan, unknown }

/// What `wifi status` said (`esp32wifi::OutputStatus`).
///
/// The parser ignores the indentation and reads the labelled lines it knows;
/// the full text stays in [raw] for the details fold.
class WifiModuleStatus {
  const WifiModuleStatus({
    required this.mode,
    required this.power,
    this.staSsid,
    this.staRssi,
    this.staBinding,
    this.staIp,
    this.apSsid,
    this.apIp,
    this.apStations,
    required this.raw,
  });

  final WifiModuleMode mode;

  /// `On`, `Off`, `Sleep`, … as the power controller names it.
  final String power;

  /// The network the client side is on, when it is on one.
  final String? staSsid;
  final double? staRssi;

  /// `scanning` (any known network) or `fixed` (one SSID).
  final String? staBinding;
  final String? staIp;
  final String? apSsid;
  final String? apIp;
  final int? apStations;
  final String raw;

  bool get hasClient =>
      mode == WifiModuleMode.client || mode == WifiModuleMode.apClient;
  bool get hasAp => mode == WifiModuleMode.ap || mode == WifiModuleMode.apClient;
}

WifiModuleStatus parseWifiStatus(String output) {
  var mode = WifiModuleMode.unknown;
  var power = '';
  String? staSsid, staBinding, staIp, apSsid, apIp;
  double? staRssi;
  int? apStations;
  var inSta = false;
  var inAp = false;

  for (final line in const LineSplitter().convert(output)) {
    final t = line.trim();
    if (t.startsWith('Power:')) {
      power = t.substring('Power:'.length).trim();
    } else if (t.startsWith('Mode:')) {
      mode = _modeOf(t.substring('Mode:'.length).trim());
    } else if (t.startsWith('STA SSID:')) {
      inSta = true;
      inAp = false;
      final m = RegExp(r'^STA SSID:\s*(.*?)\s*\((-?[\d.]+) dBm\)\s*\[(\w+)\]')
          .firstMatch(t);
      if (m != null) {
        staSsid = m.group(1);
        staRssi = double.tryParse(m.group(2)!);
        staBinding = m.group(3);
      } else {
        staSsid = t.substring('STA SSID:'.length).trim();
      }
    } else if (t.startsWith('AP SSID:')) {
      inAp = true;
      inSta = false;
      final m = RegExp(r'^AP SSID:\s*(.*?)\s*\(').firstMatch(t);
      apSsid = m?.group(1) ?? t.substring('AP SSID:'.length).trim();
    } else if (t.startsWith('IP:')) {
      // `IP: 192.168.1.5/255.255.255.0` on the client side, bare on the AP.
      final ip = t.substring('IP:'.length).trim().split('/').first;
      if (inSta && staIp == null) staIp = ip;
      if (inAp && apIp == null) apIp = ip;
    } else if (t.startsWith('AP Stations:')) {
      apStations = int.tryParse(t.substring('AP Stations:'.length).trim());
    }
  }

  return WifiModuleStatus(
    mode: mode,
    power: power,
    staSsid: staSsid,
    staRssi: staRssi,
    staBinding: staBinding,
    staIp: staIp,
    apSsid: apSsid,
    apIp: apIp,
    apStations: apStations,
    raw: output.trim(),
  );
}

WifiModuleMode _modeOf(String name) {
  switch (name) {
    case 'Modem is off':
      return WifiModuleMode.off;
    case 'Client mode':
      return WifiModuleMode.client;
    case 'Access-Point mode':
      return WifiModuleMode.ap;
    case 'Access-Point + Client mode':
      return WifiModuleMode.apClient;
    case 'SCAN mode':
      return WifiModuleMode.scan;
    default:
      return WifiModuleMode.unknown;
  }
}

/// One network seen by `wifi scan -j`.
class WifiScanEntry {
  const WifiScanEntry({
    required this.ssid,
    required this.bssid,
    required this.channel,
    required this.rssi,
    required this.auth,
  });

  final String ssid;
  final String bssid;
  final int channel;
  final int rssi;

  /// `OPEN`, `WPA2_PSK`, … as the firmware names the authentication mode.
  final String auth;

  bool get isOpen => auth == 'OPEN';
}

/// Reads `wifi scan -j`: `{"list":[{"ssid":…,"bssid":…,"chan":…,"rssi":…,
/// "auth":…}, …]}`, strongest first, one row per SSID.
///
/// Left out: hidden networks (`<HIDDEN>`, not joinable by name) and names the
/// module shell cannot be given ([isShellExpressible]). A control character in
/// an SSID would end the `config set` it is written with and run the rest as a
/// command.
///
/// Null when the scan failed (`{"error":"…"}`). No networks is not JSON either:
/// `esp32wifi::Scan` then prints `Scan complete: no access points found`, which
/// is the empty list.
List<WifiScanEntry>? parseWifiScan(String output) {
  final text = output.trim();
  if (text.startsWith('Scan complete: no access points found')) return const [];
  final dynamic decoded;
  try {
    decoded = jsonDecode(text);
  } catch (_) {
    return null;
  }
  if (decoded is! Map || decoded['list'] is! List) return null;
  final best = <String, WifiScanEntry>{};
  for (final item in decoded['list'] as List) {
    if (item is! Map) continue;
    final ssid = item['ssid'];
    if (ssid is! String || ssid.isEmpty || ssid == '<HIDDEN>') continue;
    if (!isShellExpressible(ssid)) continue;
    final entry = WifiScanEntry(
      ssid: ssid,
      bssid: item['bssid']?.toString() ?? '',
      channel: (item['chan'] as num?)?.toInt() ?? 0,
      rssi: (item['rssi'] as num?)?.toInt() ?? -127,
      auth: item['auth']?.toString() ?? '',
    );
    final seen = best[ssid];
    if (seen == null || entry.rssi > seen.rssi) best[ssid] = entry;
  }
  final list = best.values.toList()..sort((a, b) => b.rssi.compareTo(a.rssi));
  return list;
}

/// Suffixes of the side entries a client network can have in `wifi.ssid`
/// beside its password: a static address (`<ssid>.ovms.staticip`,
/// `ip,subnet,gateway`) and a MAC address to connect with (`<ssid>.ovms.mac`).
/// The firmware skips them wherever it lists networks (`web_cfg_wifi.cpp`,
/// `web_cfg_autostart.cpp`, the scan in `esp32wifi`).
const String kWifiStaticIpSuffix = '.ovms.staticip';
const String kWifiMacSuffix = '.ovms.mac';

/// The names of `config list wifi.ssid`, split into the networks and what each
/// has beside its password. A name with one of the suffixes is a side entry,
/// never a network.
class WifiClientNetworks {
  const WifiClientNetworks({
    this.networks = const [],
    this.withMac = const {},
    this.withStaticIp = const {},
  });

  /// The networks, in the module's order.
  final List<String> networks;

  /// The networks with a `.ovms.mac` entry. Its value is protected like the
  /// password, so only its presence is known.
  final Set<String> withMac;

  /// The networks with a `.ovms.staticip` entry.
  final Set<String> withStaticIp;

  /// The side entries of [ssid] that exist, by full instance name. Removing the
  /// network has to remove them too.
  List<String> sideEntriesOf(String ssid) => [
        if (withStaticIp.contains(ssid)) '$ssid$kWifiStaticIpSuffix',
        if (withMac.contains(ssid)) '$ssid$kWifiMacSuffix',
      ];
}

WifiClientNetworks parseWifiClientNames(List<String> names) {
  final networks = <String>[];
  final withMac = <String>{};
  final withStaticIp = <String>{};
  for (final name in names) {
    if (name.endsWith(kWifiStaticIpSuffix)) {
      withStaticIp
          .add(name.substring(0, name.length - kWifiStaticIpSuffix.length));
    } else if (name.endsWith(kWifiMacSuffix)) {
      withMac.add(name.substring(0, name.length - kWifiMacSuffix.length));
    } else {
      networks.add(name);
    }
  }
  return WifiClientNetworks(
      networks: networks, withMac: withMac, withStaticIp: withStaticIp);
}

/// Why a typed MAC address would not be used.
enum WifiMacProblem { format, multicast }

final RegExp _macPattern = RegExp(r'^[0-9A-Fa-f]{2}(:[0-9A-Fa-f]{2}){5}$');

/// Checks [mac] against what `esp32wifi::SetSTAWifiMAC` accepts: six two-digit
/// hex pairs with colons, unicast (bit 0 of the first byte clear). The firmware
/// only logs anything else and uses its own address. Null when usable.
WifiMacProblem? wifiMacProblem(String mac) {
  if (!_macPattern.hasMatch(mac)) return WifiMacProblem.format;
  if (int.parse(mac.substring(0, 2), radix: 16) & 0x01 != 0) {
    return WifiMacProblem.multicast;
  }
  return null;
}

/// The password `esp32wifi` reads as "no password" in a client network
/// (`OPEN` works too).
const String kWifiOpenNetworkPassword = '-';
