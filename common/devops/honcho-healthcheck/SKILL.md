---
name: honcho-healthcheck
description: Use when verifying or explaining Honcho memory.
version: 1.1.0
author: Hermes (profil default)
metadata:
  hermes:
    tags: [honcho, memory, healthcheck, verification]
---

# Healthcheck mémoire Honcho

## When to Use

Quentin demande « est-ce que la mémoire Honcho fonctionne ? », « comment ça fonctionne ? », ou après une modification de config Honcho / changement de modèle / migration de profil. Distinguer disponibilité, persistance et isolation ; pour expliquer le modèle ou brancher une UI (OpenConcho), lire `references/data-model-and-ui.md`.

## Modèle, API et UI

Chaîne workspace → peers → sessions → queue → conclusions → représentation/carte, correspondance avec les outils `honcho_*`, sonde d'authentification et de file (`/v3/workspaces/<ws>/queue/status`), fonctionnement d'OpenConcho et lecture d'un onglet du bureau du bot : **`references/data-model-and-ui.md`**.

Résoudre l’URL effective et le périmètre d’authentification du profil avant la sonde. Ne pas présumer que deux accès réseau ou deux workspaces acceptent le même jeton.

## Raccorder un profil personnel

1. Comparer `hermes -p <nom> plugins list` et `hermes -p <nom> memory status` avec la référence. Pour les profils personnels autorisés à partager la mémoire de Quentin, sélectionner explicitement le workspace `hermes`, le sujet `quentin` et un `aiPeer` propre au profil. Un peer n’est ni une clé d’accès ni une promesse de rappel de tout l’historique des autres agents. Ne provisionner un workspace séparé que si le périmètre l’exige.
2. Après autorisation, suivre la recette « Profil nommé » de `references/data-model-and-ui.md`. Vérifier le périmètre et les gardes avant de sélectionner le fournisseur ; tester ensuite la continuité avec deux conversations privées distinctes. Ne jamais présenter une sonde CLI comme un essai du routage Conduit.

## Vérifier le périmètre avant les sondes

1. Dans un processus neuf reproduisant le `HOME` du service et le `HERMES_HOME` du profil cible (le repli `~/.honcho` dépend du premier), vérifier le fournisseur effectif, le workspace et les correspondances `peerName` / `aiPeer`. Contrôler `resolve_config_path()` puis `HonchoClientConfig.from_global_config()` sans afficher l’objet : le client peut chercher `honcho.json` dans le profil cible, puis dans le profil par défaut, puis `~/.honcho/config.json`. Vérifier le chemin retenu et les identités résolues, car un home distinct ne garantit pas un workspace distinct. Ne pas utiliser les outils Honcho du profil courant pour certifier un autre profil : `user` est un alias résolu dans le contexte actif.
2. Pour un profil présent en privé et en groupe, suivre séparément la collecte des messages, la recherche et l’injection automatique de contexte dans chaque canal. Un `aiPeer` distinct ne prouve pas l’isolation si le workspace et le sujet restent communs. Dans les gardes Conduit, comparer le traitement du salon et de l’invité privé sur `sync_all`, `prefetch_all`, `queue_prefetch_all`, `on_turn_start`, les outils et la compression. Vérifier que le fournisseur ne reçoit aucune requête du salon avec un double qui compte les appels : bloquer les écritures ou masquer les outils ne coupe pas nécessairement le rappel. Tester dès `initialize_for_agent` et `initialize_all`, puis sur agent chaud, reprise d’historique et compression. Utiliser un témoin fictif positif en privé et vérifier son absence dans la requête modèle du salon : `api_content` peut rejouer un rappel sans nouvel appel au fournisseur. Contrôler séparément la mémoire intégrée et les salons non identifiables. Distinguer correctif sur disque, processus rechargé et isolation réellement observée. Ne publier aucun témoin dans un vrai salon. Rendre uniquement des états agrégés.
3. En audit de confidentialité ou lecture seule, ne pas créer de conclusion, activer de fournisseur ni migrer de mémoire. Marquer toute voie non exercée **NON TESTÉE**.

