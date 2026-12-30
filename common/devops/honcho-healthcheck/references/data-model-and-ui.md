# Modèle de données Honcho, API et OpenConcho

## Chaîne de mémoire (du brut au déduit)

| Couche | Nature | Écran OpenConcho | Outil Hermes |
|---|---|---|---|
| workspace | espace de nommage (`hermes` par défaut) | Dashboard / Workspaces | — (config `workspace`) |
| peers | `quentin` + un `aiPeer` par profil Hermes | Peers | `peer='user'` / `peer='ai'` |
| sessions | une conversation = une session, messages horodatés | Sessions | `honcho_search`, `honcho_context` |
| queue / deriver | worker async qui digère les messages en conclusions | Dashboard (work units) | — |
| conclusions | faits dérivés typés `explicit`/`deductive`/`inductive`/`contradiction` | Conclusions | `honcho_conclude` |
| représentation + peer card | synthèse de profil, reconstruite à `dialecticCadence` (5 tours) | Peers → Card | `honcho_profile` |
| dialectic | LLM qui raisonne sur la mémoire, niveaux minimal→max | Dialectic playground | `honcho_reasoning`, `honcho_context` |

Les « dreams » ne sont **pas** un objet Honcho : OpenConcho les fabrique en regroupant les conclusions partageant observer + sujet + session et distantes de moins de 60 s (`gapMs`). Tout comptage au niveau dream est un artefact de cette constante — citer le chiffre des conclusions, jamais celui des rêves.

Écrans OpenConcho **écrivants** (à ne pas manipuler sans accord) : Conclusions (création / suppression définitive), Seed Kits (injection de cartes), Schedule Dream (force une passe de consolidation).

## Profil nommé : raccordement et preuve

1. Vérifier la cible du plugin avec `readlink -f "$home/plugins/honcho"` et sa découverte avec `hermes -p "$nom" memory status`. Si le plugin partagé a été validé et que la destination est libre, `ln -s /opt/data/plugins/honcho "$home/plugins/honcho"` raccorde le code seul. Ne jamais lier le fichier de configuration d’un autre profil.
2. Pour le modèle partagé autorisé, configurer localement `$home/honcho.json` avec `workspace: hermes`, `peerName: quentin`, `aiPeer` égal au nom du profil, `baseUrl` vérifiée, `sessionStrategy: per-session`, `recallSync: false`. Utiliser du JSON valide et préserver les autres options. Vérifier dans la version installée que la stratégie évite l’import initial des fichiers mémoire ; une migration exige un accord distinct. Ne pas renseigner `apiKey` en clair : elle peut masquer la variable du coffre.
3. Vérifier la référence autorisée avec `hermes-secret-sources`, puis `hermes -p "$nom" secrets onepassword set HONCHO_API_KEY "op://Hermes/<UUID>/credential"`. Activer le plugin par `hermes -p "$nom" plugins enable honcho`. Dans un processus neuf du profil, hydrater avec `hydrate_profile_secret_sources`, contrôler l’égalité de la clé résolue avec la source sans l’afficher, puis sonder la file du workspace visé. Vérifier les peers par `POST /v3/workspaces/<ws>/peers/list?page=1&size=50` avec `{}` ; paginer avant de conclure à une absence, ne sortir que les correspondances attendues.
4. Après validation des gardes, `hermes -p "$nom" config set memory.provider honcho`, puis `hermes -p "$nom" memory status`. Si un rechargement est nécessaire, identifier le processus réellement actif selon `hermes-gateway-lifecycle` ; un slot de profil existant peut être inactif. Vérifier le nouveau PID et le statut avant de répéter une commande interrompue. Retour au fournisseur intégré : `hermes -p "$nom" memory off` ; cela n’efface pas les souvenirs.
5. Lancer deux `hermes -p "$nom" chat --oneshot -q '<demande synthétique>'` distincts selon les sondes du SKILL.md. Dans le `state.db` du profil ouvert en lecture seule, contrôler les deux `session_id`, le rôle `tool`, `tool_name='honcho_search'` et la présence du témoin via `instr(content, ?)`. Ne pas imprimer les messages. Vérifier le résultat de l’outil plutôt que chercher dans toute la sortie CLI, qui peut contenir la consigne elle-même.

