## 2.4.3

### Neu

- PyOVMS-Konfiguration: Bei einem E-Mail-Empfänger steht jetzt, wenn die Adresse noch nicht bestätigt ist. Der Server schickt neuen Adressen erst eine E-Mail mit einem Link und sendet Benachrichtigungen, sobald dieser bestätigt ist; den Link kannst du dort auch erneut senden. Benötigt einen OVMS-Server ab 2.8.0.

### Behoben

- Befehle: Tasten, Sprachassistent und Kurzbefehle melden nur noch dann Erfolg, wenn der Befehl wirklich gesendet wurde. Lehnt das Modul einen Befehl ab oder antwortet es nicht, etwa beim Verriegeln mit falscher PIN, zeigt die App das jetzt an. Die PIN kommt auch bei Kurzbefehlen für Verriegeln, Entriegeln und Valet beim Modul an.
- Mehrere Fahrzeuge: Nach einem Fahrzeugwechsel konnten eine offene Modulseite, der Klimaplan oder ein wartender Befehl noch das falsche Fahrzeug treffen. Das ist behoben.
- Reifen- und Akkuwarnungen der höchsten Stufe erschienen nicht als Alarm.
- Verbindung: stabiler nach abgebrochenen Verbindungsversuchen und bei schnellem Fahrzeugwechsel. Ohne Netz bleiben die letzten Werte sichtbar, falsche Zugangsdaten werden als solche gemeldet, und ein V2-Server, der nicht antwortet, hält die App nicht mehr dauerhaft auf „Verbinde“.
- Modulkonfiguration: Eine Einstellung gilt erst als gespeichert, wenn das Modul genau das bestätigt. Umlaute und Sonderzeichen kommen unverändert an. Verweigert das Modul das Auslesen, erscheinen keine Standardwerte mehr.
- Firmware-Update: Verliert das Handy kurz vor Schluss das Netz, wird das Update nicht mehr als erfolgreich gemeldet.
- Widgets: „Zuletzt aktualisiert“ zeigt das Alter der Fahrzeugdaten statt „Gerade eben“. Wird der Startbildschirm wiederhergestellt, behalten sie Fahrzeug und Einstellungen.
- Kleines Widget: Es passt sich jetzt an die Höhe seines Platzes auf dem Startbildschirm an. In einer einzigen Rasterzeile bleiben Temperatur und Kilometerstand sichtbar, statt abgeschnitten zu werden, und mit mehr Platz wird die Anzeige größer.
- Gelöschte Fahrzeuge hinterlassen keine Widget-Daten mehr, und dieses Gerät erhält für sie keine Push-Nachrichten mehr.
- Wischen zwischen den Bereichen: Schnelle und leicht schräge Wische werden zuverlässig erkannt, auch über dem Fahrzeugbild.
- Layout-Editor: Zurücksetzen und Importieren fragen vorher nach.
- Verlauf und Fahrten: Gewählte Kurven bleiben nach einem Ladefehler erhalten, Statistiken stimmen auch über die Zeitumstellung, und Punkte ohne Koordinaten verzerren die Route nicht mehr.
- Sicherheit: Der API-Schlüssel bleibt bei Weiterleitungen auf deinem Server, und SIM-PINs sowie Schlüssel in Kartenadressen stehen nicht mehr im Protokoll.

## 2.4.2

### Neu

- Zwischen den Bereichen wischen: Auf dem Handy wechselst du mit einem Wisch nach links oder rechts zum nächsten oder vorherigen Bereich. Die Karte und das vergrößerte Fahrzeugbild behalten das Wischen für sich – dort wechselst du wie bisher über die Leiste unten.

### Behoben

- Modulkonfiguration: Seiten wie „Mobilfunk“ zeigten über die Serververbindung mitunter alle Werte als Standard an, obwohl das Modul die geänderten Werte gespeichert hatte. Das Modul lehnt eine Anfrage ab, wenn es gerade zu viele gleichzeitig bearbeitet; die App fragt jetzt erneut, statt die Ablehnung als „nichts gespeichert“ zu lesen.

## 2.4.1

### Neu