## Sondes fonctionnelles dans le profil cible

1. **Lecture intersessions** — `honcho_search(peer='user', query='<témoin synthétique antérieur du profil>', max_tokens=600)`. Pour une preuve de continuité avec écriture autorisée, introduire un témoin synthétique neuf en session A. En session B, chercher seulement son préfixe, sans donner la partie aléatoire. Vérifier le témoin complet dans le résultat de l’outil et son absence dans la demande B, pas seulement la réponse du modèle. Pour prouver un rappel historique antérieur au test, contrôler aussi la provenance et la date du message source : une première recherche contenant le témoin complet peut elle-même le réintroduire. Ne restituer que le verdict. Sans témoin connu, ne pas conclure à une panne.
2. **Écriture + relecture, seulement si autorisée** — générer un témoin synthétique neuf ; `honcho_conclude(peer='user', conclusion='<témoin>')` puis `honcho_conclude(list=true, peer='user', query='<témoin>')`.
   Attendu : la conclusion revient à l'identique avec un `id`.
3. **Carte** — `honcho_profile(peer='user')`.
   Un retour « No profile facts available yet » + hint « cadence every 5 turns » n'est **pas** une panne : la carte se reconstruit tous les 5 tours. Ne pas conclure d'échec sur ce seul appel.

## Quand les souvenirs semblent anciens ou répétitifs

1. Comparer les derniers messages de l’utilisateur et les conclusions dont il est le sujet, puis la progression de la file. Suivre la recette API et Loki de `references/data-model-and-ui.md`. Une file qui avance ne prouve pas que le deriver produit des conclusions. Une alerte de fraîcheur signale un écart, pas sa cause.
2. Si les messages avancent seuls, consulter les erreurs du deriver avant de proposer un redémarrage. Distinguer modèle référencé, accessible au compte, compatible avec les sorties structurées et réellement utilisé. Ignorer les affectations commentées dans Dokploy. Suivre chaque variable depuis l’interpolation Compose jusqu’à `environment` ou `env_file` du service déployé : une valeur enregistrée dans Dokploy ne prouve pas sa transmission. Vérifier les clés de secours de la version installée et distinguer configuration, chargement et basculement observé. Obtenir l’accord avant un test facturable ou une mutation de production. Vérifier la reprise par une nouvelle conclusion automatique liée à un message postérieur au changement, pas par `honcho_conclude`. Traiter le rattrapage historique séparément.
3. Si les conclusions sont récentes mais le rappel ancien, comparer la représentation reçue au texte réellement injecté. Inspecter `_format_first_turn_context`, l’ordre des sections, le cache et `_truncate_to_budget` : conserver le début d’une liste chronologique peut évincer carte et faits récents. Tester sur données synthétiques dépassant le budget, avec doublons, bruit technique, fait ancien pertinent et préférence récente. Vérifier le résultat en processus neuf puis en session active. Filtrer le rappel sans effacer l’historique ; tester séparément que `sync_turn` conserve la demande utile et ne réimporte pas le bloc mémoire joint.

## Audit complet de la mémoire

`honcho_search` ne voit qu'un extrait : pour un audit de contenu explicitement autorisé, utiliser l’API v3 du profil cible et son workspace vérifié. Utiliser uniquement son authentification, sans afficher de secret ni reprendre par défaut les accès du profil racine.

```python
POST /v3/workspaces/<workspace-cible>/conclusions/list?page=N&size=50     # page/size en QUERY
```

- Passer `page` et `size` dans l’URL, jamais dans le JSON : le serveur peut renvoyer la première page à chaque appel. Utiliser des pages de 50, vérifier que les deux premières ne partagent aucun identifiant, puis comparer le nombre d’identifiants uniques au `total` relu en fin de parcours. Si le total change, ne pas annoncer un audit exhaustif.
- Compter les répétitions par `(observer_id, observed_id, contenu normalisé)` et séparer le sujet utilisateur des autres. Une conclusion déduite sans `source_message_ids` direct n’est pas nécessairement fausse ; ne pas en faire un critère de purge.

