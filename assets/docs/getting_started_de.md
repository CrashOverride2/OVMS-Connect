# Vom Karton bis zur App

Diese Anleitung führt einmal durch: neues OVMS-Modul, Telefon, fertige
Verbindung. Rechne mit etwa zehn Minuten. Du brauchst weder Vorwissen noch
einen Computer — was sonst abgetippt werden müsste, erzeugt und schreibt die
App selbst.

> **Welcher Weg ist meiner?** Mit einem Konto auf dem PyOVMS-Server Turboserv
> (`turboserv.0-c.de`), vorhanden oder gleich angelegt, sind die fünf Schritte
> unten der ganze Weg. Betreibst du einen eigenen MQTT-Broker oder einen
> OVMS-V2-Server, verbindet sich die App damit unter *Anderer Server*, und das
> Modul richtest du über seine eigene Weboberfläche ein — siehe *Wenn du es
> lieber von Hand machst* am Ende.

## Was du brauchst

- Ein OVMS-Modul im Werkszustand (V3.3 oder Lilygo)
- Dein Telefon mit dieser App
- Name und Passwort deines Heim-WLANs, das bis zum Stellplatz reicht — oder
  eine SIM-Karte, wenn dein Modul ein Mobilfunkmodem hat

## 1. Konto anlegen

[[anchor:register]]

Lege auf Turboserv ein Konto an und bestätige die E-Mail. Dabei vergibst du
das **Konto-Passwort**, deinen Zugang zum Server in dieser App und im Browser.

[[action:register]]

> **Mach das in deinem normalen Netz.** Die Registrierung braucht Internet.
> Um das WLAN des Moduls kümmert sich später die App — und nur sie nutzt es,
> dein Telefon behält seine Verbindung.

## 2. In der App anmelden

[[anchor:login]]

Melde dich mit demselben Konto an. Die App holt sich ihren Zugang dabei
selbst: Du musst keinen Schlüssel kopieren und nichts doppelt tippen.

[[action:login]]

Hat das Konto noch kein Fahrzeug, führt die App direkt weiter zur Einrichtung
des Moduls. Bau es vorher ein, wie in Schritt 3 beschrieben.

## 3. Modul einbauen

Hat dein Modul Mobilfunk, leg zuerst die SIM-Karte ein. Steck das Modul dann in
den OBD-Anschluss. Er sitzt fast immer im Fußraum der Fahrerseite, unter dem
Lenkrad.

Das Modul startet von selbst und öffnet nach etwa einer Minute ein eigenes
WLAN.

## 4. Modul einrichten

[[anchor:setup]]

Jetzt übernimmt der Assistent. Du gibst dem Fahrzeug einen Namen, und er legt
es auf dem Server an.

[[action:setup]]

Danach verbindet sich die App mit dem WLAN des Moduls — du bestätigst nur die
Rückfrage deines Telefons. Klappt das nicht, zeigt der Assistent die
Zugangsdaten an und du verbindest dich von Hand: Netzwerk `OVMS`, Passwort
`OVMSinit`. Das sind die Werkseinstellungen der Firmware.

Dann fragt der Assistent vier Dinge:

- **Das Fahrzeug.** Die Liste der Fahrzeugtypen kommt aus dem Modul selbst und
  hängt von seiner Firmware ab. Such nach Name oder Kürzel. Fehlt dein Auto,
  wähle *Nicht in der Liste*. Einheiten und Zeitzone übernimmt der Assistent
  von App und Telefon.
- **Wie das Modul online geht.** SIM-Karte, Heim-WLAN oder beides. Dein
  Heim-WLAN kannst du suchen lassen. Für die SIM brauchst du den **APN** deines
  Anbieters; leer gelassen wird „internet“ gesetzt, was zu den meisten normalen
  Karten passt. Eine IoT- oder Geschäftskarte hat meist einen eigenen.
- **Das Modulpasswort.** Es steht schon im Feld. Speichere es und setz den
  Haken bei *Ich habe das Passwort gespeichert*.
- **Die Fahrzeug-PIN.** Mindestens vier Ziffern, die du selbst wählst. Das
  Modul verlangt sie zum Ver- und Entriegeln und für den Valet-Modus.

Mit *Modul konfigurieren* schreibt der Assistent alles ins Modul; eine
Fortschrittsanzeige läuft mit. Danach startet das Modul neu und verbindet sich
über dein Heim-WLAN oder die SIM-Karte.

> Ab dem Neustart heißt das WLAN des Moduls wie die Kennung deines Fahrzeugs
> und nutzt das Modulpasswort. Die App trägt beides für dich ein, sodass du
> dich später auch ohne Netz direkt mit dem Auto verbinden kannst.

## 5. Hat es geklappt?

