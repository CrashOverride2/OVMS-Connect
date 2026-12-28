## 2.4.3

### Nouveautés

- Configuration PyOVMS : un destinataire e-mail indique maintenant si son adresse n’est pas encore confirmée. Le serveur envoie d’abord à toute nouvelle adresse un e-mail avec un lien, puis les notifications une fois celui-ci confirmé ; vous pouvez aussi y renvoyer le lien. Nécessite un serveur OVMS à partir de la version 2.8.0.

### Corrections

- Commandes : les boutons, l’assistant vocal et les raccourcis n’annoncent un succès que si la commande a réellement été envoyée. Si le module refuse une commande ou ne répond pas, par exemple lors d’un verrouillage avec un mauvais code PIN, l’app l’indique désormais. Le code PIN parvient aussi au module avec les raccourcis de verrouillage, de déverrouillage et du mode voiturier.
- Plusieurs véhicules : après un changement de véhicule, une page du module ouverte, la programmation de la climatisation ou une commande en attente pouvaient encore atteindre le mauvais véhicule. C’est corrigé.
- Les alertes de pneus et de batterie du niveau le plus élevé n’étaient pas affichées comme une alarme.
- Connexion : plus stable après des tentatives interrompues et des changements rapides de véhicule. Sans réseau, les dernières valeurs restent visibles, des identifiants erronés sont signalés comme tels, et un serveur V2 qui ne répond pas ne bloque plus l’app sur « Connexion ».
- Configuration du module : un réglage n’est considéré comme enregistré que si le module le confirme précisément. Les accents et caractères spéciaux arrivent inchangés. Si le module refuse la lecture, les valeurs par défaut ne s’affichent plus à la place.
- Mise à jour du firmware : si le téléphone perd le réseau peu avant la fin, la mise à jour n’est plus annoncée comme réussie.
- Widgets : la « dernière mise à jour » indique l’âge des données du véhicule au lieu de « À l’instant ». Ils conservent leur véhicule et leurs réglages lorsque l’écran d’accueil est restauré.
- Petit widget : il s’adapte désormais à la hauteur de son emplacement sur l’écran d’accueil. Sur une seule ligne de la grille, la température et le kilométrage restent visibles au lieu d’être coupés, et avec plus de place la jauge s’agrandit.
- Les véhicules supprimés ne laissent plus de données dans les widgets, et cet appareil ne reçoit plus de notifications push pour eux.
- Balayage entre les onglets : les balayages rapides et légèrement inclinés sont reconnus de façon fiable, même sur l’image du véhicule.
- Éditeur de disposition : la réinitialisation et l’importation demandent désormais confirmation.
- Historique et trajets : les courbes choisies sont conservées après une erreur de chargement, les statistiques sont justes même lors du changement d’heure, et les points sans coordonnées ne déforment plus l’itinéraire.
- Sécurité : la clé API reste sur votre serveur lorsqu’une requête est redirigée, et les codes PIN de la SIM ainsi que les clés dans les adresses de cartes n’apparaissent plus dans le journal.

## 2.4.2

### Nouveautés

- Balayer entre les onglets : sur un téléphone, un balayage vers la gauche ou la droite mène à l’onglet suivant ou précédent. La carte et l’image agrandie du véhicule gardent le balayage pour elles – là, vous changez comme avant avec la barre du bas.

### Corrections

- Configuration du module : via la connexion au serveur, des pages comme « Réseau mobile » affichaient parfois toutes les valeurs par défaut alors que le module avait bien enregistré les valeurs modifiées. Le module refuse une requête lorsqu’il en traite trop à la fois ; l’app redemande désormais au lieu de lire ce refus comme « rien d’enregistré ».

## 2.4.1

### Nouveautés