Axes d'analyse utiles : niveau (`explicit`/`deductive`/`inductive`), paire observer→observed (détecte l'auto-observation et les peers fantômes), `session_id`, `source_message_ids` vide (traçabilité), doublons exacts après normalisation espaces/casse, et recherche de motifs de secrets (faux positifs fréquents : empreintes SHA-256 de 64 c. et références `op://`).

Ce que l'écran OpenConcho ne montre pas : la redondance intra-session et la traçabilité. Ne pas conclure un audit depuis l'UI.

## Gouvernance des peers et reconstruction

1. Inventorier les peers par `POST /v3/workspaces/<ws>/peers/list?size=50&page=1` en vérifiant `len(ids) == total`. Repérer les paires `<nom>`/`hermes_<nom>` et les peers des profils retirés en comparant avec `hermes profile list`. Une ressemblance de nom ne prouve pas un doublon : vérifier l’activité avant de décider.
2. Contrôler dans l’OpenAPI du serveur les routes de suppression avant d’en promettre une. Un peer ordinaire peut n’avoir aucune route de suppression. Le retirer d’une session conserve ses données. Supprimer une session efface aussi les messages des autres participants, mais peut laisser des conclusions dérivées.
3. Si la mémoire est polluée de façon structurelle, recommander une reconstruction sélective plutôt qu’un nettoyage conclusion par conclusion. Créer un nouveau workspace et geler l’ancien, sans le supprimer. N’y migrer que des faits explicites sourcés, puis basculer profil par profil avec retour arrière par la configuration.
   - Cadrer le périmètre comme **global** : mémoires natives (`MEMORY.md`/`USER.md` souvent saturées), règles de mémorisation des `SOUL.md`, frontières skills/vault. Reconstruire Honcho seul laisse les autres couches réinjecter le bruit.
   - Garde anti-regonflement : ne jamais y écrire procédures/pièges/chemins/recettes (→ skill). Cible MEMORY ≤60 % de `memory_char_limit` (2200→≤1320), USER ≤40 % de `user_char_limit` (1375→≤550). Plafond runtime ≠ cible. Entrée `test` = supprimer.
   - Nommage cible : `quentin` + un peer par profil actif, nommé comme le profil, sans préfixe `hermes_`, aucun peer technique.
   - Migration sans validation humaine possible si elle est bornée : faits explicites avec `source_message_ids` vérifiés, exclusions automatiques (doublons, comptes rendus d’exécution, projets retirés, témoins de test, secrets), plafond de volume, contrôle indépendant par lot contre les sources, rejets tracés sans contenu.
   - Infra et livrables durables (charte, rétention, nomenclature, scripts d’audit) vont dans le dépôt de déploiement Honcho par PR ; aucun contenu mémoriel ni secret dans un dépôt. Piloter les tâches dans un board Kanban dédié (voir `kanban-orchestration`).
4. Pour un script hors processus Hermes, importer le client comme paquet (`/opt/data/plugins/honcho` exposé comme module parent, car ses imports sont relatifs) et forcer `HOME=/opt/data`. Avec le `HOME` du terminal, `resolve_config_path()` peut pointer vers un fichier absent et rendre une configuration vide.

## Imposer la langue des écritures (conclusions, rêves, résumés, cartes)

Honcho n'a pas de réglage de langue : le levier est `custom_instructions` de `WorkspaceConfiguration`, partagé par le deriver, le résumeur, la dialectique et le dreamer (une valeur propre à un module ou à une session la remplace). Procédure :

