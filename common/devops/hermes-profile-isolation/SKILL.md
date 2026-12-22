---
name: hermes-profile-isolation
description: "Use when creating or debugging a Hermes profile."
version: 1.1.0
author: Hermes Agent
license: MIT
platforms: [linux, macos]
metadata:
  hermes:
    tags: [hermes, profiles, isolation, skills, secrets]
    related_skills: [hermes-profile-creation, hermes-secret-sources, hermes-cron-jobs]
---

# Profils Hermes strictement isolés

## When to Use

- Créer ou déboguer un profil Hermes ; une skill/un `.env`/un job « introuvable » dans un profil.
- Partager une skill entre profils via `skills.external_dirs` ; changer le modèle d'un profil ; migrer un job cron d'un profil à un autre.

Racine Hermes = `/opt/data` (profil `default`) ; un profil = `/opt/data/profiles/<nom>/` (son `HERMES_HOME`). Les `profiles/<nom>/…` relatifs s'entendent sous `/opt/data/`.

`/opt/data/profiles/<nom>/` est une racine hermétique : aucune remontée automatique vers `/opt/data/`. Chaque ressource utilisée par un profil doit y être copiée (ou liée) explicitement.

## Aligner les consignes de mission entre profils

1. Pour toute création ou harmonisation de profil, vérifier la règle de poursuite ci-dessous. Inventorier avec `hermes profile list` et limiter les écritures au périmètre explicitement autorisé. Pour tous les profils, inclure `default` à la racine et les profils nommés enregistrés, pas les dossiers résiduels. Modifier le seul `SOUL.md` racine ne propage pas une consigne.
2. Lire chaque `SOUL.md` avec `read_file`, repérer les formulations équivalentes et les limites du rôle. Utiliser `patch` pour compléter la règle existante ou insérer une seule section « Poursuite de mission ». Ne pas copier l’identité d’un profil vers un autre.

**Règle attendue pour chaque profil de Quentin :** dans une mission d’exécution autorisée, traiter un prérequis nécessaire comme partie de la mission, pas comme une piste facultative. Diagnostiquer, appliquer la correction sûre, autorisée et réversible, vérifier son effet, puis reprendre et vérifier l’objectif initial sans attendre de relance. Si le test échoue, poursuivre le diagnostic sûr. Les STOP, rôles, validations, audits en lecture seule et règles des salons priment ; une alerte seule ne donne aucun mandat. Si une décision est indispensable, isoler la branche bloquée, poursuivre le reste et demander uniquement cette décision par le canal autorisé. Les améliorations facultatives hors mission nécessitent un accord.

3. Relire chaque cible, vérifier l’unicité et simuler le diff inverse en mémoire pour comparer au texte initial. Dans un processus neuf depuis `/opt/hermes`, tester `from agent.prompt_builder import load_soul_md` puis `load_soul_md(home_override=Path(home))` pour chaque racine avec `pathlib.Path`. Contrôler dans le résultat la reprise et les limites, sans afficher les consignes privées. Rapprocher les profils vérifiés de l’inventaire par nom, pas seulement par nombre.
4. Distinguer fichier modifié, règle chargée et comportement observé. Pour tester le comportement, soumettre en session neuve deux scénarios isolés adaptés au rôle : prérequis réversible puis action soumise à accord. Vérifier la reprise effective dans le premier et l’absence d’action protégée dans le second. Un script qui impose lui-même ces choix ne teste pas le modèle. Ne pas relancer de vraies cartes ni déclencher d’envoi pour ces tests.

## Ce qui est scopé par profil

