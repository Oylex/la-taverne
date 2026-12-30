# La Taverne 2.0.0

*2026-12-29*

## English

### New
- **Group finder:** one tab replaces Groups, Availability and Zone. Groups looking for players, players looking for a group and zone calls are in one list, with one set of filters. **Create a group** and **I'm available** are at the top.
- **Quick calls:** three round buttons (help, under attack, campfire) call the players in your zone in one click; right-click for how long. Also in the minimap button's menu. They replace the map's zone call button and its key binding.
- **Join a zone call:** asks its player to invite you, useful when you're on another layer and don't see their campfire.
- **Available where you are:** for quests, farming or PvP in the zone you're in. Your dot on the map shows it, and players there get one chat line. It replaces the quest partner call.
- **Favorites and personal notes:** right-click a player. A star and a bubble show after their name; favorites come first in the Alliance tab, and show in the Group finder while they're online. Only you see them.
- **Also in your zone:** at the end of the Group finder, the other players around you who share their position on the map. Favorites in your zone come first among your favorites.
- **Someone leaves your group during the run:** a small window asks whether to look for more players or remove the group.
- **Bosses killed:** groups in progress show how far they are ("3/8 bosses").
- **Turn off what you don't use:** each part of La Taverne has its box in Options.
- For addon authors: other addons can add their own modules to La Taverne (MODULES.md on GitHub).

### Changes
- **Alliance** tab: every player in one list, with a search, a guild filter and a sort.
- **Options:** a list of pages on the left, one page at a time. Your settings are kept.
- **Professions:** answers on one line, in three parts; the page opens on your last searches, and shows your own skill.
- **Recruiting:** recruiting for your guild first, then each guild with its recruiters online and where they are (their zone, in a dungeon or in a raid). **Explain in guild chat** tells those who ask how to find one, once per 10 minutes for the whole alliance, in the alliance's language (Setup; French by default). When someone asks in chat, a line with a link offers to do it.
- **Auto-invite:** the time limit is beside Start, and a **Keyword sets** page shows every set. Its tab shows when its box is ticked in Options (it stays on if you showed it).
- Players look the same everywhere: class color, guild tag, one tooltip, one right-click menu.
- In a party, **I'm available** offers to post a group for your party.
- A zone call's **[Map]** link shows rings around the call on the map.
- Shared guild chat: allied lines that arrive late can be left out (Options).
- **Stratholme:** the two sides are now named **Living** and **Undead**; the entrance shows in the tooltip.
- The error report becomes the **Debug report**: one text with everything useful about a problem.

### Fixes
- Planned groups: allied guilds could miss an update when several players logged in at once.
- Planned groups: about half as many messages when someone logs in, in a big guild.
- Allied chat: lines from members without La Taverne arrive sooner when the alliance channel is busy, and the time a line was typed only shows when it's over a minute late.
- Shared guild chat: a line typed during a boss fight showed a second time after the fight.
- Auto-invite: a `+1` typed during a boss fight and received long after no longer invites anyone; the page lost clicks while the party was full.
- Updated developer tools.

## Français

### Nouveautés
- **Recherche de groupe :** un seul onglet remplace Groupes, Disponibilités et Zone. Les groupes qui cherchent des joueurs, les joueurs qui cherchent un groupe et les appels de zone sont dans une seule liste, avec les mêmes filtres. **Créer un groupe** et **Je suis disponible** sont en haut.
- **Appels rapides :** trois boutons ronds (aide, attaque, feu de camp) appellent les joueurs de votre zone en un clic ; clic droit pour la durée. Aussi dans le menu du bouton de la minicarte. Ils remplacent le bouton d'appel de zone de la carte et son raccourci.
- **Rejoindre un appel de zone :** demande une invitation à son joueur, utile quand vous êtes sur une autre couche et ne voyez pas son feu de camp.
- **Disponible là où vous êtes :** pour des quêtes, du farm ou du JcJ dans votre zone. Votre point sur la carte le montre, et les joueurs sur place ont une ligne dans le chat. Remplace l'appel pour un partenaire de quête.
- **Favoris et notes personnelles :** clic droit sur un joueur. Une étoile et une bulle s'affichent après son nom ; les favoris sont en premier dans l'onglet Alliance, et dans la Recherche de groupe quand ils sont en ligne. Vous seul les voyez.
- **Aussi dans votre zone :** à la fin de la Recherche de groupe, les autres joueurs autour de vous qui partagent leur position sur la carte. Les favoris de votre zone sont en premier parmi vos favoris.
- **Quelqu'un quitte votre groupe en cours de route :** une petite fenêtre demande s'il faut chercher d'autres joueurs ou retirer le groupe.
- **Boss tués :** les groupes en cours montrent où ils en sont (« 3/8 boss »).
- **Désactivez ce que vous n'utilisez pas :** chaque partie de La Taverne a sa case dans les Options.
- Pour les auteurs d'addons : d'autres addons peuvent ajouter leurs modules à La Taverne (MODULES.md sur GitHub).

### Changements
- Onglet **Alliance :** tous les joueurs dans une seule liste, avec une recherche, un filtre par guilde et un tri.
- **Options :** une liste de pages à gauche, une page à la fois. Vos réglages sont gardés.
- **Métiers :** les réponses sur une ligne, en trois parties ; la page s'ouvre sur vos dernières recherches et montre votre propre niveau.
- **Recrutement :** le recrutement pour votre guilde d'abord, puis chaque guilde avec ses recruteurs en ligne et où ils sont (leur zone, en donjon ou en raid). **Expliquer dans le chat** dit à ceux qui demandent comment en trouver un, une fois par 10 minutes pour toute l'alliance, dans la langue de l'alliance (Configuration ; français par défaut). Quand quelqu'un le demande dans le chat, une ligne avec un lien vous le propose.
- **Invitation automatique :** la durée est à côté de Lancer, et une page **Jeux de mots-clés** montre tous les jeux. Son onglet s'affiche quand sa case est cochée dans les Options (elle l'est déjà si vous l'affichiez).
- Les joueurs s'affichent partout pareil : couleur de classe, tag de guilde, une seule infobulle, un seul menu du clic droit.
- En groupe, **Je suis disponible** propose de publier un groupe pour le vôtre.
- Le lien **[Carte]** d'un appel de zone montre des cercles autour de l'appel sur la carte.
- Chat de guilde partagé : les lignes alliées qui arrivent en retard peuvent être cachées (Options).
- **Stratholme :** les deux côtés s'appellent maintenant **vivants** et **morts-vivants** ; l'entrée s'affiche dans l'infobulle.
- Le rapport d'erreurs devient le **Rapport de débogage** : un seul texte avec tout ce qui aide à comprendre un problème.

### Corrections
- Groupes planifiés : les guildes alliées pouvaient manquer une mise à jour quand plusieurs joueurs se connectaient en même temps.
- Groupes planifiés : environ deux fois moins de messages quand quelqu'un se connecte, dans une grande guilde.
- Chat allié : les messages des membres sans La Taverne arrivent plus vite quand le canal de l'alliance est chargé, et l'heure d'écriture ne s'affiche que s'ils ont plus d'une minute de retard.
- Chat de guilde partagé : une ligne écrite pendant un combat de boss s'affichait une deuxième fois après le combat.
- Invitation automatique : un `+1` écrit pendant un combat de boss et reçu longtemps après n'invite plus personne ; la page perdait des clics quand le groupe était complet.
- Mise à jour des outils de développement.