1. Lire le schéma de l'OpenAPI du serveur (`/openapi.json`, `WorkspaceConfiguration`) avant d'écrire : les champs dépendent de la version.
2. `PUT /v3/workspaces/<ws>` avec `{"configuration": {"custom_instructions": "..."}}`. Ce PUT **remplace toute la configuration** : relire l'existante et fusionner, sinon on efface `reasoning`, `peer_card`, `dream`. Relire ensuite par `POST /v3/workspaces` (get-or-create, renvoie la configuration sans rien créer).
3. Le texte demande le français pour toutes les productions, en gardant tels quels identifiants, noms propres, commandes, chemins, code.
4. L'instruction vit dans la base : l'ajouter au script de création du workspace et à son contrôle `--verify-only`, sinon un workspace recréé la perd.
5. Preuve : envoyer des messages sources en anglais dans une session d'un workspace de test, attendre le traitement par lots du deriver (`queue/status`), puis lister les conclusions de **cette session**. Filtrer par `session_id` dans `conclusions/list` (chaque conclusion le porte). Le deriver traite par lots : une session courte a mis plus de 30 minutes à sortir, et renvoyer des messages ne l'accélère pas ; attendre `pending_work_units` à 0, puis relire. Tant qu'aucune conclusion n'est sortie, écrire « posé et relu, non prouvé » : ne pas déduire la langue des conclusions déjà présentes, produites par d'autres tests. Bon résultat = un fait par conclusion, en français, dates relatives résolues en dates absolues, termes techniques conservés. Les rêves et les peer cards demandent leur propre preuve : les marquer NON TESTÉS tant qu'aucun n'est observé.
6. Le jeton admin (création de workspace) se contrôle sans l'afficher : décoder le payload du JWT et ne lire que `ad` et `exp`.

## Basculer un profil vers un nouveau workspace