- Historique : jusqu’à quatre courbes peuvent être superposées, chacune dans sa propre couleur – l’état de charge et la température extérieure, par exemple. Les courbes d’unités différentes ont chacune leur propre échelle, la première à gauche, la seconde à droite ; touchez le graphique pour les valeurs exactes. Votre choix est conservé et fait partie de la sauvegarde de configuration.
- Historique : en plus d’un jour à un an, il y a maintenant « 3 heures » et une période personnalisée, avec le début et la fin de votre choix.
- Historique : les courbes sont désormais lisses au lieu d’être en escalier – une valeur reste valable jusqu’à la suivante, seules les transitions sont arrondies. Pincez à deux doigts pour zoomer sur la période et vous y déplacer ; un bouton en haut à droite affiche à nouveau tout. Tournez le téléphone et le graphique occupe tout l’écran.
- Les boutons du tableau de bord se modifient désormais aussi dans Paramètres → Champs du tableau de bord → Boutons – tout ce qui concerne le tableau de bord au même endroit. La recherche des paramètres les y trouve. Dans Commandes du véhicule, le bouton ouvre toujours le même éditeur.
- En-tête plus compact : la barre de titre et la ligne de connexion en dessous prennent moins de hauteur, ce qui laisse plus de place au tableau de bord et aux autres pages. La ligne de connexion a maintenant toujours la même hauteur, y compris pendant la connexion.
- Configuration du module : un réseau WiFi peut désormais être ouvert (sans mot de passe) et recevoir sa propre adresse MAC. Nouveau également : « Préférer le cellulaire quand le véhicule est allumé » et – avec le firmware original actuel – « En ligne seulement avec connexion au serveur », les coupures de la gestion d’énergie liées au WiFi et l’économie d’énergie périodique pour les véhicules longtemps immobilisés.
- Configuration du module : nouvelles pages pour le serveur V2 (pour les apps OVMS classiques), le serveur web du module, les notifications Pushover avec message de test et le mot de passe du module – quand l’app le change, elle utilise aussitôt le nouveau pour la connexion directe et, si vous le souhaitez, pour le point d’accès. Avec le firmware original actuel, l’heure et le fuseau horaire peuvent venir du réseau cellulaire.
- Éditeur de configuration : descriptions pour la charge d’entretien 12 V de la smart EQ et les nouveaux réglages du serveur V2.

### Corrections

- Réglages WiFi du module : les entrées annexes d’un réseau (IP fixe, MAC propre) apparaissaient comme des réseaux à part et restaient après la suppression du réseau.
- Gestion d’énergie : « Arrêt après alerte 12 V » n’est plus proposé avec le firmware original actuel, où plus rien ne lit ce réglage.
- Éditeur de configuration : deux réglages de la Twingo que le module supprime au démarrage ne sont plus proposés ; la valeur par défaut du redémarrage réseau de la smart EQ est désormais juste (20 au lieu de 30 minutes), et la description du correctif pneus du serveur V2 pour une ancienne app dit maintenant ce qu’il fait.

## 2.4.0

### Nouveautés

- Historique : dans « Plus », l’app affiche l’historique des principales valeurs de votre véhicule – état de charge, autonomie, santé de la batterie, tensions, températures, compteur kilométrique et plus – sur des périodes d’un jour à un an. Une interruption de la ligne signifie que le véhicule n’était pas joignable pendant ce temps. Nécessite un serveur OVMS qui enregistre l’historique ; il s’active pour chaque véhicule dans les Paramètres, sous « Configuration PyOVMS ».
- Carte d’état du véhicule repensée (Paramètres → Champs du tableau de bord → État du véhicule) : au-dessus de la barre de charge, trois places fixes ; en dessous, des lignes que vous créez vous-même – glissez une valeur sur une place, dans une ligne, ou sur le + pour une nouvelle ligne. Par défaut, les valeurs au-dessus de la barre sont aussi grandes que l’état de charge.
- L’état de charge est désormais une valeur comme les autres : déplacez-le, changez sa taille, affichez-le seulement dans certains états ou retirez-le. Il emporte l’icône d’état de la carte. Votre carte actuelle le garde là où il était.
- La barre de charge peut afficher n’importe quelle métrique, avec son propre minimum et maximum – touchez la barre dans l’éditeur.

### Corrections

