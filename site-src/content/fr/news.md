---
title: Nouveautés – La Taverne
description: Les notes des dernières versions de La Taverne pour WoW Forever.
---

# Nouveautés

Ce qui a changé dans les dernières versions de La Taverne. Les plus anciennes sont sur [CurseForge]({{CURSEFORGE}}/files).

<section class="release panel" markdown="1">

## La Taverne 1.9.0 {#v1-9-0}

<p class="date">2026-12-13</p>

### Nouveautés
- **Carte de demande :** quand quelqu'un demande à rejoindre votre groupe, une petite carte à l'écran dit qui (classe, niveau, rôles, nouveau joueur), avec **Accepter**, **Refuser** et **Voir**. Elle se déplace, attend la fin d'un combat, et se désactive dans **Options > Alertes**.
- **Une note avec votre demande :** Maj-clic sur **Rejoindre** pour ajouter une courte note pour le chef. Il la voit sur la carte, dans le chat et dans Mon groupe (le chef doit avoir la 1.9.0).

### Changements
- **Rejoindre** sans rôle coché demande maintenant lequel, et le coche pour vous.
- Rejoindre un autre groupe, ou accepter une invitation, quand le vôtre n'a que des joueurs invités ou qui demandent : La Taverne propose de retirer le vôtre et continue, au lieu de vous demander de le retirer d'abord.
- Les groupes **Planifiés** se déplient d'eux-mêmes quand l'un d'eux commence dans l'heure, et le haut de l'onglet Groupes dit combien sont planifiés.

### Corrections
- Accepter une demande quand votre groupe était déjà complet, ou quand vous n'étiez plus le chef du groupe, disait au joueur d'attendre une invitation qui ne pouvait pas marcher. C'est maintenant refusé, avec la raison.
- Page d'un groupe planifié : « Personne ne s'est encore inscrit. » s'affichait par-dessus la ligne du chef.

</section>

<section class="release panel" markdown="1">

## La Taverne 1.8.0 {#v1-8-0}

<p class="date">2026-12-10</p>

### Nouveautés
- **Onglet Zone :** les appels de zone ont maintenant leur propre onglet, pas seulement le bouton de la carte. Il liste qui de votre guilde et des guildes alliées est dans votre zone, leurs appels d'abord, avec **Chuchoter** sur chacun, et votre propre appel marqué **Votre appel**. Faites un appel en un clic avec les appels rapides, ajoutez une courte note, choisissez sa durée, ou **Annuler mon appel**. Le bouton rond de la carte, le menu du bouton de la minicarte et le raccourci clavier l'ouvrent.
- **Métiers :** choisissez un métier pour parcourir ses recettes (avec un filtre), ou cherchez dans toutes les recettes comme avant. **Qui a ce métier ?** en haut de chaque métier demande à votre guilde et aux guildes alliées qui l'a, avec son niveau. Une recette choisie montre l'objet qu'elle fabrique, ses composants avec combien vous en avez (votre banque aussi, une fois ouverte), puis **Rechercher**.
- **Noms des recettes en anglais et en français :** avec l'option des noms dans l'autre langue, les recettes montrent les deux noms et se cherchent par l'un ou l'autre. Sur un client français, les noms anglais sont activés d'office.
- **Réponses gardées :** les dernières réponses de chaque recette et métier restent une semaine, en grisé, jusqu'à votre prochaine recherche. Les réponses aux recherches des autres joueurs sont gardées aussi. Un membre de la guilde de retour en ligne peut être chuchoté depuis celles-ci.
- Dans les réponses : un drapeau vert pour les joueurs **Disponible pour aider**, une icône quand seul un autre de leurs personnages connaît la recette (son infobulle les nomme), et une coche dans la liste sur les recettes que vous ou vos alts connaissez.
- **Tutoriel de départ :** quelques courtes étapes à la première ouverture de la fenêtre : créer un groupe, être disponible, les appels de zone, les métiers. Cliquer ailleurs le met en pause jusqu'à la prochaine ouverture. **Réinitialiser le tutoriel** dans les Options le remontre.
- **Candidats potentiels :** le formulaire de création indique combien de joueurs en ligne sont près des niveaux du donjon (5 de chaque côté ; raids : niveau 60 ; champs de bataille : leurs propres niveaux ; activités : les joueurs dans cette zone à ses niveaux).

### Changements
- Liste des groupes : l'heure d'un groupe planifié et la note d'un groupe ont chacune leur ligne. Les groupes planifiés montrent leurs rôles, leurs réserves et un **?** rouge avec les joueurs qui attendent encore une réponse (le compte 2/40 disparaît).
- Onglets sur le côté : **Recrutement**, **Alliance**, **Configuration** et **Options** sont en bas ; **Métiers** est sous **Zone**.
- L'onglet **Invitation automatique** est caché tant que vous ne cochez pas **Afficher l'onglet Invitation automatique** dans les Options. Il s'affiche quand même pendant l'invitation automatique, et son lien **[Voir]** dans le chat l'ouvre toujours.
- **Rechercher** grisé dit pourquoi dans son infobulle (une recherche toutes les 5 secondes).