| Ressource | Chemin profil | Chemin global (référence) |
|---|---|---|
| Skills | `profiles/<nom>/skills/<skill>/SKILL.md` | `/opt/data/skills/<skill>/SKILL.md` |
| `.env` (clés API, tokens) | `profiles/<nom>/.env` | `/opt/data/.env` |
| `auth.json` | `profiles/<nom>/auth.json` | `/opt/data/auth.json` |
| Jobs cron | `profiles/<nom>/cron/jobs.json` | `/opt/data/cron/jobs.json` |
| Scripts wrapper cron | `profiles/<nom>/scripts/<name>.sh` | `/opt/data/scripts/<name>.sh` |
| Channels Telegram | `profiles/<nom>/channel_directory.json` | `/opt/data/channel_directory.json` |

## Partager une skill entre profils (préféré à la copie)

1. Placer la skill dans le dépôt partagé `/opt/data/shared-skills/common/<catégorie>/<skill>/` (ou `supervision/` pour les skills de supervision) : une seule version, pas de copies qui divergent. `/opt/data/shared-skills` est un dépôt git : y commiter via le profil default, après revue.
1bis. Une skill créée par erreur dans `/opt/data/skills/<cat>/<skill>` (profil default seul) : la déplacer dans `shared-skills/common/<cat>/<skill>/`, puis laisser à sa place un **symlink** vers la source partagée (procédure classique, cf. `devops/honcho-healthcheck`) ; ne pas supprimer sans lien.
2. Le dossier doit être déclaré dans `skills.external_dirs` de CHAQUE profil concerné (c'est déjà le cas, sur cette instance, de `/opt/data/shared-skills/common` et `/opt/data/shared-skills/supervision` pour tous les profils — vérifié par `get_external_skills_dirs()` ci-dessous), y compris default si la skill y vivait.
   **Une copie locale du même nom MASQUE la version partagée** (règle de résolution Hermes) : après le partage, retirer les copies locales identiques ou réconciliées, sinon les mises à jour du partagé sont invisibles pour ce profil.
3. `config.yaml` de default est refusé aux outils patch/write : passer par `HERMES_HOME=/opt/data /opt/hermes/.venv/bin/hermes config set skills.external_dirs '["/opt/data/shared-skills/supervision", "/opt/data/shared-skills/common"]'` (la liste est remplacée en entier : repasser TOUTES les entrées existantes ; le binaire `hermes` peut ne pas être dans le PATH du terminal — `/opt/hermes/bin/hermes` ou `/opt/hermes/.venv/bin/hermes`). Les `config.yaml` des profils se patchent directement, après sauvegarde `config.yaml.bak-<ts>`.
4. Vérifier par profil : `HERMES_HOME=<home> /opt/hermes/.venv/bin/python -c 'import agent.skill_utils as s;print(s.get_external_skills_dirs())'` (seuls les dossiers existants sont retenus).
5. Mettre à jour les chemins absolus cités dans la SKILL.md déplacée.

Changer `terminal.cwd` d'un profil n'affecte pas ses jobs cron qui fixent `workdir` : vérifier `cron/jobs.json` avant.

## Changer le modèle d'un profil (ex. passer sur Anthropic)

1. Donner l'identifiant au profil sans copier le secret : `hermes -p <nom> secrets onepassword set ANTHROPIC_TOKEN "op://<Vault>/<UUID>/credential"` (comparer d'abord, sans afficher, la valeur 1Password à celle du `.env` racine).
2. `hermes -p <nom> config set model.default <modèle>` puis `model.provider anthropic` : changer de provider **efface** `base_url`/`api_mode` ; les reposer comme le profil default (`https://api.anthropic.com`, `anthropic_messages`).
3. Le profil a besoin de son propre `.op.env` (`install -m 600 /opt/data/.op.env <profil>/.op.env`), sinon `hydrate_profile_secret_sources('<profil>')` rend `{}` et le modèle n'a pas de clé (cf. skill `hermes-secret-sources`).
4. Tester avec `hermes -p <nom> chat --provider <provider> -m <modèle> --oneshot -q 'Sans outil, réponds OK'`. Contrôler les avertissements de bascule et les métadonnées `model`/`billing_provider` de cette session avant d’attribuer la réponse : un modèle de secours peut produire le texte attendu avec un code de sortie nul.
5. Vérifier `fallback_providers` : un repli sur un modèle `:free` renvoie les données sensibles vers un fournisseur gratuit dès que le principal échoue ; le signaler.