- Le tableau de bord ne saute plus : quand une valeur de la carte d’état du véhicule apparaissait ou disparaissait – la perte de charge pendant la charge, par exemple –, la ligne se coupait et tout ce qui suivait se déplaçait. Chaque valeur a maintenant une place fixe ; sans valeur, elle reste libre, et une valeur trop longue est réduite ou raccourcie au lieu d’être coupée.

## 2.3.11

### Nouveautés

- Options pour les développeurs : le mode développeur enregistre un journal de diagnostic à consulter et à joindre à un rapport de bug.
- Configuration du module : débit du modem et retour au firmware précédent après une mise à jour ratée (firmware récent).
- Mise à jour du firmware : si le module refuse une image, l’app en indique la raison.

### Corrigé

- Connexion wifi directe : une valeur invalide du module faisait disparaître des groupes entiers de données, comme les températures extérieure et intérieure ou l’éclairage.
- La connexion wifi directe ne recevait aucune donnée en direct si un mot de passe était défini sur le module.

## 2.3.10

### Corrigé

- Le symbole du véhicule manquait parfois sur la carte – sur l'onglet carte comme sur la carte ouverte depuis un point de recharge, surtout pour un véhicule à l'arrêt. Il s'affiche désormais de façon fiable, tout comme les points de recharge.
- Les entrées longues des listes de sélection ne débordent plus du champ, par exemple lors du changement de mode wifi dans la configuration du module ou du choix d'un serveur. Un texte trop long est désormais abrégé par « … ».

## 2.3.9

### Nouveau

- Si plusieurs véhicules sont enregistrés, le balayage fonctionne maintenant partout : le nom dans la barre de titre y répond sur tous les onglets qui l'affichent – véhicule, carte et plus – et non plus seulement sur le tableau de bord.
- Une barre de titre épurée : elle ne contient plus que la cloche, le nom du véhicule et au plus un bouton de l'onglet, et le nom est bien au centre sur chaque onglet. Pour changer de véhicule, balayez le nom. Pour actualiser, tirez la page vers le bas, désormais aussi sur l'onglet du véhicule. La connexion WiFi directe est le symbole WiFi de la ligne de connexion, sur chaque page.
- Au premier démarrage, l'application propose une courte visite de ses cinq pages. Si vous la refusez, les autres astuces restent aussi désactivées jusqu'à ce que vous les réactiviez dans les paramètres.

### Corrigé

- Tous les identifiants sont désormais conservés dans le coffre sécurisé de l'appareil : le mot de passe du module, la clé de son point d'accès, les mots de passe des véhicules et les clés d'API. Une sauvegarde de configuration ne les emporte plus avec elle. Les raccourcis de commande sont en outre signés et n'exécutent que la commande pour laquelle ils ont été créés, et un lien vers un véhicule bascule uniquement vers un véhicule déjà enregistré.
- Autour du module : s'il refuse de redémarrer, l'application le dit et le propose à nouveau. Une actualisation n'écrase plus les valeurs que vous venez d'écrire. Et les réglages wifi vous signalent aussitôt qu'un nom de réseau ou un mot de passe est trop long.
- La liaison avec le module tient mieux : une connexion rompue est fermée proprement, les reconnexions sont plus fiables et les notifications en double disparaissent.
- Corrections mineures : un widget qui suit le véhicule sélectionné affiche les bonnes valeurs dès le changement. Une modification du tableau de bord ou de la disposition qui ne peut pas être enregistrée ne disparaît plus sans rien dire. Et si une archive de carte hors ligne ne peut pas être ouverte, la carte standard s'affiche à la place d'une carte vide.

## 2.3.8

### Corrigé

- Après un changement de véhicule, la ligne d’état affichait parfois « Données périmées » alors que le véhicule sélectionné était joignable normalement. Les données en direct d’un autre véhicule ne l’influencent plus.
- Sur certains appareils, la carte ne trouvait pas votre propre position : après l’autorisation de la localisation, l’indicateur de chargement tournait sans fin. Le suivi de la position et la navigation fonctionnent à nouveau.

## 2.3.7

### Nouveautés