- Verlauf: Bis zu vier Kurven lassen sich übereinanderlegen, jede in einer eigenen Farbe – etwa Ladezustand und Außentemperatur. Kurven mit unterschiedlicher Einheit bekommen je eine eigene Skala, die erste links, die zweite rechts; tippe in das Diagramm für die genauen Werte. Deine Auswahl bleibt gespeichert und ist Teil der Konfigurationssicherung.
- Verlauf: Neben einem Tag bis einem Jahr gibt es jetzt „3 Stunden“ und einen eigenen Zeitraum mit frei gewähltem Beginn und Ende.
- Verlauf: Die Kurven sind jetzt glatt statt treppenförmig – ein Wert gilt weiterhin, bis ein neuer kommt, nur die Übergänge sind gerundet. Mit zwei Fingern zoomst du in den Zeitraum hinein und verschiebst ihn; ein Knopf oben rechts zeigt wieder alles. Hältst du das Handy quer, füllt das Diagramm den ganzen Bildschirm.
- Die Dashboard-Tasten bearbeitest du jetzt auch unter Einstellungen → Dashboard-Felder → Tasten – alles, was das Dashboard betrifft, an einer Stelle. Die Einstellungssuche findet sie dort. Unter Fahrzeugbefehle öffnet die Taste weiterhin denselben Editor.
- Kompaktere Kopfzeile: Titelleiste und Verbindungszeile darunter brauchen weniger Höhe, damit mehr Platz für das Dashboard und die übrigen Seiten bleibt. Die Verbindungszeile hat jetzt immer dieselbe Höhe, auch beim Verbinden.
- Modulkonfiguration: Ein WLAN-Netz kann jetzt offen sein (ohne Passwort) und eine eigene MAC-Adresse bekommen. Neu sind außerdem „Mobilfunk bevorzugen, solange das Fahrzeug an ist“ und – mit aktueller Original-Firmware – „Online nur mit Serververbindung“, die WLAN-abhängigen Abschaltungen der Energieverwaltung und das periodische Energiesparen für lange stehende Fahrzeuge.
- Modulkonfiguration: Neue Seiten für den V2-Server (für die klassischen OVMS-Apps), den Webserver des Moduls, Pushover-Benachrichtigungen mit Testnachricht und das Modulpasswort – ändert die App es, nutzt sie das neue gleich für die Direktverbindung und auf Wunsch auch für den Access Point. Mit aktueller Original-Firmware lassen sich Uhrzeit und Zeitzone aus dem Mobilfunknetz übernehmen.
- Konfigurationseditor: Beschreibungen für die 12-V-Erhaltungsladung des smart EQ und die neuen V2-Server-Einstellungen.

### Behoben

- WLAN-Einstellungen des Moduls: Zusatzeinträge eines Netzes (feste IP, eigene MAC) erschienen als eigene Netze in der Liste und blieben beim Löschen des Netzes zurück.
- Energieverwaltung: „Abschalten nach 12-V-Alarm“ wird bei aktueller Original-Firmware nicht mehr angeboten – dort liest diese Einstellung nichts mehr.
- Konfigurationseditor: Zwei Twingo-Einstellungen, die das Modul beim Start löscht, werden nicht mehr angeboten; beim smart EQ stimmt der Standard für den Netzwerk-Neustart jetzt (20 statt 30 Minuten), und die Beschreibung der Reifenkorrektur des V2-Servers für eine ältere App sagt jetzt, was sie tut.

## 2.4.0

### Neu