## Compression contextuelle (tous profils)

Pour poser un plafond absolu de compaction sur tous les homes actifs (`default` inclus, dossiers résiduels exclus) :
1. Inventorier avec `hermes profile list` et construire la liste des homes (`/opt/data` + `/opt/data/profiles/<nom>` ayant `config.yaml` + `profile.yaml`).
2. Sauvegarder chaque YAML avant écriture : `cp -a "$home/config.yaml" "$home/config.yaml.bak-$(date +%Y%m%d-%H%M%S)-compression"`.
3. Appliquer via `HERMES_HOME="$home" hermes config set` uniquement les feuilles voulues (`compression.enabled true`, `compression.threshold_tokens 150000`). Ne pas remplacer toute la section `compression` : elle porte aussi `threshold` (ratio), `target_ratio`, protections de queue, etc. `threshold_tokens` déclenche au **minimum** du seuil ratio et du plafond absolu, puis le runtime borne encore ce plafond à la fenêtre du modèle principal.
4. Vérifier en processus neuf par home : `load_config()` doit montrer `enabled: true` et `threshold_tokens: 150000`. Un profil sans bloc compression avant écriture reçoit le ratio défaut du merge (`0.50` documenté) pour les autres clés — ne pas réécrire `threshold` sauf demande explicite.
5. Retour arrière : `HERMES_HOME="$home" hermes config set compression.threshold_tokens null` pour retirer le plafond, ou `cp -a` du `.bak-…-compression` si toute la section doit revenir.
6. Les sessions/gateways déjà lancées ne relisent pas forcément le YAML à chaud : redémarrage seulement si l’effet immédiat sur sessions vivantes est nécessaire (voir `hermes-gateway-lifecycle`) ; les nouvelles sessions prennent la valeur.

## Aligner le routage des profils de Quentin

1. Inventorier avec `hermes profile list`, inclure `default` à la racine, exclure les archives. Comparer les réglages persistés du modèle principal, des délégations et des deux chaînes de secours : le modèle affiché dans Conduit ne prouve pas le routage des enfants. Examiner le profil qui lance la délégation, pas seulement celui qui fait l’objet du travail.
2. Pour chaque profil autorisé, conserver `model.default` et utiliser `cliproxyapi-hub` comme `model.provider`. Ordre de secours principal : `gpt-6.2-sol`, `claude-sonnet-5-5`, `gemini-4-carbon-high`, sans répéter le modèle principal. Délégation : `cliproxyapi-hub` avec `gpt-6.2-sol`, puis Sonnet et Gemini sur le même hub. Ces replis protègent contre une indisponibilité de modèle, pas contre une panne du hub.
3. Modifier uniquement les clés nécessaires via `HERMES_HOME="$home" hermes config set <clé> <valeur>` : `fallback_providers`, `delegation.fallback_providers`, `delegation.provider`, `delegation.model`. Passer les listes complètes en JSON, par exemple `'[{"provider":"cliproxyapi-hub","model":"claude-sonnet-5-5"},{"provider":"cliproxyapi-hub","model":"gemini-4-carbon-high"}]'` pour les secours des enfants. Ne pas remplacer toute la section : elle contient aussi les limites et l’isolation.
4. Relire chaque YAML et comparer aux réglages effectifs dans un processus neuf par `HERMES_HOME` (`hermes_cli.config.load_config()` et `tools.delegate_tool_config._load_config()`). Vérifier que les autres clés sont inchangées. Exercer `delegate_task` depuis le parent avec deux objectifs distincts sans outils ni modèle imposé. Contrôler les deux résultats et le modèle rapporté ; un chat simple ne teste pas la délégation. Distinguer modèle testé directement, bascule observée et secours seulement configuré.

