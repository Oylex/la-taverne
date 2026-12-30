---
title: Aide – La Taverne
description: Les questions fréquentes sur La Taverne pour WoW Forever, et comment signaler un bug.
---

# Aide

Les questions qui reviennent le plus. Pour les officiers, voyez aussi [Si ça ne marche pas](officers.html#troubleshooting).

## Installer et ouvrir {#install}

<details class="faq panel" markdown="1"><summary>Où télécharger La Taverne ?</summary><div markdown="1">

Sur [CurseForge]({{CURSEFORGE}}) ou avec [WowUp]({{WOWUP}}). Elle est gratuite, en français et en anglais, pour WoW Forever. Après l'installation, redémarrez le jeu complètement (un `/reload` ne suffit pas pour un nouvel addon).
</div></details>

<details class="faq panel" markdown="1"><summary>Je ne trouve pas la fenêtre</summary><div markdown="1">

Le bouton du lynx sur la minicarte, la commande `/taverne`, le menu des addons du jeu, ou un raccourci clavier (Options du jeu > Raccourcis > AddOns).
</div></details>

<details class="faq panel" markdown="1"><summary>Il me manque un onglet (Invitation automatique, Recrutement, Configuration)</summary><div markdown="1">

- **Invitation automatique :** désactivée par défaut ; cochez sa case dans les Options, puis **Recharger maintenant**.
- **Recrutement :** seulement quand votre guilde fait partie d'une Alliance de guildes.
- **Configuration :** seulement pour les rangs qui peuvent modifier les infos de guilde.
- **Un autre :** sa case est peut-être décochée dans les **Options**.
- **Groupes, Disponibilités et Zone :** depuis la 2.0.0, ils ne font qu'un onglet, la **Recherche de groupe**.
</div></details>

<details class="faq panel" markdown="1"><summary>Ma guilde doit-elle faire quelque chose ?</summary><div markdown="1">

Dans votre guilde seule, non : tout marche dès que les membres ont l'addon. Pour relier des guildes alliées, un officier suit la [page Officiers](officers.html).
</div></details>

## Chat et alliés {#chat}

<details class="faq panel" markdown="1"><summary>Les lignes des alliés s'affichent deux fois</summary><div markdown="1">

GuildUnion est encore installé et partage aussi le chat de guilde. Dans La Taverne, **Options > Chat de guilde partagé** : laissez un seul des deux partager. Voir [GuildUnion](officers.html#guildunion).
</div></details>

<details class="faq panel" markdown="1"><summary>Un joueur est marqué « (pas encore vérifié) »</summary><div markdown="1">

Personne de sa guilde n'est en ligne pour confirmer qu'il en fait partie. Ça se règle quand un de ses compagnons se connecte. Pour vérifier tout de suite : onglet **Alliance**, clic droit sur lui, **Vérifier avec /who**.
</div></details>

<details class="faq panel" markdown="1"><summary>Un joueur est marqué « N'a pas La Taverne »</summary><div markdown="1">

Il est dans votre guilde mais n'utilise pas l'addon : vous pouvez l'inviter ou lui chuchoter, mais il ne voit ni les groupes ni les alliés. Ses lignes de chat arrivent quand même aux alliés grâce au [relais de guilde](guide.html#relay).
</div></details>

<details class="faq panel" markdown="1"><summary>Rien ne passe pendant un combat de boss</summary><div markdown="1">

C'est le jeu : pendant un combat de boss en donjon ou en raid, il bloque les messages des addons et cache le chat. La Taverne reprend dès la fin du combat.
</div></details>

## Carte {#map}

<details class="faq panel" markdown="1"><summary>Je ne vois pas mon point, ou celui d'un ami</summary><div markdown="1">

- Le partage est peut-être coupé : **Options > Carte**.
- Rien n'est partagé depuis un donjon, un raid ou un champ de bataille.
- Un joueur sans La Taverne n'a pas de point, sauf s'il partage sa position avec OpenMap.
- Les points de la guilde et des alliés peuvent être cachés : l'onglet lynx sur la carte.
</div></details>

<details class="faq panel" markdown="1"><summary>Je suis à un appel de zone, mais il n'y a personne</summary><div markdown="1">

Vous êtes peut-être sur une autre couche (le jeu divise une zone en plusieurs copies). Cliquez sur **Rejoindre** sur l'appel : son joueur peut vous inviter, et le jeu vous amène sur sa couche. Voir [Appels de zone](guide.html#zone-calls).
</div></details>

## Groupes {#groups}

<details class="faq panel" markdown="1"><summary>L'heure d'un groupe planifié n'est pas la même que chez mon ami</summary><div markdown="1">

Chacun voit l'heure selon l'horloge de son propre jeu (heure du royaume ou locale, 12 h ou 24 h). C'est bien la même heure de départ.
</div></details>

<details class="faq panel" markdown="1"><summary>Le chef ne répond pas à ma demande</summary><div markdown="1">

S'il est hors ligne, votre demande attend et repart à son retour. Vous pouvez aussi lui chuchoter, ou annuler et rejoindre un autre groupe.
</div></details>

<details class="faq panel" markdown="1"><summary>Je ne reçois pas d'alertes pour les nouveaux groupes</summary><div markdown="1">

Voyez **Options > Recherche de groupe** : nouveaux groupes (tous, ceux pour votre perso, ou aucun), ligne dans le chat, son, et **Silencieux en donjon, en raid et en combat**.
</div></details>

## Signaler un bug {#bugs}

1. Dans La Taverne, **Options > Rapport de débogage** (ou `/taverne debug`) : copiez le texte.
2. Ouvrez une [issue sur GitHub]({{ISSUES}}), ou laissez un commentaire sur [CurseForge]({{CURSEFORGE}}), avec ce texte et ce que vous faisiez.

Une idée ou une suggestion ? Même chemin : elles sont toutes lues.

<p class="center"><img src="../img/thumbsup.webp" alt="Le lynx, pouce en l'air" width="220" height="220" loading="lazy"></p>