- Verlauf: Unter „Mehr“ zeigt die App den Verlauf der wichtigsten Werte deines Fahrzeugs – Ladezustand, Reichweite, Akkugesundheit, Spannungen, Temperaturen, Kilometerstand und mehr – über Zeiträume von einem Tag bis zu einem Jahr. Eine Lücke in der Linie bedeutet, dass das Fahrzeug in dieser Zeit nicht erreichbar war. Benötigt einen OVMS-Server, der den Verlauf aufzeichnet; eingeschaltet wird er pro Fahrzeug in den Einstellungen unter „PyOVMS-Konfiguration“.
- Fahrzeugstatus-Karte neu aufgebaut (Einstellungen → Dashboard-Felder → Fahrzeugstatus): Über dem Ladebalken stehen drei feste Plätze, darunter Zeilen, die du selbst anlegst – ziehe einen Wert auf einen Platz, in eine Zeile oder auf das + für eine neue Zeile. Werte über dem Balken sind ab Werk so groß wie der Ladezustand.
- Der Ladezustand ist jetzt ein Wert wie jeder andere: Du kannst ihn verschieben, in der Größe ändern, nur in bestimmten Zuständen zeigen oder entfernen. Er bringt das Zustandssymbol der Karte mit. Deine bisherige Karte behält ihn dort, wo er stand.
- Der Ladebalken kann eine beliebige Metrik zeigen, mit eigenem Minimum und Maximum – tippe im Editor auf den Balken.

### Behoben

- Das Dashboard springt nicht mehr: Kam ein Wert auf der Fahrzeugstatus-Karte hinzu oder fiel weg, etwa der Ladeverlust beim Laden, brach die Zeile um, und alles darunter verschob sich. Jeder Wert hat jetzt seinen festen Platz; einer ohne Wert lässt ihn frei, und ein zu langer Wert wird verkleinert oder gekürzt statt umbrochen.

## 2.3.11

### Neu

- Entwickleroptionen: Der Entwicklermodus zeichnet ein Diagnoseprotokoll auf, das du ansehen und für eine Fehlermeldung teilen kannst.
- Modulkonfiguration: Modem-Baudrate und Rückfall auf die vorherige Firmware nach einem missglückten Update einstellbar (aktuelle Firmware).
- Firmware-Update: Lehnt das Modul ein Image ab, nennt die App jetzt den Grund.

### Behoben

- Direkte WLAN-Verbindung: Lieferte das Modul einen ungültigen Messwert, fehlten ganze Gruppen von Werten, etwa Außen- und Innentemperatur oder das Licht.
- Die direkte WLAN-Verbindung bekam keine Live-Daten, wenn am Modul ein Passwort gesetzt war.

## 2.3.10

### Behoben

- Das Fahrzeugsymbol fehlte manchmal auf der Karte – auf der Kartenseite ebenso wie auf der Karte, die von einem Ladepunkt aus geöffnet wird, vor allem bei einem parkenden Fahrzeug. Es erscheint jetzt zuverlässig, ebenso die Ladepunkte.
- Lange Einträge in Auswahlfeldern laufen nicht mehr über den Rand hinaus, etwa beim Wechseln des WLAN-Modus in der Modulkonfiguration oder bei der Serverauswahl. Ein zu langer Text wird jetzt mit „…“ gekürzt.

## 2.3.9

### Neu

- Hast du mehrere Fahrzeuge gespeichert, wechselst du sie jetzt überall per Wischgeste: Der Name in der Titelzeile reagiert auf jedem Tab, der ihn zeigt – Fahrzeug, Karte und Mehr –, nicht mehr nur auf dem Dashboard.
- Aufgeräumte Titelzeile: Sie zeigt nur noch Glocke, Fahrzeugname und höchstens eine Taste des jeweiligen Tabs, und der Name steht auf jedem Tab genau in der Mitte. Gewechselt wird per Wischen über den Namen. Aktualisiert wird durch Herunterziehen der Seite, jetzt auch auf dem Fahrzeug-Tab. Die direkte WLAN-Verbindung erreichst du über das WLAN-Symbol in der Verbindungszeile, auf jeder Seite.
- Beim ersten Start bietet die App eine kurze Tour durch ihre fünf Seiten an. Lehnst du ab, bleiben auch die übrigen Hinweise aus, bis du sie in den Einstellungen wieder einschaltest.

### Behoben