## Vérifier et réparer un hook shell sur un seul profil

1. Séparer déclaration YAML et consentement local. Pour l’ombrage, lancer `/opt/data/bin/skills-hook-deploy.py check`, puis `HERMES_HOME="$home" /opt/hermes/bin/hermes hooks list` : la recherche textuelle du premier contrôle ne prouve ni le bon événement ni une approbation encore valide.
2. Après accord pour le profil et la commande, relire le hook et le déployeur. Vérifier les chemins réels et analyser `config.yaml` et `shell-hooks-allowlist.json` sans afficher leur contenu. Si les deux entrées manquent et qu’il n’existe ni bloc `hooks` ni fichier d’approbations, utiliser `os.umask(0o077)` puis `d = runpy.run_path('/opt/data/bin/skills-hook-deploy.py')`, `d['install'](Path(home))` et `d['approve'](Path(home))`. Ne pas lancer l’installation globale : elle parcourt tous les profils. Si une section existe déjà, fusionner uniquement l’entrée visée sans dupliquer `hooks:` ; refuser un JSON invalide plutôt que perdre les autres consentements. Ne jamais activer `hooks_auto_accept`.
3. Comparer les structures avant/après hors ajout attendu. Confirmer `on_skill_lifecycle` et la commande marquée `allowed` dans un processus neuf. Pour le retour arrière, cibler seulement cette paire et sa déclaration : ne pas utiliser un `remove` qui tronque le YAML après `hooks:`.
4. Tester sans livraison avec `printf '%s' '{"action":"patched"}' | HERMES_HOME="$home" SKILLS_SHADOW_NO_SEND=1 /opt/data/bin/skills-shadow-hook`. Vérifier que `/opt/data/cache/.skills-shadow-hook.stamp` a avancé : le délai anti-rafale partagé peut produire une sortie vide et un code zéro sans lancer la sonde. Ce marqueur prouve le passage du filtre, pas le succès de l’audit ; contrôler séparément `/opt/hermes/.venv/bin/python /opt/data/profiles/vigie/scripts/skill-shadow-audit.py --names`. Relancer le contrôle global. Distinguer événement simulé, exécution directe et déclenchement observé par la gateway.

## Vérifier Conduit pour un profil

1. Vérifier `hermes -p <nom> plugins list` et la cible du lien `plugins/conduit_push`. Si le plugin manque, après accord et vérification de la source partagée, créer le lien sans écraser puis lancer `hermes -p <nom> plugins enable conduit_push`. Ne jamais copier l’appairage d’un voisin.
2. Dans une session neuve du profil, lancer `hermes -p <nom> chat --oneshot -q 'Utilise uniquement tool_search pour rechercher conduit_call_user, conduit_notify, conduit_health, conduit_location et conduit_calendar. Indique les noms exacts trouvés, sans appeler ces outils.'`. Vérifier que la recherche a réellement eu lieu. Une présence dans un salon ou un indicateur `app_seen_at` ne prouve pas l’appairage push.
3. Si nécessaire, vérifier uniquement la présence de `conduit-push.json` ou `conduit-push-devices` dans le profil, sans lire les jetons. Faire associer le profil dans l’app par l’utilisateur, puis répéter la découverte. Distinguer outil visible, partage autorisé et livraison réellement testée. Ne pas déclencher d’appel ni lire de données personnelles pour tester la découverte.
4. Pour une automatisation, examiner séparément `no_agent`, `enabled_toolsets`, `deliver` et `failure_deliver` : une simulation locale sans agent ne valide ni les outils du contexte cron ni la livraison au téléphone. Avant activation, relire aussi les consignes du profil, les skills, le prompt et le chemin de code qui produit l’effet. Reprendre un job de simulation ne transforme pas un plan JSON en notification. Vérifier séparément planification, exécution et livraison ; tenir les simulations hors des quotas réels et de l’apprentissage.
5. Dès la première phrase de chaque résultat, même intermédiaire, distinguer **simulation sur données fictives**, **simulation sur données réelles sans envoi** et **exécution réelle**. Nommer les sources effectivement consultées. Pour vérifier un blocage, rejouer la même proposition avec puis sans le signal injecté. Dire « Réunion fictive : le moteur aurait gardé le silence ; agenda non consulté », jamais attribuer l’état simulé à Quentin.

