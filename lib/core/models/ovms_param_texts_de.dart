// German descriptions for the OVMS config parameter catalog.
// Ids: "<param>" for a namespace, "<param>/<key>" for a single instance.

const Map<String, String> ovmsParamTextsDe = {
  'auto':
      'Auto-Initialisierung. Legt fest, welche Komponenten beim Start hochfahren.',
  'auto/init':
      'Umfang der Auto-Initialisierung: vollständig, minimal (nur Basisnetzwerk) oder deaktiviert (nur USB-Zugang).',
  'auto/vehicle.type':
      'Fahrzeugtyp-Kürzel des beim Start geladenen Treibers (z. B. VWUP, RT, NEVO, MGEV).',
  'auto/wifi.mode':
      'WLAN-Modus beim Start: Access Point, Client, beides oder aus.',
  'auto/wifi.ssid.ap':
      'SSID des aufzuspannenden Access Points. Standard ist OVMS.',
  'auto/wifi.ssid.client':
      'SSID für den Client-Modus. Leer = nach allen bekannten Netzen suchen.',
  'auto/modem': 'Mobilfunkmodem beim Start einschalten.',
  'auto/server.v2': 'Beim Start mit dem V2-Server verbinden.',
  'auto/server.v3': 'Beim Start mit dem V3-MQTT-Server verbinden.',
  'auto/ota': 'Automatische Firmware-Updates aktivieren.',
  'auto/scripting': 'JavaScript-Engine (Duktape) beim Start starten.',
  'auto/dbc': 'DBC-Unterstützung (CAN-Datenbank) beim Start laden.',
  'auto/egpio': 'Erweiterte GPIOs (MAX7317) beim Start aktivieren.',
  'auto/ext12v': 'Externe 12-V-Versorgung beim Start einschalten.',
  'auto/swcan': 'Single-Wire-CAN-Adapter (SWCAN) beim Start starten.',
  'auto/obd2ecu':
      'OBD2-Steuergeräte-Emulation auf diesem Bus starten (can1 bis can4). Leer = aus.',

  'vehicle':
      'Fahrzeugidentität, Einheiten, Überwachung und Alarmeinstellungen.',
  'vehicle/id':
      'Fahrzeug-ID für MQTT-Topics und Serverregistrierung. Buchstaben, Ziffern und Bindestrich.',
  'vehicle/name': 'Anzeigename des Fahrzeugs. Optional.',
  'vehicle/timezone':
      'Zeitzone im POSIX-TZ-Format, z. B. CET-1CEST,M3.5.0,M10.5.0/3.',
  'vehicle/timezone_region':
      'Im Web-UI gewählte Zeitzonenregion, z. B. Europe/Berlin.',
  'vehicle/units.distance': 'Entfernungseinheit: km oder miles.',
  'vehicle/units.distanceshort': 'Kurze Entfernungseinheit: meters oder feet.',
  'vehicle/units.speed': 'Geschwindigkeitseinheit: kmph, miph, mps oder ftps.',
  'vehicle/units.accel': 'Beschleunigungseinheit: kmphps oder miphps.',
  'vehicle/units.accelshort': 'Kurze Beschleunigungseinheit: mpss oder ftpss.',
  'vehicle/units.power': 'Leistungseinheit: kw oder watts.',
  'vehicle/units.energy': 'Energieeinheit: kwh, watthours oder megajoules.',
  'vehicle/units.consumption':
      'Verbrauchseinheit: whpkm, whpmi, kwhp100km, kmpkwh oder mipkwh.',
  'vehicle/units.temp': 'Temperatureinheit: celcius oder fahrenheit.',
  'vehicle/units.pressure': 'Druckeinheit: kpa, pa, psi oder bar.',
  'vehicle/units.signal': 'Einheit der Signalstärke: dbm oder sq.',
  'vehicle/units.ratio': 'Verhältniseinheit: percent oder permille.',
  'vehicle/units.charge': 'Ladungseinheit: amphours oder kilocoulombs.',
  'vehicle/canwrite':
      'CAN-Schreibzugriff erlauben. Alle Fernsteuerfunktionen hängen davon ab. Entspricht App-Feature 15.',
  'vehicle/carbits':
      'Bitmaske fahrzeugspezifischer Optionen. Entspricht App-Feature 14.',
  'vehicle/can.autooff':
      'CAN-Transceiver automatisch abschalten, während das Fahrzeug schläft.',
  'vehicle/stream':
      'Während der Fahrt alle n Sekunden eine Position an den V2-Server senden. 0 = Serverintervall verwenden.',
  'vehicle/minsoc':
      'Warnen, wenn der Ladezustand unter diesen Prozentwert fällt. 0 = aus.',
  'vehicle/climate.precondition':
      'Vorklimatisierung darf aus der Ferne gestartet werden.',
  'vehicle/dbc.can1': 'DBC-Datei für CAN-Bus 1.',
  'vehicle/dbc.can2': 'DBC-Datei für CAN-Bus 2.',
  'vehicle/dbc.can3': 'DBC-Datei für CAN-Bus 3.',
  'vehicle/12v.ref':
      'Referenzspannung einer gesunden 12-V-Batterie als Basis für Warnungen.',
  'vehicle/12v.alert':
      'Spannungsabfall unter die Referenz, der einen 12-V-Alarm auslöst.',
  'vehicle/12v.shutdown':
      'Modul abschalten, wenn die 12-V-Spannung darunter bleibt. 0 = aus.',
  'vehicle/12v.shutdown_delay':
      'Minuten, die die Spannung niedrig bleiben muss, bevor abgeschaltet wird.',
  'vehicle/12v.wakeup':
      'Modul wieder starten, wenn die 12-V-Spannung darüber steigt. 0 = aus.',
  'vehicle/12v.wakeup_interval':
      'Minuten zwischen 12-V-Prüfungen, während das Modul abgeschaltet ist.',
  'vehicle/accel.smoothing':
      'Glättungsfaktor für die Beschleunigungswerte. Höher = ruhiger.',
  'vehicle/batpwr.smoothing':
      'Glättungsfaktor für die Batterieleistung. Höher = ruhiger.',
  'vehicle/bms.alerts.enabled':
      'Benachrichtigungen bei Zellabweichungs-Warnungen und -Alarmen senden.',
  'vehicle/bms.dev.voltage.warn':
      'Zellspannungsabweichung in Millivolt, die eine Warnung auslöst.',
  'vehicle/bms.dev.voltage.alert':
      'Zellspannungsabweichung in Millivolt, die einen Alarm auslöst.',
  'vehicle/bms.dev.voltage.maxgrad':
      'Maximal plausible Zellspannungsänderung in Millivolt. Größere Sprünge werden verworfen.',
  'vehicle/bms.dev.voltage.maxsddev':
      'Maximal akzeptierte Standardabweichung der Zellspannungen in Millivolt.',
  'vehicle/bms.dev.temp.warn':
      'Zelltemperaturabweichung in Grad, die eine Warnung auslöst.',
  'vehicle/bms.dev.temp.alert':
      'Zelltemperaturabweichung in Grad, die einen Alarm auslöst.',
  'vehicle/bms.log.voltage.interval':
      'Intervall in Sekunden für das Protokollieren der Zellspannungen. 0 = aus.',
  'vehicle/bms.log.temp.interval':
      'Intervall in Sekunden für das Protokollieren der Zelltemperaturen. 0 = aus.',
  'vehicle/brakelight.enable':
      'Zusätzliches Bremslicht über einen EGPIO-Port bei Rekuperation ansteuern.',
  'vehicle/brakelight.port': 'EGPIO-Port, an dem das Bremslicht hängt.',
  'vehicle/brakelight.on':
      'Verzögerung in Meter pro Sekunde im Quadrat, ab der das Bremslicht angeht.',
  'vehicle/brakelight.off':
      'Verzögerung in Meter pro Sekunde im Quadrat, ab der das Bremslicht ausgeht.',
  'vehicle/brakelight.basepwr':
      'Basis-Rekuperationsleistung in kW, die vor der Auswertung abgezogen wird.',
  'vehicle/brakelight.ignftbrk':
      'Bremspedalsignal ignorieren und nur die Verzögerung auswerten.',
  'vehicle/gps.sq.good': 'GPS-Signalqualität in Prozent, die als gut gilt.',
  'vehicle/gps.sq.bad': 'GPS-Signalqualität in Prozent, die als schlecht gilt.',
  'vehicle/flatbed.alarmdistance':
      'Strecke in Metern, die das geparkte Fahrzeug bewegt werden darf, bevor ein Abschlepp-Alarm ausgelöst wird.',
  'vehicle/flatbed.alarminterval':
      'Minuten zwischen wiederholten Abschlepp-Alarmen.',
  'vehicle/flatbed.simcombugdistance':
      'Positionssprünge über diese Strecke in Metern werden als Modem-GPS-Fehler verworfen.',
  'vehicle/valet.alarmdistance':
      'Strecke in Metern, die im Valet-Modus gefahren werden darf, bevor ein Alarm folgt. 0 = aus.',
  'vehicle/valet.alarminterval': 'Minuten zwischen wiederholten Valet-Alarmen.',
  'vehicle/tpms.alerts.enabled':
      'Benachrichtigungen bei Reifendruck- und Reifentemperatur-Alarmen senden.',
  'vehicle/tpms.fl': 'Sensorposition für das Rad vorne links.',
  'vehicle/tpms.fr': 'Sensorposition für das Rad vorne rechts.',
  'vehicle/tpms.rl': 'Sensorposition für das Rad hinten links.',
  'vehicle/tpms.rr': 'Sensorposition für das Rad hinten rechts.',

  'server.v3': 'MQTT-Verbindung (V3). Die moderne Anbindung an App und Cloud.',
  'server.v3/server': 'Hostname oder IP-Adresse des MQTT-Brokers.',
  'server.v3/user': 'Benutzername für den MQTT-Broker.',
  'server.v3/port': 'Port des MQTT-Brokers. Leer = 1883, mit TLS 8883.',
  'server.v3/tls': 'MQTT-Verbindung mit TLS verschlüsseln.',
  'server.v3/clientid':
      'MQTT-Client-ID. Wird aus der Fahrzeug-ID abgeleitet, wenn leer.',
  'server.v3/topic.prefix':
      'Topic-Präfix überschreiben. Standard ist ovms/benutzer/fahrzeugid.',
  'server.v3/updatetime.connected@original':
      "Sekunden zwischen Metrik-Updates, solange ein Client verbunden ist. Standard 10.",
  'server.v3/updatetime.connected@fork':
      "Sekunden zwischen Metrik-Updates, solange ein Client verbunden ist. Standard 3.",
  'server.v3/updatetime.idle':
      'Sekunden zwischen Metrik-Updates, solange das Fahrzeug ruht.',
  'server.v3/updatetime.on':
      'Sekunden zwischen Metrik-Updates, solange das Fahrzeug eingeschaltet ist.',
  'server.v3/updatetime.charging':
      'Sekunden zwischen Metrik-Updates während des Ladens.',
  'server.v3/updatetime.awake':
      'Sekunden zwischen Metrik-Updates, solange das Fahrzeug wach aber aus ist.',
  'server.v3/updatetime.sendall':
      "Sekunden zwischen vollständigen Metrik-Übertragungen. Die Weboberfläche des Moduls nimmt 60 oder mehr an.",
  'server.v3/updatetime.keepalive@original':
      "MQTT-Keepalive-Intervall in Sekunden. Muss unter dem Broker-Timeout liegen. Standard 1740.",
  'server.v3/updatetime.keepalive@fork':
      "MQTT-Keepalive-Intervall in Sekunden. Muss unter dem Broker-Timeout liegen. Standard 120, zwischen 60 und 65535.",
  'server.v3/updatetime.probe@original':
      "Sekunden ohne Daten vom Broker, bevor ein Ping die Verbindung prüft; bleibt er unbeantwortet, wird sie neu aufgebaut. Nur solange liveness.enabled an ist. Standard 60, mindestens 10.",
  'server.v3/updatetime.probe@fork':
      "Sekunden ohne Daten vom Broker, bevor ein Ping die Verbindung prüft; bleibt er unbeantwortet, wird sie neu aufgebaut. Immer aktiv. 0 = dem Keepalive folgen, sonst mindestens 30.",
  'server.v3/conn.jitter.max':
      "Bis zu so viele zufällige Zusatzsekunden vor dem Verbinden, damit nicht viele Module gleichzeitig neu verbinden. Standard 5, 0 = keine.",
  'server.v3/conn.stable_wait':
      "Sekunden, die das Netz stehen muss, bevor zum ersten Mal verbunden wird. Standard 10, mindestens 3.",
  'server.v3/liveness.enabled':
      "Den Broker nach updatetime.probe Sekunden Stille anpingen und die Verbindung neu aufbauen, wenn keine Antwort kommt. Standard nein.",
  'server.v3/updatetime.immediately':
      'Metriken aus metrics.include.immediately sofort senden, ohne auf das Intervall zu warten.',
  'server.v3/updatetime.priority':
      'Metriken aus metrics.priority in einem verkürzten Intervall senden.',
  'server.v3/metrics.include':
      'Nur diese Metriken senden. Ein Name oder Präfix pro Zeile. Leer = alle senden.',
  'server.v3/metrics.exclude':
      'Diese Metriken nie senden. Ein Name oder Präfix pro Zeile.',
  'server.v3/metrics.include.immediately':
      'Metriken, die sofort bei jeder Änderung gesendet werden.',
  'server.v3/metrics.exclude.immediately':
      'Metriken, die vom sofortigen Senden ausgenommen sind.',
  'server.v3/metrics.priority':
      'Metriken, die im verkürzten Prioritätsintervall gesendet werden.',
  'server.v3/queue.modified':
      'Maximale Anzahl geänderter Metriken, die pro Sekunde veröffentlicht werden.',
  'server.v3/queue.sendall':
      'Maximale Anzahl Metriken, die bei einer Vollübertragung pro Sekunde veröffentlicht werden.',
  'server.v3/retain.depth.limit':
      'Retain-Tiefe begrenzen, damit der Broker keine tiefen Metrikbäume speichert.',
  'server.v3/events.legacy_topic':
      'Ereignisse zusätzlich auf dem alten Event-Topic senden, für ältere Clients.',
  'server.v3/conn.retry.min':
      'Sekunden bis zum ersten Neuverbindungsversuch nach einem Verbindungsabbruch. Verdoppelt sich mit jedem Fehlschlag.',
  'server.v3/conn.retry.max':
      'Obergrenze in Sekunden für die wachsende Wartezeit zwischen Verbindungsversuchen.',

  'server.v2': 'Verbindung zum alten V2-Server (klassisches OVMS-Protokoll).',
  'server.v2/server': 'Hostname oder IP-Adresse des V2-Servers.',
  'server.v2/port': 'Port des V2-Servers. Standard 6867.',
  'server.v2/tls': 'V2-Verbindung mit TLS verschlüsseln.',
  'server.v2/paranoid':
      'Paranoid-Modus: Nutzdaten Ende zu Ende verschlüsseln, sodass der Server sie nicht lesen kann.',
  'server.v2/password': 'Passwort für die Anmeldung am V2-Server.',
  'server.v2/updatetime.connected':
      'Sekunden zwischen Updates, solange eine App verbunden ist.',
  'server.v2/updatetime.idle':
      'Sekunden zwischen Updates, solange das Fahrzeug ruht.',
  'server.v2/timeout.rx':
      'Sekunden ohne Empfang, bevor die Verbindung neu aufgebaut wird.',
  'server.v2/workaround.ios_tpms_display':
      "Für einen Reifen ohne Temperatur über 1 °C stattdessen 1 °C senden, damit die alte iOS-App überhaupt seinen Druck zeigt.",
  'server.v2/workaround.legacy_field_enc':
      "Jedes Komma in Befehlsantworten und Benachrichtigungen durch ein Semikolon ersetzen – für alte V2-Apps, die beim ersten Komma abschneiden.",
  'server.v2/liveness.enabled':
      "Nach dem Prüfintervall ohne eingehende Daten den Server anpingen und nach weiteren 30 s Stille neu verbinden.",
  'server.v2/updatetime.probe':
      "Sekunden ohne eingehende Daten, bis die Verbindungsprüfung den Server anpingt. Mindestens 10.",

  'modem': 'Mobilfunkmodem, SIM, mobile Daten und Modem-GPS.',
  'modem/apn': 'APN für mobile Daten Ihres Anbieters. Häufig internet.',
  'modem/apn.user': 'APN-Benutzername, falls der Anbieter einen verlangt.',
  'modem/apn.password': 'APN-Passwort, falls der Anbieter eines verlangt.',
  'modem/pincode':
      'PIN der SIM-Karte. Leer lassen, wenn keine PIN gesetzt ist.',
  'modem/wrongpincode':
      'Statusflag: wird nach einer abgelehnten PIN gesetzt, damit die SIM nicht gesperrt wird.',
  'modem/driver':
      'Modemtreiber: auto erkennt das eingebaute Modem, SIM5360, SIM7000, SIM7600 oder A7670 legt es fest. Wird beim Einschalten des Modems gelesen.',
  'modem/net.type':
      'Funktechnik: auto, 2G, 3G oder 4G, soweit das Modem sie kann (SIM5360: kein 4G, SIM7000: kein 3G). Das A7670 hat kein 3G-Funkteil.',
  'modem/baud':
      "UART-Baudrate zwischen Modul und Modem: 115200, 230400, 460800 oder 921600. Wird bei jedem Modemstart gesetzt; eine Rate, die die Verbindung nicht trägt, fällt bis zur nächsten Änderung auf 115200 zurück.",
  'modem/pdp.type': 'PDP-Kontexttyp: IP, IPV6 oder IPV4V6.',
  'modem/enable.net': 'Mobile Daten (IP-Netzwerk) über das Modem aktivieren.',
  'modem/enable.sms':
      "SMS-Empfang und SMS-Befehle aktivieren. Ohne Eintrag aus, auch wenn die Webseite des Moduls es als eingeschaltet anzeigt.",
  'modem/enable.gps': 'GPS-Empfänger des Modemmoduls nutzen.',
  'modem/enable.gpstime':
      "Systemuhr aus dem GPS-Zeitsignal stellen. Wirkt beim nächsten Start des GPS.",
  'modem/enable.gsmtime':
      "Die Systemuhr aus der Zeit des Mobilfunknetzes (NITZ) stellen, wenn weder NTP- noch GPS-Zeit vorliegt.",
  'modem/enable.autotz':
      "Die Zeitzone aus dem Mobilfunknetz (NITZ) übernehmen, nur im Speicher: Die gespeicherte Zeitzone bleibt unverändert.",
  'modem/gps.parkpause':
      'Minuten nach dem Parken, bis GPS abgeschaltet wird. 0 = nie abschalten.',
  'modem/gps.parkreactivate':
      'Minuten zwischen GPS-Reaktivierungen im Parkbetrieb. 0 = keine Reaktivierung.',
  'modem/gps.parkreactlock':
      'Minuten, die GPS je Reaktivierung eingeschaltet bleibt, um einen Fix zu bekommen.',
  'modem/gps.parkreactawake':
      'GPS einschalten, wenn das Fahrzeug während der Parkpause aufwacht. Schnellerer erster Fix, höherer Verbrauch.',
  'modem/gps.parkholiday':
      'Parkdauer in Tagen, ab der das Intervall der GPS-Reaktivierung mit gps.parkholiday.multi multipliert wird. 0 = aus.',
  'modem/gps.parkholiday.multi':
      'Faktor für das Intervall der GPS-Reaktivierung bei langem Parken. 0 = aus.',

  'network': 'Netzwerk-Stack, Firewall, DNS und Signalschwellen.',
  'network/dns':
      'Feste DNS-Server, durch Leerzeichen getrennt, z. B. 8.8.8.8 8.8.4.4. Leer = DHCP nutzen.',
  'network/mac': 'WLAN-MAC-Adresse überschreiben. Nur für Experten.',
  'network/reboot.no.ip':
      'Neu starten, wenn trotz gutem Signal binnen fünf Minuten keine IP-Adresse zugewiesen wird.',
  'network/modem.prefer.on':
      "Bei eingeschaltetem Fahrzeug das Modem statt WLAN verwenden.",
  'network/conncheck.v2v3':
      "Eine Verbindung erst mit verbundenem V2/V3-Server als online werten. Leer = an, solange ein V2- oder V3-Server eingeschaltet ist.",
  'network/ipv6.prefer':
      'IPv6 gegenüber IPv4 für ausgehende Verbindungen bevorzugen.',
  'network/ipv6.fallback':
      "Nach einer gescheiterten IPv6-Verbindung zu einem Server so viele Sekunden IPv4 für diesen Server verwenden, bevor IPv6 erneut versucht wird. 0 = kein Rückfall, weiter IPv6.",
  'network/ipv6.mtu': 'MTU für IPv6 über Mobilfunk.',
  'network/ppp.fsm.timeout':
      'Sekunden, bis eine unbeantwortete PPP-Konfigurationsanfrage wiederholt wird, 1 bis 6.',
  'network/ppp.lcp.echo':
      'Sekunden zwischen PPP-LCP-Echoanfragen zur Prüfung der Mobilfunkverbindung. 0 = aus.',
  'network/ppp.lcp.fails':
      'Anzahl unbeantworteter LCP-Echoanfragen, bis die Mobilfunkverbindung als getrennt gilt.',
  'network/fw.modem':
      'Eingehende Pakete auf der Mobilfunkverbindung verwerfen, die nicht zu einer selbst geöffneten Verbindung gehören. Bei IPv6 dringend empfohlen.',
  'network/fw.ping': 'Auf eingehende ICMP-Echo-Anfragen (Ping) antworten.',
  'network/fw.ports':
      'Eingehend erlaubte TCP-Ports, durch Leerzeichen getrennt, z. B. 22 80. Leer = keine.',
  'network/fw.log': 'Von der Firewall verworfene Pakete protokollieren.',
  'network/wifi.sq.good': 'WLAN-Signalstärke in dBm, die als brauchbar gilt.',
  'network/wifi.sq.bad': 'WLAN-Signalstärke in dBm, die als unbrauchbar gilt.',
  'network/wifi.bad.reconnect':
      'Bei schlechtem Signal sofort nach einem besseren Access Point suchen.',
  'network/wifi.ap.bw': 'Kanalbreite des Access Points in MHz.',
  'network/wifi.ap2client.enable':
      'Von Access Point plus Client auf reinen Client umschalten, wenn sich kein Gerät verbindet.',
  'network/wifi.ap2client.timeout':
      'Minuten ohne verbundenes Gerät, bis der Access Point abgeschaltet wird.',
  'network/wifi.ap2client.notify':
      'Benachrichtigung senden, wenn der Access Point abgeschaltet wird.',
  'network/wifi.scan.tmin': 'Minimale Scanzeit pro WLAN-Kanal in ms.',
  'network/wifi.scan.tmax': 'Maximale Scanzeit pro WLAN-Kanal in ms.',
  'network/modem.sq.good':
      'Mobilfunk-Signalstärke in dBm, die als brauchbar gilt.',
  'network/modem.sq.bad':
      'Mobilfunk-Signalstärke in dBm, die als unbrauchbar gilt.',

  'ota': 'Firmware-Updates über die Luftschnittstelle.',
  'ota/server@original':
      "URL des Update-Servers. Leer = api.openvehicles.com/firmware/ota.",
  'ota/server@fork':
      "URL des Update-Servers. Leer = firmware.turboserv.0-c.de.",
  'ota/tag@original':
      "Versions-Tag des Update-Kanals: main (stabil), edge (Entwicklung) oder eap (Vorabversionen). Leer = Tag der laufenden Firmware.",
  'ota/tag@fork':
      "Versions-Tag des Update-Kanals: main (stabil) oder edge (Entwicklung). Leer = Tag der laufenden Firmware.",
  'ota/auto.hour':
      'Tagesstunde (0 bis 23) für die automatische Update-Prüfung.',
  'ota/auto.allow.modem':
      'Firmware-Downloads über Mobilfunk erlauben. Kann teuer werden.',
  'ota/http.mru':
      'Status: letzte für ein manuelles Update benutzte Firmware-URL.',
  'ota/vfs.mru':
      'Status: letzte für ein manuelles Update benutzte Firmware-Datei.',
  'ota/parttype.notified':
      'Status: ob der Hinweis zum Partitionslayout schon gesendet wurde.',
  'ota/parttype.notifyversion':
      'Status: Firmware-Version, auf die sich der Partitionshinweis bezieht.',
  'ota/fallback.enable':
      "Probelauf nach einem Update: Stürzt die neue Firmware wiederholt ab, bevor sie lange genug gelaufen ist, startet das Modul wieder die vorherige Firmware und sendet einen ota.fallback-Alarm.",
  'ota/fallback.crashes':
      "Abstürze (Panic- oder Watchdog-Resets) im Probelauf, nach denen die vorherige Firmware gestartet wird. 0 = nie zurückfallen.",
  'ota/fallback.validate':
      "Sekunden ununterbrochener Laufzeit, nach denen eine neue Firmware als gut gilt und der Probelauf endet.",
  'ota/auto.rejected':
      "Status: ein Auto-Update-Image (Version|Größe), das abgelehnt wurde oder abgestürzt ist und nicht erneut geladen wird. Entfernen, um es wieder zuzulassen.",

  'power': 'Energieverwaltung zur Senkung des 12-V-Verbrauchs im Parkbetrieb.',
  'power/enabled':
      'Energieverwaltung aktivieren: Modem und WLAN abschalten, wenn längere Zeit nicht geladen wurde.',
  'power/modemoff_delay':
      'Stunden ohne Ladevorgang, bis das Modem abgeschaltet wird. 0 = nie.',
  'power/wifioff_delay':
      'Stunden ohne Ladevorgang, bis das WLAN abgeschaltet wird. 0 = nie.',
  'power/12v_shutdown_delay':
      'Minuten nach einem 12-V-Batteriealarm, bis das Modul abschaltet. 0 = nie.',
  'power/modemoff_wifi_delay':
      "Minuten mit WLAN ohne 12-V-Laden, bis das Modem abgeschaltet wird. 0 = nie.",
  'power/modem_wifi_fallback':
      "Das Modem wieder einschalten, wenn die WLAN-Verbindung verloren geht.",
  'power/wifioff_if_disconnected':
      "Das WLAN nach der Verzögerung nur abschalten, solange es keine Verbindung hat.",
  'power/powersaving.enabled':
      "Periodisches Energiesparen nach Tagen, in denen das Fahrzeug nicht eingeschaltet wurde.",
  'power/powersaving.days':
      "Tage ohne eingeschaltetes Fahrzeug, bis das periodische Energiesparen beginnt.",
  'power/powersaving.target':
      "Was das periodische Energiesparen abschaltet: modem, wifi, both oder deepsleep.",
  'power/powersaving.interval':
      "Stunden zwischen den Wachphasen des periodischen Energiesparens.",
  'power/powersaving.duration':
      "Minuten jeder Wachphase des periodischen Energiesparens.",
  'power/powersaving.deepsleep_days':
      "Tage im Tiefschlaf, bis das Energiesparen mit Modem und WLAN weitergeht. 0 = unbegrenzt.",

  'notify':
      'Zustellung von Benachrichtigungen und Fahrtenprotokoll. Weitere Instanzschlüssel sind Benachrichtigungs-Subtypen (z. B. charge.stopped) mit einem Kanalfilter: ovmsv2,ovmsv3 = nur diese, *,-pushover = alle außer diesen, - = keiner.',
  'notify/log.trip.storetime':
      'Tage, die Fahrtenprotokolle auf dem Server bleiben. 0 = nicht protokollieren.',
  'notify/log.trip.minlength':
      'Mindestlänge einer Fahrt in km, bevor ein Protokollsatz gesendet wird.',
  'notify/log.grid.storetime':
      'Tage, die Lade- und Netzprotokolle auf dem Server bleiben. 0 = nicht protokollieren.',
  'notify/report.trip.enable':
      'Nach jeder Fahrt eine Textzusammenfassung als Benachrichtigung senden.',
  'notify/report.trip.minlength':
      'Mindestlänge einer Fahrt in km, bevor eine Zusammenfassung gesendet wird.',

  'http.server': 'Eingebauter Webserver.',
  'http.server/enable.files':
      'Dateien von der SD-Karte und dem internen Speicher ausliefern.',
  'http.server/enable.dirlist':
      'Verzeichnisauflistungen im Dateibrowser erlauben.',
  'http.server/docroot': 'Wurzelverzeichnis des Dateibrowsers.',
  'http.server/auth.domain': 'Realm der HTTP-Authentifizierung.',
  'http.server/auth.file': 'Name der htpasswd-Datei je Verzeichnis.',
  'http.server/auth.global':
      'Allen Dateizugriff mit dem Modulpasswort schützen. Ausgeschaltet sind Verzeichnisse ohne Auth-Datei öffentlich.',
  'http.server/ws.txqueuesize':
      'Größe der WebSocket-Sendewarteschlange in Frames. Erhöhen, wenn Updates verloren gehen.',
  'http.server/ws.auth':
      "Anmeldung (Session-Cookie oder ?apikey=<Modulpasswort>) für den WebSocket /msg verlangen. Nur für Kiosk-Anzeigen abschalten; ohne Modulpasswort wird nichts geprüft.",

  'http.plugin':
      'Webserver-Plugins. Instanzschlüssel sind Plugin-Namen, Werte deren Einhängepunkte.',

  'password':
      'Passwortspeicher. Werte sind nur schreibbar und können nicht gelesen werden.',
  'password/module':
      'Modulpasswort für Web-UI, SSH und Telnet. Wird auch als API-Passwort verwendet.',
  'password/server.v2': 'Passwort für die Anmeldung am V2-Server.',
  'password/server.v3': 'Passwort für den MQTT-Broker.',
  'password/pin': 'Fahrzeug-PIN, die manche Fernsteuerbefehle verlangen.',
  'password/changed': 'Statusflag: ob das Modulpasswort vom Standard abweicht.',

  'wifi.ssid':
      'WLAN-Client-Passwörter (nur schreibbar). Instanzschlüssel sind die SSIDs.',
  'wifi.ap':
      'WLAN-Access-Point-Passwörter (nur schreibbar). Instanzschlüssel sind die SSIDs.',

  'module': 'Moduleinstellungen und Einrichtungsstatus.',
  'module/init':
      'Status des Einrichtungsassistenten. Wird vom Assistenten geschrieben, nicht manuell ändern.',
  'module/cfgversion':
      'Version des Konfigurationsschemas für automatische Migrationen. Nicht ändern.',
  'module/debug.tasks': 'CPU- und Stack-Statistiken pro Task erfassen.',
  'module/debug.heap.alert': 'Benachrichtigen, wenn der freie Heap knapp wird.',
  'module/duktape.heapsize':
      "Für die JavaScript-Engine reservierter Speicher in KB. Wirkt nach einem Neustart.",

  'system.adc': 'Kalibrierung des Analog-Digital-Wandlers.',
  'system.adc/factor12v':
      'Kalibrierfaktor für die 12-V-Messung. Erhöhen, wenn der Messwert zu niedrig ist.',

  'log':
      'Protokollierung. Mit Instanzen level.<Komponente> lässt sich die Stufe pro Komponente setzen.',
  'log/level': 'Standard-Protokollstufe für alle Komponenten.',
  'log/file.enable': 'Protokoll in eine Datei auf der SD-Karte schreiben.',
  'log/file.path': 'Pfad der Protokolldatei, z. B. /sd/ovms.log.',
  'log/file.maxsize':
      'Größe in kB, ab der die Protokolldatei rotiert wird. 0 = keine Rotation.',
  'log/file.keepdays':
      'Tage, die rotierte Protokolldateien behalten werden. 0 = alle behalten.',
  'log/file.syncperiod':
      'Anzahl Protokollzeilen zwischen zwei Schreibvorgängen auf die SD-Karte. 0 = jede Zeile schreiben.',
  'log/poller.timers':
      'Timer-Aktivität des CAN-Pollers protokollieren. Sehr gesprächig.',

  'sdcard': 'SD-Karten-Slot.',
  'sdcard/automount': 'SD-Karte beim Einstecken automatisch einbinden.',
  'sdcard/maxfreq.khz':
      'Maximale SD-Bustaktfrequenz in kHz. Senken, wenn die Karte unzuverlässig ist.',

  'pushover':
      'Pushover-Benachrichtigungen. Mit Instanzen np.<Typ> und ep.<Ereignis> werden Prioritäten zugeordnet.',
  'pushover/enable': 'Pushover-Benachrichtigungen aktivieren.',
  'pushover/user_key': 'Ihr Pushover-Benutzerschlüssel, etwa 30 Zeichen.',
  'pushover/token': 'Anwendungs-Token Ihrer Pushover-App, etwa 30 Zeichen.',
  'pushover/retry':
      'Sekunden zwischen Wiederholungen bei unbestätigten Notfallmeldungen.',
  'pushover/expire':
      'Sekunden, nach denen eine unbestätigte Notfallmeldung verfällt.',
  'pushover/sound.normal': 'Ton für Meldungen mit normaler Priorität.',
  'pushover/sound.high': 'Ton für Meldungen mit hoher Priorität.',
  'pushover/sound.emergency': 'Ton für Meldungen mit Notfallpriorität.',
  'pushover/np.alert':
      'Pushover-Priorität für Alarmmeldungen, von -2 (niedrigste) bis 2 (Notfall). Leer = nicht senden.',
  'pushover/np.info':
      'Pushover-Priorität für Informationsmeldungen, von -2 (niedrigste) bis 2 (Notfall). Leer = nicht senden.',
  'pushover/np.error':
      'Pushover-Priorität für Fehlermeldungen, von -2 (niedrigste) bis 2 (Notfall). Leer = nicht senden.',

  'ssh.server': 'Speicher für den SSH-Hostschlüssel.',
  'ssh.server/key':
      'Erzeugter privater SSH-Hostschlüssel. Von der Firmware verwaltet, nicht ändern.',
  'ssh.info': 'Informationen zum SSH-Server.',
  'ssh.info/fingerprint':
      'Fingerprint des SSH-Hostschlüssels. Beim ersten Anmelden vergleichen.',
  'ssh.keys':
      'Autorisierte öffentliche SSH-Schlüssel. Instanzschlüssel sind Benutzernamen, Werte die Public Keys.',

  'egpio': 'Erweiterte GPIOs (MAX7317-Expander).',
  'egpio/monitor.ports':
      'Zu überwachende EGPIO-Eingänge, durch Leerzeichen getrennt. Änderungen lösen Ereignisse aus.',
  'egpio/monitor.interval': 'Abfrageintervall der überwachten Ports in ms.',

  'dbc': 'Unterstützung für CAN-Datenbanken (DBC).',
  'dbc/autodirs':
      'Beim Start nach DBC-Dateien durchsuchte Verzeichnisse, durch Leerzeichen getrennt.',

  'obd2ecu':
      'OBD2-Steuergeräte-Emulation: Metriken für ein externes OBD2-Lesegerät bereitstellen.',
  'obd2ecu/autocreate':
      'PID-Zuordnungen automatisch aus den Metriken des aktiven Fahrzeugs erzeugen.',
  'obd2ecu/private':
      'VIN und andere identifizierende Daten in den emulierten Antworten unterdrücken.',
  'obd2ecu.map':
      'Zuordnung OBD2-PID zu Metrik. Instanzschlüssel sind PIDs, Werte Metriknamen.',

  'plugin': 'Plugin-Speicher.',
  'plugin/repo.refresh':
      'Sekunden zwischen Aktualisierungen der Plugin-Repositories. 0 = nur manuell.',
  'plugin.repos':
      'Plugin-Repositories. Instanzschlüssel sind Repository-Namen, Werte deren URLs.',
  'plugin.enabled':
      'Ausdrücklich aktivierte Plugins. Instanzschlüssel sind Plugin-Namen.',
  'plugin.disabled':
      'Ausdrücklich deaktivierte Plugins. Instanzschlüssel sind Plugin-Namen.',

  'can': 'CAN-Framework: Einstellungen des CAN-Loggers.',
  'can/log.events_filters':
      'Ereignisse, die in CAN-Logs aufgezeichnet werden, per Komma getrennt, Platzhalter erlaubt.',
  'can/log.metrics_filters':
      'Metriken, die in CAN-Logs aufgezeichnet werden, per Komma getrennt, Platzhalter erlaubt.',
  'can/log.queuesize':
      "Größe der CAN-Log-Warteschlange in Einträgen (Frames und protokollierte Ereignisse). Gilt für danach gestartete Logger.",
  'can/log.monitor.maxrate':
      "Höchstens so viele CAN-Frame-Zeilen pro Sekunde zeigt der Monitor-Logger; weitere werden gezählt und zusammengefasst. 0 = unbegrenzt.",
  'tpms':
      'TPMS-Reifensätze (z. B. Sommer, Winter): die Sensor-IDs je Satz, wie die tpms-Befehle sie speichern. Instanzschlüssel = Name des Satzes.',
  'locations':
      'Geo-Orte: Breitengrad,Längengrad,Radius in m, gefolgt von den Aktionen beim Betreten und Verlassen. Instanzschlüssel = Name des Orts.',
  'usr':
      'Freier Namensraum für Plugins und Skripte. Ein eindeutiges Schlüsselpräfix verwenden.',

  'xcb': 'Chevrolet Bolt EV / Opel Ampera-e.',
  'xcb/use_swcan_adapter':
      'Ein externes MCP2515-plus-TH8056-Modul ist eingebaut und wird als CAN4 genutzt.',
  'xcb/extended_wakeup':
      'Erweiterte Aufwecksequenz für das Fahrzeug verwenden.',
  'xcb/notify_va_metrics':
      'Die fahrzeugspezifischen Metriken als Benachrichtigungen senden.',
  'xcb/preheat.max_time':
      'Maximale Vorheiz- oder Vorkühlzeit in Minuten. Gilt nur mit BCM-Übersteuerung.',
  'xcb/preheat.override_bcm':
      'Karosseriesteuergerät übersteuern, um länger vorheizen zu können.',
  'xcb/range.km':
      'Reichweite in km bei voller Ladung als Basis für die Idealreichweite. 0 = automatisch.',

  'xva': 'Chevrolet Volt / Opel Ampera.',
  'xva/use_swcan_adapter':
      'Ein externes MCP2515-plus-TH8056-Modul ist eingebaut und wird als CAN4 genutzt.',
  'xva/extended_wakeup':
      'Erweiterte Aufwecksequenz für das Fahrzeug verwenden.',
  'xva/notify_va_metrics':
      'Die fahrzeugspezifischen Metriken als Benachrichtigungen senden.',
  'xva/preheat.max_time':
      'Maximale Vorheiz- oder Vorkühlzeit in Minuten. Gilt nur mit BCM-Übersteuerung.',
  'xva/preheat.override_bcm':
      'Karosseriesteuergerät übersteuern, um länger vorheizen zu können.',
  'xva/range.km':
      'Reichweite in km bei voller Ladung als Basis für die Idealreichweite. 0 = automatisch.',
  'xva/battery.capacity':
      'Nutzbare Batteriekapazität in kWh. 0 = aus der vom Fahrzeug gemeldeten Kapazität ableiten.',
  'xva/soc.source':
      'Skala für den Ladezustand: displayed (Armaturenbrett) oder raw (tatsächlicher Akkustand).',
  'xva/control.enabled':
      'Motorstart und -stopp, Heckklappe und Fenster fernsteuerbar machen.',
  'xva/chargelimit.enabled':
      'Laden pausieren, sobald das Ladelimit erreicht ist.',
  'xva/chargelimit.soc':
      'Ladelimit in Prozent. Das Laden wird fortgesetzt, wenn der Stand mehr als 2 Prozent darunter fällt.',
  'xva/chargelimit.source':
      'Skala, an der das Ladelimit gemessen wird: raw (tatsächlicher Akkustand) oder displayed (Armaturenbrett).',
  'xva/chargelimit.location':
      'Ladelimit nur an diesem Ort anwenden. Leer = überall.',
  'xva/chargelimit.maxdefer':
      'Versuche pro Ladevorgang, bevor das Ladelimit aufgibt und einen Alarm auslöst.',
  'xva/chargelimit.notify':
      'Benachrichtigen, wenn das Ladelimit das Laden pausiert.',
  'xva/chargelimit.debug':
      'Jeden gesendeten Ladesteuerungs-Frame protokollieren. Nur zur Fehlersuche.',
  'xva/chargelimit.unclear':
      'Status: Das Fahrzeug muss noch auf sofortiges Laden zurückgestellt werden, vom Modul gesetzt.',
  'xva/modelyear':
      'Status: aus der FIN ermitteltes Modelljahr, vom Modul gesetzt.',

  'xhi': 'Hyundai Ioniq (vFL, über OBD2).',
  'xhi/range.ideal': 'Ideale Maximalreichweite in km einer neuen Batterie.',
  'xhi/range.user': 'Eigene Referenzreichweite in km bei voller Ladung.',
  'xhi/range.smoothing':
      'Glättungsfaktor für die Reichweitenschätzung. Höher = ruhiger.',
  'xhi/ctp.soclimit':
      'Ziel-Ladezustand in Prozent für die Restladezeit-Schätzung.',
  'xhi/ctp.maxpower':
      'Ladeleistungsgrenze in kW für die Restladezeit-Schätzung. 0 = keine Grenze.',
  'xhi/notify.charge.delay.ccs':
      'Sekunden nach Beginn einer DC-Ladung (CCS) bis zur Benachrichtigung.',
  'xhi/notify.charge.delay.type2':
      'Sekunden nach Beginn einer AC-Ladung (Typ 2) bis zur Benachrichtigung.',
  'xhi/tpms.pressure.warn':
      'Reifendruck in kPa, ab dem eine Warnung ausgelöst wird.',
  'xhi/tpms.pressure.alert':
      'Reifendruck in kPa, ab dem ein Alarm ausgelöst wird.',
  'xhi/tpms.temp.warn':
      'Reifentemperatur in °C, ab der eine Warnung ausgelöst wird.',
  'xhi/tpms.temp.alert':
      'Reifentemperatur in °C, ab der ein Alarm ausgelöst wird.',

  'xiq': 'Hyundai Ioniq 5 und Kia EV6.',
  'xiq/canwrite':
      'CAN-Schreibzugriff erlauben. Alle Steuerfunktionen hängen davon ab.',
  'xiq/leftDrive': 'Linkslenker. Für Rechtslenker abschalten.',
  'xiq/cap_act_kwh':
      "Nutzbare Batteriekapazität im Neuzustand überschreiben, in ganzen kWh (ein Wert über 10000 gilt als Wh). Leer oder 0 = aus der Zellanordnung.",
  'xiq/maxrange':
      'Reichweite in km, die Sie normalerweise bei 100 Prozent SoC und 20 °C erreichen.',
  'xiq/suffrange':
      'Bei dieser Reichweite in km benachrichtigen oder Laden beenden. 0 = aus.',
  'xiq/suffsoc':
      'Bei diesem Ladezustand in Prozent benachrichtigen oder Laden beenden. 0 = aus.',
  'xiq/notify.charge.delay.ccs':
      'Sekunden nach Beginn einer DC-Ladung (CCS) bis zur Benachrichtigung.',
  'xiq/notify.charge.delay.type2':
      'Sekunden nach Beginn einer AC-Ladung (Typ 2) bis zur Benachrichtigung.',
  'xiq/poll_subtick':
      'Mehrmals pro Sekunde abfragen, für schnellere Metrik-Updates.',

  'xkn': 'Kia e-Niro und Hyundai Kona EV.',
  'xkn/canwrite':
      'CAN-Schreibzugriff erlauben. Alle Steuerfunktionen hängen davon ab.',
  'xkn/leftDrive': 'Linkslenker. Für Rechtslenker abschalten.',
  'xkn/consoleKilometers':
      'Der Kilometerzähler im Fahrzeug zeigt Kilometer. Für Meilen abschalten.',
  'xkn/cap_act_kwh':
      'Nutzbare Batteriekapazität im Neuzustand, trotz des Schlüsselnamens in Wh.',
  'xkn/maxrange':
      'Reichweite in km, die Sie normalerweise bei 100 Prozent SoC und 20 °C erreichen.',
  'xkn/suffrange':
      'Bei dieser Reichweite in km benachrichtigen oder Laden beenden. 0 = aus.',
  'xkn/suffsoc':
      'Bei diesem Ladezustand in Prozent benachrichtigen oder Laden beenden. 0 = aus.',

  'xks': 'Kia Soul EV.',
  'xks/canwrite':
      'CAN-Schreibzugriff erlauben. Alle Steuerfunktionen hängen davon ab.',
  'xks/remote_charge_port':
      'Ladeklappe mit der Halten-Taste der Funkfernbedienung öffnen.',
  'xks/cap_act_kwh':
      'Nutzbare Batteriekapazität im Neuzustand, trotz des Schlüsselnamens in Wh.',
  'xks/maxrange':
      'Reichweite in km, die Sie normalerweise bei 100 Prozent SoC und 20 °C erreichen.',
  'xks/suffrange':
      'Bei dieser Reichweite in km benachrichtigen oder Laden beenden. 0 = aus.',
  'xks/suffsoc':
      'Bei diesem Ladezustand in Prozent benachrichtigen oder Laden beenden. 0 = aus.',

  'xtc': 'Think City.',
  'xtc/canwrite':
      "CAN-Schreibzugriff erlauben. Wird von der Webseite des Moduls gespeichert; die aktuelle Firmware wertet es nicht aus.",
  'xtc/remote_charge_port':
      "Ladeklappe mit der Halten-Taste der Funkfernbedienung öffnen. Wird von der Webseite des Moduls gespeichert; die aktuelle Firmware wertet es nicht aus.",
  'xtc/cap_act_kwh':
      "Nutzbare Batteriekapazität im Neuzustand, trotz des Schlüsselnamens in Wh. Wird von der aktuellen Firmware nicht gelesen.",
  'xtc/maxrange':
      "Reichweite in km, die Sie normalerweise bei 100 Prozent SoC und 20 °C erreichen. Wird von der aktuellen Firmware nicht gelesen.",
  'xtc/suffrange':
      "Bei dieser Reichweite in km benachrichtigen oder Laden beenden. 0 = aus. Wird von der aktuellen Firmware nicht gelesen.",
  'xtc/suffsoc':
      "Bei diesem Ladezustand in Prozent benachrichtigen oder Laden beenden. 0 = aus. Wird von der aktuellen Firmware nicht gelesen.",

  'xme': 'Maxus eUniq 5 und 6.',
  'xme/suffrange': 'Bei dieser Reichweite in km benachrichtigen. 0 = aus.',
  'xme/suffsoc': 'Bei diesem Ladezustand in Prozent benachrichtigen. 0 = aus.',

  'xmg': 'MG ZS EV, MG5, MG4 und Maxus eDeliver 3.',
  'xmg/caninterface':
      'CAN-Bus, an dem das Fahrzeug angeschlossen ist, 1 bis 4. Entspricht App-Feature 10.',
  'xmg/bmstype':
      'BMS-Firmware: 0 original, 1 aktualisiert, 2 aktualisiert, aber SoC erreicht keine 100 Prozent.',
  'xmg/bmsval':
      "Numerische BMS-Version, wird zusammen mit dem BMS-Typ gesetzt. Ohne Eintrag verwendet das Modul 1; seine Webseite zeigt 0.",
  'xmg/vehtype':
      'Modellvariante: MG5 0 = 49 kWh, 1 = 57 kWh; MG4 0 = 51 kWh, 1 = 64 kWh, 2 = 77 kWh.',
  'xmg/vehval': 'Numerische Fahrzeugvariante, aus der Auswahl abgeleitet.',
  'xmg/bms.dod.lower':
      "Roher BMS-SoC-Wert (in Zehntelprozent), der als 0 Prozent gilt. Beim ZS EV aus dem BMS-Typ gesetzt; ein MG4 schreibt bei jedem Start 25.",
  'xmg/bms.dod.upper':
      "Roher BMS-SoC-Wert (in Zehntelprozent), der als 100 Prozent gilt. Beim ZS EV aus dem BMS-Typ gesetzt; ein MG4 schreibt bei jedem Start 930.",
  'xmg/polling.manual':
      "1 = das Fahrzeug nur abfragen, wenn die Abfrage manuell eingeschaltet wurde, 0 = automatisch. MG4 und MG5 setzen bei jedem Start 1.",
  'xmg/suffrange':
      "Bei dieser Reichweite benachrichtigen, in km oder Meilen je nach vehicle units.distance. 0 = aus.",
  'xmg/suffsoc': 'Bei diesem Ladezustand in Prozent benachrichtigen. 0 = aus.',

  'xmi': 'Mitsubishi i-MiEV, Peugeot iOn und Citroen C-Zero.',
  'xmi/oldheater':
      'Heizung der ersten Generation, verbaut bis einschließlich Baujahr 2011.',
  'xmi/newcell':
      'Batterie mit 80 Zellen, verbaut in Peugeot iOn und Citroen C-Zero, deren VIN mit VF beginnt und an achter Stelle ein Y hat.',

  'xnevo': 'NIU MQi GT EVO und GT 100.',
  'xnevo/rangeideal': 'Ideale Reichweite in km im Alltagsbetrieb, 10 bis 100.',
  'xnevo/cap_user@original':
      "Akkukapazität in Ah je Akku, 10 bis 200. Standard 26.",
  'xnevo/cap_user@fork':
      "Akkukapazität in Ah je Akku, 10 bis 200. 0 = die von den Akkus gemeldete Nennkapazität verwenden (26 Ah beim Originalakku).",
  'xnevo/soh_user@original':
      "Eigener Gesundheitszustand in Prozent, 30 bis 100. Standard 100.",
  'xnevo/soh_user@fork':
      "Eigener Gesundheitszustand in Prozent, 30 bis 100. 0 = den Wert des BMS verwenden.",
  'xnevo/gps_source':
      'Positionsquelle: modem (GPS des Moduls) oder can (Position vom Roller).',
  'xnevo/gpslog_interval':
      'Intervall in Sekunden für gepufferte GPS-Protokollsätze, 1 bis 3600. 0 = aus.',
  'xnevo/dash_send':
      'Heißeste Zelle jeder Batterie bei eingeschalteter Zündung in der Wetteransicht des Displays anzeigen. Benötigt eine gepatchte ECU-Firmware.',
  'xnevo/wx_send':
      'Wettervorhersage (Open-Meteo, über das Modem abgerufen) in der Wetteransicht des Displays anzeigen. Sendet die gerundete Position an einen Drittanbieter. Benötigt eine gepatchte ECU-Firmware.',
  'xnevo/dash_cycle':
      'Sekunden, die jede Ansicht auf dem Display gehalten wird, wenn Packtemperaturen und Vorhersage beide eingeschaltet sind, 2 bis 120.',
  'xnevo/wx_interval':
      'Minuten zwischen zwei Vorhersageabrufen, 10 bis 360. Das Verlassen des Vorhersagegebiets (20 km) zieht den nächsten vor.',
  'xnevo/wx_wind':
      'Böengeschwindigkeit in km/h, ab der das Starkwind-Symbol das Wettersymbol ersetzt, 20 bis 150. 0 = aus.',

  'xnl': 'Nissan Leaf und e-NV200.',
  'xnl/canwrite':
      'CAN-Schreibzugriff erlauben. Standheizung und ähnliche Funktionen hängen davon ab.',
  'xnl/modelyear':
      'Modelljahr. Bestimmt das CAN-Nachrichtenformat, das sich je Jahrgang leicht unterscheidet.',
  'xnl/ze1': 'ZE1-Modell. Nutzt eine andere CAN-Struktur als ZE0 und AZE0.',
  'xnl/cabintempoffset':
      'Korrekturwert in °C für den Innenraum-Temperatursensor.',
  'xnl/cfg_ev_request_port@original':
      "EGPIO-Port für die Anforderungsleitung der EV-Systemaktivierung. Ohne Eintrag Port 0, obwohl die Webseite des Moduls 1 anzeigt.",
  'xnl/cfg_ev_request_port@fork':
      "EGPIO-Port für die Anforderungsleitung der EV-Systemaktivierung. Standard 1.",
  'xnl/command.wakeup': 'Das Fahrzeug darf über CAN geweckt werden.',
  'xnl/autocharge': 'Laden automatisch starten, sobald das Kabel steckt.',
  'xnl/maxGids': 'Gids einer neuen Batterie, Basis der Kapazitätsberechnung.',
  'xnl/newCarAh': 'Kapazität einer neuen Batterie in Ah.',
  'xnl/whPerGid': 'Wattstunden pro Gid für die Energieberechnung.',
  'xnl/kmPerKWh':
      'Angenommener Verbrauch in km pro kWh für die Reichweitenschätzung.',
  'xnl/speeddivisor': 'Teiler für den rohen CAN-Geschwindigkeitswert.',
  'xnl/soc.newcar':
      'Ladezustand auf die Neuwagenkapazität beziehen statt auf die aktuelle.',
  'xnl/soc.newcar.capacity':
      'Neuwagenkapazität für die Ladezustandsberechnung verwenden.',
  'xnl/soh.newcar': 'Gesundheitszustand auf die Neuwagenkapazität beziehen.',
  'xnl/suffrange':
      'Bei dieser Reichweite in km benachrichtigen oder Laden beenden. 0 = aus.',
  'xnl/suffsoc':
      'Bei diesem Ladezustand in Prozent benachrichtigen oder Laden beenden. 0 = aus.',
  'xnl/suffrangecalc':
      'Für die Reichweitenprüfung verwendeter Wert: ideal oder est (geschätzt).',
  'xnl/rangedrop':
      'Benachrichtigen oder Laden erneut starten, wenn die Reichweite so viele km unter den Zielwert fällt. 0 = aus.',
  'xnl/socdrop':
      'Benachrichtigen oder Laden erneut starten, wenn der Ladezustand so viele Prozent unter den Zielwert fällt. 0 = aus.',
  'xnl/minrange':
      'Bei dieser Reichweite in km benachrichtigen oder Entladen beenden. 0 = aus.',
  'xnl/minsoc':
      'Bei diesem Ladezustand in Prozent benachrichtigen oder Entladen beenden. 0 = aus.',

  'xrt': 'Renault Twizy.',
  'xrt/canwrite':
      'CAN-Schreibzugriff erlauben. Alle Steuerfunktionen hängen davon ab.',
  'xrt/type': 'SEVCON-Reglertyp: SC80GB45 oder SC45GB80.',
  'xrt/autoreset':
      'SEVCON-Tuning darf durch dreimaliges Drücken von D-N-R in STOP zurückgesetzt werden.',
  'xrt/autopower':
      'Leistungsgrenze automatisch an den Batteriezustand anpassen.',
  'xrt/console': 'Eine SimpleConsole-Anzeige ist angeschlossen.',
  'xrt/kickdown': 'Kickdown-Funktion aktivieren.',
  'xrt/kd_threshold':
      'Kickdown-Empfindlichkeit. Kleinerer Wert = insgesamt empfindlicher.',
  'xrt/kd_compzero':
      'Kickdown-Kompensation. Kleinerer Wert = empfindlicher bei hoher Geschwindigkeit.',
  'xrt/cap_nom_ah': 'Nutzbare Kapazität einer neuen Batterie in Ah.',
  'xrt/cap_act_prc': 'Aktuelle Kapazität in Prozent der Nennkapazität.',
  'xrt/maxrange':
      'Reichweite in km, die Sie normalerweise bei 100 Prozent SoC und 20 °C erreichen.',
  'xrt/suffrange':
      'Bei dieser Reichweite in km benachrichtigen oder Laden beenden. 0 = aus.',
  'xrt/suffsoc':
      'Bei diesem Ladezustand in Prozent benachrichtigen oder Laden beenden. 0 = aus.',
  'xrt/chargemode': 'Standard-Lademodus. 0 = Standard.',
  'xrt/chargelevel': 'Standard-Ladeleistungsgrenze. 0 = keine Grenze.',
  'xrt/gpslogint':
      'Intervall in Sekunden für GPS-Protokollsätze während der Fahrt. 0 = aus.',
  'xrt/cell_volt_min': 'Als leer gewertete Zellspannung, Basis der SoC-Skala.',
  'xrt/cell_volt_max': 'Als voll gewertete Zellspannung, Basis der SoC-Skala.',
  'xrt/motor_rpm_rated':
      'Nenndrehzahl des Motors in min-1 für die Tuning-Profile.',
  'xrt/motor_trq_breakdown':
      'Kippmoment des Motors in Nm für die Tuning-Profile.',
  'xrt/profile_user': 'Aktuell gewähltes SEVCON-Tuning-Profil, 0 bis 3.',
  'xrt/profile_cfgmode':
      'Profil, auf das der Konfigurationsmodus wirkt. Von der Firmware verwaltet.',
  'xrt/profile_buttons':
      'Über die Konsolentasten erreichbare Profile, per Komma getrennt.',
  'xrt/aux_charger_port': 'EGPIO-Port, der das Zusatzladegerät schaltet.',
  'xrt/aux_fan_port': 'EGPIO-Port, der den Zusatzlüfter schaltet.',
  'xrt/lock_on':
      'Geschwindigkeitsbegrenzung in km/h bei verriegeltem Fahrzeug.',
  'xrt/valet_on': 'Kilometerstand, bei dem der Valet-Modus aktiviert wurde.',
  'xrt/dtc_autoreset': 'Gespeicherte Fehlercodes automatisch löschen.',

  'xrt32': 'Renault Twingo III Phase 2 (elektrisch).',
  'xrt32/suffrange':
      'Bei dieser Reichweite in km benachrichtigen oder Laden beenden. 0 = aus.',
  'xrt32/suffsoc':
      'Bei diesem Ladezustand in Prozent benachrichtigen oder Laden beenden. 0 = aus.',
  'xrt32/full.km':
      'Reichweite in km bei voller Ladung als Basis für die Idealreichweite, 126 WLTP oder 155 NEFZ.',
  'xrt32/cell_interval_drv':
      "Intervall in Sekunden für die Zellüberwachung während der Fahrt. Wird gespeichert, vom Twingo derzeit aber nicht verwendet.",
  'xrt32/cell_interval_chg':
      "Intervall in Sekunden für die Zellüberwachung während des Ladens. Wird gespeichert, vom Twingo derzeit aber nicht verwendet.",
  'xrt32/resettrip':
      'Fahrtzähler beim Ladebeginn zurücksetzen statt beim Fahrtbeginn.',
  'xrt32/resettotal':
      'Berechnete kWh pro 100 km beim Einschalten zurücksetzen. Schaltet sich danach selbst ab.',
  'xrt32/reset.notify':
      'Beim Zurücksetzen eine Benachrichtigung mit den Fahrtwerten senden.',
  'xrt32/extended.stats':
      'Erweiterte Statistik inklusive Wartungs- und Fahrtdaten anzeigen. Für die iOS-App nicht empfohlen.',
  'xrt32/12v.charge':
      'Die 12-V-Batterie laden, wenn ein Unterspannungsalarm auftritt.',
  'xrt32/modem.check': 'Modem neu starten, wenn die WLAN-Verbindung abbricht.',
  'xrt32/unlock.warning':
      'Warnen, wenn das Fahrzeug zehn Minuten unverriegelt geparkt steht.',
  'xrt32/door.warning':
      'Warnen, wenn das Fahrzeug zehn Minuten mit offenen Türen geparkt steht.',
  'xrt32/park.timeout':
      'Sekunden nach dem Parken, ab denen die Warnungen für unverriegeltes Fahrzeug und offene Türen greifen.',
  'xrt32/tpms.temp': 'Reifentemperaturen anzeigen.',
  'xrt32/led': 'Verbindungsstatus über die EGPIO-Status-LEDs anzeigen.',
  'xrt32/calc.adcfactor':
      'Den 12-V-ADC-Faktor automatisch aus dem CAN-Spannungswert neu berechnen.',
  'xrt32/adc.samples':
      'Anzahl der ADC-Messungen, die für die 12-V-Kalibrierung gemittelt werden.',
  'xrt32/climate.notify':
      'Benachrichtigung senden, wenn die Vorklimatisierung gestartet wurde.',
  'xrt32/precond.mode':
      'Vorklimatisierung: can (Fahrzeugklima), dieselheater (Standheizung) oder both (beides).',
  'xrt32/dieselheater.egpio': 'EGPIO-Port, der die Standheizung schaltet.',
  'xrt32/dieselheater.input.egpio':
      'EGPIO-Eingang für das Rückmeldesignal der Standheizung.',
  'xrt32/ignition.trigger':
      'Einen EGPIO-Port für eine Sekunde pulsen, fünf Sekunden nach dem Einschalten der Zündung.',
  'xrt32/ignition.egpio': 'EGPIO-Port für den Zündungsimpuls.',
  'xrt32/lock.byte': 'Rohe CAN-Befehlsbytes zum Verriegeln des Fahrzeugs.',
  'xrt32/unlock.byte': 'Rohe CAN-Befehlsbytes zum Entriegeln des Fahrzeugs.',
  'xrt32/indicator':
      "Nach einem Ver- oder Entriegelungsbefehl die Blinker aufleuchten lassen.",
  'xrt32/indicator.byte': "Rohe CAN-Anfragebytes (hex) für das Blinken.",

  'xrz': 'Renault Zoe Phase 1 und Kangoo Z.E.',
  'xrz/canwrite':
      'CAN-Schreibzugriff und OBD-Abfrage erlauben. Manche Funktionen hängen davon ab.',
  'xrz/vehicle.type': 'Fahrzeug: 0 Zoe R240 (Ph1), 1 Kangoo.',
  'xrz/battcapacity': 'Batteriekapazität in Wh.',
  'xrz/rangeideal': 'Ideale Reichweite in km bei voller Ladung.',
  'xrz/suffrange':
      'Bei dieser Reichweite in km benachrichtigen oder Laden beenden. 0 = aus.',
  'xrz/suffsoc':
      'Bei diesem Ladezustand in Prozent benachrichtigen oder Laden beenden. 0 = aus.',
  'xrz/enable_egpio':
      'EGPIO-Ports 3, 4 und 5 für Homelink 1 bis 3 nutzen statt für die Klimasteuerung.',
  'xrz/reset.trip.charge':
      'Fahrtzähler beim Ladebeginn zurücksetzen statt beim Fahrtbeginn.',

  'xrz2': 'Renault Zoe Phase 2.',
  'xrz2/vCanEnabled':
      'Der V-CAN-Bus ist angezapft und an CAN1 verdrahtet. Bei reinem OBD-Betrieb ausschalten.',
  'xrz2/battcapacity': 'Batteriekapazität in Wh.',
  'xrz2/rangeideal': 'Erwartete Reichweite in km bei voller Ladung.',
  'xrz2/UseBMScalculation@original':
      'Die pro Ladevorgang geladene sowie die auf einer Fahrt verbrauchte und rekuperierte Energie aus den BMS-Zählern übernehmen, statt sie im Modul aus Batteriespannung und -strom aufzusummieren.',
  'xrz2/UseBMScalculation@fork':
      'Die pro Ladevorgang geladene sowie die auf einer Fahrt verbrauchte und rekuperierte Energie aus den BMS-Zählern übernehmen, statt sie im Modul aus Batteriespannung und -strom aufzusummieren.',
  'xrz2/coming_home_enabled':
      'Scheinwerfer nach dem Verriegeln 30 Sekunden anlassen, wenn sie vorher an waren.',
  'xrz2/remote_climate_enabled':
      'Die Fernlicht-Taste der Funkfernbedienung stattdessen zum Starten der Klimatisierung nutzen.',
  'xrz2/alt_unlock_cmd':
      'Alternativen Entriegelungsbefehl nutzen, wenn das Fahrzeug auf den Standardbefehl nicht reagiert.',
  'xrz2/hfm.rke_code':
      'Kennung des Funkschlüssels, vom Modul aus der Entriegelungs- und Kofferraumtaste eines echten Schlüssels gelernt und in den Schlüsselbefehlen verwendet, die es selbst sendet (Ver-, Entriegeln, Licht). 0 = noch nicht gelernt: Dann gilt die bekannte Kennung der Fahrzeugvariante. Leeren, um sie neu lernen zu lassen.',
  'xrz2/pv_charge_notification':
      'PV-Modus: einzelne Lade-Start- und -Stopp-Meldungen unterdrücken und beim Abstecken eine Zusammenfassung senden.',
  'xrz2/dtc_autoscan':
      'Fehlercodes aller bekannten Steuergeräte 30 Sekunden nach Einschalten der Zündung und nach Ladestart auslesen. Neue bestätigte DTCs werden als Alarm gemeldet.',
  'xrz2/dtc_known':
      'Bereits gemeldete DTCs, vom Modul gepflegt („ECU:Code“, durch Leerzeichen getrennt). Leeren, damit alle aktuellen DTCs erneut gemeldet werden.',
  'xrz2/chargeport_egpio': 'EGPIO-Port, der die Ladeklappe öffnet.',
  'xrz2/chargeport_ignore_state':
      'Den gemeldeten Ladeklappenzustand ignorieren und den Befehl immer zulassen.',
  'xrz2/auto_12v_recharge_enabled':
      'DC/DC-Wandler automatisch starten, wenn die 12-V-Spannung bei verriegeltem, nicht ladendem Fahrzeug abfällt.',
  'xrz2/auto_12v_threshold':
      'Spannung, unter der die automatische 12-V-Nachladung startet.',
  'xrz2/dcdc_after_ignition_time':
      'Minuten, die der DC/DC-Wandler nach dem Ausschalten der Zündung weiterläuft. Schont die Schütze.',
  'xrz2/dcdc_soc_limit@original':
      "DC/DC-Wandler abschalten, wenn die Traktionsbatterie auf diesen Ladezustand fällt. Ohne Eintrag verwendet das Modul 50; seine Webseite zeigt 80.",
  'xrz2/dcdc_soc_limit@fork':
      'DC/DC-Wandler abschalten, wenn die Traktionsbatterie auf diesen Ladezustand fällt.',
  'xrz2/dcdc_time_limit':
      'DC/DC-Wandler nach so vielen Minuten abschalten. 0 = nur bei Erreichen der SoC-Grenze.',
  'xrz2/auto_ptc_enabled':
      'PTC-Heizer automatisch einschalten, wenn die Außentemperatur im eingestellten Bereich liegt.',
  'xrz2/auto_ptc_temp_min':
      'PTC-Heizer oberhalb dieser Außentemperatur in °C einschalten.',
  'xrz2/auto_ptc_temp_max':
      'PTC-Heizer unterhalb dieser Außentemperatur in °C einschalten.',
  'xrz2/ignition_trigger_enabled':
      'Einen EGPIO-Port für eine Sekunde pulsen, fünf Sekunden nach dem Einschalten der Zündung.',
  'xrz2/ignition_trigger_egpio': 'EGPIO-Port für den Zündungsimpuls.',
  'xrz2/awake_alert_time':
      "Minuten, die der V-CAN bei ausgeschalteter Zündung ohne Grund aktiv bleiben darf, bevor ein Alarm kommt (ein wach hängendes Steuergerät leert die 12-V-Batterie). 0 = aus, höchstens 240.",

  'xrk3': 'Renault Kangoo der 3. Generation, E-Tech Electric.',
  'xrk3/rangeideal': 'Erwartete Reichweite in km bei voller Ladung.',
  'xrk3/UseBMScalculation':
      'Die pro Ladevorgang geladene Energie aus dem BMS-Energiezähler übernehmen, statt sie im Modul aus Batteriespannung und -strom aufzusummieren.',
  'xrk3/hfm.rke_code':
      'Kennung des Funkschlüssels, vom Modul aus der Entriegelungs- und Kofferraumtaste eines echten Schlüssels gelernt und in den Schlüsselbefehlen verwendet, die es selbst sendet (Ver-, Entriegeln, Licht). 0 = noch nicht gelernt: Dann gilt die bekannte Kennung der Fahrzeugvariante. Leeren, um sie neu lernen zu lassen.',
  'xrk3/coming_home_enabled':
      'Nach dem Verriegeln die Scheinwerfer über die Lichtfunktion des Funkschlüssels für etwa 30 Sekunden einschalten, wenn beim Ausschalten der Zündung das Abblendlicht an war.',
  'xrk3/remote_climate_enabled':
      'Die Lichttaste der Funkfernbedienung stattdessen zum Starten der Klimatisierung nutzen. Ein erneuter Druck innerhalb von 30 Sekunden wird ignoriert.',
  'xrk3/pv_charge_notification':
      'PV-Modus: einzelne Lade-Start- und -Stopp-Meldungen unterdrücken und beim Abstecken eine Zusammenfassung senden.',
  'xrk3/dtc_autoscan':
      'Fehlercodes aller bekannten Steuergeräte 30 Sekunden nach Einschalten der Zündung und nach Ladestart auslesen. Neue bestätigte DTCs werden als Alarm gemeldet.',
  'xrk3/dtc_known':
      'Bereits gemeldete DTCs, vom Modul gepflegt („ECU:Code“, durch Leerzeichen getrennt). Leeren, damit alle aktuellen DTCs erneut gemeldet werden.',
  'xrk3/chargeport_egpio': 'EGPIO-Port, der die Ladeklappe öffnet.',
  'xrk3/chargeport_ignore_state':
      'Den gemeldeten Ladeklappenzustand ignorieren und den Befehl immer zulassen.',
  'xrk3/auto_12v_recharge_enabled':
      'DC/DC-Wandler automatisch starten, wenn die 12-V-Spannung bei ausgeschalteter Zündung abfällt, während weder geladen noch vorklimatisiert wird.',
  'xrk3/auto_12v_threshold':
      'Spannung, unter der die automatische 12-V-Nachladung startet, 11,0 bis 14,0.',
  'xrk3/dcdc_after_ignition_time':
      'Minuten, die der DC/DC-Wandler nach dem Ausschalten der Zündung weiterläuft, 0 bis 60. Schont die Schütze.',
  'xrk3/dcdc_soc_limit':
      'DC/DC-Wandler abschalten, wenn die Traktionsbatterie auf diesen Ladezustand fällt, 5 bis 100.',
  'xrk3/dcdc_time_limit':
      'DC/DC-Wandler nach so vielen Minuten abschalten. 0 = nur bei Erreichen der SoC-Grenze.',
  'xrk3/ignition_trigger_enabled':
      'Einen EGPIO-Port für eine Sekunde pulsen, fünf Sekunden nach dem Einschalten der Zündung.',
  'xrk3/ignition_trigger_egpio': 'EGPIO-Port für den Zündungsimpuls.',
  'xrk3/awake_alert_time':
      "Minuten, die der V-CAN bei ausgeschalteter Zündung ohne Grund aktiv bleiben darf, bevor ein Alarm kommt (ein wach hängendes Steuergerät leert die 12-V-Batterie). 0 = aus, höchstens 240.",

  'xse': 'Smart ED und Smart EQ (451 und 453).',
  'xse/canwrite':
      'CAN-Schreibzugriff und OBD-Abfrage erlauben. Manche Funktionen hängen davon ab.',
  'xse/rangeideal': 'Ideale Reichweite in km bei voller Ladung, 90 bis 200.',
  'xse/soc_rsoc':
      'Den echten Ladezustand anzeigen statt des im Fahrzeug angezeigten Werts.',
  'xse/suffrange':
      'Bei dieser Reichweite in km benachrichtigen oder Laden beenden. 0 = aus.',
  'xse/suffsoc':
      'Bei diesem Ladezustand in Prozent benachrichtigen oder Laden beenden. 0 = aus.',
  'xse/cell_interval_drv':
      'Intervall in Sekunden für die Zellüberwachung während der Fahrt. 0 = aus.',
  'xse/cell_interval_chg':
      'Intervall in Sekunden für die Zellüberwachung während des Ladens. 0 = aus.',
  'xse/cell_interval_awk':
      'Intervall in Sekunden für die Zellüberwachung im Wachzustand. Unter 30 Sekunden kann das Fahrzeug wach halten.',
  'xse/lockstate':
      'Verriegelungszustand auslesen. Nur nötig, wenn der externe Türstatus am Erweiterungsport hängt.',
  'xse/gpio_highlow':
      'EGPIO-Richtung umkehren (high nach low statt low nach high), für Ver- und Entriegeln.',
  'xse/doorlock.port': 'EGPIO-Port, der das Fahrzeug verriegelt.',
  'xse/doorunlock.port': 'EGPIO-Port, der das Fahrzeug entriegelt.',
  'xse/doorstatus.port': 'EGPIO-Eingang mit dem Verriegelungsstatus.',
  'xse/ignition.port': 'EGPIO-Port, der die Zündung schaltet.',
  'xse/egpio_timout': 'Minuten, die die Zündung eingeschaltet bleibt.',
  'xse/preclimatime': 'Dauer der Vorklimatisierung in Minuten.',
  'xse/autosetrecu': 'Umluft automatisch setzen. 0 = aus.',
  'xse/notify.trip':
      'Nach der Fahrt eine Benachrichtigung mit den Fahrtwerten senden.',
  'xse/reset.trip.charge':
      'Fahrtzähler beim Ladebeginn zurücksetzen statt beim Fahrtbeginn.',
  'xse/reboot':
      'Minuten ohne V2-Serververbindung, bis das Netzwerk neu gestartet wird. 0 = aus.',
  'xse/doreboot':
      'Löst einen Neustart des Moduls aus. Wird von der Firmware danach zurückgesetzt.',

  'xsq': 'smart EQ fortwo und forfour (453).',
  'xsq/canwrite':
      'CAN-Schreibzugriff jederzeit erlauben, nötig für OBD-Abfrage und Vorklimatisierung.',
  'xsq/canwrite.caron':
      'CAN-Schreibzugriff nur bei eingeschaltetem Fahrzeug erlauben.',
  'xsq/canwrite.caroff':
      'CAN-Schreibzugriff nur bei ausgeschaltetem Fahrzeug erlauben.',
  'xsq/canwrite.sleep': 'Abfrageliste leeren, während das Fahrzeug schläft.',
  'xsq/suffrange':
      'Bei dieser Reichweite in km benachrichtigen oder Laden beenden. 0 = aus.',
  'xsq/suffsoc':
      'Bei diesem Ladezustand in Prozent benachrichtigen oder Laden beenden. 0 = aus.',
  'xsq/full.km':
      'Reichweite in km bei voller Ladung als Basis für die Idealreichweite, 126 WLTP oder 155 NEFZ.',
  'xsq/bcvalue': 'Den über OBD gelesenen Wert kWh pro 100 km anzeigen.',
  'xsq/resettrip':
      'Fahrtzähler beim Ladebeginn zurücksetzen statt beim Fahrtbeginn.',
  'xsq/resettotal':
      'Berechnete kWh pro 100 km beim Einschalten zurücksetzen. Schaltet sich danach selbst ab.',
  'xsq/reset.notify':
      'Beim Zurücksetzen eine Benachrichtigung mit den Fahrtwerten senden.',
  'xsq/extended.stats':
      'Erweiterte Statistik inklusive Wartungs- und Fahrtdaten anzeigen. Für die iOS-App nicht empfohlen.',
  'xsq/12v.charge':
      'Die 12-V-Batterie bei Unterspannungsalarm über die Vorklimatisierung nachladen.',
  'xsq/rebootnw':
      'Minuten ohne Serververbindung, bis das Netzwerk neu gestartet wird. 0 = aus.',
  'xsq/led':
      'Status-LED an EGPIO 7 bis 9: rot kein Internet, blau Internet, grün V2 verbunden.',
  'xsq/unlock.warning':
      'Warnen, wenn das Fahrzeug zehn Minuten unverriegelt geparkt steht.',
  'xsq/door.warning':
      'Warnen, wenn das Fahrzeug zehn Minuten mit offenen Türen geparkt steht.',
  'xsq/park.timeout':
      'Sekunden nach dem Parken, ab denen die Warnungen für unverriegeltes Fahrzeug und offene Türen greifen.',
  'xsq/indicator':
      "Beim Ver- und Entriegeln aus der Ferne die Blinker aufleuchten lassen. xsq preset entfernt diese Einstellung und schaltet es damit ab.",
  'xsq/gps.log':
      'Während der Fahrt GPS-Verlaufsdaten senden, damit Verbindungslücken nachgetragen werden können.',
  'xsq/service.time':
      'Tage bis zum nächsten Service. -1 = unbekannt, wird aus dem Fahrzeug gelesen.',
  'xsq/calc.adcfactor':
      'Den 12-V-ADC-Faktor einmal pro DC/DC-Ladung aus dem CAN-Spannungswert neu berechnen.',
  'xsq/bms.alert.above.cycles':
      "Einen BMS-Alarm auslösen, sobald das HV-Schütz so oft geschaltet hat. Nach jedem Alarm erhöht das Modul die Schwelle selbst.",
  'xsq/bms.contactor.1h.limit':
      'Maximale Schützschaltungen pro Stunde, bevor ein Alarm ausgelöst wird.',
  'xsq/tpms.temp': 'Reifentemperaturen anzeigen.',
  'xsq/tpms.alert.enable': 'Alarme bei zu niedrigem und zu hohem Reifendruck.',
  'xsq/tpms.front.pressure': 'Solldruck der Vorderreifen in kPa.',
  'xsq/tpms.rear.pressure': 'Solldruck der Hinterreifen in kPa.',
  'xsq/tpms.value.warn':
      'Abweichung vom Solldruck in kPa, die eine Warnung auslöst.',
  'xsq/tpms.value.alert':
      'Abweichung vom Solldruck in kPa, die einen Alarm auslöst.',
  'xsq/obdii.743': 'Steuergerät 743 abfragen, z. B. Wartungsdaten.',
  'xsq/obdii.745': 'Steuergerät 745 abfragen, z. B. den Verriegelungszustand.',
  'xsq/obdii.745.tpms':
      'Vollständige TPMS-Daten abfragen (Druck, Temperatur, Alarm). Aus = nur Druck.',
  'xsq/obdii.79b':
      'Steuergerät 79b abfragen, z. B. den Zustand der Hochvoltbatterie.',
  'xsq/obdii.79b.cell':
      'Den BMS-Zellmonitor abfragen (Spannungen, Temperaturen, Widerstände).',
  'xsq/obdii.7e4': 'Steuergerät 7e4 abfragen, z. B. ob der Ladestecker steckt.',
  'xsq/obdii.7e4.dcdc': 'Werte des DC/DC-Wandlers abfragen.',
  'xsq/cfg.preset.ver':
      'Status: Version der zuletzt angewendeten Konfigurationsvorlage, vom Modul gesetzt.',
  'xsq/12v.trickle.time':
      "Minuten, die eine 12-V-Erhaltungsladung läuft. 5 bis 30.",
  'xsq/12v.trickle.park.days':
      "Tage geparkt bis zu einer geplanten 12-V-Erhaltungsladung. 0 = aus.",
  'xsq/12v.trickle.park.time':
      "Ortszeit (HH:MM) der geplanten 12-V-Erhaltungsladung.",
  'xsq/12v.trickle.park.duration':
      "Minuten, die die geplante 12-V-Erhaltungsladung läuft. 5 bis 30.",
  'xsq/charge12v.threshold':
      "Eingabe der Seite zur Erhaltungsladung: setzt vehicle 12v.alert auf 12v.ref minus diese Spannung. Allein geschrieben bewirkt es nichts.",
  'xsq/dcdc.log':
      "Beim Laden jede Minute ein Protokoll des DC-DC-Wandlers als Datenbenachrichtigung senden.",
  'xsq/calc.adcfactor.base':
      "Welcher der berechneten 12-V-ADC-Faktoren gilt (Index; 2 = getrimmter Mittelwert).",
  'xsq/canwrite.alert':
      "Sperrt alle CAN-Schreiboptionen nach einem unerwarteten Sprung der HV-Schützzyklen; das Modul setzt es bei einem solchen Sprung selbst. Aus hebt die Sperre auf.",
  'xsq/12v.trickle.charging':
      "12-V-Spannung, unter der eine Erhaltungsladung beginnt.",

  'xtr': 'Tesla Roadster.',
  'xtr/cooldown.current': 'Ladestrom in A während der Batteriekühlung.',
  'xtr/cooldown.templimit':
      'Batterietemperatur in °C, bei der die Kühlung endet.',
  'xtr/cooldown.timelimit': 'Maximale Kühldauer in Minuten.',
  'xtr/digital.speedo': 'Digitale Geschwindigkeitsanzeige im Display zeigen.',
  'xtr/digital.speedo.reps':
      'Anzahl der Wiederholungen je Anzeige-Frame der Digitalanzeige.',
  'xtr/protect.lock':
      'Befehle ablehnen, die das Fahrzeug während der Fahrt entriegeln könnten.',

  'xvu': 'VW e-Up, Skoda Citigo-e iV und SEAT Mii electric.',
  'xvu/canwrite':
      'CAN-Schreibzugriff erlauben. OBD-Abfrage und Klimasteuerung hängen davon ab. Entspricht App-Feature 15.',
  'xvu/modelyear':
      'Modelljahr. Setzt Parameter, die sich bei Fahrzeugen vor 2020 unterscheiden, z. B. die Batteriekapazität.',
  'xvu/con_obd': 'CAN1 ist am OBD2-Anschluss angeschlossen.',
  'xvu/con_t26':
      'CAN3 ist am T26A-Stecker unter dem Beifahrersitz angeschlossen.',
  'xvu/cc_onbat':
      'Klimatisierung im Batteriebetrieb erlauben. Entspricht App-Feature 22.',
  'xvu/cc_temp': 'Solltemperatur im Innenraum in °C für die Klimatisierung.',
  'xvu/chg_climit':
      'Im Fahrzeug gesetzte Ladestromgrenze in A. Die Ladeinfrastruktur kann sie weiter senken.',
  'xvu/chg_soclimit':
      'Ladegrenze in Prozent, wenn kein Ladetimer verfügbar ist.',
  'xvu/chg_autostop':
      'Laden automatisch beenden, wenn die Ladegrenze erreicht ist.',
  'xvu/chg_workaround':
      'Behelfslösung für Fahrzeuge aktivieren, die das Laden nach einem Aufwachen abbrechen.',
  'xvu/ctp.maxpower':
      'Ladeleistungsgrenze in kW für die Restladezeit-Schätzung. 0 = keine Grenze.',
  'xvu/bat.soh.source':
      'Quelle des Gesundheitszustands: vw (offizieller Wert über OBD), charge (Ladekapazität) oder range (Reichweitenschätzung).',
  'xvu/bms.autoreset':
      'Zellstatistik automatisch zu Beginn jedes Ladevorgangs zurücksetzen.',
  'xvu/cell_interval_drv':
      'Intervall in Sekunden für die Zellüberwachung während der Fahrt. 0 = aus.',
  'xvu/cell_interval_chg':
      'Intervall in Sekunden für die Zellüberwachung während des Ladens. 0 = aus.',
  'xvu/cell_interval_awk':
      'Intervall in Sekunden für die Zellüberwachung im Wachzustand. Unter 30 Sekunden kann das Fahrzeug wach halten.',
  'xvu/dc_interval':
      'Intervall in Sekunden für die Abfrage beim DC-Laden. 0 = Ladeintervall verwenden.',
  'xvu/notify.charge.start.delay':
      'Sekunden nach Ladebeginn bis zur Benachrichtigung, damit die Ladeart bekannt ist.',
  'xvu/serv_warn_days': 'So viele Tage vor dem nächsten Service warnen.',
  'xvu/serv_warn_range': 'So viele km vor dem nächsten Service warnen.',
  'xvu/tpms_warn': 'Reifendruckabweichung in kPa, die eine Warnung auslöst.',
  'xvu/tpms_alert': 'Reifendruckabweichung in kPa, die einen Alarm auslöst.',
  'xvu/log.socmon.storetime':
      'Tage, die Protokollsätze des Ladezustandsmonitors behalten werden. 0 = nicht protokollieren.',
  'xvu/log.chargecap.storetime':
      'Tage, die Protokollsätze der Ladekapazität behalten werden. 0 = nicht protokollieren.',
  'xvu/log.chargecap.cpstep':
      'Schrittweite in Prozent Ladung zwischen zwei Ladekapazitäts-Protokollsätzen.',
  'xvu/log.chargecap.minvalid':
      'Mindest-Ladespannung in V, damit ein Ladekapazitätssatz als gültig zählt.',

  'xte': 'Toyota-e-TNGA-Plattform: Toyota bZ4X und Subaru Solterra.',
  'xte/tpms.pressure.warn':
      'Reifendruck in kPa, unterhalb dessen eine Warnung ausgelöst wird.',
  'xte/tpms.pressure.alert':
      'Reifendruck in kPa, unterhalb dessen ein Alarm ausgelöst wird.',
  'xte/tpms.temp.warn':
      'Reifentemperatur in °C, oberhalb derer eine Warnung ausgelöst wird.',
  'xte/tpms.temp.alert':
      'Reifentemperatur in °C, oberhalb derer ein Alarm ausgelöst wird.',
  'xte/bat.nominal.ah':
      'Nennkapazität des Akkus in Ah für den Gesundheitszustand (SoH). 0 = automatisch, nur für den 96-Zellen-Akku bekannt.',
  'xte/bat.nominal.volt':
      'Nennspannung des Akkus in V. 0 = automatisch, nur für den 96-Zellen-Akku bekannt.',

  'xvc': 'VW Crafter (ab 2017, Verbrennungsmotor).',
  'xvc/tank.capacity':
      'Tankvolumen in Litern, um den Füllstand in Liter umzurechnen.',
  'xvc/probe.interval':
      'Sekunden zwischen Kontrollabfragen bei ausgeschaltetem Fahrzeug. Kürzere Abstände belasten die 12-V-Batterie stärker. 0 = aus.',
  'xvc/probe.idle':
      "Sekunden zwischen Kontrollabfragen, sobald das Fahrzeug probe.idle.after Minuten aus ist.",
  'xvc/probe.idle.after':
      "Minuten nach dem Ausschalten, bis die Kontrollabfrage auf probe.idle verlangsamt. 0 = nie verlangsamen.",

  'xvg': 'VW e-Golf.',

  'xji': 'Jaguar I-Pace.',
};