### Corrections
- Un lien d'objet fabriqué, épique ou de monture dans le chat des guildes alliées s'affichait en codes au lieu d'un lien.
- Un Maj-clic sur un objet rare ou épique dans la recherche des Métiers laissait un code dans la case et ne trouvait rien.
- Juste après une connexion, cliquer sur un métier ne faisait parfois rien.
- Le bouton d'appel de la carte fermait La Taverne quand elle était ouverte derrière la carte.

</section>

<section class="release panel" markdown="1">

## La Taverne 1.7.0 {#v1-7-0}

<p class="date">2026-12-09</p>

### Nouveautés
- **Groupes planifiés :** planifiez un groupe pour plus tard. Dans le formulaire de création, choisissez **Plus tard**, puis **Une fois** ou **Chaque semaine** (les jours cochés), un jour et une heure, et **Planifier le groupe**. Les joueurs s'inscrivent avec leurs rôles ; vous les acceptez, les refusez ou les mettez en **Réserve**, et pouvez nommer un **Co-chef**. Changer l'heure ou le donjon redemande aux joueurs : ils répondent **Je viens** ou **Se retirer**. Les joueurs peuvent dire **Je serai en retard** ou **Je ne peux pas venir**, et sur un groupe hebdomadaire **Pas cette fois**.
- **Rappels et lancement :** chaque inscrit reçoit une ligne dans le chat 10 minutes avant et au début. **Lancer maintenant** (à partir de 6 h avant) affiche le groupe et invite les joueurs acceptés. Si le chef ne le lance pas, un joueur accepté peut **Prendre la tête**.
- Les heures s'affichent selon votre horloge du jeu (heure du royaume ou locale, 12 h ou 24 h, comme l'horloge du jeu est réglée), avec le jour et le mois.
- **Raids :** un nouveau type de groupe : les profondeurs des Saisons (10), le Sommet d’Hyjal (20) et le repaire d’Onyxia (40), niveau 60. Affichez-les ou planifiez-les comme un donjon ; la liste a un filtre **Raids**.
- **Champs de bataille :** Goulet des Chanteguerres, Bassin Arathi, Îles des Sombrelances et Vallée d’Alterac, en groupes de 5 au plus, dès leur premier niveau. Dans le formulaire de création, les filtres de la liste et la disponibilité.
- **Disponible pour plus :** **Je suis disponible** couvre maintenant les donjons, les raids, les champs de bataille et les activités, chacun avec **Aucun**, **N'importe lequel** (à votre niveau) ou une liste, à mélanger comme vous voulez. Les activités peuvent nommer jusqu'à 5 zones. Le formulaire commence sur **Aucun** pour chaque type après une connexion, et un `/reload` garde votre disponibilité. Les joueurs en 1.6.1 voient des raids ou des champs de bataille seuls comme Autre (champs de bataille : JcJ), pas comme n'importe quel donjon.
- **Quoi de neuf :** après une mise à jour avec de grandes nouveautés, une petite fenêtre en donne les grandes lignes une fois. **Quoi de neuf** dans les Options la remontre (aussi `/taverne whatsnew`) ; désactivez-la avec **Afficher les nouveautés après une mise à jour**, dans les Options ou dans la fenêtre.
- **Carte :** en vue d'Azeroth, les points des deux continents s'affichent ensemble, chacun sur son continent. Avec MapWise, dézoomer depuis une zone affiche tout de suite les points de tout le continent et de l'autre. Merci à Flisher.

### Changements
- L'infobulle d'un joueur disponible donne son niveau et ses souhaits par type (donjons, raids, champs de bataille, activités avec leurs zones).
- Liste des groupes : **Votre groupe** sur la ligne de votre groupe est un bouton vert qui ouvre **Mon groupe**.
- Les listes de donjons s'ouvrent sur le donjon choisi, ou le premier de votre niveau.
- Le type d'activité du formulaire de création commence vide, comme le donjon.
- La fenêtre est un peu plus haute.
- Bouton de la minicarte : les lignes du relais de guilde dans son infobulle seulement en **Mode avancé** ; les options des points de la carte quittent son menu du clic droit (elles sont dans les Options et sur la carte).

### Corrections
- Les en-têtes repliables (Groupes, Disponibilité, Alliance) rataient parfois un clic.
- La fenêtre de La Taverne ouverte pour la première fois depuis un lien ou une fenêtre (pas le bouton de la minicarte ni le raccourci) était vide.

</section>

<section class="release panel" markdown="1">

## La Taverne 1.6.1 {#v1-6-1}