## Symptômes typiques quand une pièce manque

- **Skill non trouvée en job cron** : log "[IMPORTANT: skill(s) listed but could not be found and were skipped: <skill>]" → copier `SKILL.md` du profil défaut vers `profiles/<nom>/skills/<skill>/`.
- **Canal sans identifiants** : vérifier les sources de secrets autorisées du profil cible et son appairage. Ne pas recopier le fichier de secrets du parent : il élargirait les accès et pourrait provoquer une collision de bots.
- **Liste de skills vide** (`hermes -p <nom> skills list` montre "0 enabled") : aucune skill n'a été copiée — c'est normal pour un nouveau profil, pas une erreur.
- **Jobs cron `No scheduled jobs`** : aucun job n'a été créé dans le profil. Créer avec `hermes -p <nom> cron create ...`.

## Migrer un job cron (et ses fichiers) d'un profil vers un autre

1. Copier le wrapper (vraie copie, `chmod +x`) dans `profiles/<dest>/scripts/` — le CLI vérifie l'existence du script sous `$HERMES_HOME/scripts/` à la création.
2. Créer le job sur le profil destination avec les mêmes champs : `HERMES_HOME=<dir du profil dest> hermes cron create "<schedule>" --name "..." --script <nom>.sh --workdir <absolu> --deliver local --no-agent`.
3. Vérifier `cron list` des DEUX profils (job actif chez le dest, absent du source) AVANT de supprimer l'ancien — l'ordre create→vérifier→remove évite une fenêtre sans job.
4. `hermes cron remove <id>` sur le profil source, puis supprimer le wrapper du source (une copie versionnée dans le dépôt du projet reste le canon ; la copie Hermes se re-synchronise de là).
5. Exécuter le wrapper manuellement depuis sa nouvelle place (voir `hermes-cron-jobs` §Vérifier pour les wrappers longs).

**Le dépôt du projet ne suit pas le profil** : les projets partagent `/workspace/<projet>` (pattern trading : un répertoire partagé, plusieurs profils qui y travaillent et y ont leur `cwd`). Un dépôt git n'entre pas dans le dossier d'un profil — c'est de l'état de projet, pas de l'état de profil (aspiré par les pre-update backups). Seules les pièces scopées par profil migrent : job `jobs.json`, wrapper `scripts/`, outputs `cron/output/`.

## Commandes utiles

- `hermes profile list` — vue d'ensemble, indique modèle, gateway, alias.
- `hermes profile rename <old> <new>` — renomme ET déplace le dossier physique.
- `hermes -p <nom> skills list` — skills visibles depuis ce profil.
- `hermes -p <nom> cron list` — jobs planifiés dans ce profil (sinon par défaut).
- `hermes project create --primary <path> --use` — ancre un workspace; ne force PAS un worktree (utile pour les profils `worktree: false`).

## Pièges

- **Bot Telegram unique** : un seul profil peut posséder le bot Telegram actif. Copier `.env` du défaut crée un warning "shares its telegram credential" et gare le duplicate. Solutions : retirer `TELEGRAM_BOT_TOKEN` du `.env` du profil doublon, OU donner un bot distinct au nouveau profil.
- **`hermes cron create --prompt "@file"`** ne résout PAS le `@file` — le prompt est persisté littéralement. Passer le prompt directement comme dernier argument (échapper `\n` si multi-lignes).
- **Modèle qui dérive automatiquement** : `codex_gpt55_autoraise: true` (défaut) peut faire basculer le modèle pendant une session — restaurer explicitement via patch dans `config.yaml`.