## Sonder le serveur Honcho (lecture seule)

Config de référence : `/opt/data/.honcho/config.json` — clés utiles `baseUrl`, `workspace`, `peerName`, `apiKey`, `hosts` (un `aiPeer` par profil). L'`apiKey` ne s'affiche **jamais** (ni chat, ni log, ni fichier) : la lire en variable, l'envoyer en en-tête.

- Endpoint de santé sans auth : `GET http://honcho-api:8000/health` → 200.
- État de la file, authentifié : `GET /v3/workspaces/<ws>/queue/status` → `{"total_work_units":…,"completed_work_units":…}`. Comparer deux relevés pendant une période de travail connue : un compteur cumulé isolé ne prouve pas une progression actuelle.
- La plupart des routes v3 (`/v3/workspaces`, `…/peers`) sont **POST** : un `GET` renvoie `405`, pas une absence de route. Un 405 ne prouve rien sur l'auth ; un `401` oui.
- Auth : seul `Authorization: Bearer <apiKey>` est accepté. `X-API-Key` → 401.
- Conserver le préfixe du `baseUrl` résolu, sans ajouter `/api` par habitude. Vérifier la route dans l’OpenAPI du serveur autorisé, puis sonder `GET /v3/workspaces/<ws>/queue/status`. Un 200 sur un workspace et un 401 sur un autre avec la même authentification prouvent seulement une différence d’accès, ni l’absence du second workspace ni le droit d’y créer une clé. Ne pas remplacer le workspace cible par celui qui répond.

Test d’auth du profil racine uniquement, si sa configuration correspond à cette instance. Pour un profil nommé, vérifier d’abord le serveur et le workspace effectifs ; ne pas utiliser cet exemple en substitution. Une réponse HTTP valide confirme l’accès, pas l’isolation ni la progression de la file :

```bash
python3 - <<'EOF'
import json, urllib.request
k = json.load(open('/opt/data/.honcho/config.json'))['apiKey']
req = urllib.request.Request('http://honcho-api:8000/v3/workspaces/hermes/queue/status',
                             headers={'Authorization': 'Bearer ' + k})
print(urllib.request.urlopen(req, timeout=8).status)
EOF
```

## Matrice des perspectives

1. Utiliser un témoin synthétique distinct par conversation privée autorisée. Faire choisir chaque suffixe hors des autres fils : transmettre les deux valeurs dans une même consigne crée des copies légitimes. Pour les témoins existants, identifier les messages sources par auteur, session et identifiant, pas par simple occurrence du mot.
2. Tracer `_tool_search` → `_resolve_peer_id` → `search_context` dans le plugin installé. Vérifier l’alias par défaut (`ai` = profil courant ; `user` seulement si passé explicitement), le filtre `peer_perspective` et le repli éventuel sur la recherche du peer. Ne pas substituer une recherche globale à l’appel filtré. Un défaut `user` sur un workspace multi-profils avec `peerName` partagé fuit les sessions privées des autres profils.
3. Avec le jeton autorisé du profil et le même préfixe sans suffixe, comparer `POST /v3/workspaces/<ws>/search` avec `{"query":"<préfixe>","filters":{"peer_perspective":"<peer>"},"limit":10}` pour l’utilisateur commun, chaque IA concernée et un observateur témoin. En parallèle, interroger `POST /v3/workspaces/<ws>/peers/<observateur>/representation` avec `{"target":"<utilisateur>","search_query":"<préfixe>"}`. Conserver un contrôle positif par voie. Filtrer localement les messages sources exacts ; ne jamais imprimer les extraits voisins, potentiellement sensibles.
4. Rendre une ligne par perspective et par voie. Une correspondance croisée prouve la visibilité sous cette perspective, pas une lecture effective par un bot. Un résultat absent dans les premiers éléments n’est pas une preuve d’inaccessibilité ; pour certifier l’absence dans un ancien workspace, paginer les messages des sessions pertinentes avec son accès autorisé. Un refus HTTP reste non vérifiable.

## Fraîcheur et diagnostic du deriver