1. Sauvegarder `/opt/data/.honcho/config.json`, puis relire le diff avec la clé API masquée : seuls `workspace`, `aiPeer`, `peerName` de l'hôte visé doivent changer ; les autres hôtes restent intacts.
2. Avant de redémarrer, décoder le payload JWT de la clé de chaque hôte basculé (claims `w`, `ad`, `exp` seulement) : elle doit être limitée au nouveau workspace, ne pas être la clé racine, et ne pas porter `ad`. Sinon le profil démarre en 401.
3. Redémarrer : `hermes gateway restart` ne couvre que le slot `default` ; chaque autre profil basculé demande `s6-svc -r /run/hermes-service/gateway-<profil>` (voir `hermes-gateway-lifecycle`). Le restart coupe les sessions vivantes : GO explicite requis.
4. Après le restart, lister les `plugin_host_child` du profil (`ps -eo pid,etime,args`) : un hôte plus ancien que le restart garde l'ancienne config en mémoire et écrit encore dans l'ancien workspace. `kill -TERM <pid>` ciblé (il se relance seul, sans toucher au gateway) après GO, puis contrôler que le nouveau pid est récent.
5. Tester le profil sans attendre un message de Quentin : `HERMES_HOME=/opt/data/profiles/<nom> hermes chat --oneshot -q "<témoin synthétique>"` depuis le terminal, puis lister les sessions et messages du workspace cible ET de l'ancien (le témoin doit n'apparaître que dans le nouveau). Le rappel du témoin dépend du lot du deriver : attendre `pending_work_units` à 0 avant de conclure ; avant cela le verdict est « non prouvé », pas « échec ». Isolation et groupe exigent de vrais échanges privés/salon : les demander à Quentin, ne pas les simuler.
6. Tester séparément la représentation par observateur, la recherche brute sous la perspective réellement sélectionnée par `honcho_search` et le routage du salon. Suivre la [matrice des perspectives](references/data-model-and-ui.md#matrice-des-perspectives). L’alias `user` peut désigner le même utilisateur dans plusieurs profils : un filtre présent ne garantit pas le cloisonnement. Ne pas déduire une divulgation en salon d’un résultat API privé, ni une isolation globale d’un rappel sélectif.
7. Défaut `honcho_search` : `peer="ai"` (profil courant), pas `user`. Un workspace multi-profils avec `peerName` partagé (`quentin`) fait voir à `peer_perspective=quentin` les DM de tous les profils. Vérifier dans le plugin installé `_tool_search` → `args.get("peer", …)` et la signature de `search_context` ; si le défaut est encore `user`, le corriger puis redémarrer le gateway/plugin host (disque ≠ mémoire). Pour une recherche volontaire sous la perspective propriétaire, passer explicitement `peer="user"`.
8. Une carte attendant ce GO se reprend par un commentaire (GO, restart fait, tests restants, retour arrière = restaurer la sauvegarde + même restart) puis `unblock` ; si la carte est en `triage` (blocage répété), `unblock` et `promote` la refusent : utiliser `hermes kanban specify <id>` (modèle : `auxiliary.triage_specifier`, à changer si le quota du modèle par défaut est atteint). Rien n'est prouvé avant les tests de rappel, d'isolation et de groupe, et l'ancien workspace n'est jamais écrit.

## Audits automatisés de hermes-v2

`my-honcho/scripts/memoire/audit-memoire.py` (doc `docs/memoire/audits.md`) : 3 jobs cron `no_agent` `default · memoire-audit-*`, wrappers `cron-audit-memoire-<daily|weekly|monthly>.sh` copiés dans `/opt/data/scripts/` (la cadence vient du nom). Le jeton admin (JWT, expire en 24 h) est lu par `op read` ; son expiration produit une ligne 🛠️, pas un faux vert : le régénérer. Un premier run réel révèle les faux positifs (le mot « 1Password » ne doit pas être un secret) : toujours faire un run réel avant de planifier.

## Verdict

Tableau par voie (périmètre / preuve / PROUVÉ, ÉCHEC ou NON TESTÉ), puis les écarts éventuels. Ne jamais annoncer « ça marche » sur la seule réussite de `honcho_conclude`.

## Pièges

- Banc synthétique (`my-honcho/scripts/memoire/banc-memoire.py`, workspace `hermes-v2-test` seul) : une session courte reste `pending` dans la file du deriver (seuil de lot de tokens) ; ajouter du bruit neutre ou attendre du volume avant de conclure « aucune conclusion ». La file est indexée par `uid` de session, pas par `id` (mapper via `sessions/list`). Noter le rappel sans faux négatif : apostrophe typographique, ancienne valeur citée comme remplacée.
- La carte (`honcho_profile`) est vide en début de session : `honcho_search` aide à retrouver un fait, mais ne prouve pas l'isolation (voir l'étape 6 de « Basculer un profil ») ; trancher par l'API de représentation.
- La déduplication sémantique n'est pas faite : le même fait revient en plusieurs formulations (fr + en). Ce n'est pas un défaut de fonctionnement.
- Le test **écrit** une conclusion : elle reste dans le profil. Demander l’accord avant suppression (`delete_id` obtenu via `list`, jamais deviné) — la suppression est définitive.
- Un jeton de test réutilisé d'une exécution précédente prouve la relecture, pas la persistance : toujours générer un jeton neuf par exécution.
- Un `GET` sur une route v3 qui n'accepte que `POST` renvoie `405`, pas `404` : ne pas en déduire que l'endpoint ou l'auth est cassé — sonder une route GET réelle (`/health`, `…/queue/status`) pour trancher un 401.