- Alle Zugangsdaten liegen jetzt im sicheren Speicher des Geräts: Modulpasswort, WLAN-Passphrase, Fahrzeugpasswörter und API-Schlüssel. Eine Konfigurationssicherung nimmt sie nicht mehr mit. Befehlsverknüpfungen sind außerdem signiert und führen nur noch den Befehl aus, für den sie erstellt wurden, und ein Fahrzeuglink wechselt ausschließlich zu einem Fahrzeug, das du bereits gespeichert hast.
- Rund um das Modul: Verweigert es den Neustart, sagt die App das und bietet ihn erneut an. Eine Aktualisierung überschreibt keine Werte mehr, die du gerade geschrieben hast. Und die WLAN-Einstellungen weisen dich sofort darauf hin, wenn Netzwerkname oder Passwort zu lang sind.
- Die Verbindung zum Modul hält besser: Eine abgebrochene Verbindung wird sauber beendet, die App verbindet sich zuverlässiger neu, und doppelte Benachrichtigungen bleiben aus.
- Kleinere Korrekturen: Ein Widget, das dem gewählten Fahrzeug folgt, zeigt nach einem Wechsel sofort die richtigen Werte. Eine Dashboard- oder Layoutänderung, die sich nicht speichern lässt, verschwindet nicht mehr stillschweigend. Und lässt sich ein Offline-Kartenarchiv nicht öffnen, erscheint die Standardkarte statt einer leeren.

## 2.3.8

### Behoben

- Nach einem Fahrzeugwechsel zeigte die Statuszeile manchmal „Veraltete Daten“, obwohl das gewählte Fahrzeug normal erreichbar war. Live-Daten eines anderen Fahrzeugs beeinflussen die Anzeige nicht mehr.
- Auf manchen Geräten fand die Karte die eigene Position nicht: Nach der Standortfreigabe drehte sich der Ladekreis endlos. Standortverfolgung und Navigation funktionieren wieder.

## 2.3.7

### Neu

- Mit mehreren Fahrzeugen wechselst du auf dem Dashboard das Fahrzeug, indem du auf seinem Namen in der Titelzeile nach links oder rechts wischst. Punkte unter dem Namen zeigen, welches Fahrzeug gerade gewählt ist.

### Behoben

- Ein Tipp auf ein Homescreen-Widget öffnet die App, ohne die Ansicht neu aufzubauen – auch wenn das Fahrzeug schon angezeigt wird. Geöffnete Tabs behalten ihren Zustand.

## 2.3.6

### Neu

- Ein Balken zeigt den Fortschritt beim Laden von Logdateien vom Modul.
- Beim Verbinden mit dem WLAN des Moduls zählt die Statuszeile die Sekunden mit.
- Der Konfigurationseditor kennt den Renault Kangoo 3 E-Tech und weitere Einstellungen der Zoe Ph2.

### Behoben

- Die Verbindung mit dem WLAN des Moduls blieb manchmal hängen, bis die App neu gestartet wurde.
- Live-Daten erscheinen nach dem Verbinden schneller.
- Fahrzeugliste und Benachrichtigungen gehen nicht mehr verloren, und schnelles Wechseln zwischen Fahrzeugen bringt keine Werte mehr durcheinander.
- Bricht die direkte Verbindung zum Modul ab, verbindet sich die App neu, statt alte Werte zu zeigen.
- „Zertifikatsfehler ignorieren“ gilt jetzt in der ganzen App.
- Weniger Akkuverbrauch.
- Moduleinrichtung: Mobilfunk bleibt wählbar, auch wenn das Modul nicht antwortet.
- Verknüpfungen starten die App nicht mehr neu, wenn sie schon läuft.
- Kann die App nicht starten, zeigt sie eine Fehlerseite mit „Erneut versuchen“, statt hängen zu bleiben.

## 2.3.5

### Neu

