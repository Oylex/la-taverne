---
title: La Taverne pour les officiers – relier des guildes
description: Guide pas à pas pour les officiers : configurer La Taverne pour la guilde, relier des guildes alliées, le relais de guilde, l'invitation automatique et le passage depuis GuildUnion.
---

# Guide des officiers

Ce guide est pour les officiers qui installent La Taverne pour leur guilde. Il se lit en dix minutes, et le travail se fait une fois.

<div class="note" markdown="1">
**En bref :** dans votre guilde seule, il n'y a **rien à configurer**. Pour relier des guildes, un officier de la première guilde crée l'alliance, l'**exporte** vers un officier de chaque autre guilde, et chacun colle quelques lignes dans les **infos de guilde**. L'addon de chaque membre suit tout seul.
</div>

## Avant de commencer {#before}

- **Qui :** l'onglet **Configuration** n'apparaît que pour les joueurs dont le rang peut **modifier les infos de guilde**. Ce sont eux qui font les étapes de ce guide.
- **Tout le monde a besoin de l'addon** pour les groupes, les disponibilités, la carte et les métiers. Donnez-leur le lien de ce site, ou directement celui de [CurseForge]({{CURSEFORGE}}) ou de [WowUp]({{WOWUP}}).
- **Les membres sans La Taverne** voient quand même le chat des guildes alliées ? Non : ils ne voient que leur propre chat de guilde. Mais leurs lignes à eux sont transmises aux alliés par le [relais de guilde](#relay).
- **Où La Taverne garde les réglages de la guilde :** dans les **infos de guilde**, que seuls les officiers peuvent modifier et que tous les membres peuvent lire. La Taverne y ajoute quelques lignes courtes qui commencent par `LT:`, et ne touche pas au reste.

!shot 23-setup | L'onglet Configuration | Onglet Configuration : droits d'invitation automatique, guildes membres et leurs tags, clé commune, cases du relais et lignes LT: des infos de guilde

## Votre guilde seule {#one-guild}

Rien à faire : dès que vos membres installent La Taverne, les groupes, les disponibilités, la carte, les métiers et l'onglet Alliance marchent entre eux.

Deux réglages pour la guilde, dans **Configuration**, si vous voulez :

- **Invitation automatique :** qui peut l'utiliser : tout le monde, certains rangs seulement, ou personne.
- **Relais de guilde :** activé par défaut. Voir [plus bas](#relay).

Après un changement, **Enregistrer**, puis collez le texte dans les infos de guilde (voir l'étape 3 ci-dessous).

## Relier des guildes {#link}

Une **Alliance de guildes** réunit plusieurs guildes : chat de guilde partagé, groupes, disponibilités, carte, métiers et recrutement entre elles. Elle se fait en deux temps : une guilde la crée, puis chaque autre guilde l'importe.

### 1. Ajouter les guildes {#link-1 data-menu="1"}

Dans **Configuration**, partie **Alliance de guildes** :

- ajoutez **chaque guilde de l'alliance, la vôtre comprise**, avec un **tag** court pour chacune (par exemple `NDQ`). Le tag s'affiche devant les lignes des alliés dans le chat ;
- écrivez le nom de chaque guilde **exactement** comme dans le jeu (majuscules et accents compris).

### 2. Créer la clé {#link-2 data-menu="1"}

- **Créez la clé** (le bouton devient ensuite **Changer la clé**). C'est le mot de passe du canal caché par lequel les guildes communiquent.
- **Gardez-la pour les officiers** : ne la mettez pas dans un message public ou sur Discord en clair. Les membres n'ont pas besoin de la connaître : leur addon la lit dans les infos de guilde.

- **Langue de l'alliance**, juste en dessous : français ou anglais, pour ce que La Taverne écrit dans le chat de guilde (le bouton **Expliquer dans le chat** de l'onglet Recrutement). Français si vous n'y touchez pas.

### 3. Enregistrer et coller dans les infos de guilde {#link-3 data-menu="1"}

- Cliquez sur **Enregistrer**. Le jeu ne permet pas aux addons de modifier les infos de guilde : La Taverne affiche donc **le nouveau texte complet** à copier, c'est-à-dire votre texte actuel avec les lignes `LT:` ajoutées ou mises à jour.
- **Copiez-le** (Ctrl+A, Ctrl+C), ouvrez la fenêtre de guilde, **Infos de guilde**, remplacez tout le texte par celui-ci (Ctrl+A, Ctrl+V), et acceptez.
- Les infos de guilde sont limitées à **500 caractères** : La Taverne montre la longueur. Si c'est trop long, raccourcissez votre propre texte (pas les lignes `LT:`).

!shot 24-setup-guildinfo | Le texte à copier dans les infos de guilde après Enregistrer | Fenêtre avec quatre étapes numérotées et le texte sélectionné à copier dans les infos de guilde

Les lignes ressemblent à ceci (vous n'avez pas à les écrire vous-même) :

```
LT:g:Nation du Québec:NDQ
LT:g:Autre Guilde:AG
LT:k:la-clé-de-l'alliance
```

Une alliance en anglais a aussi la ligne `LT:l:en`. Pas de ligne : français.

### 4. Exporter vers les autres guildes {#link-4 data-menu="1"}

- Cliquez sur **Exporter** : La Taverne affiche un texte avec les guildes, les tags, la clé et la langue.
- Envoyez-le **en privé** à un officier de chaque guilde alliée (chuchotement, message privé Discord).

!shot 25-setup-export | La fenêtre Exporter | Fenêtre d'export : les étapes pour l'autre officier et le texte sélectionné avec les guildes, les tags et la clé

### 5. Dans chaque guilde alliée {#link-5 data-menu="1"}

Un officier de chaque guilde alliée, avec La Taverne installée :

1. ouvre **Configuration**, **Importer**, et colle le texte reçu ;
2. vérifie la liste des guildes, puis **Enregistrer** ;
3. colle le texte affiché dans les **infos de guilde** de sa guilde, comme à l'étape 3.

### 6. Vérifier {#link-6 data-menu="1"}

- L'addon de chaque membre lit les infos de guilde et rejoint l'alliance tout seul. Un membre déjà connecté peut faire `/reload` pour l'avoir tout de suite.
- Ouvrez l'onglet **Alliance** : une ligne par guilde, puis les joueurs en ligne. Écrivez une ligne dans le chat de guilde : les alliés la voient avec votre tag.
- Personne en ligne pour une guilde ? Voir [Si ça ne marche pas](#troubleshooting).

## Changer l'alliance plus tard {#changes}

- **Ajouter une guilde :** chaque guilde de l'alliance doit la connaître. Un officier l'ajoute dans **Configuration**, **Enregistrer**, colle le texte dans ses infos de guilde, puis **Exporte** vers un officier de chaque guilde (la nouvelle comprise), qui **Importe**, **Enregistre** et colle aussi.
- **Retirer une guilde :** même chose sans elle, dans chacune des guildes qui restent. Changez aussi la clé (ci-dessous), sinon la guilde retirée la connaît encore.
- **Changer la clé** (si elle a circulé, ou après le départ d'une guilde) : **Configuration**, créer une nouvelle clé, **Enregistrer**, coller, puis **Exporter** vers toutes les guildes. Les addons passent au nouveau canal tout seuls ; l'ancien reste ouvert 10 minutes pour la transition.
- **Un membre quitte la guilde :** il ne peut plus lire les infos de guilde, mais il peut encore avoir la clé (son addon l'a gardée). S'il part en mauvais termes, changez la clé (ci-dessus) ; sinon, rien à faire.

## Relais de guilde {#relay}

Les membres sans La Taverne ne peuvent pas partager leur chat de guilde eux-mêmes. Un joueur de la guilde qui a La Taverne s'en charge pour eux, choisi tout seul (en ville d'abord, jamais en donjon ou en raid). Il transmet aussi les positions de carte des membres qui les partagent avec OpenMap. Rien n'est écrit dans le vrai chat de guilde.

- **Activé par défaut**, en deux cases : **Chat de guilde** et **Positions OpenMap**. Pour en couper un pour toute la guilde : **Configuration**, **Relais de guilde**, décochez-le, **Enregistrer**, puis collez dans les infos de guilde.
- Chaque joueur peut aussi arrêter d'aider dans **Options > Général**.
- L'onglet Alliance montre qui relaie pour chaque guilde.

## Passer de GuildUnion à La Taverne {#guildunion}

- **Importer > Depuis GuildUnion** reprend les guildes et les tags de GuildUnion (ses lignes `GU:` dans les infos de guilde). Ajoutez la clé, **Enregistrer**, et collez : les lignes des deux addons tiennent ensemble dans les infos de guilde.
- **Tant que les deux addons sont installés** chez un joueur, un seul doit partager le chat de guilde, sinon les lignes alliées s'affichent deux fois. Dans La Taverne, l'option est dans **Options > Chat de guilde partagé** (elle n'apparaît que quand GuildUnion est chargé).
- Une fois que tout le monde a La Taverne, vos membres peuvent désinstaller GuildUnion, et vous pouvez retirer ses lignes `GU:` des infos de guilde.

## Annoncer La Taverne à vos membres {#announce}

Un message à copier dans votre Discord ou votre message du jour :

<div class="panel" markdown="1">
La guilde utilise maintenant **La Taverne** : chat de guilde partagé avec nos guildes alliées, recherche de groupes, qui est disponible, carte et métiers. Installez-la avec CurseForge ou WowUp, et lisez le guide : https://lataverne.oylex.com/fr/
</div>

## Si ça ne marche pas {#troubleshooting}

<details class="faq panel" markdown="1"><summary>Une guilde alliée manque dans l'onglet Alliance, ou personne n'y apparaît jamais</summary><div markdown="1">

- Ses infos de guilde contiennent-elles les lignes `LT:` ? Un officier a peut-être oublié de coller le texte après **Enregistrer**.
- Les deux guildes ont-elles **la même clé** et **la même liste de guildes** (chacune s'y liste elle-même) ? Le plus simple : réexporter depuis une guilde et réimporter dans l'autre.
- Le nom de la guilde est-il écrit exactement comme dans le jeu ?
- Il faut au moins un joueur de cette guilde en ligne avec La Taverne.
</div></details>

<details class="faq panel" markdown="1"><summary>Les lignes des alliés s'affichent deux fois</summary><div markdown="1">

GuildUnion est encore installé et partage aussi le chat de guilde. Désactivez le partage dans l'un des deux (voir [GuildUnion](#guildunion)).
</div></details>

<details class="faq panel" markdown="1"><summary>Un joueur allié est marqué « (pas encore vérifié) »</summary><div markdown="1">

Personne de sa guilde n'est en ligne pour confirmer qu'il en fait partie. Ça se règle tout seul quand un de ses compagnons de guilde se connecte. Pour vérifier tout de suite : onglet Alliance, clic droit sur le joueur, **Vérifier avec /who**.
</div></details>

<details class="faq panel" markdown="1"><summary>Le texte est trop long pour les infos de guilde</summary><div markdown="1">

La limite du jeu est de 500 caractères. Raccourcissez votre propre texte, ou les tags. Les lignes `LT:` sont déjà courtes.
</div></details>

Autre souci ? Voyez l'[Aide](help.html), ou ouvrez une [issue sur GitHub]({{ISSUES}}).
