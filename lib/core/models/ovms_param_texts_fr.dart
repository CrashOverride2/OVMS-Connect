// French descriptions for the OVMS config parameter catalog.
// Ids: "<param>" for a namespace, "<param>/<key>" for a single instance.

const Map<String, String> ovmsParamTextsFr = {
  'auto':
      "Auto-initialisation. Définit les composants démarrés à la mise sous tension.",
  'auto/init':
      "Niveau d’auto-initialisation : complet, minimal (réseau de base seulement) ou désactivé (accès USB seulement).",
  'auto/vehicle.type':
      "Code du type de véhicule dont le pilote est chargé au démarrage (par ex. VWUP, RT, NEVO, MGEV).",
  'auto/wifi.mode':
      "Mode WiFi au démarrage : point d’accès, client, les deux ou arrêt.",
  'auto/wifi.ssid.ap': "SSID du point d’accès à créer. Par défaut OVMS.",
  'auto/wifi.ssid.client':
      "SSID auquel se connecter en mode client. Vide = rechercher tout réseau connu.",
  'auto/modem': "Démarrer le modem cellulaire au démarrage.",
  'auto/server.v2': "Se connecter au serveur V2 au démarrage.",
  'auto/server.v3': "Se connecter au serveur MQTT V3 au démarrage.",
  'auto/ota': "Activer la vérification automatique des mises à jour.",
  'auto/scripting': "Démarrer le moteur JavaScript (Duktape) au démarrage.",
  'auto/dbc':
      "Charger la prise en charge DBC (base de données CAN) au démarrage.",
  'auto/egpio': "Activer les GPIO étendus (MAX7317) au démarrage.",
  'auto/ext12v': "Activer l’alimentation externe 12 V au démarrage.",
  'auto/swcan': "Démarrer l’adaptateur CAN monofilaire (SWCAN) au démarrage.",
  'auto/obd2ecu':
      "Démarrer l’émulation de calculateur OBD2 sur ce bus (can1 à can4). Vide = désactivé.",

  'vehicle': "Identité du véhicule, unités, surveillance et réglages d’alarme.",
  'vehicle/id':
      "Identifiant du véhicule utilisé dans les sujets MQTT et l’enregistrement serveur. Lettres, chiffres et tiret.",
  'vehicle/name': "Nom affiché de la voiture. Optionnel.",
  'vehicle/timezone':
      "Fuseau horaire au format POSIX TZ, par ex. CET-1CEST,M3.5.0,M10.5.0/3.",
  'vehicle/timezone_region':
      "Région horaire choisie dans l’interface web, par ex. Europe/Paris.",
  'vehicle/units.distance': "Unité de distance : km ou miles.",
  'vehicle/units.distanceshort': "Unité de distance courte : meters ou feet.",
  'vehicle/units.speed': "Unité de vitesse : kmph, miph, mps ou ftps.",
  'vehicle/units.accel': "Unité d’accélération : kmphps ou miphps.",
  'vehicle/units.accelshort': "Unité d’accélération courte : mpss ou ftpss.",
  'vehicle/units.power': "Unité de puissance : kw ou watts.",
  'vehicle/units.energy': "Unité d’énergie : kwh, watthours ou megajoules.",
  'vehicle/units.consumption':
      "Unité de consommation : whpkm, whpmi, kwhp100km, kmpkwh ou mipkwh.",
  'vehicle/units.temp': "Unité de température : celcius ou fahrenheit.",
  'vehicle/units.pressure': "Unité de pression : kpa, pa, psi ou bar.",
  'vehicle/units.signal': "Unité de niveau de signal : dbm ou sq.",
  'vehicle/units.ratio': "Unité de proportion : percent ou permille.",
  'vehicle/units.charge': "Unité de charge : amphours ou kilocoulombs.",
  'vehicle/canwrite':
      "Autoriser l’écriture sur le bus CAN. Toutes les commandes à distance en dépendent. Équivaut à la fonction 15 de l’application.",
  'vehicle/carbits':
      "Masque de bits des options propres au véhicule. Équivaut à la fonction 14 de l’application.",
  'vehicle/can.autooff':
      "Couper automatiquement les émetteurs-récepteurs CAN pendant le sommeil de la voiture.",
  'vehicle/stream':
      "Envoyer une position au serveur V2 toutes les n secondes en roulant. 0 = utiliser l’intervalle du serveur.",
  'vehicle/minsoc':
      "Alerter lorsque l’état de charge descend sous ce pourcentage. 0 = désactivé.",
  'vehicle/climate.precondition':
      "Autoriser le déclenchement à distance du préconditionnement.",
  'vehicle/dbc.can1': "Fichier DBC chargé pour le bus CAN 1.",
  'vehicle/dbc.can2': "Fichier DBC chargé pour le bus CAN 2.",
  'vehicle/dbc.can3': "Fichier DBC chargé pour le bus CAN 3.",
  'vehicle/12v.ref':
      "Tension de référence d’une batterie 12 V saine, base des alertes.",
  'vehicle/12v.alert':
      "Chute de tension sous la référence qui déclenche une alerte 12 V.",
  'vehicle/12v.shutdown':
      "Éteindre le module si la tension 12 V reste sous cette valeur. 0 = désactivé.",
  'vehicle/12v.shutdown_delay':
      "Minutes pendant lesquelles la tension doit rester basse avant l’extinction.",
  'vehicle/12v.wakeup':
      "Redémarrer le module lorsque la tension 12 V repasse au-dessus de cette valeur. 0 = désactivé.",
  'vehicle/12v.wakeup_interval':
      "Minutes entre deux contrôles 12 V pendant que le module est éteint.",
  'vehicle/accel.smoothing':
      "Facteur de lissage des mesures d’accélération. Plus élevé = plus lisse.",
  'vehicle/batpwr.smoothing':
      "Facteur de lissage de la puissance batterie. Plus élevé = plus lisse.",
  'vehicle/bms.alerts.enabled':
      "Envoyer des notifications pour les écarts de cellules (avertissement et alerte).",
  'vehicle/bms.dev.voltage.warn':
      "Écart de tension de cellule en millivolts déclenchant un avertissement.",
  'vehicle/bms.dev.voltage.alert':
      "Écart de tension de cellule en millivolts déclenchant une alerte.",
  'vehicle/bms.dev.voltage.maxgrad':
      "Variation maximale plausible de tension de cellule en millivolts. Les sauts plus grands sont ignorés.",
  'vehicle/bms.dev.voltage.maxsddev':
      "Écart type maximal accepté des tensions de cellules en millivolts.",
  'vehicle/bms.dev.temp.warn':
      "Écart de température de cellule en degrés déclenchant un avertissement.",
  'vehicle/bms.dev.temp.alert':
      "Écart de température de cellule en degrés déclenchant une alerte.",
  'vehicle/bms.log.voltage.interval':
      "Intervalle en secondes pour journaliser les tensions de cellules. 0 = désactivé.",
  'vehicle/bms.log.temp.interval':
      "Intervalle en secondes pour journaliser les températures de cellules. 0 = désactivé.",
  'vehicle/brakelight.enable':
      "Piloter un feu stop supplémentaire via un port EGPIO lors de la récupération.",
  'vehicle/brakelight.port': "Port EGPIO auquel le feu stop est raccordé.",
  'vehicle/brakelight.on':
      "Décélération en mètres par seconde carrée qui allume le feu stop.",
  'vehicle/brakelight.off':
      "Décélération en mètres par seconde carrée qui éteint le feu stop.",
  'vehicle/brakelight.basepwr':
      "Puissance de récupération de base en kW retirée avant l’évaluation des seuils.",
  'vehicle/brakelight.ignftbrk':
      "Ignorer le signal de pédale de frein et n’utiliser que la décélération.",
  'vehicle/gps.sq.good':
      "Qualité du signal GPS en pourcentage considérée bonne.",
  'vehicle/gps.sq.bad':
      "Qualité du signal GPS en pourcentage considérée mauvaise.",
  'vehicle/flatbed.alarmdistance':
      "Distance en mètres dont la voiture garée peut être déplacée avant l’alarme de remorquage.",
  'vehicle/flatbed.alarminterval':
      "Minutes entre deux alarmes de remorquage répétées.",
  'vehicle/flatbed.simcombugdistance':
      "Les sauts de position supérieurs à cette distance en mètres sont écartés comme défauts du GPS modem.",
  'vehicle/valet.alarmdistance':
      "Distance en mètres autorisée en mode valet avant l’alarme. 0 = désactivé.",
  'vehicle/valet.alarminterval': "Minutes entre deux alarmes valet répétées.",
  'vehicle/tpms.alerts.enabled':
      "Envoyer des notifications pour les alertes de pression et de température des pneus.",
  'vehicle/tpms.fl': "Position du capteur affectée à la roue avant gauche.",
  'vehicle/tpms.fr': "Position du capteur affectée à la roue avant droite.",
  'vehicle/tpms.rl': "Position du capteur affectée à la roue arrière gauche.",
  'vehicle/tpms.rr': "Position du capteur affectée à la roue arrière droite.",

  'server.v3':
      "Connexion MQTT (V3). La liaison moderne vers l’application et le cloud.",
  'server.v3/server': "Nom d’hôte ou adresse IP du broker MQTT.",
  'server.v3/user': "Nom d’utilisateur du broker MQTT.",
  'server.v3/port': "Port du broker MQTT. Vide = 1883, ou 8883 avec TLS.",
  'server.v3/tls': "Chiffrer la connexion MQTT avec TLS.",
  'server.v3/clientid':
      "Identifiant client MQTT. Dérivé de l’identifiant du véhicule si vide.",
  'server.v3/topic.prefix':
      "Remplacer le préfixe des sujets. Par défaut ovms/utilisateur/idvehicule.",
  'server.v3/updatetime.connected@original':
      "Secondes entre deux mises à jour des mesures tant qu’un client est abonné. 10 par défaut.",
  'server.v3/updatetime.connected@fork':
      "Secondes entre deux mises à jour des mesures tant qu’un client est abonné. 3 par défaut.",
  'server.v3/updatetime.idle':
      "Secondes entre deux mises à jour des mesures quand la voiture est au repos.",
  'server.v3/updatetime.on':
      "Secondes entre deux mises à jour des mesures quand la voiture est allumée.",
  'server.v3/updatetime.charging':
      "Secondes entre deux mises à jour des mesures pendant la charge.",
  'server.v3/updatetime.awake':
      "Secondes entre deux mises à jour des mesures quand la voiture est éveillée mais éteinte.",
  'server.v3/updatetime.sendall':
      "Secondes entre deux envois complets de toutes les mesures. L’interface web du module accepte 60 ou plus.",
  'server.v3/updatetime.keepalive@original':
      "Intervalle keepalive MQTT en secondes. Doit rester sous le délai du broker. 1740 par défaut.",
  'server.v3/updatetime.keepalive@fork':
      "Intervalle keepalive MQTT en secondes. Doit rester sous le délai du broker. 120 par défaut, entre 60 et 65535.",
  'server.v3/updatetime.probe@original':
      "Secondes sans données du broker avant qu’un ping vérifie la liaison ; sans réponse, la connexion est rétablie. Seulement tant que liveness.enabled est activé. 60 par défaut, au moins 10.",
  'server.v3/updatetime.probe@fork':
      "Secondes sans données du broker avant qu’un ping vérifie la liaison ; sans réponse, la connexion est rétablie. Toujours actif. 0 = suivre le keepalive, sinon au moins 30.",
  'server.v3/conn.jitter.max':
      "Jusqu’à ce nombre de secondes aléatoires avant de se connecter, pour que de nombreux modules ne se reconnectent pas en même temps. 5 par défaut, 0 = aucun.",
  'server.v3/conn.stable_wait':
      "Secondes pendant lesquelles le réseau doit être établi avant la première connexion. 10 par défaut, au moins 3.",
  'server.v3/liveness.enabled':
      "Envoyer un ping au broker après updatetime.probe secondes de silence et rétablir la connexion sans réponse. Non par défaut.",
  'server.v3/updatetime.immediately':
      "Publier les mesures de metrics.include.immediately sans attendre l’intervalle.",
  'server.v3/updatetime.priority':
      "Publier les mesures de metrics.priority sur un intervalle raccourci.",
  'server.v3/metrics.include':
      "Ne publier que ces mesures. Un nom ou préfixe par ligne. Vide = tout publier.",
  'server.v3/metrics.exclude':
      "Ne jamais publier ces mesures. Un nom ou préfixe par ligne.",
  'server.v3/metrics.include.immediately':
      "Mesures publiées dès qu’elles changent.",
  'server.v3/metrics.exclude.immediately':
      "Mesures exclues de la publication immédiate.",
  'server.v3/metrics.priority':
      "Mesures publiées sur l’intervalle prioritaire raccourci.",
  'server.v3/queue.modified':
      "Nombre maximal de mesures modifiées publiées par seconde.",
  'server.v3/queue.sendall':
      "Nombre maximal de mesures publiées par seconde lors d’un envoi complet.",
  'server.v3/retain.depth.limit':
      "Limiter la profondeur de rétention afin que le broker ne stocke pas d’arbres de mesures profonds.",
  'server.v3/events.legacy_topic':
      "Publier aussi les événements sur l’ancien sujet, pour les clients plus anciens.",
  'server.v3/conn.retry.min':
      "Secondes avant la première tentative de reconnexion après la fermeture de la connexion. Double à chaque échec.",
  'server.v3/conn.retry.max':
      "Limite supérieure en secondes du délai croissant entre les reconnexions.",

  'server.v2': "Connexion à l’ancien serveur V2 (protocole OVMS classique).",
  'server.v2/server': "Nom d’hôte ou adresse IP du serveur V2.",
  'server.v2/port': "Port du serveur V2. Par défaut 6867.",
  'server.v2/tls': "Chiffrer la connexion V2 avec TLS.",
  'server.v2/paranoid':
      "Mode paranoïaque : chiffrer les données de bout en bout pour que le serveur ne puisse pas les lire.",
  'server.v2/password': "Mot de passe d’authentification sur le serveur V2.",
  'server.v2/updatetime.connected':
      "Secondes entre deux mises à jour tant qu’une application est connectée.",
  'server.v2/updatetime.idle':
      "Secondes entre deux mises à jour quand la voiture est au repos.",
  'server.v2/timeout.rx':
      "Secondes sans réception avant de rétablir la connexion.",
  'server.v2/workaround.ios_tpms_display':
      "Pour un pneu sans température supérieure à 1 °C, envoyer 1 °C, afin que l’ancienne app iOS affiche au moins sa pression.",
  'server.v2/workaround.legacy_field_enc':
      "Remplacer chaque virgule des réponses aux commandes et des notifications par un point-virgule, pour les anciennes apps V2 qui coupent à la première virgule.",
  'server.v2/liveness.enabled':
      "Envoyer un ping au serveur après l’intervalle de test sans trafic entrant et se reconnecter après 30 s de silence supplémentaires.",
  'server.v2/updatetime.probe':
      "Secondes sans trafic entrant avant que le contrôle envoie un ping au serveur. Au moins 10.",

  'modem': "Modem cellulaire, SIM, données mobiles et GPS du modem.",
  'modem/apn': "APN de données mobiles de votre opérateur. Souvent internet.",
  'modem/apn.user': "Nom d’utilisateur APN, si votre opérateur en exige un.",
  'modem/apn.password': "Mot de passe APN, si votre opérateur en exige un.",
  'modem/pincode':
      "Code PIN de la carte SIM. Laisser vide si la SIM n’a pas de PIN.",
  'modem/wrongpincode':
      "Indicateur d’état : positionné par le firmware après un PIN refusé, pour ne pas bloquer la SIM.",
  'modem/driver':
      "Pilote du modem : auto détecte le modem installé ; SIM5360, SIM7000, SIM7600 ou A7670 l’impose. Lu à la mise sous tension du modem.",
  'modem/net.type':
      "Technologie radio : auto, 2G, 3G ou 4G, selon ce que le modem prend en charge (SIM5360 : pas de 4G, SIM7000 : pas de 3G). L’A7670 n’a pas de radio 3G.",
  'modem/baud':
      "Débit UART entre le module et le modem : 115200, 230400, 460800 ou 921600. Appliqué à chaque démarrage du modem ; un débit que la liaison ne supporte pas revient à 115200 jusqu’au prochain changement du réglage.",
  'modem/pdp.type': "Type de contexte PDP : IP, IPV6 ou IPV4V6.",
  'modem/enable.net': "Activer les données mobiles (réseau IP) via le modem.",
  'modem/enable.sms':
      "Activer la réception des SMS et les commandes SMS. Désactivé sans valeur, même si la page web du module l’affiche activé.",
  'modem/enable.gps': "Utiliser le récepteur GPS du module modem.",
  'modem/enable.gpstime':
      "Régler l’horloge système sur le signal horaire GPS. Pris en compte au prochain démarrage du GPS.",
  'modem/enable.gsmtime':
      "Régler l’horloge système sur l’heure du réseau cellulaire (NITZ) quand ni l’heure NTP ni l’heure GPS ne sont disponibles.",
  'modem/enable.autotz':
      "Prendre le fuseau horaire du réseau cellulaire (NITZ), en mémoire seulement : le fuseau enregistré n’est pas modifié.",
  'modem/gps.parkpause':
      "Minutes après le stationnement avant la coupure du GPS. 0 = ne jamais couper.",
  'modem/gps.parkreactivate':
      "Minutes entre deux réactivations du GPS en stationnement. 0 = pas de réactivation.",
  'modem/gps.parkreactlock':
      "Minutes pendant lesquelles le GPS reste allumé à chaque réactivation pour obtenir un point.",
  'modem/gps.parkreactawake':
      "Allumer le GPS lorsque la voiture s’éveille pendant la pause de stationnement. Premier point plus rapide, consommation accrue.",
  'modem/gps.parkholiday':
      "Jours de stationnement après lesquels l’intervalle de réactivation du GPS est multiplié par gps.parkholiday.multi. 0 = désactivé.",
  'modem/gps.parkholiday.multi':
      "Facteur appliqué à l’intervalle de réactivation du GPS en cas de long stationnement. 0 = désactivé.",

  'network': "Pile réseau, pare-feu, DNS et seuils de qualité de signal.",
  'network/dns':
      "Serveurs DNS fixes, séparés par des espaces, par ex. 8.8.8.8 8.8.4.4. Vide = utiliser DHCP.",
  'network/mac': "Remplacer l’adresse MAC WiFi. Réservé aux experts.",
  'network/reboot.no.ip':
      "Redémarrer si aucune adresse IP n’est obtenue en cinq minutes malgré un bon signal.",
  'network/modem.prefer.on':
      "Utiliser le modem plutôt que le WiFi tant que le véhicule est allumé.",
  'network/conncheck.v2v3':
      "Ne compter un lien en ligne qu’avec le serveur V2/V3 connecté. Vide = activé tant qu’un serveur V2 ou V3 est activé.",
  'network/ipv6.prefer': "Préférer IPv6 à IPv4 pour les connexions sortantes.",
  'network/ipv6.fallback':
      "Après l’échec d’une connexion IPv6 vers un serveur, utiliser IPv4 pour ce serveur pendant ce nombre de secondes avant de réessayer IPv6. 0 = pas de repli, IPv6 reste utilisé.",
  'network/ipv6.mtu': "MTU utilisée sur les liens cellulaires IPv6.",
  'network/ppp.fsm.timeout':
      "Secondes avant de répéter une demande de configuration PPP restée sans réponse, de 1 à 6.",
  'network/ppp.lcp.echo':
      "Secondes entre les requêtes d’écho LCP PPP qui vérifient la liaison cellulaire. 0 = désactivé.",
  'network/ppp.lcp.fails':
      "Requêtes d’écho LCP sans réponse avant que la liaison cellulaire soit considérée comme perdue.",
  'network/fw.modem':
      "Rejeter les paquets entrants du lien cellulaire n’appartenant pas à une connexion ouverte par le module. Fortement recommandé en IPv6.",
  'network/fw.ping': "Répondre aux requêtes ICMP echo entrantes (ping).",
  'network/fw.ports':
      "Ports TCP entrants acceptés, séparés par des espaces, par ex. 22 80. Vide = aucun.",
  'network/fw.log': "Journaliser les paquets rejetés par le pare-feu.",
  'network/wifi.sq.good': "Niveau WiFi en dBm considéré utilisable.",
  'network/wifi.sq.bad': "Niveau WiFi en dBm considéré inutilisable.",
  'network/wifi.bad.reconnect':
      "Chercher immédiatement un meilleur point d’accès quand le signal se dégrade.",
  'network/wifi.ap.bw': "Largeur de canal du point d’accès en MHz.",
  'network/wifi.ap2client.enable':
      "Passer de point d’accès plus client à client seul quand aucun équipement ne se connecte.",
  'network/wifi.ap2client.timeout':
      "Minutes sans équipement connecté avant l’arrêt du point d’accès.",
  'network/wifi.ap2client.notify':
      "Envoyer une notification lors de l’arrêt du point d’accès.",
  'network/wifi.scan.tmin': "Durée minimale de balayage par canal WiFi en ms.",
  'network/wifi.scan.tmax': "Durée maximale de balayage par canal WiFi en ms.",
  'network/modem.sq.good': "Niveau cellulaire en dBm considéré utilisable.",
  'network/modem.sq.bad': "Niveau cellulaire en dBm considéré inutilisable.",

  'ota': "Mises à jour du firmware par liaison radio.",
  'ota/server@original':
      "URL du serveur de mise à jour. Vide = api.openvehicles.com/firmware/ota.",
  'ota/server@fork':
      "URL du serveur de mise à jour. Vide = firmware.turboserv.0-c.de.",
  'ota/tag@original':
      "Étiquette de version du canal de mise à jour : main (stable), edge (développement) ou eap (accès anticipé). Vide = celle du firmware installé.",
  'ota/tag@fork':
      "Étiquette de version du canal de mise à jour : main (stable) ou edge (développement). Vide = celle du firmware installé.",
  'ota/auto.hour':
      "Heure de la journée (0 à 23) pour la vérification automatique des mises à jour.",
  'ota/auto.allow.modem':
      "Autoriser le téléchargement du firmware via les données mobiles. Peut coûter cher.",
  'ota/http.mru':
      "État : dernière URL de firmware utilisée pour une mise à jour manuelle.",
  'ota/vfs.mru':
      "État : dernier fichier de firmware utilisé pour une mise à jour manuelle.",
  'ota/parttype.notified':
      "État : indique si l’avertissement sur le schéma de partitions a déjà été envoyé.",
  'ota/parttype.notifyversion':
      "État : version du firmware concernée par l’avertissement de partitions.",
  'ota/fallback.enable':
      "Période d’essai après une mise à jour : si le nouveau firmware plante à répétition avant d’avoir tourné assez longtemps, le module redémarre sur le firmware précédent et envoie une alerte ota.fallback.",
  'ota/fallback.crashes':
      "Plantages (redémarrages panic ou watchdog) pendant l’essai après lesquels le firmware précédent est démarré. 0 = jamais de retour.",
  'ota/fallback.validate':
      "Secondes de fonctionnement ininterrompu après lesquelles un nouveau firmware est considéré comme bon et l’essai se termine.",
  'ota/auto.rejected':
      "État : image de mise à jour automatique (version|taille) refusée ou ayant planté, qui n’est plus téléchargée. La supprimer pour l’autoriser à nouveau.",

  'power':
      "Gestion d’énergie pour réduire la consommation 12 V en stationnement.",
  'power/enabled':
      "Activer la gestion d’énergie : couper le modem et le WiFi après une période sans charge.",
  'power/modemoff_delay':
      "Heures sans charge avant la coupure du modem. 0 = jamais.",
  'power/wifioff_delay':
      "Heures sans charge avant la coupure du WiFi. 0 = jamais.",
  'power/12v_shutdown_delay':
      "Minutes après une alerte de batterie 12 V avant l’extinction du module. 0 = jamais.",
  'power/modemoff_wifi_delay':
      "Minutes en WiFi sans charge 12 V avant la coupure du modem. 0 = jamais.",
  'power/modem_wifi_fallback':
      "Rallumer le modem quand la connexion WiFi est perdue.",
  'power/wifioff_if_disconnected':
      "Ne couper le WiFi après le délai que s’il n’a pas de connexion.",
  'power/powersaving.enabled':
      "Économie d’énergie périodique après des jours sans que le véhicule soit allumé.",
  'power/powersaving.days':
      "Jours sans véhicule allumé avant le début de l’économie d’énergie périodique.",
  'power/powersaving.target':
      "Ce que l’économie d’énergie périodique coupe : modem, wifi, both ou deepsleep.",
  'power/powersaving.interval':
      "Heures entre les phases d’éveil de l’économie d’énergie périodique.",
  'power/powersaving.duration':
      "Minutes de chaque phase d’éveil de l’économie d’énergie périodique.",
  'power/powersaving.deepsleep_days':
      "Jours de sommeil profond avant que l’économie continue avec modem et WiFi. 0 = sans limite.",

  'notify':
      "Routage des notifications et journal des trajets. Les autres clés d’instance sont des sous-types de notification (p. ex. charge.stopped) avec un filtre de canaux : ovmsv2,ovmsv3 = uniquement ceux-ci, *,-pushover = tous sauf ceux-ci, - = aucun.",
  'notify/log.trip.storetime':
      "Jours de conservation des enregistrements de trajet sur le serveur. 0 = ne pas journaliser.",
  'notify/log.trip.minlength':
      "Longueur minimale du trajet en km avant l’envoi d’un enregistrement.",
  'notify/log.grid.storetime':
      "Jours de conservation des enregistrements de charge et de réseau. 0 = ne pas journaliser.",
  'notify/report.trip.enable':
      "Envoyer un résumé textuel du trajet en notification après chaque trajet.",
  'notify/report.trip.minlength':
      "Longueur minimale du trajet en km avant l’envoi d’un résumé.",

  'http.server': "Serveur web intégré.",
  'http.server/enable.files':
      "Servir les fichiers de la carte SD et du stockage interne.",
  'http.server/enable.dirlist':
      "Autoriser l’affichage des dossiers dans l’explorateur de fichiers.",
  'http.server/docroot': "Répertoire racine de l’explorateur de fichiers.",
  'http.server/auth.domain': "Domaine (realm) de l’authentification HTTP.",
  'http.server/auth.file': "Nom du fichier htpasswd par répertoire.",
  'http.server/auth.global':
      "Protéger tout accès aux fichiers par le mot de passe du module. Désactivé, les dossiers sans fichier d’authentification sont publics.",
  'http.server/ws.txqueuesize':
      "Taille de la file d’envoi WebSocket en trames. À augmenter si des mises à jour sont perdues.",
  'http.server/ws.auth':
      "Exiger une connexion (cookie de session ou ?apikey=<mot de passe du module>) pour le WebSocket /msg. À désactiver seulement pour un affichage kiosque ; sans mot de passe du module, rien n’est vérifié.",

  'http.plugin':
      "Extensions du serveur web. Les clés d’instance sont des noms d’extension et les valeurs leurs points de montage.",

  'password':
      "Coffre à mots de passe. Les valeurs sont en écriture seule et ne peuvent pas être relues.",
  'password/module':
      "Mot de passe du module pour l’interface web, SSH et telnet. Sert aussi de mot de passe API.",
  'password/server.v2': "Mot de passe d’authentification sur le serveur V2.",
  'password/server.v3': "Mot de passe du broker MQTT.",
  'password/pin':
      "Code PIN du véhicule exigé par certaines commandes à distance.",
  'password/changed':
      "Indicateur d’état : indique si le mot de passe du module a été changé.",

  'wifi.ssid':
      "Mots de passe des réseaux WiFi en mode client (écriture seule). Les clés d’instance sont les SSID.",
  'wifi.ap':
      "Mots de passe du point d’accès WiFi (écriture seule). Les clés d’instance sont les SSID.",

  'module': "Réglages du module et état de la configuration initiale.",
  'module/init':
      "État de l’assistant de configuration. Écrit par l’assistant, ne pas modifier à la main.",
  'module/cfgversion':
      "Version du schéma de configuration pour les migrations automatiques. Ne pas modifier.",
  'module/debug.tasks': "Collecter les statistiques CPU et pile par tâche.",
  'module/debug.heap.alert':
      "Notifier lorsque la mémoire libre devient faible.",
  'module/duktape.heapsize':
      "Mémoire en Ko réservée au moteur JavaScript. Prise en compte après un redémarrage.",

  'system.adc': "Calibrage du convertisseur analogique-numérique.",
  'system.adc/factor12v':
      "Facteur de calibrage de la mesure 12 V. À augmenter si la lecture est trop basse.",

  'log':
      "Journalisation. Ajoutez des instances level.<composant> pour fixer le niveau par composant.",
  'log/level': "Niveau de journalisation par défaut pour tous les composants.",
  'log/file.enable': "Écrire le journal dans un fichier sur la carte SD.",
  'log/file.path': "Chemin du fichier journal, par ex. /sd/ovms.log.",
  'log/file.maxsize':
      "Taille en ko à partir de laquelle le fichier journal est permuté. 0 = pas de rotation.",
  'log/file.keepdays':
      "Jours de conservation des fichiers journaux permutés. 0 = tout conserver.",
  'log/file.syncperiod':
      "Nombre de lignes de journal entre deux écritures sur la carte SD. 0 = écrire chaque ligne.",
  'log/poller.timers':
      "Journaliser l’activité des minuteries d’interrogation CAN. Très verbeux.",

  'sdcard': "Emplacement de carte SD.",
  'sdcard/automount': "Monter la carte SD automatiquement à l’insertion.",
  'sdcard/maxfreq.khz':
      "Fréquence maximale du bus SD en kHz. À réduire si la carte n’est pas fiable.",

  'pushover':
      "Notifications Pushover. Ajoutez des instances np.<type> et ep.<événement> pour affecter les priorités.",
  'pushover/enable': "Activer les notifications Pushover.",
  'pushover/user_key': "Votre clé utilisateur Pushover, environ 30 caractères.",
  'pushover/token':
      "Jeton applicatif de votre application Pushover, environ 30 caractères.",
  'pushover/retry':
      "Secondes entre deux répétitions pour un message d’urgence non acquitté.",
  'pushover/expire':
      "Secondes au bout desquelles un message d’urgence non acquitté expire.",
  'pushover/sound.normal': "Son des messages de priorité normale.",
  'pushover/sound.high': "Son des messages de priorité élevée.",
  'pushover/sound.emergency': "Son des messages de priorité urgence.",
  'pushover/np.alert':
      "Priorité Pushover des notifications d’alerte, de -2 (minimale) à 2 (urgence). Vide = non envoyées.",
  'pushover/np.info':
      "Priorité Pushover des notifications d’information, de -2 (minimale) à 2 (urgence). Vide = non envoyées.",
  'pushover/np.error':
      "Priorité Pushover des notifications d’erreur, de -2 (minimale) à 2 (urgence). Vide = non envoyées.",

  'ssh.server': "Coffre de la clé d’hôte du serveur SSH.",
  'ssh.server/key':
      "Clé privée d’hôte SSH générée. Gérée par le firmware, ne pas modifier.",
  'ssh.info': "Informations sur le serveur SSH.",
  'ssh.info/fingerprint':
      "Empreinte de la clé d’hôte SSH. À comparer lors de la première connexion.",
  'ssh.keys':
      "Clés publiques SSH autorisées. Les clés d’instance sont des noms d’utilisateur et les valeurs les clés publiques.",

  'egpio': "GPIO étendus (expandeur MAX7317).",
  'egpio/monitor.ports':
      "Entrées EGPIO à surveiller, séparées par des espaces. Les changements déclenchent des événements.",
  'egpio/monitor.interval':
      "Intervalle d’interrogation des ports surveillés en ms.",

  'dbc': "Prise en charge des bases de données CAN (DBC).",
  'dbc/autodirs':
      "Répertoires parcourus au démarrage à la recherche de fichiers DBC, séparés par des espaces.",

  'obd2ecu':
      "Émulation de calculateur OBD2 : présenter les mesures à un lecteur OBD2 externe.",
  'obd2ecu/autocreate':
      "Créer automatiquement les correspondances de PID à partir des mesures du véhicule actif.",
  'obd2ecu/private':
      "Masquer le VIN et les autres données identifiantes dans les réponses émulées.",
  'obd2ecu.map':
      "Correspondance PID OBD2 vers mesure. Les clés d’instance sont des PID et les valeurs des noms de mesure.",

  'plugin': "Magasin d’extensions.",
  'plugin/repo.refresh':
      "Secondes entre deux rafraîchissements des dépôts d’extensions. 0 = manuel uniquement.",
  'plugin.repos':
      "Dépôts d’extensions. Les clés d’instance sont des noms de dépôt et les valeurs leurs URL.",
  'plugin.enabled':
      "Extensions explicitement activées. Les clés d’instance sont des noms d’extension.",
  'plugin.disabled':
      "Extensions explicitement désactivées. Les clés d’instance sont des noms d’extension.",

  'can': "Cadre CAN : réglages de l’enregistreur CAN.",
  'can/log.events_filters':
      "Événements enregistrés dans les journaux CAN, séparés par des virgules, jokers autorisés.",
  'can/log.metrics_filters':
      "Mesures enregistrées dans les journaux CAN, séparées par des virgules, jokers autorisés.",
  'can/log.queuesize':
      "Taille de la file du journal CAN en entrées (trames et événements journalisés). S’applique aux enregistreurs démarrés ensuite.",
  'can/log.monitor.maxrate':
      "Nombre maximal de lignes de trames CAN par seconde affichées par le journal monitor ; les autres sont comptées et résumées. 0 = illimité.",
  'tpms':
      "Jeux de pneus TPMS (p. ex. été, hiver) : les identifiants de capteur de chaque jeu, enregistrés par les commandes tpms. Clé d’instance = nom du jeu.",
  'locations':
      "Lieux géographiques : latitude,longitude,rayon en m, suivis des actions à l’entrée et à la sortie. Clé d’instance = nom du lieu.",
  'usr':
      "Espace de noms libre pour les extensions et les scripts. Utilisez un préfixe de clé unique.",

  'xcb': "Chevrolet Bolt EV / Opel Ampera-e.",
  'xcb/use_swcan_adapter':
      "Un module externe MCP2515 plus TH8056 est installé et utilisé comme CAN4.",
  'xcb/extended_wakeup': "Utiliser la séquence de réveil étendue du véhicule.",
  'xcb/notify_va_metrics':
      "Envoyer les mesures propres au véhicule sous forme de notifications.",
  'xcb/preheat.max_time':
      "Durée maximale de préchauffage ou de prérefroidissement en minutes. Ne s’applique qu’avec la neutralisation du BCM.",
  'xcb/preheat.override_bcm':
      "Neutraliser le calculateur de carrosserie pour prolonger le préchauffage.",
  'xcb/range.km':
      "Autonomie en km à pleine charge servant de base à l’autonomie idéale. 0 = automatique.",

  'xva': "Chevrolet Volt / Opel Ampera.",
  'xva/use_swcan_adapter':
      "Un module externe MCP2515 plus TH8056 est installé et utilisé comme CAN4.",
  'xva/extended_wakeup': "Utiliser la séquence de réveil étendue du véhicule.",
  'xva/notify_va_metrics':
      "Envoyer les mesures propres au véhicule sous forme de notifications.",
  'xva/preheat.max_time':
      "Durée maximale de préchauffage ou de prérefroidissement en minutes. Ne s’applique qu’avec la neutralisation du BCM.",
  'xva/preheat.override_bcm':
      "Neutraliser le calculateur de carrosserie pour prolonger le préchauffage.",
  'xva/range.km':
      "Autonomie en km à pleine charge servant de base à l’autonomie idéale. 0 = automatique.",
  'xva/battery.capacity':
      "Capacité utile de la batterie en kWh. 0 = déduite de la capacité signalée par le véhicule.",
  'xva/soc.source':
      "Échelle utilisée pour l’état de charge : displayed (tableau de bord) ou raw (niveau réel de la batterie).",
  'xva/control.enabled':
      "Activer les commandes de démarrage et d’arrêt du moteur, du coffre et des vitres.",
  'xva/chargelimit.enabled':
      "Suspendre la charge une fois la limite de charge atteinte.",
  'xva/chargelimit.soc':
      "Limite de charge en pour cent. La charge reprend lorsque le niveau descend de plus de 2 pour cent en dessous.",
  'xva/chargelimit.source':
      "Échelle de mesure de la limite de charge : raw (niveau réel de la batterie) ou displayed (tableau de bord).",
  'xva/chargelimit.location':
      "N’appliquer la limite de charge que dans ce lieu. Vide = partout.",
  'xva/chargelimit.maxdefer':
      "Tentatives par session de charge avant que la limite de charge abandonne et émette une alerte.",
  'xva/chargelimit.notify':
      "Notifier lorsque la limite de charge suspend la charge.",
  'xva/chargelimit.debug':
      "Journaliser chaque trame de contrôle de charge envoyée. Pour le débogage uniquement.",
  'xva/chargelimit.unclear':
      "État : le véhicule doit encore être remis en charge immédiate, fixé par le module.",
  'xva/modelyear': "État : année modèle décodée du VIN, fixée par le module.",

  'xhi': "Hyundai Ioniq (vFL, via OBD2).",
  'xhi/range.ideal': "Autonomie maximale idéale en km d’une batterie neuve.",
  'xhi/range.user': "Votre autonomie de référence en km à pleine charge.",
  'xhi/range.smoothing':
      "Facteur de lissage de l’estimation d’autonomie. Plus élevé = plus lisse.",
  'xhi/ctp.soclimit':
      "État de charge cible en pourcentage utilisé pour estimer le temps restant.",
  'xhi/ctp.maxpower':
      "Limite de puissance de charge en kW utilisée pour estimer le temps restant. 0 = sans limite.",
  'xhi/notify.charge.delay.ccs':
      "Secondes après le début d’une charge en continu (CCS) avant de notifier.",
  'xhi/notify.charge.delay.type2':
      "Secondes après le début d’une charge en alternatif (type 2) avant de notifier.",
  'xhi/tpms.pressure.warn':
      "Pression de pneu en kPa à partir de laquelle un avertissement est émis.",
  'xhi/tpms.pressure.alert':
      "Pression de pneu en kPa à partir de laquelle une alerte est émise.",
  'xhi/tpms.temp.warn':
      "Température de pneu en degrés C à partir de laquelle un avertissement est émis.",
  'xhi/tpms.temp.alert':
      "Température de pneu en degrés C à partir de laquelle une alerte est émise.",

  'xiq': "Hyundai Ioniq 5 et Kia EV6.",
  'xiq/canwrite':
      "Autoriser l’écriture CAN. Toutes les fonctions de commande en dépendent.",
  'xiq/leftDrive':
      "Véhicule à conduite à gauche. Désactiver pour la conduite à droite.",
  'xiq/cap_act_kwh':
      "Remplacer la capacité utile de la batterie neuve, en kWh entiers (une valeur au-delà de 10000 est lue en Wh). Vide ou 0 = d’après l’agencement des cellules.",
  'xiq/maxrange':
      "Autonomie en km atteinte habituellement à 100 pour cent de charge et 20 degrés C.",
  'xiq/suffrange':
      "Notifier ou arrêter la charge à cette autonomie en km. 0 = désactivé.",
  'xiq/suffsoc':
      "Notifier ou arrêter la charge à cet état de charge en pourcentage. 0 = désactivé.",
  'xiq/notify.charge.delay.ccs':
      "Secondes après le début d’une charge en continu (CCS) avant de notifier.",
  'xiq/notify.charge.delay.type2':
      "Secondes après le début d’une charge en alternatif (type 2) avant de notifier.",
  'xiq/poll_subtick':
      "Interroger plusieurs fois par seconde pour des mesures plus réactives.",

  'xkn': "Kia e-Niro et Hyundai Kona EV.",
  'xkn/canwrite':
      "Autoriser l’écriture CAN. Toutes les fonctions de commande en dépendent.",
  'xkn/leftDrive':
      "Véhicule à conduite à gauche. Désactiver pour la conduite à droite.",
  'xkn/consoleKilometers':
      "Le compteur du véhicule affiche des kilomètres. Désactiver pour les miles.",
  'xkn/cap_act_kwh':
      "Capacité utile de la batterie neuve, en Wh malgré le nom de la clé.",
  'xkn/maxrange':
      "Autonomie en km atteinte habituellement à 100 pour cent de charge et 20 degrés C.",
  'xkn/suffrange':
      "Notifier ou arrêter la charge à cette autonomie en km. 0 = désactivé.",
  'xkn/suffsoc':
      "Notifier ou arrêter la charge à cet état de charge en pourcentage. 0 = désactivé.",

  'xks': "Kia Soul EV.",
  'xks/canwrite':
      "Autoriser l’écriture CAN. Toutes les fonctions de commande en dépendent.",
  'xks/remote_charge_port':
      "Ouvrir la trappe de charge avec le bouton maintenu de la télécommande.",
  'xks/cap_act_kwh':
      "Capacité utile de la batterie neuve, en Wh malgré le nom de la clé.",
  'xks/maxrange':
      "Autonomie en km atteinte habituellement à 100 pour cent de charge et 20 degrés C.",
  'xks/suffrange':
      "Notifier ou arrêter la charge à cette autonomie en km. 0 = désactivé.",
  'xks/suffsoc':
      "Notifier ou arrêter la charge à cet état de charge en pourcentage. 0 = désactivé.",

  'xtc': "Think City.",
  'xtc/canwrite':
      "Autoriser l’écriture CAN. Enregistré par la page web du module ; le firmware actuel ne l’utilise pas.",
  'xtc/remote_charge_port':
      "Ouvrir la trappe de charge avec le bouton maintenu de la télécommande. Enregistré par la page web du module ; le firmware actuel ne l’utilise pas.",
  'xtc/cap_act_kwh':
      "Capacité utile de la batterie neuve, en Wh malgré le nom de la clé. Le firmware actuel ne le lit pas.",
  'xtc/maxrange':
      "Autonomie en km atteinte habituellement à 100 pour cent de charge et 20 degrés C. Le firmware actuel ne le lit pas.",
  'xtc/suffrange':
      "Notifier ou arrêter la charge à cette autonomie en km. 0 = désactivé. Le firmware actuel ne le lit pas.",
  'xtc/suffsoc':
      "Notifier ou arrêter la charge à cet état de charge en pourcentage. 0 = désactivé. Le firmware actuel ne le lit pas.",

  'xme': "Maxus eUniq 5 et 6.",
  'xme/suffrange': "Notifier à cette autonomie en km. 0 = désactivé.",
  'xme/suffsoc': "Notifier à cet état de charge en pourcentage. 0 = désactivé.",

  'xmg': "MG ZS EV, MG5, MG4 et Maxus eDeliver 3.",
  'xmg/caninterface':
      "Bus CAN auquel le véhicule est relié, de 1 à 4. Équivaut à la fonction 10 de l’application.",
  'xmg/bmstype':
      "Firmware du BMS : 0 original, 1 mis à jour, 2 mis à jour mais SoC n’atteignant pas 100 pour cent.",
  'xmg/bmsval':
      "Version numérique du BMS, fixée avec le type de BMS. Sans valeur, le module utilise 1 ; sa page web affiche 0.",
  'xmg/vehtype':
      "Variante du modèle : MG5 0 = 49 kWh, 1 = 57 kWh ; MG4 0 = 51 kWh, 1 = 64 kWh, 2 = 77 kWh.",
  'xmg/vehval': "Variante numérique du véhicule déduite du choix.",
  'xmg/bms.dod.lower':
      "Valeur brute du SoC du BMS (en dixièmes de pour cent) prise pour 0 pour cent. Sur le ZS EV, fixée selon le type de BMS ; un MG4 écrit 25 à chaque démarrage.",
  'xmg/bms.dod.upper':
      "Valeur brute du SoC du BMS (en dixièmes de pour cent) prise pour 100 pour cent. Sur le ZS EV, fixée selon le type de BMS ; un MG4 écrit 930 à chaque démarrage.",
  'xmg/polling.manual':
      "1 = n’interroger la voiture que lorsque l’interrogation est activée manuellement, 0 = automatique. Les MG4 et MG5 écrivent 1 à chaque démarrage.",
  'xmg/suffrange':
      "Notifier lorsque cette autonomie est atteinte, en km ou en miles selon vehicle units.distance. 0 = désactivé.",
  'xmg/suffsoc': "Notifier à cet état de charge en pourcentage. 0 = désactivé.",

  'xmi': "Mitsubishi i-MiEV, Peugeot iOn et Citroen C-Zero.",
  'xmi/oldheater':
      "Chauffage de première génération, monté sur les véhicules jusqu’à 2011 inclus.",
  'xmi/newcell':
      "Batterie de 80 cellules, montée sur les Peugeot iOn et Citroen C-Zero dont le VIN commence par VF avec un Y en huitième position.",

  'xnevo': "NIU MQi GT EVO et GT 100.",
  'xnevo/rangeideal': "Autonomie idéale en km en usage quotidien, de 10 à 100.",
  'xnevo/cap_user@original':
      "Capacité en Ah par batterie, de 10 à 200. 26 par défaut.",
  'xnevo/cap_user@fork':
      "Capacité en Ah par batterie, de 10 à 200. 0 = utiliser la capacité nominale indiquée par les batteries (26 Ah pour un pack d’origine).",
  'xnevo/soh_user@original':
      "État de santé propre en pourcentage, de 30 à 100. 100 par défaut.",
  'xnevo/soh_user@fork':
      "État de santé propre en pourcentage, de 30 à 100. 0 = utiliser la valeur du BMS.",
  'xnevo/gps_source':
      "Source de position : modem (GPS du module) ou can (position du scooter).",
  'xnevo/gpslog_interval':
      "Intervalle en secondes des enregistrements GPS mis en tampon, de 1 à 3600. 0 = désactivé.",
  'xnevo/dash_send':
      "Afficher la cellule la plus chaude de chaque batterie dans la vue météo du tableau de bord, contact mis. Nécessite un firmware ECU modifié.",
  'xnevo/wx_send':
      "Afficher les prévisions météo (Open-Meteo, via le modem) dans la vue météo du tableau de bord. Envoie la position arrondie à un tiers. Nécessite un firmware ECU modifié.",
  'xnevo/dash_cycle':
      "Secondes pendant lesquelles chaque vue reste affichée quand températures du pack et prévisions sont toutes deux activées, de 2 à 120.",
  'xnevo/wx_interval':
      "Minutes entre deux récupérations des prévisions, de 10 à 360. Quitter la zone des prévisions (20 km) avance la suivante.",
  'xnevo/wx_wind':
      "Vitesse des rafales en km/h à partir de laquelle l’icône de vent fort remplace l’icône météo, de 20 à 150. 0 = désactivé.",

  'xnl': "Nissan Leaf et e-NV200.",
  'xnl/canwrite':
      "Autoriser l’écriture CAN. Le chauffage à distance et les fonctions similaires en dépendent.",
  'xnl/modelyear':
      "Année modèle. Détermine le format des messages CAN, qui varie selon les années.",
  'xnl/ze1':
      "Modèle ZE1. Utilise une structure CAN différente des ZE0 et AZE0.",
  'xnl/cabintempoffset':
      "Correction en degrés C appliquée au capteur de température intérieure.",
  'xnl/cfg_ev_request_port@original':
      "Port EGPIO relié à la ligne de demande d’activation du système EV. Sans valeur, le port 0 est utilisé, bien que la page web du module affiche 1.",
  'xnl/cfg_ev_request_port@fork':
      "Port EGPIO relié à la ligne de demande d’activation du système EV. 1 par défaut.",
  'xnl/command.wakeup': "Autoriser le réveil du véhicule par CAN.",
  'xnl/autocharge': "Démarrer la charge automatiquement dès le branchement.",
  'xnl/maxGids': "Gids d’une batterie neuve, base du calcul de capacité.",
  'xnl/newCarAh': "Capacité d’une batterie neuve en Ah.",
  'xnl/whPerGid': "Wattheures par gid pour le calcul d’énergie.",
  'xnl/kmPerKWh':
      "Consommation supposée en km par kWh pour l’estimation d’autonomie.",
  'xnl/speeddivisor': "Diviseur appliqué à la valeur brute de vitesse CAN.",
  'xnl/soc.newcar':
      "Calculer l’état de charge sur la capacité du véhicule neuf plutôt que sur l’actuelle.",
  'xnl/soc.newcar.capacity':
      "Utiliser la capacité du véhicule neuf pour calculer l’état de charge.",
  'xnl/soh.newcar':
      "Calculer l’état de santé sur la capacité du véhicule neuf.",
  'xnl/suffrange':
      "Notifier ou arrêter la charge à cette autonomie en km. 0 = désactivé.",
  'xnl/suffsoc':
      "Notifier ou arrêter la charge à cet état de charge en pourcentage. 0 = désactivé.",
  'xnl/suffrangecalc':
      "Autonomie utilisée pour le contrôle : ideal ou est (estimée).",
  'xnl/rangedrop':
      "Notifier ou relancer la charge quand l’autonomie descend de ce nombre de km sous la valeur cible. 0 = désactivé.",
  'xnl/socdrop':
      "Notifier ou relancer la charge quand l’état de charge descend de ce nombre de points sous la valeur cible. 0 = désactivé.",
  'xnl/minrange':
      "Notifier ou arrêter la décharge à cette autonomie en km. 0 = désactivé.",
  'xnl/minsoc':
      "Notifier ou arrêter la décharge à cet état de charge en pourcentage. 0 = désactivé.",

  'xrt': "Renault Twizy.",
  'xrt/canwrite':
      "Autoriser l’écriture CAN. Toutes les fonctions de commande en dépendent.",
  'xrt/type': "Type de contrôleur SEVCON : SC80GB45 ou SC45GB80.",
  'xrt/autoreset':
      "Autoriser la réinitialisation du réglage SEVCON en poussant D-N-R trois fois en STOP.",
  'xrt/autopower':
      "Adapter automatiquement la limite de puissance à l’état de la batterie.",
  'xrt/console': "Un afficheur SimpleConsole est raccordé.",
  'xrt/kickdown': "Activer la fonction kickdown.",
  'xrt/kd_threshold':
      "Sensibilité du kickdown. Valeur plus faible = sensibilité globale plus élevée.",
  'xrt/kd_compzero':
      "Compensation du kickdown. Valeur plus faible = sensibilité accrue à haute vitesse.",
  'xrt/cap_nom_ah': "Capacité utile d’une batterie neuve en Ah.",
  'xrt/cap_act_prc':
      "Capacité actuelle en pourcentage de la capacité nominale.",
  'xrt/maxrange':
      "Autonomie en km atteinte habituellement à 100 pour cent de charge et 20 degrés C.",
  'xrt/suffrange':
      "Notifier ou arrêter la charge à cette autonomie en km. 0 = désactivé.",
  'xrt/suffsoc':
      "Notifier ou arrêter la charge à cet état de charge en pourcentage. 0 = désactivé.",
  'xrt/chargemode': "Mode de charge par défaut. 0 = standard.",
  'xrt/chargelevel':
      "Limite de puissance de charge par défaut. 0 = sans limite.",
  'xrt/gpslogint':
      "Intervalle en secondes des enregistrements GPS en roulant. 0 = désactivé.",
  'xrt/cell_volt_min':
      "Tension de cellule considérée vide, base de l’échelle de SoC.",
  'xrt/cell_volt_max':
      "Tension de cellule considérée pleine, base de l’échelle de SoC.",
  'xrt/motor_rpm_rated':
      "Régime nominal du moteur en tr/min pour les profils de réglage.",
  'xrt/motor_trq_breakdown':
      "Couple de décrochage du moteur en Nm pour les profils de réglage.",
  'xrt/profile_user': "Profil de réglage SEVCON sélectionné, de 0 à 3.",
  'xrt/profile_cfgmode':
      "Profil sur lequel agit le mode configuration. Géré par le firmware.",
  'xrt/profile_buttons':
      "Profils accessibles par les boutons de la console, séparés par des virgules.",
  'xrt/aux_charger_port': "Port EGPIO qui commande le chargeur auxiliaire.",
  'xrt/aux_fan_port': "Port EGPIO qui commande le ventilateur auxiliaire.",
  'xrt/lock_on':
      "Limite de vitesse en km/h lorsque le véhicule est verrouillé.",
  'xrt/valet_on': "Kilométrage auquel le mode valet a été armé.",
  'xrt/dtc_autoreset': "Effacer automatiquement les codes défaut enregistrés.",

  'xrt32': "Renault Twingo III phase 2 (électrique).",
  'xrt32/suffrange':
      "Notifier ou arrêter la charge à cette autonomie en km. 0 = désactivé.",
  'xrt32/suffsoc':
      "Notifier ou arrêter la charge à cet état de charge en pourcentage. 0 = désactivé.",
  'xrt32/full.km':
      "Autonomie en km à pleine charge servant de base à l’autonomie idéale, 126 WLTP ou 155 NEDC.",
  'xrt32/cell_interval_drv':
      "Intervalle en secondes de la surveillance des cellules en roulant. Enregistré, mais la Twingo ne l’utilise pas pour l’instant.",
  'xrt32/cell_interval_chg':
      "Intervalle en secondes de la surveillance des cellules en charge. Enregistré, mais la Twingo ne l’utilise pas pour l’instant.",
  'xrt32/resettrip':
      "Remettre à zéro les compteurs de trajet au début de la charge au lieu du début du trajet.",
  'xrt32/resettotal':
      "Remettre à zéro les kWh aux 100 km calculés à la mise sous contact. Se désactive après la remise à zéro.",
  'xrt32/reset.notify':
      "Envoyer une notification avec les valeurs du trajet lors de la remise à zéro.",
  'xrt32/extended.stats':
      "Afficher les statistiques étendues avec les données d’entretien et de trajet. Non recommandé pour l’application iOS.",
  'xrt32/12v.charge':
      "Recharger la batterie 12 V lorsqu’une alerte de tension basse est émise.",
  'xrt32/modem.check':
      "Redémarrer le modem lorsque la connexion WiFi est perdue.",
  'xrt32/unlock.warning':
      "Alerter lorsque le véhicule est garé déverrouillé depuis dix minutes.",
  'xrt32/door.warning':
      "Alerter lorsque le véhicule est garé portes ouvertes depuis dix minutes.",
  'xrt32/park.timeout':
      "Secondes de stationnement avant le contrôle des alertes de véhicule déverrouillé et de portes ouvertes.",
  'xrt32/tpms.temp': "Afficher les températures des pneus.",
  'xrt32/led': "Afficher l’état de connexion sur les LED d’état EGPIO.",
  'xrt32/calc.adcfactor':
      "Recalculer automatiquement le facteur ADC 12 V à partir de la tension lue par CAN.",
  'xrt32/adc.samples':
      "Nombre d’échantillons ADC moyennés pour l’étalonnage 12 V.",
  'xrt32/climate.notify':
      "Envoyer une notification au démarrage du préconditionnement.",
  'xrt32/precond.mode':
      "Méthode de préconditionnement : can (climatisation du véhicule), dieselheater (chauffage additionnel) ou both (les deux).",
  'xrt32/dieselheater.egpio':
      "Port EGPIO qui commande le chauffage additionnel.",
  'xrt32/dieselheater.input.egpio':
      "Entrée EGPIO du signal de retour du chauffage additionnel.",
  'xrt32/ignition.trigger':
      "Impulsion d’une seconde sur un port EGPIO, cinq secondes après la mise sous contact.",
  'xrt32/ignition.egpio': "Port EGPIO utilisé pour l’impulsion de contact.",
  'xrt32/lock.byte': "Octets CAN bruts de la commande de verrouillage.",
  'xrt32/unlock.byte': "Octets CAN bruts de la commande de déverrouillage.",
  'xrt32/indicator':
      "Faire clignoter les clignotants après une commande de verrouillage ou de déverrouillage.",
  'xrt32/indicator.byte':
      "Octets CAN bruts (hex) de la requête de clignotement.",

  'xrz': "Renault Zoe phase 1 et Kangoo Z.E.",
  'xrz/canwrite':
      "Autoriser l’écriture CAN et l’interrogation OBD. Certaines fonctions en dépendent.",
  'xrz/vehicle.type': "Véhicule : 0 Zoe R240 (Ph1), 1 Kangoo.",
  'xrz/battcapacity': "Capacité de la batterie en Wh.",
  'xrz/rangeideal': "Autonomie idéale en km à pleine charge.",
  'xrz/suffrange':
      "Notifier ou arrêter la charge à cette autonomie en km. 0 = désactivé.",
  'xrz/suffsoc':
      "Notifier ou arrêter la charge à cet état de charge en pourcentage. 0 = désactivé.",
  'xrz/enable_egpio':
      "Utiliser les ports EGPIO 3, 4 et 5 pour Homelink 1 à 3 au lieu de la climatisation.",
  'xrz/reset.trip.charge':
      "Remettre à zéro les compteurs de trajet au début de la charge au lieu du début du trajet.",

  'xrz2': "Renault Zoe phase 2.",
  'xrz2/vCanEnabled':
      "Le bus V-CAN est piqué et raccordé à CAN1. En OBD seul, laisser désactivé.",
  'xrz2/battcapacity': "Capacité de la batterie en Wh.",
  'xrz2/rangeideal': "Autonomie attendue en km à pleine charge.",
  'xrz2/UseBMScalculation@original':
      "Reprendre l’énergie chargée par session ainsi que l’énergie consommée et récupérée sur un trajet des compteurs du BMS, au lieu de les intégrer dans le module à partir de la tension et du courant de la batterie.",
  'xrz2/UseBMScalculation@fork':
      "Reprendre l’énergie chargée par session ainsi que l’énergie consommée et récupérée sur un trajet des compteurs du BMS, au lieu de les intégrer dans le module à partir de la tension et du courant de la batterie.",
  'xrz2/coming_home_enabled':
      "Laisser les phares allumés 30 secondes après le verrouillage, s’ils étaient allumés avant.",
  'xrz2/remote_climate_enabled':
      "Détourner le bouton d’éclairage de la télécommande pour lancer la climatisation.",
  'xrz2/alt_unlock_cmd':
      "Utiliser la commande de déverrouillage alternative si le véhicule ne répond pas à la commande standard.",
  'xrz2/hfm.rke_code':
      "Identité de la télécommande, apprise par le module à partir des boutons de déverrouillage et de coffre d’une clé d’origine et utilisée dans les commandes de télécommande qu’il envoie lui-même (verrouillage, déverrouillage, éclairage). 0 = pas encore apprise : l’identité connue de la variante du véhicule est utilisée. Vider pour la faire apprendre de nouveau.",
  'xrz2/pv_charge_notification':
      "Mode photovoltaïque : supprimer les notifications de début et de fin de charge et envoyer un résumé au débranchement.",
  'xrz2/dtc_autoscan':
      "Lire les codes défaut de tous les calculateurs connus 30 secondes après la mise du contact et après le début de la charge. Les nouveaux DTC confirmés sont envoyés en alerte.",
  'xrz2/dtc_known':
      "DTC déjà signalés, tenus à jour par le module (« ECU:code », séparés par des espaces). Vider pour que chaque DTC actuel soit signalé à nouveau.",
  'xrz2/chargeport_egpio': "Port EGPIO qui ouvre la trappe de charge.",
  'xrz2/chargeport_ignore_state':
      "Ignorer l’état signalé de la trappe et toujours autoriser la commande.",
  'xrz2/auto_12v_recharge_enabled':
      "Démarrer automatiquement le convertisseur CC/CC quand la tension 12 V baisse, véhicule verrouillé et hors charge.",
  'xrz2/auto_12v_threshold':
      "Tension sous laquelle la recharge automatique 12 V démarre.",
  'xrz2/dcdc_after_ignition_time':
      "Minutes pendant lesquelles le convertisseur CC/CC continue après la coupure du contact. Ménage les contacteurs.",
  'xrz2/dcdc_soc_limit@original':
      "Arrêter le convertisseur CC/CC quand la batterie de traction atteint cet état de charge. Sans valeur, le module utilise 50 ; sa page web affiche 80.",
  'xrz2/dcdc_soc_limit@fork':
      "Arrêter le convertisseur CC/CC quand la batterie de traction atteint cet état de charge.",
  'xrz2/dcdc_time_limit':
      "Arrêter le convertisseur CC/CC après ce nombre de minutes. 0 = seulement à la limite de SoC.",
  'xrz2/auto_ptc_enabled':
      "Activer automatiquement les chauffages PTC quand la température extérieure est dans la plage configurée.",
  'xrz2/auto_ptc_temp_min':
      "Activer les PTC au-dessus de cette température extérieure en degrés C.",
  'xrz2/auto_ptc_temp_max':
      "Activer les PTC en dessous de cette température extérieure en degrés C.",
  'xrz2/ignition_trigger_enabled':
      "Impulsion d’une seconde sur un port EGPIO, cinq secondes après la mise sous contact.",
  'xrz2/ignition_trigger_egpio':
      "Port EGPIO utilisé pour l’impulsion de contact.",
  'xrz2/awake_alert_time':
      "Minutes pendant lesquelles le V-CAN peut rester actif contact coupé sans raison avant l’envoi d’une alerte (un calculateur resté éveillé vide la batterie 12 V). 0 = désactivé, 240 au plus.",

  'xrk3': "Renault Kangoo de 3e génération, E-Tech Electric.",
  'xrk3/rangeideal': "Autonomie attendue en km à pleine charge.",
  'xrk3/UseBMScalculation':
      "Reprendre l’énergie chargée par session du compteur d’énergie du BMS, au lieu de l’intégrer dans le module à partir de la tension et du courant de la batterie.",
  'xrk3/hfm.rke_code':
      "Identité de la télécommande, apprise par le module à partir des boutons de déverrouillage et de coffre d’une clé d’origine et utilisée dans les commandes de télécommande qu’il envoie lui-même (verrouillage, déverrouillage, éclairage). 0 = pas encore apprise : l’identité connue de la variante du véhicule est utilisée. Vider pour la faire apprendre de nouveau.",
  'xrk3/coming_home_enabled':
      "Après le verrouillage, allumer les phares par la fonction d’éclairage de la télécommande pendant environ 30 secondes, si les feux de croisement étaient allumés à la coupure du contact.",
  'xrk3/remote_climate_enabled':
      "Détourner le bouton d’éclairage de la télécommande pour lancer la climatisation. Un appui dans les 30 secondes qui suivent le précédent est ignoré.",
  'xrk3/pv_charge_notification':
      "Mode photovoltaïque : supprimer les notifications de début et de fin de charge et envoyer un résumé au débranchement.",
  'xrk3/dtc_autoscan':
      "Lire les codes défaut de tous les calculateurs connus 30 secondes après la mise du contact et après le début de la charge. Les nouveaux DTC confirmés sont envoyés en alerte.",
  'xrk3/dtc_known':
      "DTC déjà signalés, tenus à jour par le module (« ECU:code », séparés par des espaces). Vider pour que chaque DTC actuel soit signalé à nouveau.",
  'xrk3/chargeport_egpio': "Port EGPIO qui ouvre la trappe de charge.",
  'xrk3/chargeport_ignore_state':
      "Ignorer l’état signalé de la trappe et toujours autoriser la commande.",
  'xrk3/auto_12v_recharge_enabled':
      "Démarrer automatiquement le convertisseur CC/CC quand la tension 12 V baisse, contact coupé, hors charge et sans préclimatisation en cours.",
  'xrk3/auto_12v_threshold':
      "Tension sous laquelle la recharge automatique 12 V démarre, de 11,0 à 14,0.",
  'xrk3/dcdc_after_ignition_time':
      "Minutes pendant lesquelles le convertisseur CC/CC continue après la coupure du contact, de 0 à 60. Ménage les contacteurs.",
  'xrk3/dcdc_soc_limit':
      "Arrêter le convertisseur CC/CC quand la batterie de traction atteint cet état de charge, de 5 à 100.",
  'xrk3/dcdc_time_limit':
      "Arrêter le convertisseur CC/CC après ce nombre de minutes. 0 = seulement à la limite de SoC.",
  'xrk3/ignition_trigger_enabled':
      "Impulsion d’une seconde sur un port EGPIO, cinq secondes après la mise sous contact.",
  'xrk3/ignition_trigger_egpio':
      "Port EGPIO utilisé pour l’impulsion de contact.",
  'xrk3/awake_alert_time':
      "Minutes pendant lesquelles le V-CAN peut rester actif contact coupé sans raison avant l’envoi d’une alerte (un calculateur resté éveillé vide la batterie 12 V). 0 = désactivé, 240 au plus.",

  'xse': "Smart ED et Smart EQ (451 et 453).",
  'xse/canwrite':
      "Autoriser l’écriture CAN et l’interrogation OBD. Certaines fonctions en dépendent.",
  'xse/rangeideal': "Autonomie idéale en km à pleine charge, de 90 à 200.",
  'xse/soc_rsoc':
      "Afficher l’état de charge réel au lieu de la valeur affichée par le véhicule.",
  'xse/suffrange':
      "Notifier ou arrêter la charge à cette autonomie en km. 0 = désactivé.",
  'xse/suffsoc':
      "Notifier ou arrêter la charge à cet état de charge en pourcentage. 0 = désactivé.",
  'xse/cell_interval_drv':
      "Intervalle en secondes de la surveillance des cellules en roulant. 0 = désactivé.",
  'xse/cell_interval_chg':
      "Intervalle en secondes de la surveillance des cellules en charge. 0 = désactivé.",
  'xse/cell_interval_awk':
      "Intervalle en secondes de la surveillance des cellules à l’éveil. Sous 30 secondes, le véhicule peut rester éveillé.",
  'xse/lockstate':
      "Lire l’état du verrouillage. Nécessaire seulement si l’état de portes externe est câblé au port d’extension.",
  'xse/gpio_highlow':
      "Inverser le sens EGPIO (haut vers bas au lieu de bas vers haut), pour verrouiller et déverrouiller.",
  'xse/doorlock.port': "Port EGPIO qui verrouille le véhicule.",
  'xse/doorunlock.port': "Port EGPIO qui déverrouille le véhicule.",
  'xse/doorstatus.port': "Entrée EGPIO portant l’état du verrouillage.",
  'xse/ignition.port': "Port EGPIO qui commande le contact.",
  'xse/egpio_timout': "Minutes pendant lesquelles le contact reste activé.",
  'xse/preclimatime': "Durée du préconditionnement en minutes.",
  'xse/autosetrecu':
      "Activer automatiquement le recyclage d’air. 0 = désactivé.",
  'xse/notify.trip':
      "Envoyer une notification avec les valeurs du trajet à la fin du parcours.",
  'xse/reset.trip.charge':
      "Remettre à zéro les compteurs de trajet au début de la charge au lieu du début du trajet.",
  'xse/reboot':
      "Minutes sans connexion au serveur V2 avant de redémarrer le réseau. 0 = désactivé.",
  'xse/doreboot':
      "Déclenche un redémarrage du module. Réinitialisé ensuite par le firmware.",

  'xsq': "smart EQ fortwo et forfour (453).",
  'xsq/canwrite':
      "Autoriser l’écriture CAN en permanence, nécessaire à l’interrogation OBD et au préconditionnement.",
  'xsq/canwrite.caron':
      "N’autoriser l’écriture CAN que lorsque le véhicule est allumé.",
  'xsq/canwrite.caroff':
      "N’autoriser l’écriture CAN que lorsque le véhicule est éteint.",
  'xsq/canwrite.sleep':
      "Vider la liste d’interrogation pendant le sommeil du véhicule.",
  'xsq/suffrange':
      "Notifier ou arrêter la charge à cette autonomie en km. 0 = désactivé.",
  'xsq/suffsoc':
      "Notifier ou arrêter la charge à cet état de charge en pourcentage. 0 = désactivé.",
  'xsq/full.km':
      "Autonomie en km à pleine charge servant de base à l’autonomie idéale, 126 WLTP ou 155 NEDC.",
  'xsq/bcvalue': "Afficher la valeur kWh aux 100 km lue par OBD.",
  'xsq/resettrip':
      "Remettre à zéro les compteurs de trajet au début de la charge au lieu du début du trajet.",
  'xsq/resettotal':
      "Remettre à zéro les kWh aux 100 km calculés à la mise sous contact. Se désactive après la remise à zéro.",
  'xsq/reset.notify':
      "Envoyer une notification avec les valeurs du trajet lors de la remise à zéro.",
  'xsq/extended.stats':
      "Afficher les statistiques étendues avec les données d’entretien et de trajet. Non recommandé pour l’application iOS.",
  'xsq/12v.charge':
      "Recharger la batterie 12 V sur alerte de tension basse au moyen du préconditionnement.",
  'xsq/rebootnw':
      "Minutes sans connexion au serveur avant de redémarrer le réseau. 0 = désactivé.",
  'xsq/led':
      "LED d’état sur EGPIO 7 à 9 : rouge sans internet, bleu avec internet, vert V2 connecté.",
  'xsq/unlock.warning':
      "Alerter lorsque le véhicule est garé déverrouillé depuis dix minutes.",
  'xsq/door.warning':
      "Alerter lorsque le véhicule est garé portes ouvertes depuis dix minutes.",
  'xsq/park.timeout':
      "Secondes de stationnement avant le contrôle des alertes de véhicule déverrouillé et de portes ouvertes.",
  'xsq/indicator':
      "Faire clignoter les clignotants lors du verrouillage et du déverrouillage à distance. xsq preset supprime ce réglage, ce qui le désactive.",
  'xsq/gps.log':
      "Envoyer un historique GPS pendant la conduite afin de combler les coupures de connexion.",
  'xsq/service.time':
      "Jours avant le prochain entretien. -1 = inconnu, lu depuis le véhicule.",
  'xsq/calc.adcfactor':
      "Recalculer le facteur ADC 12 V une fois par charge CC/CC à partir de la tension lue par CAN.",
  'xsq/bms.alert.above.cycles':
      "Déclencher une alerte BMS lorsque le contacteur HT a commuté ce nombre de fois. Après chaque alerte, le module relève le seuil lui-même.",
  'xsq/bms.contactor.1h.limit':
      "Nombre maximal de cycles de contacteur par heure avant alerte.",
  'xsq/tpms.temp': "Afficher les températures des pneus.",
  'xsq/tpms.alert.enable':
      "Émettre des alertes en cas de pression de pneu trop basse ou trop haute.",
  'xsq/tpms.front.pressure': "Pression cible des pneus avant en kPa.",
  'xsq/tpms.rear.pressure': "Pression cible des pneus arrière en kPa.",
  'xsq/tpms.value.warn':
      "Écart en kPa par rapport à la pression cible déclenchant un avertissement.",
  'xsq/tpms.value.alert':
      "Écart en kPa par rapport à la pression cible déclenchant une alerte.",
  'xsq/obdii.743':
      "Interroger le calculateur 743, par ex. les données d’entretien.",
  'xsq/obdii.745':
      "Interroger le calculateur 745, par ex. l’état du verrouillage.",
  'xsq/obdii.745.tpms':
      "Interroger toutes les données TPMS (pression, température, alerte). Désactivé = pression seule.",
  'xsq/obdii.79b':
      "Interroger le calculateur 79b, par ex. l’état de la batterie haute tension.",
  'xsq/obdii.79b.cell':
      "Interroger le moniteur de cellules du BMS (tensions, températures, résistances).",
  'xsq/obdii.7e4':
      "Interroger le calculateur 7e4, par ex. la présence du câble de charge.",
  'xsq/obdii.7e4.dcdc': "Interroger les valeurs du convertisseur CC/CC.",
  'xsq/cfg.preset.ver':
      "État : version du préréglage de configuration appliqué en dernier, fixée par le module.",
  'xsq/12v.trickle.time':
      "Minutes de durée d’une charge d’entretien 12 V. De 5 à 30.",
  'xsq/12v.trickle.park.days':
      "Jours de stationnement avant une charge d’entretien 12 V programmée. 0 = désactivé.",
  'xsq/12v.trickle.park.time':
      "Heure locale (HH:MM) de la charge d’entretien 12 V programmée.",
  'xsq/12v.trickle.park.duration':
      "Minutes de durée de la charge d’entretien 12 V programmée. De 5 à 30.",
  'xsq/charge12v.threshold':
      "Saisie de la page de charge d’entretien : fixe vehicle 12v.alert à 12v.ref moins cette tension. Écrite seule, elle ne change rien.",
  'xsq/dcdc.log':
      "Envoyer chaque minute pendant la charge un journal du convertisseur DC-DC comme notification de données.",
  'xsq/calc.adcfactor.base':
      "Lequel des facteurs ADC 12 V calculés est appliqué (indice ; 2 = moyenne tronquée).",
  'xsq/canwrite.alert':
      "Verrouille toutes les options d’écriture CAN après un saut inattendu des cycles du contacteur HV ; le module l’active lui-même lors d’un tel saut. Désactivé, le verrou est levé.",
  'xsq/12v.trickle.charging':
      "Tension 12 V en dessous de laquelle une charge d’entretien démarre.",

  'xtr': "Tesla Roadster.",
  'xtr/cooldown.current':
      "Courant de charge en A pendant le refroidissement de la batterie.",
  'xtr/cooldown.templimit':
      "Température de batterie en degrés C à laquelle le refroidissement s’arrête.",
  'xtr/cooldown.timelimit': "Durée maximale du refroidissement en minutes.",
  'xtr/digital.speedo':
      "Afficher un indicateur de vitesse numérique au tableau de bord.",
  'xtr/digital.speedo.reps':
      "Nombre de répétitions de chaque trame de l’affichage numérique.",
  'xtr/protect.lock':
      "Refuser les commandes susceptibles de déverrouiller le véhicule en roulant.",

  'xvu': "VW e-Up, Skoda Citigo-e iV et SEAT Mii electric.",
  'xvu/canwrite':
      "Autoriser l’écriture CAN. L’interrogation OBD et la climatisation en dépendent. Équivaut à la fonction 15 de l’application.",
  'xvu/modelyear':
      "Année modèle. Définit des paramètres qui diffèrent avant 2020, par ex. la capacité de la batterie.",
  'xvu/con_obd': "CAN1 est raccordé à la prise OBD2.",
  'xvu/con_t26': "CAN3 est raccordé au connecteur T26A sous le siège passager.",
  'xvu/cc_onbat':
      "Autoriser la climatisation sur la batterie de traction. Équivaut à la fonction 22 de l’application.",
  'xvu/cc_temp':
      "Température intérieure cible en degrés C pour la climatisation.",
  'xvu/chg_climit':
      "Limite de courant de charge en A réglée dans le véhicule. L’installation peut la réduire davantage.",
  'xvu/chg_soclimit':
      "Limite de charge en pourcentage utilisée en l’absence de programmation.",
  'xvu/chg_autostop':
      "Arrêter automatiquement la charge lorsque la limite est atteinte.",
  'xvu/chg_workaround':
      "Activer le contournement pour les véhicules qui interrompent la charge après un réveil.",
  'xvu/ctp.maxpower':
      "Limite de puissance de charge en kW utilisée pour estimer le temps restant. 0 = sans limite.",
  'xvu/bat.soh.source':
      "Source de l’état de santé : vw (valeur officielle par OBD), charge (capacité de charge) ou range (estimation d’autonomie).",
  'xvu/bms.autoreset':
      "Réinitialiser automatiquement les statistiques de cellules au début de chaque charge.",
  'xvu/cell_interval_drv':
      "Intervalle en secondes de la surveillance des cellules en roulant. 0 = désactivé.",
  'xvu/cell_interval_chg':
      "Intervalle en secondes de la surveillance des cellules en charge. 0 = désactivé.",
  'xvu/cell_interval_awk':
      "Intervalle en secondes de la surveillance des cellules à l’éveil. Sous 30 secondes, le véhicule peut rester éveillé.",
  'xvu/dc_interval':
      "Intervalle en secondes de l’interrogation en charge continue. 0 = utiliser l’intervalle de charge.",
  'xvu/notify.charge.start.delay':
      "Secondes après le début de la charge avant de notifier, le temps de connaître le type de charge.",
  'xvu/serv_warn_days':
      "Alerter ce nombre de jours avant le prochain entretien.",
  'xvu/serv_warn_range': "Alerter ce nombre de km avant le prochain entretien.",
  'xvu/tpms_warn':
      "Écart de pression des pneus en kPa déclenchant un avertissement.",
  'xvu/tpms_alert':
      "Écart de pression des pneus en kPa déclenchant une alerte.",
  'xvu/log.socmon.storetime':
      "Jours de conservation des enregistrements du moniteur d’état de charge. 0 = ne pas journaliser.",
  'xvu/log.chargecap.storetime':
      "Jours de conservation des enregistrements de capacité de charge. 0 = ne pas journaliser.",
  'xvu/log.chargecap.cpstep':
      "Pas en pourcentage de charge entre deux enregistrements de capacité de charge.",
  'xvu/log.chargecap.minvalid':
      "Tension de charge minimale en V pour qu’un enregistrement de capacité soit valide.",

  'xte': "Plateforme Toyota e-TNGA : Toyota bZ4X et Subaru Solterra.",
  'xte/tpms.pressure.warn':
      "Pression de pneu en kPa en dessous de laquelle un avertissement est émis.",
  'xte/tpms.pressure.alert':
      "Pression de pneu en kPa en dessous de laquelle une alerte est émise.",
  'xte/tpms.temp.warn':
      "Température de pneu en degrés C au-dessus de laquelle un avertissement est émis.",
  'xte/tpms.temp.alert':
      "Température de pneu en degrés C au-dessus de laquelle une alerte est émise.",
  'xte/bat.nominal.ah':
      "Capacité nominale de la batterie en Ah pour l’état de santé. 0 = automatique, connue uniquement pour la batterie à 96 cellules.",
  'xte/bat.nominal.volt':
      "Tension nominale de la batterie en V. 0 = automatique, connue uniquement pour la batterie à 96 cellules.",

  'xvc': "VW Crafter (depuis 2017, moteur thermique).",
  'xvc/tank.capacity':
      "Capacité du réservoir en litres, pour convertir le niveau de carburant en litres.",
  'xvc/probe.interval':
      "Secondes entre deux interrogations de contrôle lorsque le véhicule est éteint. Un intervalle plus court sollicite davantage la batterie 12 V. 0 = désactivé.",
  'xvc/probe.idle':
      "Secondes entre deux interrogations de contrôle une fois le véhicule éteint depuis probe.idle.after minutes.",
  'xvc/probe.idle.after':
      "Minutes après l’arrêt avant que l’interrogation ralentisse à probe.idle. 0 = ne jamais ralentir.",

  'xvg': "VW e-Golf.",

  'xji': "Jaguar I-Pace.",
};