- **Anpassbare Homescreen-Widgets**: Jedes Widget hat jetzt eigene Einstellungen – festgelegt beim Platzieren und später änderbar, indem du das Widget bearbeitest. Wähle, welche drei Werte es zeigt (Reichweite, Zeit bis voll, Akku-, Innenraum- oder Außentemperatur, Ladeleistung, Kilometerstand, 12-V-Batterie, Türen, Ladelimit), sein Design (dunkel, hell, wie das System oder wie das Design der App), eine Akzentfarbe (nach Ladestand, die der App, die des Fahrzeugs oder eine eigene), wie der Ladestand dargestellt wird (Bogen, Ring, Balken oder nur die Zahl), geschätzte oder ideale Reichweite und was ein Tipp öffnet (Übersicht, Fahrzeug, Karte, Laden, Akku, Klimaplaner, Fahrten oder Ladevorgänge). Dazu kommen neue Widget-Größen.
- **Dashboard-Tasten im Raster**: Jede der zehn Tasten hat jetzt einen festen Platz im 2×5-Raster – ein leerer Platz bleibt leer, statt dass die Nachbarn aufrücken. Halte eine Taste gedrückt und ziehe sie auf einen anderen Platz, um sie zu verschieben oder zwei Tasten zu tauschen; lässt du sie an Ort und Stelle los, wählst du wie bisher einen anderen Befehl. Wer die Lücken nicht mag, schaltet in der Dashboard-Konfiguration *Tasten gleichmäßig verteilen* ein: Dann teilen sich die Tasten einer Reihe die Breite.
- **Ansichten auf Tasten**: Jede Ansicht aus *Mehr* – Zeitleiste, Fahrten, Ladevorgänge, Klimaplaner, Konsole, Modulkonfiguration und alle anderen – lässt sich auf eine Dashboard-Taste legen und öffnet sich dann mit einem Tipp, auch ohne Verbindung zum Fahrzeug.
- **Vorklimatisieren und 12-V-Boostern in der Zeitleiste**: Mit einem aktuellen PyOVMS-Server erscheinen Vorklimatisierungen und das Nachladen der 12-V-Batterie über den DC/DC-Wandler als eigene Einträge in der Standzeit, in der sie stattfanden – mit Innenraumtemperatur, 12-V-Spannung und dem, was sie den Fahrakku gekostet haben. Hat eine Vorklimatisierung zugleich die 12-V-Batterie geladen, steht beides in einem Eintrag, jedes in seiner eigenen Zeile. Erkannt wird das über die Standardmetriken des Moduls, also für jede Fahrzeugintegration, die sie meldet. Über die Filter oben lassen sich Fahrten, Ladevorgänge und diese Ereignisse einzeln ausblenden.
- **Ladeorte auf der Karte**: *Ladepunkte anzeigen* fasst die Ladevorgänge jetzt nach Orten zusammen. Rausgezoomt werden nahe Orte zu einem Sammelmarker mit der Zahl der Ladevorgänge, ein Tipp darauf zoomt hinein, bis sie sich trennen; Marker liegen nicht mehr übereinander. Schnelllader (DC) sind orange mit Blitz, AC-Ladeorte blau, die Zahl im Abzeichen nennt die Ladevorgänge dort. Ein Tipp auf einen Ort zeigt Anzahl, geladene Energie, Höchstleistung und alle Ladevorgänge dort.
- **Mehr Werte für die Dashboard-Karten**: Die Detailfelder bieten jetzt alle Standardmetriken des Moduls an – auch Zellspannungen und -temperaturen sowie Modul-, Netzwerk- und Serverstatus – und unter *Fahrzeugspezifisch* die Metriken, die die Integration deines Fahrzeugs meldet. Einer selbst hinzugefügten Metrik gibst du unter ihrem Pfad einen Kurznamen, eine Einheit und ein Symbol; auf der Fahrzeugstatus-Karte steht sie ohne Kurznamen so kompakt wie die übrigen Werte. Die Felder werden pro Fahrzeug gespeichert – eingestellt werden die des gerade gewählten.
- **Fahrzeugstatus-Karte nach Wunsch**: Die Karte mit dem Ladezustand trägt keine Überschrift mehr, das Symbol steht jetzt direkt vor dem Ladezustand. Unter Dashboard-Felder → *Fahrzeugstatus* bearbeitest du die Karte selbst, genau so, wie das Dashboard sie zeigt: Füge Werte hinzu – Reichweite, Temperatur, Leistung, Ladeverlust, Ladezeiten oder jede andere Metrik, auch die fahrzeugspezifischen –, tippe einen an, um ihn klein, mittel oder groß zu machen, neben den Ladezustand oder unter den Balken zu stellen und festzulegen, wann er erscheint: geparkt, beim Fahren, beim Laden oder beim Einspeisen. Halte einen Wert gedrückt, um ihn an einen anderen Platz zu ziehen. Ein Tipp auf den Ladezustand legt seine Größe und sein Symbol fest. Jedes Fahrzeug hat seine eigene Karte – bearbeitet wird die des gewählten Fahrzeugs. Der Knopf für die Ladevorgänge ist von der Karte verschwunden; lege *Ladevorgänge* stattdessen auf einen Dashboard-Knopf.
- **Dashboard-Felder zurücksetzen**: Jeder Tab der Dashboard-Felder hat einen Knopf, der ihn für das gewählte Fahrzeug auf den Standard zurücksetzt.
- **Fahrzeug-PIN bei der Moduleinrichtung**: Der Einrichtungsassistent fragt jetzt nach der PIN, die das Modul zum Ver- und Entriegeln und für den Valet-Modus verlangt. Ohne sie lehnte ein neu eingerichtetes Modul diese Befehle ab.

