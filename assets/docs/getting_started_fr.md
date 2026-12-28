# Du carton à l'application

Ce guide parcourt tout le chemin une fois : module OVMS neuf, téléphone,
connexion qui fonctionne. Comptez une dizaine de minutes. Il ne faut ni
connaissances préalables ni ordinateur — ce qu'il faudrait autrement recopier à
la main, l'application le génère et l'écrit elle-même.

> **Quel est mon chemin ?** Avec un compte sur le serveur PyOVMS Turboserv
> (`turboserv.0-c.de`), existant ou à créer, les cinq étapes ci-dessous sont
> tout le chemin. Si vous exploitez votre propre broker MQTT ou un serveur OVMS
> V2, l'application s'y connecte sous *Autre serveur*, et le module se
> configure par sa propre interface web — voir *Si vous préférez le faire à la
> main* à la fin.

## Ce qu'il vous faut

- Un module OVMS en état d'usine (V3.3 ou Lilygo)
- Votre téléphone avec cette application
- Le nom et le mot de passe d'un wifi domestique qui porte jusqu'à la place de
  stationnement — ou une carte SIM, si votre module a un modem

## 1. Créer un compte

[[anchor:register]]

Créez un compte sur Turboserv et confirmez l'e-mail. Vous y choisissez le **mot
de passe du compte**, votre accès au serveur dans cette application et dans un
navigateur.

[[action:register]]

> **Faites-le sur votre réseau habituel.** L'inscription a besoin d'internet.
> Le wifi du module est l'affaire de l'application, plus tard — et elle seule
> l'utilise, votre téléphone garde sa connexion.

## 2. Se connecter dans l'application

[[anchor:login]]

Connectez-vous avec le même compte. L'application obtient ainsi son propre
accès : aucune clé à copier, rien à saisir deux fois.

[[action:login]]

Si le compte n'a pas encore de véhicule, l'application vous emmène directement
à la configuration du module. Installez-le d'abord, comme décrit à l'étape 3.

## 3. Installer le module

Si votre module a des données mobiles, insérez d'abord la carte SIM. Branchez
ensuite le module sur la prise OBD. Elle se trouve presque toujours dans le
plancher côté conducteur, sous le volant.

Le module démarre seul et ouvre son propre réseau wifi après environ une
minute.

## 4. Configurer le module

[[anchor:setup]]

L'assistant prend le relais ici. Vous donnez un nom au véhicule, et il
l'enregistre sur le serveur.

[[action:setup]]

L'application se connecte ensuite au wifi du module — vous ne faites que
confirmer la demande de votre téléphone. Si cela échoue, l'assistant montre les
identifiants et vous vous connectez à la main : réseau `OVMS`, mot de passe
`OVMSinit`. Ce sont les valeurs d'usine du firmware.

L'assistant demande alors quatre choses :

- **Le véhicule.** La liste des types de véhicule vient du module lui-même et
  dépend de son firmware. Cherchez par nom ou par code. Si votre voiture
  manque, choisissez *Absent de la liste*. L'assistant reprend les unités et le
  fuseau horaire de l'application et du téléphone.
- **Comment le module se connecte.** Carte SIM, wifi domestique, ou les deux.
  Vous pouvez rechercher votre wifi domestique. Pour la SIM il vous faut
  l'**APN** de votre opérateur ; laissé vide, « internet » est écrit, ce qui
  convient à la plupart des cartes ordinaires. Une SIM IoT ou professionnelle a
  généralement le sien.
- **Le mot de passe du module.** Il est déjà rempli. Enregistrez-le et cochez
  *J'ai enregistré ce mot de passe*.
- **Le PIN du véhicule.** Au moins quatre chiffres, choisis par vous. Le module
  le demande pour verrouiller et déverrouiller la voiture et pour le mode
  voiturier.

Avec *Configurer le module*, l'assistant écrit le tout dans le module et
affiche la progression. Le module redémarre ensuite et se connecte par votre
wifi domestique ou par la SIM.

> À partir du redémarrage, le wifi du module porte l'identifiant de votre
> véhicule et utilise le mot de passe du module. L'application remplit les deux
> pour vous, pour que vous puissiez plus tard vous connecter directement à la
> voiture même sans réseau.

## 5. Est-ce que ça a marché ?