- Avec plusieurs véhicules, balayez vers la gauche ou la droite sur le nom du véhicule dans la barre de titre du tableau de bord pour passer au suivant ou au précédent. Des points sous le nom indiquent le véhicule sélectionné.

### Corrigé

- Un appui sur un widget de l’écran d’accueil ouvre l’app sans reconstruire la vue, même quand le véhicule est déjà affiché. Les onglets ouverts conservent leur état.

## 2.3.6

### Nouveautés

- Une barre indique la progression du chargement d’un fichier journal du module.
- Pendant la connexion au WiFi du module, la ligne d’état compte les secondes.
- L’éditeur de configuration connaît la Renault Kangoo 3 E-Tech et davantage de réglages de la Zoe Ph2.

### Corrigé

- La connexion au WiFi du module restait parfois bloquée jusqu’au redémarrage de l’app.
- Les données en direct apparaissent plus vite après la connexion.
- La liste des véhicules et les notifications ne se perdent plus, et changer rapidement de véhicule ne mélange plus les valeurs.
- Si la connexion directe au module se coupe, l’app se reconnecte au lieu d’afficher d’anciennes valeurs.
- « Ignorer les erreurs de certificat » s’applique désormais dans toute l’app.
- Moins de consommation de batterie.
- Configuration du module : les données mobiles restent sélectionnables même si le module ne répond pas.
- Les raccourcis ne redémarrent plus l’app si elle est déjà ouverte.
- Si l’app ne peut pas démarrer, elle affiche une page d’erreur avec « Réessayer » au lieu de rester bloquée.

## 2.3.5

### Nouveautés