1. Sous le préfixe authentifié `/v3/workspaces/<ws>`, comparer `created_at` en UTC. Vérifier l’ordre sur plusieurs éléments avant de réduire à `size=1` : le sens de `reverse` diffère selon la collection.

| POST relatif | Corps JSON | Mesure |
|---|---|---|
| `sessions/<session>/messages/list?size=5&reverse=true` | `{"filters":{"peer_id":"<user>"}}` | Dernier message de l’auteur dans la session |
| `conclusions/list?size=5&reverse=false` | `{"filters":{"observed_id":"<user>"}}` | Dernière conclusion sur le sujet dans le workspace |

Vérifier les identités retournées et, si nécessaire, restreindre la comparaison à la même session et au même observateur. Une autre session peut masquer une panne locale. Distinguer résultat vide, accès refusé et absence d’activité. Pour le contrôle quotidien, résoudre le workspace via `HonchoClientConfig.from_global_config().workspace_id` (ne jamais coder en dur `hermes` / `hermes-v2`) ; alerter si la dernière conclusion dépasse 48 h **et** qu’un message la suit ; signaler séparément une sonde impossible. Tester alerte, silence et erreur avant planification via `hermes-cron-jobs`. Avant d’ajouter une alerte Loki/Prometheus, chercher une règle existante (`rules-honcho-memory.yml` / dashboard Memory Health) pour éviter un doublon.

2. Pour corréler les compteurs avec les erreurs applicatives, utiliser le helper `gq_get` de `alert-verify` en lecture seule. Résoudre l’UID Loki par `GET /api/datasources` (`type=loki`), puis sous `/api/datasources/proxy/uid/<uid>/loki/api/v1/` : `label/container/values` pour confirmer le conteneur, `query_range` avec `urllib.parse.urlencode({'query':'{container=~".*honcho-deriver.*"} |~ "(?i)error|failed|deprecated"','since':'3h','limit':1000})`. Contrôler HTTP et statut Loki. Agréger en mémoire type d’exception, code HTTP, motif et modèle sans imprimer les lignes. Les retries multiplient les traces : ne pas assimiler leur nombre au nombre de messages perdus.

3. Pour une erreur fournisseur, confirmer le motif explicite : un 404 seul ne démontre pas un retrait. Comparer les références de modèle déployées au catalogue du compte concerné et aux dépréciations officielles. Ne pas déduire d’une liste de modèles que les paramètres du client sont acceptés. Après accord, tester une entrée synthétique bornée avec le même protocole et le même schéma que le deriver avant de proposer la bascule.

## OpenConcho (UI web/desktop)

SPA React/Vite (MIT, + coquille Tauri) qui **ne stocke pas de mémoire** : c'est un lecteur/proxy de l'API Honcho. Le navigateur appelle `/api` en same-origin et nomme l'instance via un header `X-Honcho-Upstream`, d'où l'absence de CORS à configurer. Instances et jeton sont en `localStorage` (`openconcho:*`), jamais côté serveur.

Dépannage : la bannière « Authentication token required — none is configured » signifie que l'instance exige un jeton (401 prouvé sans en-tête) et qu'aucun n'est enregistré pour cette instance. Le corriger dans **Settings** (nom d'instance, base URL, API token optionnel, bouton Test) ; un jeton se colle, il ne se dicte pas : proposer l'injection programmatique ou laisser Quentin le saisir.

## Lire l'onglet ouvert sur le bureau du bot (sans capture d'écran)

Quand Quentin dit avoir ouvert une page « sur ton ordinateur », l'onglet vit dans le Chromium du bot. Si `computer_use` refuse la capture (`human_has_control`), lire le DOM est encore possible et non intrusif :

1. Port de debug : `head -1 /opt/data/bot-desktop/browser-profile/DevToolsActivePort`.
2. `GET http://127.0.0.1:<port>/json/list` → titre + URL de chaque page.
3. Ouvrir `webSocketDebuggerUrl` en `websockets` et évaluer `document.body.innerText` (et `Object.keys(localStorage)`, en masquant tout ce qui contient `token`/`key`/`secret`).

C'est en lecture seule : ne pas cliquer, ne pas taper, ne pas écrire de valeur d'identifiant.