Comptez une à deux minutes après le redémarrage avant que la voiture ne se
signale. Trois endroits montrent jusqu'où elle est arrivée :

1. **Dans l'application** : le véhicule apparaît et affiche un niveau de
   charge. C'est terminé.
2. **Sur l'interface web du serveur** (`turboserv.0-c.de`) : le véhicule est
   listé `Online (V3)`. S'il indique `Offline`, le module n'atteint pas le
   serveur — généralement à cause du wifi.
3. **Sur le module lui-même** (`http://192.168.4.1`, utilisateur `admin`) :
   s'il est connecté à internet mais que le serveur ne le voit pas, les
   identifiants sont généralement faux.

## Si quelque chose coince

- **L'assistant ne trouve pas le module.** Il est généralement encore en train
  de démarrer — laissez-lui une minute et réessayez. S'il a déjà été configuré,
  son réseau ne s'appelle plus `OVMS` : ouvrez *Module déjà configuré ?
  Indiquez son réseau* et saisissez son réseau et son mot de passe actuels.
- **Le module demande son mot de passe pendant la configuration.** Il a alors
  déjà été configuré. Saisissez le mot de passe actuel du module, ou choisissez
  *Réinitialiser aux réglages d'usine*. Cela efface toute sa configuration et
  c'est le meilleur choix pour un module de seconde main.
- **Le téléphone demande l'autorisation réseau local.** Accordez-la — sans
  elle le système jette les requêtes de l'application en silence et le module
  semble mort. Une fois refusée, elle se réaccorde après coup : sur Android
  sous *Réglages → Applications → OVMS Connect → Autorisations*, sur iOS sous
  *Réglages → Confidentialité et sécurité → Réseau local*.
- **Le wifi du module n'apparaît pas.** Attendez environ une minute. Certaines
  voitures coupent l'alimentation de la prise OBD après un arrêt prolongé —
  ouvrez une porte ou mettez brièvement le contact.
- **Le véhicule reste hors ligne.** Vérifiez que votre wifi porte vraiment
  jusqu'à l'endroit où la voiture est garée. C'est la cause la plus fréquente.
- **Changer le wifi ou la SIM plus tard.** Cela se fait sous *Plus →
  Configuration du module*, sur les pages *Wifi* et *Réseau mobile*.

## Les mots de passe en un coup d'œil

Plusieurs mots de passe apparaissent en même temps et se confondent
facilement :

- **Mot de passe du compte** — votre accès au serveur, dans cette application
  et dans un navigateur. Vous le choisissez à l'inscription.
- **Mot de passe du module** — protège l'interface web du module.
  L'application en propose un et l'écrit ; **c'est celui-là qu'il faut
  conserver.**
- **PIN du véhicule** — le module le demande pour verrouiller et déverrouiller
  la voiture et pour le mode voiturier. L'application le demande à chaque fois
  et ne l'enregistre pas ; **retenez-le.**
- **Mot de passe du wifi domestique** — vous le connaissez déjà.
- **Mot de passe serveur du module** — l'application le génère et l'inscrit des
  deux côtés. Vous n'en avez pas besoin.

> Un module neuf n'a **pas** de mot de passe de module. Tant qu'aucun n'est
> défini, n'importe qui à portée radio peut ouvrir son interface web — et
> piloter la voiture par là. C'est pourquoi l'assistant en définit un.

## Si vous préférez le faire à la main

Le module embarque son propre assistant de configuration
(`http://192.168.4.1`, utilisateur `admin`, mot de passe vide au départ). Il
couvre le mot de passe du module, le wifi et la mise à jour du firmware.

Deux choses comptent là :

- Son étape 4 configure le **Serveur V2**. Le chemin décrit ici passe par le
  **Serveur V3 (MQTT)**, qu'il faut ajouter ensuite sous
  *Config → Server V3 (MQTT)* — sans lui l'application reste vide.
  L'application sait aussi parler directement à un serveur V2. C'est un type de
  serveur à part : il se choisit sous *Config → Connexion au serveur → Autre
  serveur* et n'a besoin d'aucune des étapes ci-dessus.
- Désactivez le gestionnaire de mots de passe en vous connectant au module.
  Certains navigateurs remplissent l'ID du véhicule comme identifiant ; le bon
  est `admin`.

Les valeurs pour Turboserv sont générées par l'assistant *Ajouter un véhicule*
sur `turboserv.0-c.de`.