- **Widgets d'écran d'accueil personnalisables** : chaque widget a désormais ses propres réglages, choisis à sa pose et que l'on change ensuite en modifiant le widget. Choisissez les trois valeurs qu'il affiche (autonomie, temps jusqu'à la charge complète, température de la batterie, de l'habitacle ou extérieure, puissance de charge, compteur kilométrique, batterie 12 V, portes, limite de charge), son thème (sombre, clair, selon le système ou le thème de l'app), une couleur d'accent (selon l'état de charge, celle de l'app, celle du véhicule ou une couleur au choix), la façon d'afficher l'état de charge (arc, anneau, barre ou le nombre seul), l'autonomie estimée ou idéale et ce qu'ouvre un appui (aperçu, véhicule, carte, recharge, batterie, programmateur de climatisation, trajets ou journaux de recharge). De nouvelles tailles de widget s'y ajoutent.
- **Boutons du tableau de bord sur une grille** : chacun des dix boutons a désormais une place fixe sur la grille 2×5 ; une place vide reste vide au lieu que ses voisins se décalent. Maintenez un bouton et faites-le glisser vers une autre place pour le déplacer ou échanger deux boutons ; relâchez-le sur place pour choisir une autre commande, comme avant. Si vous préférez éviter les trous, activez *Répartir les boutons uniformément* dans la configuration du tableau de bord : les boutons d'une rangée se partagent alors sa largeur.
- **Des vues sur les boutons** : toute vue de *Plus* – chronologie, trajets, journaux de recharge, programmateur de climatisation, console, configuration du module et toutes les autres – peut être placée sur un bouton du tableau de bord et s'ouvre alors d'un toucher, même sans connexion au véhicule.
- **Préclimatisation et recharge 12 V dans la chronologie** : avec un serveur PyOVMS à jour, la préclimatisation et la recharge de la batterie 12 V par le convertisseur CC/CC apparaissent comme des entrées propres à l'intérieur de l'arrêt où elles ont eu lieu – avec la température de l'habitacle, la tension 12 V et ce qu'elles ont coûté à la batterie de traction. Une préclimatisation qui a aussi rechargé la batterie 12 V forme une seule entrée qui montre les deux, chacune sur sa propre ligne. Elles sont reconnues à partir des métriques standard du module, donc pour toute intégration de véhicule qui les fournit. Les filtres en haut masquent séparément les trajets, les recharges ou ces événements.
- **Lieux de recharge sur la carte** : *afficher les points de recharge* regroupe désormais les recharges par lieu. En vue éloignée, les lieux proches fusionnent en un marqueur indiquant le nombre de recharges, et un appui dessus zoome jusqu'à ce qu'ils se séparent ; les marqueurs ne se superposent plus. Les bornes rapides (CC) sont orange avec un éclair, les lieux en CA bleus, et le badge compte les recharges sur place. Un appui sur un lieu affiche le nombre, l'énergie chargée, la puissance maximale et toutes les recharges.
- **Plus de valeurs pour les cartes du tableau de bord** : les champs de détail proposent désormais toutes les métriques standard du module – y compris tensions et températures des cellules, état du module, du réseau et du serveur – et, sous *Spécifiques au véhicule*, les métriques remontées par l'intégration de votre véhicule. Une métrique que vous ajoutez vous-même reçoit, sous son chemin, un nom court, une unité et une icône ; sans nom court, elle s'affiche sur la carte d'état du véhicule aussi compacte que les autres valeurs. Les champs sont enregistrés par véhicule : ceux que vous modifiez sont ceux du véhicule sélectionné.
- **Une carte d'état du véhicule à votre goût** : la carte de l'état de charge n'a plus de titre, et son icône se place désormais juste devant l'état de charge. Sous champs du tableau de bord → *État du véhicule*, vous modifiez la carte elle-même, telle que le tableau de bord l'affichera : ajoutez des valeurs – autonomie, température, puissance, pertes de charge, temps de charge ou toute autre métrique, y compris celles propres au véhicule –, puis touchez-en une pour la rendre petite, moyenne ou grande, la placer à côté de l'état de charge ou sous la barre et fixer quand elle apparaît : stationné, en conduite, en charge ou en production. Maintenez une valeur pour la faire glisser ailleurs. Un appui sur l'état de charge règle sa taille et son icône. Chaque véhicule a sa propre carte – vous modifiez celle du véhicule sélectionné. Le bouton des journaux de charge a quitté la carte ; placez plutôt *Journaux de charge* sur un bouton du tableau de bord.
- **Rétablir les champs du tableau de bord** : chaque onglet des champs du tableau de bord a un bouton qui le remet aux valeurs par défaut pour le véhicule sélectionné.
- **PIN du véhicule à la configuration du module** : l'assistant de configuration demande désormais le PIN que le module exige pour verrouiller, déverrouiller et pour le mode voiturier. Sans lui, un module fraîchement configuré refusait ces commandes.

### Corrections

- **Déplacer les champs du tableau de bord** : déplacer un champ ne fait plus monter une barre blanche depuis le bas de l'écran – le champ flotte sous le doigt comme une carte.
- **Lieu d'une recharge** : le point de recharge sur la carte est désormais une épingle dressée au-dessus de son emplacement – si la voiture y est encore garée, les deux symboles ne se recouvrent plus.
- **Courbe de recharge** : l'échelle de température sous la courbe de recharge affiche maintenant trois valeurs rondes – les nombres en haut et en bas ne se chevauchent plus.
- **Les trajets et les recharges défilent sans à-coups** : la page suivante est désormais chargée avant d'atteindre la fin de la liste, au lieu que la liste s'arrête en bas et attende sous un indicateur de chargement. Si une page ne peut pas être chargée, un bouton sous la liste réessaie.
- **Carte sur une tablette** : le bouton des trajets sur la carte referme de nouveau la liste des trajets à côté de la carte, au lieu de l'ouvrir une nouvelle fois.

## 2.3.4

### Nouveautés

- **Chronologie** (Plus → Chronologie) : trajets et charges réunis dans une seule liste, triés par date et regroupés par jour. Les trajets montrent leur aperçu de carte, les charges l’énergie ajoutée et le SoC gagné ; entre eux, combien de temps le véhicule est resté stationné et ce que la batterie a perdu entre-temps. Un trajet en cours figure en haut, et une entrée se supprime d’un glissement vers la gauche.

### Corrections

- **Journaux de charge** : une session dont le serveur n’a pas enregistré le SoC de départ n’apparaît plus comme une charge depuis 0 %. Une charge encore en cours d’enregistrement ne peut plus être supprimée d’un glissement, car la supprimer mettait fin à son enregistrement. Une session qui se termine sous son SoC de départ affiche la perte comme « −2,0 % » au lieu de « +-2,0 % ».
- **Trajets et journaux de charge** : une entrée déjà supprimée ailleurs – dans la chronologie ou sur un autre appareil – ne revient plus avec une erreur après un glissement. La liste des charges n’affiche plus une entrée en double quand une charge commence pendant le défilement, et « En cours » n’apparaît plus que pour une charge en cours d’enregistrement.
- **Trajets** : les aperçus de carte se chargent désormais aussi sur un serveur auto-hébergé avec un certificat auto-signé, et *Effacer le cache de la carte* les efface également.

## 2.3.3

### Nouveautés

- **Les trajets en cours** apparaissent désormais au-dessus de la liste des trajets, avec la distance, la durée et la consommation jusqu'ici ; la vue détaillée montre le parcours jusqu'à présent et se met à jour d'elle-même.
- **Réseau mobile** (Plus → Configuration du module) : le code PIN de la SIM, l'APN, le DNS, le type de réseau, le GPS et le GPS à l'arrêt se règlent désormais dans l'app, et plus seulement dans l'éditeur de paramètres. Un PIN corrigé lève le blocage laissé par un PIN erroné. Sur un firmware qui les prend en charge s'y ajoutent la version IP et le pare-feu. Le GPS et l'heure par GPS figurent aussi sous **Démarrage automatique**, à côté du modem.
- **Gestion de l'énergie** et — sur la smart EQ et la Think City — l'**affectation des capteurs TPMS** sur la page du véhicule ; **alertes vol et voiturier** dans les notifications ; l'**heure de la mise à jour automatique** sur la page du firmware ; options avancées de la connexion au serveur.
- L'assistant de configuration active le **GPS** et l'**heure par GPS** sur un module équipé d'un modem.
- L'**éditeur de paramètres** connaît les réglages du Toyota bZ4X/Subaru Solterra, davantage de ceux de la smart EQ, de la Twingo 3, de la Volt/Ampera et des MG, et ses valeurs par défaut des intervalles du serveur sont corrigées.

### Corrections

- Une rafale de valeurs entrantes — juste après la connexion, par exemple — réécrivait plusieurs fois de suite le widget de l'écran d'accueil avec les mêmes données. Cela épuisait le quota quotidien d'actualisations du système, après quoi le widget ne se mettait plus à jour.
- La page du firmware pouvait indiquer comme serveur de mise à jour par défaut un serveur que le module n'utilise pas ; elle affiche désormais celui du module, par exemple `api.openvehicles.com`.
- L'éditeur de paramètres pouvait remplir une valeur par défaut prévue pour un autre firmware — par exemple un keepalive de 120 s au lieu de 1740 s. Les valeurs par défaut suivent désormais le firmware du module, et si sa version n'est pas encore connue, l'app la demande au module. Les réglages que le firmware du module ne lit pas sont signalés.
- L'envoi du firmware depuis le téléphone n'est plus proposé sur un firmware qui ne peut pas le recevoir — il restait bloqué jusqu'ici ; la page explique désormais pourquoi il manque.
- Changer de véhicule vidait définitivement la liste des notifications. Elle est désormais conservée : elle affiche les notifications de tous vos véhicules, chacune avec le nom de son véhicule, et peut être filtrée par véhicule. Les push reçus alors que l'app était fermée ou en arrière-plan y apparaissent désormais aussi.

## 2.3.2

### Nouveautés

- **Journal en direct** (Plus → Configuration du module, connecté au wifi du module) : le journal du module au fil de l'eau, avec un filtre, une pause et un bouton qui l'enregistre sur le téléphone ou le partage — pour cerner un problème à côté de la voiture. L'app l'enregistre dès la connexion, si bien que ce qui s'est passé juste avant d'ouvrir la page y est aussi.

### Corrections

- Une mise à jour du firmware qui avait réussi était parfois annoncée comme échouée alors que le module redémarrait déjà sur la nouvelle version.

## 2.3.1

### Nouveautés

- **Configurez votre module depuis l'app** (Plus → Configuration du module). Ce qui demandait jusqu'ici la console ou la page web du module est désormais une page de réglages dans l'app : Wifi, fuseau horaire, ce qui démarre à l'allumage, type de véhicule et PIN, connexion au serveur, notifications et journaux. Chaque réglage explique ce qu'il fait et montre la valeur d'usine.
- **Wifi** : voir comment le module est connecté, changer de mode, gérer les réseaux connus et le point d'accès du module.
- **Heure et fuseau** : choisir le fuseau horaire du module par région, pour que ses journaux et notifications portent la bonne heure.
- **Lieux** : créer et modifier les lieux que le module reconnaît — maison, travail, votre borne — et ce qui doit se passer quand la voiture arrive ou repart.
- **Diagnostic** : redémarrages et plantages, état du réseau et du mobile, carte SD — avec les actions correspondantes juste à côté.
- **Mise à jour du firmware** depuis l'app : chercher une nouvelle version, l'installer avec une barre de progression, choisir entre le canal stable et le canal edge, et revenir à la version précédente au besoin. Connecté au Wifi du module, vous pouvez aussi installer un fichier de firmware depuis le téléphone.
- **Fichiers journaux** : choisir ce que le module journalise et conserver le journal sur sa carte SD. Connecté au Wifi du module, vous pouvez consulter, filtrer, télécharger et supprimer les fichiers journaux.
- La liste de **tous les paramètres de configuration** se trouve désormais sous Configuration du module.
- **Éditeur de disposition** : une grille optionnelle — activez-la dans les outils, et les éléments que vous déplacez s'alignent par leur centre.
- **Carte et éditeur dégagés** : les boutons sur la carte et sur le véhicule se replient en un seul bouton et apparaissent en fondu quand vous en avez besoin ; après usage ils se replient d'eux-mêmes.
- De courtes présentations à la première ouverture des nouvelles pages.

### Corrections

- L'app démarre nettement plus vite ; la carte se charge ensuite et s'ouvre quand même sur votre véhicule.
- Le trajet est enregistré même quand la carte n'est pas ouverte, et un long trajet ne ralentit plus la carte.
- La carte restait parfois sur la vue du monde entier après le démarrage.

## 2.3.0

### Nouveautés

- **Première configuration plus simple** : l'app demande si vous avez déjà un compte et s'occupe du reste.
- **Guide de démarrage** dans l'app (Réglages → Support), étape par étape, avec le bouton de chaque étape à sa place.
- **Sauvegarde et restauration** : enregistrez tous vos réglages et vos propres images de véhicule dans un fichier à conserver ou à partager.
- **Sauvegarde dans le cloud** de vos réglages sur votre serveur OVMS, s'il le permet (PyOVMS 2.4 ou plus récent) — automatiquement à chaque changement, si vous le souhaitez. Après connexion sur un nouveau téléphone, l'app propose de les restaurer.
- **Prise en charge des anciens serveurs OVMS** qui utilisent le protocole V2 d'origine.
- **Commandes favorites** sur l'écran de la console, à portée d'un geste.
- **Votre véhicule sur la carte** : choisissez l'icône et la couleur du marqueur.
- **De courtes présentations** à la première ouverture d'un écran, pour montrer ce qui est facile à manquer.
- Les valeurs ne sont plus affichées avec plus de décimales que la voiture n'en transmet.
- Davantage de réglages connus pour le NIU GT Evo et la Renault Zoe (2ᵉ génération).

### Corrections

- Connexion sans mot de passe sur les serveurs OVMS récents (PyOVMS 2.2 ou plus récent).
- La saisie du code à deux facteurs expirait trop tôt.
- Plantage après la restauration d'une sauvegarde.
- Widgets de l'écran d'accueil après la restauration d'une sauvegarde.
- La plupart des messages d'erreur sont désormais traduits.