### Behoben

- **Dashboard-Felder verschieben**: Beim Verschieben eines Felds schiebt sich kein weißer Balken mehr von unten ins Bild – das Feld schwebt als Karte unter dem Finger.
- **Standort eines Ladevorgangs**: Die Ladestelle ist auf der Karte jetzt eine Stecknadel, die über ihrem Punkt steht – steht das Auto noch dort, verdecken sich die beiden Symbole nicht mehr.
- **Ladekurve**: Die Temperaturskala unter der Ladekurve zeigt jetzt drei runde Werte – die Zahlen am oberen und unteren Rand liegen nicht mehr übereinander.
- **Fahrten und Ladevorgänge scrollen flüssig**: Die nächste Seite wird jetzt schon geladen, bevor das Ende der Liste erreicht ist – statt dass die Liste unten anhält und auf einen Ladekreis wartet. Kann eine Seite nicht geladen werden, steht unter der Liste ein Knopf zum erneuten Versuch.
- **Karte auf dem Tablet**: Der Fahrten-Knopf auf der Karte schließt die Fahrtenliste neben der Karte wieder, statt sie erneut zu öffnen.

## 2.3.4

### Neu

- **Zeitleiste** (Mehr → Zeitleiste): Fahrten und Ladevorgänge zusammen in einer Liste, nach Datum sortiert und nach Tagen gegliedert. Fahrten zeigen ihre Kartenvorschau, Ladevorgänge die geladene Energie und den SoC-Gewinn; dazwischen steht, wie lange das Fahrzeug geparkt war und was der Akku in der Zeit verloren hat. Eine laufende Fahrt steht oben, ein Eintrag lässt sich mit einem Wisch nach links löschen.

### Behoben

- **Ladevorgänge**: Ein Ladevorgang, dessen Start-SoC der Server nicht aufgezeichnet hat, erscheint nicht mehr als Ladung ab 0 %. Ein Ladevorgang, der gerade aufgezeichnet wird, lässt sich nicht mehr wegwischen, denn das Löschen beendete seine Aufzeichnung. Ein Ladevorgang, der unter seinem Start-SoC endet, zeigt den Verlust als „−2,0 %“ statt „+-2,0 %“.
- **Fahrten und Ladevorgänge**: Ein Eintrag, der schon anderswo gelöscht wurde – in der Zeitleiste oder auf einem anderen Gerät –, kommt beim Wischen nicht mehr mit einer Fehlermeldung zurück. Die Liste der Ladevorgänge zeigt keinen Eintrag mehr doppelt, wenn beim Blättern ein neuer Ladevorgang beginnt, und „Läuft“ steht nur noch bei einem Ladevorgang, der gerade aufgezeichnet wird.
- **Fahrten**: Die Kartenvorschauen laden jetzt auch auf einem selbst gehosteten Server mit selbstsigniertem Zertifikat, und *Map-Cache leeren* löscht sie mit.

## 2.3.3

### Neu