Rechne nach dem Neustart mit ein bis zwei Minuten, bis das Auto sich meldet. An
drei Stellen siehst du, wie weit es gekommen ist:

1. **In der App**: Das Fahrzeug erscheint und zeigt einen Ladestand. Dann ist
   alles in Ordnung.
2. **Auf der Weboberfläche des Servers** (`turboserv.0-c.de`): Das Fahrzeug
   steht dort auf `Online (V3)`. Steht es auf `Offline`, kommt das Modul nicht
   bis zum Server — meist liegt es am WLAN.
3. **Im Modul selbst** (`http://192.168.4.1`, Benutzer `admin`): Ist es mit dem
   Internet verbunden, aber der Server sieht es nicht, stimmen meist die
   Zugangsdaten nicht.

## Wenn etwas klemmt

- **Der Assistent findet das Modul nicht.** Meist startet es noch — gib ihm
  eine Minute und versuch es erneut. Wurde es schon einmal eingerichtet, heißt
  sein Netz nicht mehr `OVMS`: Öffne *Modul war schon eingerichtet? Netzwerk
  eingeben* und trag sein jetziges Netz und Passwort ein.
- **Das Modul verlangt beim Einrichten sein Passwort.** Dann wurde es schon
  einmal konfiguriert. Gib das vorhandene Modulpasswort ein, oder wähle *Auf
  Werkseinstellungen zurücksetzen*. Das löscht seine gesamte Konfiguration und
  ist bei einem gebrauchten Modul die bessere Wahl.
- **Das Telefon fragt nach der Erlaubnis für das lokale Netzwerk.** Erteile
  sie — ohne sie verwirft das System die Anfragen der App wortlos, und das
  Modul wirkt tot. Einmal abgelehnt, holst du es nach: auf Android unter
  *Einstellungen → Apps → OVMS Connect → Berechtigungen*, auf iOS unter
  *Einstellungen → Datenschutz & Sicherheit → Lokales Netzwerk*.
- **Das Modul-WLAN erscheint nicht.** Warte etwa eine Minute. Manche Fahrzeuge
  schalten den OBD-Anschluss stromlos, wenn sie länger stehen — öffne eine Tür
  oder schalte kurz die Zündung ein.
- **Das Fahrzeug bleibt offline.** Prüfe, ob dein WLAN dort ankommt, wo das
  Auto steht. Das ist der häufigste Grund.
- **WLAN oder SIM später ändern.** Das geht unter *Mehr → Modulkonfiguration*,
  auf den Seiten *WLAN* und *Mobilfunk*.

## Die Passwörter im Überblick

Mehrere Passwörter tauchen gleichzeitig auf und sind leicht zu verwechseln:

- **Konto-Passwort** — dein Zugang zum Server, in dieser App und im Browser. Du
  vergibst es bei der Registrierung.
- **Modulpasswort** — schützt die Weboberfläche des Moduls. Die App schlägt
  eines vor und schreibt es hinein; **dieses musst du aufbewahren.**
- **Fahrzeug-PIN** — verlangt das Modul zum Ver- und Entriegeln und für den
  Valet-Modus. Die App fragt jedes Mal danach und speichert sie nicht;
  **merk sie dir.**
- **Heim-WLAN-Passwort** — kennst du bereits.
- **Server-Passwort des Moduls** — erzeugt die App und trägt es auf beiden
  Seiten ein. Du brauchst es nicht.

> Ein neues Modul hat **kein** Modulpasswort. Bis eines gesetzt ist, kann jeder
> in Funkreichweite seine Weboberfläche öffnen — und darüber das Auto steuern.
> Der Assistent setzt deshalb eines.

## Wenn du es lieber von Hand machst

Das Modul bringt einen eigenen Einrichtungsassistenten mit
(`http://192.168.4.1`, Benutzer `admin`, Passwort zunächst leer). Er führt
durch Modulpasswort, WLAN und Firmware-Update.

Zwei Dinge sind dabei wichtig:

- Sein Schritt 4 richtet **Server V2** ein. Der hier beschriebene Weg läuft
  über **Server V3 (MQTT)** — den musst du danach unter
  *Config → Server V3 (MQTT)* von Hand nachtragen, sonst bleibt die App leer.
  Die App kann auch direkt mit einem V2-Server sprechen. Das ist ein eigener
  Servertyp: Du wählst ihn unter *Konfig → Serververbindung → Anderer Server*,
  und er braucht keinen der Schritte oben.
- Schalte beim Anmelden am Modul den Passwortmanager ab. Manche Browser
  tragen dort die Fahrzeugkennung als Benutzernamen ein; richtig ist `admin`.

Die passenden Werte für Turboserv erzeugt der *Fahrzeug hinzufügen*-Assistent
auf `turboserv.0-c.de`.
