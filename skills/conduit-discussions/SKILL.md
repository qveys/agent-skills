---
name: conduit-discussions
description: Use when opening Conduit Discussions or bot work.
---
# Conduit : choisir le bon fil

Avant de créer, reprendre ou déléguer une conversation, identifier où Quentin veut la retrouver. Cette règle vaut pour tous les profils, dans les limites de leur rôle et des consignes du salon.

| Demande | Destination | Critère de réussite |
|---|---|---|
| « Discussion », nouvelle conversation indépendante, fil de chantier à retrouver | Onglet « Discussions » | Fil autonome visible et réouvrable dans cet onglet |
| Tâche technique ponctuelle en arrière-plan | « Travail de ce bot » si autorisé | Travail identifié, résultat vérifié puis résumé dans le fil d’origine |
| Groupe ou salon explicitement demandé | Hors de l’onglet « Discussions » | Vérifier séparément les possibilités de groupe et les participants autorisés |

1. Dans l’interface de Quentin, l’onglet « Discussions » ne permet pas de créer de groupe. Une Discussion est un fil individuel avec un seul bot. Ne jamais demander « individuel ou collectif ? » pour cet onglet. Plusieurs chantiers signifient plusieurs fils individuels, pas un groupe. Vérifier les doublons auprès du bon profil dans la bonne catégorie. Réutiliser le bon fil sauf demande explicite d’un nouveau. Un travail du même nom ne remplace jamais une Discussion.
2. Pour une Discussion, utiliser uniquement une fonction disponible et documentée de création de conversation ordinaire. Préparer un titre par chantier **commençant par un emoji pertinent au sujet** (norme Quentin, 22/12/26 : emoji + espace + texte), un objectif, le responsable, le contexte autorisé, la prochaine étape et la preuve attendue. Ne pas importer de récit privé ni inventer de message de Quentin. Créer le fil ne vaut pas mandat d’exécution. Un titre sans emoji en tête est refusé par `conduit_create_discussion`.
3. Vérifier le classement dans « Discussions » par l’interface ou une liste officielle qui distingue les types. Un identifiant de session, un lien, un statut `done` ou un retour `queued` ne suffit pas. Donner le lien vérifié ou distinguer « créé, visibilité non vérifiée » de « non créé ». Après un délai ou un échec incertain, relire avant toute nouvelle tentative.
4. Si la création ordinaire est indisponible, signaler le blocage et fournir le titre et le premier message prêts à utiliser. Ne jamais substituer `work_start`, `work_send`, une carte Kanban, un salon ou une écriture directe en base. Ne pas déplacer, supprimer ou archiver un ancien travail sans autorisation.
5. **Ne pas conclure « indisponible » sans avoir cherché le code existant.** `tool_search` ne liste pas `conduit_create_discussion` tant que le plugin n'est pas déployé, mais il peut exister dans un worktree : `grep -rIl conduit_create_discussion /workspace/.worktrees --include=*.py` (plugin `conduit-discussions`, worktree `conduit-w7`). Ses fonctions passent par les RPC natifs `session.list` / `session.create` (pas de SQL) : les appeler depuis un script Python lancé avec `HERMES_HOME=/opt/data` et `sys.path` sur `/opt/hermes` est une création ordinaire et légitime, sans substitut. Cette règle précise la règle 2 : tant que le plugin n'est pas déployé, l'appel direct de sa fonction est la voie ordinaire disponible. Procédure :
   - (a) Exécuter les tests du plugin. Ils sont écrits en style pytest et pytest est absent du venv : les lancer par un petit lanceur qui importe le module ; le test qui demande la fixture `monkeypatch` ne tourne pas sans elle (échec connu, à signaler, pas à ignorer en silence).
   - (b) Appeler `create_discussion({title, note[, project]})` UNE fois.
   - (c) Relire : `session.list` sans `title` (`limit` large) et compter les lignes de ce titre exact ; attendu : une seule, `source: desktop`.
   - L'anti-doublon se fait sur le titre exact : ne pas relancer si la sortie est vide, relire d'abord (les avertissements de config du dashboard polluent la sortie, le JSON du plugin peut ne pas s'afficher).

## Clôture

Quand l'objectif d'une discussion est atteint et vérifié (preuve réelle), la marquer terminée avec `conduit_chat_done` sans demander : règle de Quentin (21/12/26). Ne pas la marquer si l'objectif n'est pas vérifié ou si une décision de Quentin reste en attente. Réversible : `done: false`.

`conduit_chat_done` vient du plugin `conduit_push`. **`tool_search` peut ne pas le lister, même quand il est disponible** (21/12/26 : seuls `conduit_create_discussion` et `drive_preview` ressortaient ; constat du 21/12/26 dans une seule session). Ne jamais conclure « absent » sur la recherche : charger directement `tool_describe(["conduit_chat_done"])`, puis l'appeler via `tool_call`. Seule une erreur « outil inconnu » à cet appel prouve l'absence : alors lire la config du profil avant de conclure. Il faut `conduit_push` dans `plugins.enabled` ET le toolset `conduit` dans `platform_toolsets.cli` : l'outil appartient au toolset `conduit`, un plugin activé seul ne l'expose pas. Si `conduit` manque, le correctif est sûr et réversible : sauvegarder `config.yaml`, puis `HERMES_HOME=/opt/data/profiles/<profil> hermes tools enable conduit` (ajoute `conduit` et `conduit_rooms`, retire les toolsets inconnus de `known_*`). La session en cours garde sa liste d'outils figée : l'outil n'apparaît qu'en nouvelle session. Dire l'état tel quel et ne jamais prétendre avoir clos le fil.

Relance dans une discussion déjà marquée terminée : AVANT de commencer le travail, la rouvrir avec `conduit_chat_done(done: false)` (règle de Quentin, 21/12/26), puis la re-clôturer une fois le nouvel objectif vérifié. Si `conduit_chat_done` est prouvé absent (voir ci-dessus), la réouverture n'est pas possible ici : le signaler à Quentin et attendre sa réponse avant de commencer le travail.

Automatisme orchestre (`cloture.a_rouvrir`) : tout nouveau message postérieur à la marque (Quentin, agent ou orchestrateur) lève le marquage « terminé », quelle que soit l'origine de la marque (`by=agent` ou `by=user`). Ne pas attendre uniquement une écriture de Quentin. Le job live lit aussi `/workspace/.agents/tools/orchestre/cloture.py`.

## Exemples

- « Lance une Discussion pour gérer Grafana » : chercher un fil autonome Grafana dans Discussions. Si absent et création possible, le créer et vérifier son emplacement. Une carte W intitulée Grafana ne convient pas.
- « Vérifie les captures en arrière-plan » : travail ponctuel autorisé, pas de nouvelle Discussion implicite. Rapporter le résultat dans le fil demandeur.
- « Crée un groupe dans Discussions » : expliquer que cet onglet ne le permet pas. Ne rien créer ailleurs sans accord. Ne jamais publier un historique privé dans un groupe.