- **Laufende Fahrten** stehen jetzt über der Fahrtenliste – mit Strecke, Dauer und Verbrauch bis jetzt; die Detailansicht zeigt den bisherigen Weg und aktualisiert sich selbst.
- **Mobilfunk** (Mehr → Modulkonfiguration): SIM-PIN, APN, DNS, Netztyp, GPS und GPS beim Parken lassen sich jetzt in der App einstellen, statt nur im Parameter-Editor. Eine korrigierte PIN hebt die Sperre nach einer falschen auf. Auf Firmware, die sie unterstützt, kommen IP-Version und Firewall dazu. GPS und Uhrzeit per GPS stehen außerdem unter **Autostart** neben dem Modem.
- **Energieverwaltung** und – beim smart EQ und Think City – die **Zuordnung der Reifendrucksensoren** auf der Fahrzeugseite; **Diebstahl- und Valet-Alarm** bei den Benachrichtigungen; die **Uhrzeit des automatischen Updates** auf der Firmware-Seite; erweiterte Optionen der Server-Verbindung.
- Der Einrichtungsassistent schaltet auf einem Modul mit Modem **GPS** und die **Uhrzeit per GPS** ein.
- Der **Parameter-Editor** kennt die Einstellungen von Toyota bZ4X/Subaru Solterra, mehr Einstellungen von smart EQ, Twingo 3, Volt/Ampera und MG und hat korrigierte Standardwerte für die Server-Intervalle.

### Behoben

- Das Home-Widget wurde bei einem Schwung eintreffender Werte – etwa direkt nach dem Verbinden – mehrfach hintereinander mit derselben Anzeige neu geschrieben. Das verbrauchte das tägliche Aktualisierungs-Kontingent des Systems, sodass das Widget danach stehen blieb.
- Die Firmware-Seite konnte als Standard einen Update-Server nennen, den das Modul gar nicht nutzt; jetzt zeigt sie den Standard des Moduls selbst, etwa `api.openvehicles.com`.
- Der Parameter-Editor konnte einen Standardwert einer anderen Firmware eintragen – etwa 120 s Keepalive statt 1740 s. Die Standardwerte folgen jetzt der Firmware des Moduls; ist deren Version noch nicht bekannt, fragt die App das Modul. Einstellungen, die die Firmware des Moduls nicht liest, sind gekennzeichnet.
- Das Hochladen der Firmware vom Telefon wird auf Firmware, die es nicht annehmen kann, nicht mehr angeboten – dort blieb es bisher hängen; die Seite erklärt stattdessen, warum es fehlt.
- Ein Fahrzeugwechsel leerte die Benachrichtigungsliste – endgültig. Jetzt bleibt sie erhalten: Sie zeigt die Benachrichtigungen aller Fahrzeuge, jede mit dem Namen ihres Fahrzeugs, und lässt sich nach Fahrzeug filtern. Push-Nachrichten, die bei geschlossener App oder im Hintergrund eintreffen, erscheinen jetzt ebenfalls darin.

## 2.3.2

### Neu

- **Live-Log** (Mehr → Modulkonfiguration, verbunden mit dem WLAN des Moduls): das Protokoll des Moduls, während es entsteht — mit Filter, Pause und einem Knopf, der es auf dem Handy speichert oder teilt. Zum Eingrenzen eines Problems direkt am Auto. Die App zeichnet ab dem Verbinden auf, sodass auch da ist, was kurz vor dem Öffnen der Seite passiert ist.

### Behoben

- Ein erfolgreiches Firmware-Update wurde manchmal als fehlgeschlagen gemeldet, während das Modul bereits mit der neuen Version neu startete.

## 2.3.1

### Neu