<p class="date">2026-12-03</p>

### Changements
- Carte : un appel de zone est maintenant un anneau autour du point du joueur, dans la couleur de l'appel, avec son icône en pastille sur l'anneau. L'icône ne se cache plus sous l'icône du joueur.

</section>

<section class="release panel" markdown="1">

## La Taverne 1.6.0 {#v1-6-0}

<p class="date">2026-12-02</p>

### Nouveautés
- **Activités :** des groupes qui ne sont pas des donjons. En créant un groupe, choisissez **Donjon** ou **Activité** : une activité a un type (Quêtes, Boss mondial, Farm, JcJ, Autre) avec son icône, un titre, une zone si vous voulez, et une taille de 2 à 40 (au-delà de 5, un raid). « Autre (voir la note) » devient l'activité Autre. Les joueurs en 1.4.0 ou 1.5.0 voient les activités comme « Autre (voir la note) » avec leur titre.
- **Appels de zone :** demandez de l'aide là où vous êtes : **Aide : quête difficile / élite**, **Aide : on m'attaque (JcJ)**, **Feu de camp / buffs** ou **Cherche un partenaire de quête**. Lancez-en un avec le bouton rond sur la carte, le menu de l'onglet lynx, le menu du bouton de la minicarte, un raccourci ou `/taverne call`. Votre guilde et les guildes alliées voient une icône sur votre point (survolez pour l'appel, cliquez pour vous chuchoter) ; les joueurs de cette zone ont une ligne dans le chat avec un lien [Carte]. Un appel se termine après 3 ou 10 minutes, quand vous l'annulez, ou quand vous quittez la zone. Pour ne pas avoir les lignes dans le chat : **Options > Alertes**.
- **Métiers :** sous la recette choisie, ses composants : combien vos sacs en contiennent sur combien il en faut (en vert quand vous en avez assez ; toutes les qualités d'un composant comptent). Survolez-en un pour l'objet, Maj-clic pour le lier. Les infobulles des recettes les listent aussi. Chuchoter dit que vous avez les composants quand vos sacs les contiennent tous. Merci à Flisher.
- **Alliance :** vérifiez un joueur avec le /who du jeu, une preuve qu'aucun joueur ne peut falsifier. Clic droit sur un joueur pour **Vérifier avec /who** ; un relais allié pas encore vérifié a un bouton **Vérifier l'identité**. Merci à Flisher.
- **Recruter depuis un alt hors de l'alliance :** un personnage sans guilde (ou dans une guilde hors de l'alliance) peut chercher un recruteur d'une guilde alliée, grâce à l'alliance qu'un autre de vos personnages a vue (même royaume et faction, dans les 14 derniers jours). Il ne fait qu'écouter, puis vous chuchotez au recruteur. Une demande peut être arrêtée depuis n'importe quel personnage (aussi `/taverne recruit stop`).

### Changements
- Liste des groupes : les filtres sont toujours affichés, sur deux lignes : **Tous / Donjons / Activités** avec un seul menu de donjons ou de types d'activité, puis **Besoin d'un de mes rôles**, **À mon niveau**, **Dans ma zone** (activités) et **Réinitialiser**. Le bouton Filtres disparaît.
- Formulaire de création : la taille est dans la ligne Recherche (flèches, Maj pour 5 à la fois, la molette, ou tapée) ; « Par défaut » devient **Rôles recommandés**. Le champ de zone suggère les zones avec leur tranche de niveau.
- **Options > Alertes :** **M'avertir des nouvelles activités** : toutes, seulement dans ma zone, ou aucune.
- Recrutement : quand vous êtes disponible pour recruter, vous vous voyez dans **Recrutent en ce moment**, marqué « (vous) ». « Cherche une guilde » devient **Cherche un recruteur**.
- Les canaux cachés de La Taverne ne prennent plus le /1 après un écran de chargement : ils passent après les canaux du jeu (Général reste /1), chaque canal gardant sa couleur.
- Carte : **Faire clignoter mon groupe** se place dans le coin quand il n'y a pas de bouton d'appel de zone.

### Corrections
- Plus d'erreurs en combat de boss à cause des lignes de chat des guildes alliées (« secret string value », exécution corrompue par La Taverne).
- Une ligne de chat alliée avec plusieurs liens de recettes ou d'objets était coupée et affichait des codes à la fin.
- Les lignes de chat alliées passent par les addons de filtre anti-spam comme les lignes de guilde, et ressemblent aux lignes de guilde avec les addons qui remplacent le chat du jeu.
- Plus de lignes « a rejoint le canal » ou « a quitté le canal » pour les canaux cachés de La Taverne.
- Relais de guilde : un relais que les guildes alliées n'entendaient pas gardait le rôle ; les membres de sa guilde le lui disent maintenant, et il passe la main.

</section>