- Bascule de workspace d'un profil nommé : son provider tourne dans un `plugin_host_child` (HOME=`profiles/<nom>/home`) qui lit `$HERMES_HOME/honcho.json`, sinon `~/.honcho/config.json` de CE home, et non la racine `/opt/data/.honcho`. Pour basculer, poser `profiles/<nom>/honcho.json` (mode 600), le vérifier en rejouant `/proc/<pid>/environ` de l'hôte, puis relancer l'hôte (lancé avant la bascule, il garde l'ancienne config). Les services s6 `gateway-<nom>` peuvent être « down » : le profil est alors servi par le gateway principal. Preuve de bascule : messages postérieurs au redémarrage par peer dans chaque workspace (horloge du conteneur en UTC). Les workers Kanban (HOME=/opt/data/home) n'ont pas Honcho : ils ne peuvent pas tester le rappel en conversation.
- Bascule en série de profils : script par profil (honcho.json 600 + kill -TERM du seul hôte + `hermes chat -q` témoin + écriture hermes-v2 / 0 dans hermes + rappel par représentation + isolation sur les autres observateurs + suppression par ID), arrêt au premier échec. Le rappel prend 30 à 60 min par profil (deriver) : lancer en arrière-plan, heartbeat toutes les ~10 min, tolérer un timeout réseau en séparant le nettoyage (fin) du reste. Le workspace-guard refuse `$VAR` dans les redirections et `rm` : écrire les scripts dans le workspace de la carte et les appeler par chemin absolu.
- Fait stable absent de la mémoire alors qu'il est dans le vault (ex. identité) : ce n'est pas une panne, la reprise de la v1 est sélective. Amorcer depuis le vault avec l'importeur existant (`importer-lot.py`) : fichier de lot + verdicts, **une ligne par observateur** (`quentin` et chaque profil), car chaque observateur ne voit que ses propres conclusions. Ordre : dry-run (mode par défaut, pas d'option `--dry-run`), `--apply --ids-out`, `--verify`, puis rappel par la représentation d'API pour chaque observateur. Faits stables et sourcés seulement, rédigés en français, aucune donnée relationnelle ni sensible. Un appel `--apply` interrompu : relancer `--verify` avant tout (l'import est idempotent sur le lot et les identifiants fournis, pas de doublon pour ce même lot). Retour arrière : `--rollback <ids.json>`.
- Une file Honcho « pending » qui descend n'est pas bloquée : le deriver regroupe par lots. Une unité part dès le seuil de tokens, ou, sous le seuil, après un délai d'ancienneté (journaux « age-flushing … tokens=3 < 512 ») : un petit message attend donc ce délai. Mesurer la tendance (deux relevés espacés de `queue/status`) et chercher erreurs/quota dans les journaux du deriver avant de proposer un changement de configuration.
- Un recomptage qui renvoie « 0 » avec un jeton admin expiré est une erreur 401, pas une mémoire vide : contrôler le code HTTP avant de citer un chiffre ; la clé limitée au workspace suffit pour lister et vérifier.
- Un job cron `no_agent` qui lance un script honcho échoue en `ModuleNotFoundError: No module named 'ruamel'` (ou `requests`) : l'environnement du job n'hérite pas du venv Hermes, donc `python`/`python3` par nom y résout l'interpréteur système, et importer le plugin honcho entraîne toute la chaîne `agent.memory_manager` → `hermes_yaml`. Le script doit lire `/opt/data/honcho.json` directement et appeler l'API avec `/opt/hermes/.venv/bin/python` (chemin absolu vers un python doté de ses dépendances). Vérifier avant de planifier avec `env -i HOME=/opt/data PATH=/usr/bin:/bin bash <script>` — l'environnement interactif du terminal masque le défaut, car il a le venv activé.
- Si `honcho_search` ne renvoie rien alors que la conversation source est connue : vérifier côté config (`honcho` actif, défaut `peer=ai` ; passer `peer="user"` seulement si la preuve vise la perspective propriétaire) avant de conclure à une perte de données ; `honcho_context` donne la vue de session.
- Documenter l'exploitation (guide, alertes, cycle de vie d'un peer) : chaque affirmation se vérifie dans le script (`audit-memoire.py`), la charte et les règles Grafana ; ne citer aucune section ni règle qu'on n'a pas relue. Dire ce que fait le code (clés d'anomalie, délais `for`, déduplication), pas ce qu'on suppose. Faire relire en neutre avec un cadrage strict : refus seulement pour erreur factuelle, secret ou action destructrice non gardée, le reste en remarques non bloquantes.