- **Das Modul aus der App einrichten** (Mehr → Modulkonfiguration). Wofür bisher die Konsole oder die Weboberfläche des Moduls nötig war, gibt es jetzt als Einstellungsseiten in der App: WLAN, Zeitzone, was beim Start läuft, Fahrzeugtyp und PIN, Serververbindung, Benachrichtigungen und Protokolle. Jede Einstellung erklärt, was sie tut, und zeigt den Werkswert.
- **WLAN**: sehen, wie das Modul verbunden ist, den Modus wechseln, die bekannten Netzwerke und den eigenen Hotspot des Moduls verwalten.
- **Zeit & Zeitzone**: die Zeitzone des Moduls nach Region wählen, damit Protokolle und Benachrichtigungen die richtige Uhrzeit tragen.
- **Orte**: die Orte anlegen und bearbeiten, die das Modul erkennt — zuhause, Arbeit, die Ladesäule — und was passieren soll, wenn das Auto ankommt oder wegfährt.
- **Diagnose**: Neustarts und Abstürze, Netzwerk- und Mobilfunkstatus, SD-Karte — mit den passenden Aktionen direkt daneben.
- **Firmware-Update** aus der App: nach einer neuen Version suchen, mit Fortschrittsanzeige installieren, zwischen dem stabilen und dem Edge-Kanal wählen und bei Bedarf zur vorherigen Version zurück. Mit dem WLAN des Moduls verbunden lässt sich auch eine Firmware-Datei vom Handy aus installieren.
- **Protokolldateien**: festlegen, wie viel das Modul protokolliert, und das Protokoll auf seiner SD-Karte behalten. Mit dem WLAN des Moduls verbunden lassen sich die Protokolldateien ansehen, filtern, herunterladen und löschen.
- Die Liste **aller Konfigurationsparameter** findet sich jetzt unter Modulkonfiguration.
- **Layout-Editor**: ein optionales Raster — in den Werkzeugen einschalten, und verschobene Elemente rasten mit ihrer Mitte bündig ein.
- **Aufgeräumte Karte und Editor**: Die Tasten über der Karte und über dem Fahrzeug klappen zu einer einzigen Taste zusammen und blenden sich ein, wenn du sie brauchst; nach dem Gebrauch klappen sie von selbst wieder weg.
- Kurze Einführungen beim ersten Öffnen der neuen Seiten.

### Behoben

- Die App startet spürbar schneller; die Karte lädt danach und öffnet trotzdem auf dem Fahrzeug.
- Die gefahrene Strecke wird auch aufgezeichnet, während die Karte nicht offen ist, und eine lange Strecke bremst die Karte nicht mehr.
- Die Karte blieb nach dem Start manchmal auf der Weltansicht stehen.

## 2.3.0

### Neu

- **Einfachere Ersteinrichtung**: Die App fragt, ob du schon ein Konto hast, und kümmert sich um den Rest.
- **Einstiegshilfe** in der App (Einstellungen → Support), Schritt für Schritt, mit dem Button für jeden Schritt an Ort und Stelle.
- **Sichern und Wiederherstellen**: alle Einstellungen und die eigenen Fahrzeugbilder als Datei speichern, die du aufbewahren oder weitergeben kannst.
- **Cloud-Sicherung** der Einstellungen auf deinem OVMS-Server, wenn er das unterstützt (PyOVMS 2.4 oder neuer) — auf Wunsch automatisch, sobald sich etwas ändert. Nach der Anmeldung auf einem neuen Handy bietet die App die Wiederherstellung an.
- **Unterstützung für ältere OVMS-Server**, die das ursprüngliche V2-Protokoll verwenden.
- **Favoriten** auf der Konsolenseite, mit einem Tipp erreichbar.
- **Dein Fahrzeug auf der Karte**: Symbol und Farbe der Markierung wählen.
- **Kurze Einführungen** beim ersten Öffnen einer Seite, die zeigen, was leicht zu übersehen ist.
- Werte werden nicht mehr mit mehr Nachkommastellen angezeigt, als das Auto meldet.
- Mehr bekannte Einstellungen für den NIU GT Evo und den Renault Zoe (2. Generation).

### Behoben

- Anmeldung ohne Passwort auf neueren OVMS-Servern (PyOVMS 2.2 oder neuer).
- Die Eingabe des Zwei-Faktor-Codes lief zu früh ab.
- Absturz nach dem Wiederherstellen einer Sicherung.
- Startbildschirm-Widgets nach dem Wiederherstellen einer Sicherung.
- Die meisten Fehlermeldungen sind jetzt übersetzt.
