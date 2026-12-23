---
name: hermes-profile-creation
description: "Use when creating a Hermes profile; mirror a sibling first."
version: 1.1.0
author: Hermes Agent
license: MIT
platforms: [linux, macos]
metadata:
  hermes:
    tags: [hermes, profiles, isolation, cron, skills]
    related_skills: [hermes-profile-isolation, hermes-cron-jobs]
---

# Créer ou étendre un profil Hermes

## When to Use

- Créer un nouveau profil Hermes (satellite de service, rôle dédié), en cloner un, ou étendre un profil existant (skills, `.env`, scripts, jobs cron).
- Diagnostiquer un profil dont une pièce manque (skill introuvable en cron, `.env` absent, pas de job).

Convention de chemins : racine Hermes = `/opt/data` (home du profil `default`) ; un profil vit sous `/opt/data/profiles/<nom>/` et son `HERMES_HOME` pointe dessus. Les `profiles/<nom>/…` relatifs ci-dessous s'entendent sous `/opt/data/`.

Fixer `HERMES_HOME=/opt/data/profiles/<nom>` pour les opérations propres au profil. Distinguer ressources locales, skills partagées et comptes accessibles par héritage. Ne pas copier la mémoire, les identifiants ou les canaux du profil de référence pour reproduire son catalogue.

## Pré-vol obligatoire : inspecter un profil sibling

Avant toute création, lancer `hermes profile list`, vérifier que la cible est libre et choisir un profil actif de mission proche. Comparer les modèles par défaut : ils peuvent différer même à catalogue égal. Annoncer la référence choisie. Inspecter uniquement la structure :

```bash
ls -la profiles/<sibling>/               # squelette (droits, taille de auth.json vs .env)
ls profiles/<sibling>/skills/             # quelles skills ? copiées (vrai fichier) ou absentes
ls profiles/<sibling>/scripts/            # quels wrappers ?
ls profiles/<sibling>/cron/               # a-t-il déjà des jobs ?
```

Reproduire les réglages nécessaires au rôle, pas le contenu du profil. Installer les wrappers comme fichiers locaux : le planificateur rejette les liens qui sortent du dossier `scripts/`.

## Ce qui est scopé par profil

| Ressource | Chemin profil | Source canonique |
|---|---|---|
| Skills | `profiles/<nom>/skills/<skill>/SKILL.md` | `/opt/data/skills/<skill>/SKILL.md` |
| `.env` (clés API, tokens) | `profiles/<nom>/.env` | `/opt/data/.env` |
| `auth.json` | `profiles/<nom>/auth.json` | `/opt/data/auth.json` |
| Jobs cron | `profiles/<nom>/cron/jobs.json` | `/opt/data/cron/jobs.json` |
| Scripts wrapper cron | `profiles/<nom>/scripts/<name>.sh` | `/opt/data/scripts/<name>.sh` |
| Channels Telegram | `profiles/<nom>/channel_directory.json` | `/opt/data/channel_directory.json` |

## Symptômes typiques quand une pièce manque

- **Skill absente** : vérifier `skills.external_dirs`, les désactivations et les doublons locaux avant toute copie ; une copie locale masque les mises à jour partagées.
- **Livraison Telegram refusée** : vérifier la route du satellite côté propriétaire selon `hermes-cron-jobs`. Ne pas importer le token du propriétaire.
- **Aucun job** : contrôler le home effectif et le provisionneur avant de créer quoi que ce soit.

## Procédure type

1. Pour une identité indépendante, utiliser `hermes profile create <nom> --no-alias --no-credentials --description "<rôle>"`. Poser `home=/opt/data/profiles/<nom>` avec le nom réel. `--no-credentials` évite la copie initiale, sans garantir l’isolation des comptes partagés. Réserver `--clone-from` au clonage explicitement voulu : il reprend aussi des éléments d’identité et de configuration hors catalogue.
2. **Personnaliser `SOUL.md` et contrôler la poursuite de mission.** Lire l’identité entière, adapter le rôle du clone et conserver une seule fois le bloc `Poursuite de mission` du modèle d’Hermès. Pour tous les profils, un prérequis nécessaire n’est pas une piste facultative : diagnostiquer, appliquer la correction sûre, autorisée et réversible, vérifier, puis reprendre et vérifier l’objectif sans nouvelle sollicitation. Si le test échoue, poursuivre le diagnostic sûr. Les STOP, le rôle, la lecture seule, les validations et les règles des salons priment ; une alerte seule ne donne aucun mandat. En cas de blocage réel, poursuivre les branches indépendantes et ne soumettre que la décision indispensable par le canal autorisé. Les améliorations hors mission attendent un accord.

   Vérifier après personnalisation avec `agent.prompt_builder.load_soul_md(home_override=Path(home))` : règle présente une seule fois et restrictions métier intactes. Pour une demande globale, partir de `hermes profile list` et contrôler chaque home effectif, y compris la racine pour `default` : modifier le parent ne propage pas son identité. Distinguer chargement, simulation du comportement et exécution réelle.
3. Pour chaque skill **locale** voulue (les skills de `/opt/data/shared-skills/common` sont visibles sans copie si le `config.yaml` du profil liste ce dossier dans `skills.external_dirs`) : `mkdir -p profiles/<nom>/skills/<skill> && cp /opt/data/skills/<skill>/SKILL.md profiles/<nom>/skills/<skill>/`.
4. **Aligner les fournisseurs, modèles et compression** sur la référence : comparer `model`, `providers`, `custom_providers`, `model_catalog`, `model_aliases`, `fallback_providers`, puis `compression.enabled` / `compression.threshold_tokens` (feuilles seules, jamais toute la section — voir `hermes-profile-isolation` « Compression contextuelle »). Appliquer uniquement les réglages non sensibles manquants via `HERMES_HOME="$home" hermes config set <clé> '<json>'`. Configurer les références 1Password nécessaires selon `hermes-secret-sources`, sans copier `.env` ni afficher les valeurs. Vérifier la parité réelle selon `hermes-model-picker-custom` : un processus par profil, `build_model_options_payload(load_picker_context(), refresh=True)`, comparer les identifiants triés par fournisseur, pas les seuls totaux. Tester une réponse sans outil ni donnée personnelle. Contrôler séparément `delegation.provider`, `delegation.model` et `delegation.fallback_providers` dans le home cible avec `hermes config set` uniquement pour les feuilles à corriger : un changement du sélecteur Conduit ne prouve pas la route des enfants. Lancer une délégation sans modèle imposé et vérifier le fournisseur et le modèle effectivement utilisés ; une réponse après repli ne valide que le secours.
   **Contrôler systématiquement la parité Honcho avant le premier échange.** Comparer `hermes -p <nom> memory status` et `hermes -p <nom> plugins list` avec la référence. Vérifier séparément le plugin, `memory.provider` et la configuration effectivement résolue : aligner les modèles ne configure pas la mémoire. Pour les profils personnels de Quentin autorisés à partager Honcho, reprendre le modèle de Compagnon : `workspace=hermes`, `peerName=quentin`, `aiPeer=<nom>` distinct et sessions propres. Ne pas créer un workspace ou une clé par profil par réflexe : les peers distinguent les perspectives, pas les droits. Si la mission exige une frontière d’accès, faire valider un espace et des accès séparés. Suivre `honcho-healthcheck` pour configurer et vérifier en processus neuf les identités, la source 1Password et l’absence de repli involontaire. Ne pas copier les fichiers d’accès ou de mémoire du profil de référence. **Ne jamais créer de `honcho.json` local par profil** : le plugin lit `$HERMES_HOME/honcho.json`, puis celui de default, puis `~/.honcho/config.json`, et un fichier local masque le partagé (dérive, clé d’API dupliquée). Ajouter à la place un bloc `hosts.hermes_<nom>` (`aiPeer`, `enabled`, `recallMode`, `observationMode`, `dialecticReasoningLevel`) dans le fichier partagé. Observé sur Coach : `honcho_reasoning` en `minimal` n'a pas restitué des conclusions que `low` restitue ; viser `low`. Le fichier partagé se résout par `Path.home()` : tester avec le `HOME` du processus gateway (observé : `/opt/data`, alors que le shell d'un agent peut avoir `/opt/data/home`), sinon la sonde lit un autre fichier ou aucun. Pour les profils en salon, exiger des tests avec témoins fictifs : rappel positif en privé, aucune initialisation, injection, lecture par outil ou écriture Honcho en groupe et chez un invité. Tant que le cloisonnement n’est pas prouvé, laisser le fournisseur désactivé. À la remise, indiquer séparément plugin installé, fournisseur sélectionné, isolation et fonctionnement vérifiés.
5. Pour chaque wrapper cron : `cp /opt/data/scripts/<name>.sh profiles/<nom>/scripts/ && chmod +x ...`.
6. Inventorier avec `HERMES_HOME="$home" hermes cron list` avant toute migration. Réserver la relève au provisionneur de l’étape 7. Pour les autres jobs, suivre l’étape 9 sans recopier `jobs.json` : chaque ID et chaque trace appartiennent au home qui résout le script.
7. **Boîte inter-agents obligatoire pour tout nouveau profil éligible.** Vérifier `default · inbox-provision` dans `HERMES_HOME=/opt/data hermes cron list`. Le provisionneur vérifie toutes les cinq minutes les profils Desktop et CLI, hors `default` et `portier`. Contrôler aussi la règle de poursuite avant le retour anticipé sur une relève déjà présente : un profil créé manuellement peut avoir sa boîte sans avoir la règle. Vérifier la concordance source/copie active avant toute exécution. Pour tester une modification, isoler `reconcile` dans un répertoire temporaire, simuler la liste des profils et les appels cron, puis passer deux fois : un seul ajout, rôle intact, aucune recréation de job. Tester le refus des identités absentes, vides, liées ou à section conflictuelle. Ne pas déclencher le cron global comme test : il agit sur tous les profils éligibles. Après accord de déploiement, vérifier la copie active et distinguer un passage postérieur au déploiement du dernier succès antérieur. Préserver les relèves existantes, même en pause.
8. **Contrôler le résultat**, pas seulement le statut du provisionneur. Poser `home=/opt/data/profiles/<nom>` avec le nom réel. Vérifier que `/workspace/_inbox/<nom>` est un dossier non lié et que `HERMES_HOME="$home" hermes cron list` montre exactement un `<nom> · inbox-check`, actif toutes les 30 minutes pour une nouvelle relève. Identifier le script et le mode réels du job. Pour `inbox-cycle.py`, consulter `HERMES_HOME="$home" python3 -B "$home/scripts/inbox-cycle.py" status` dans le périmètre autorisé ; sans argument, le lanceur avance l’état. Ne pas déduire d’un inventaire que le traitement est effectué. Relire le statut du job et sa prochaine échéance. Si une boîte manque, comparer la source et la copie active avec `cmp /workspace/_inbox/_controle/inbox-provision.py /opt/data/scripts/inbox-provision.py` et vérifier les exclusions avant toute correction. Ne modifier ni les cadences existantes ni les pauses sans accord.
9. Vérifier `HERMES_HOME="$home" hermes skills list`. Créer les automatisations métier en attente de validation avec `hermes cron create --paused --catch-up off` dans le même home ; vérifier `enabled=false` avant toute simulation. L’accord pour la relève locale ne vaut pas activation des appels ou notifications. Après accord pour le canal concerné, exécuter `HERMES_HOME="$home" hermes cron resume <id>` puis `HERMES_HOME="$home" hermes cron run <id>` et relire le job, sa prochaine échéance et l’effet métier. Un passage silencieux réussi ne valide pas la livraison.

   **Profil Conduit proactif** : depuis le home cible, vérifier le plugin puis les droits réels par catégorie avec les lectures autorisées `conduit_calendar(action=overview)`, `conduit_health(action=overview)` et `conduit_phone(action=status, fresh=false)`. Ne relever que les statuts et la fraîcheur. L’appairage et la découverte des outils ne prouvent pas le partage. Classer `nothing_shared` comme inconnu, jamais comme réunion ou disponibilité. Tester séparément la décision avec transport simulé et la réception sur appareil avec accord ; distinguer acceptation par le relais et affichage. Pour un appel dépendant de la fin de tour, valider ce chemin dans le contexte réel du job et le repli unique sur appel manqué avant activation.

10. **Groupe Conduit multi-profils** : vérifier en lecture seule l’identité du salon et ses membres réels avant de définir les rôles. Appliquer le contrat à chaque profil explicitement autorisé, pas seulement au nouveau. Répondre depuis le fil partagé uniquement, sans allusion aux données privées. Un bot ne vaut ni témoignage de Quentin ni autorisation ; si seul un bot sollicite une réponse, garder le silence même pour refuser. Pour les interventions spontanées, partager le quota entre groupe et privé, sans double envoi ; réserver les appels au privé. Si la provenance ou les membres ne sont pas vérifiables, ne rien publier. Suivre `references/groupes-conduit.md` pour vérifier sans envoyer.

Un profil cloné sans canaux n'a pas de section `platforms:` dans son `config.yaml` : c'est un **satellite**, il ne possède aucune plateforme et doit passer par `gateway.profile_routes` du propriétaire pour livrer (cf. `hermes-cron-jobs`, section satellite). C'est la forme voulue pour un profil de service — pas une pièce manquante à réparer.

## Pièges

- **Bot Telegram unique** : conserver un seul propriétaire par bot ; un doublon de token peut bloquer la livraison multiplexée.
- **`hermes cron create --prompt "@file"`** ne résout PAS le `@file` — le prompt est persisté littéralement. Passer le prompt directement comme dernier argument (échapper `\n` si multi-lignes).
- **`hermes config set` sur une clé liste REMPLACE la liste entière.** `config set gateway.profile_routes '[{...}]'` écrase toutes les entrées existantes : poser la route d'un nouveau profil de cette façon efface en silence celle des autres. Toujours passer la liste complète fusionnée (anciennes + nouvelles entrées) et vérifier par `diff` contre un backup. Sauvegarder le `config.yaml` avant toute écriture de clé liste.
- **L'outil `patch` / `write_file` refuse d'écrire un `config.yaml` Hermes** (« Refusing to write to Hermes config file »). Passer par `hermes config set <clé> '<json>'` (ou `hermes config edit`) ; ne pas contourner le garde-fou.
- **`worktree: true` dans le profil + cron hors dépôt Git** : worker dispatché échoue en silence. Garder `worktree: false` sur les profils non-git.
- **Modèle dérivé par `codex_gpt55_autoraise`** : une session Telegram qui pin un modèle peut basculer le `default` du profil. Vérifier le modèle effectif après le test et rétablir si nécessaire le réglage convenu via `hermes config set` dans le home cible.
- **Pas de `.env` copié ni lié** : le profil reçoit ses secrets par `secrets.onepassword` (`--no-credentials` à la création) ; un symlink `.env` casse en plus les résolveurs de tokens et le multiplex gate.

## Retirer ou archiver un profil

À faire quand l'utilisateur dit ne plus utiliser un profil. Ordre :

1. **Mesurer l'usage avant de proposer** (lecture seule) : sessions du profil (`sqlite3 ... file:profiles/<nom>/state.db?mode=ro` via Python : nombre, première/dernière date, sources `kanban`/`cron`/`oneshot`), `cron/jobs.json`, mentions dans les `config.yaml` des autres profils et dans `brain/AGENTS.md`. Les sessions de réécriture de son propre SOUL et les tests `oneshot` ne comptent pas comme usage réel. Distinguer le dernier usage réel de la dernière activité.
2. **Exporter, vérifier, puis supprimer** : `mkdir -p /workspace/archives/<AAAA-MM-JJ>-profil-<nom>` avec le chemin littéral (le garde-fou workspace-guard ne développe pas `$VAR` dans les chemins et refuse), `hermes profile export <nom> -o <dossier>/<nom>.tar.gz`, `tar tzf ... | head` pour prouver l'archive lisible, puis `hermes profile delete <nom> -y` (supprime aussi l'alias et arrête sa gateway). Restauration : `hermes profile import <archive>`.
3. **Retirer la ligne du profil** dans le tableau de `brain/AGENTS.md`, puis commit + push et `git ls-remote` pour constater l'empreinte distante.
4. Si le profil est le relecteur neutre d'une règle de fusion ou d'un flux (revue de PR, relecture de fiches), vérifier qu'aucun flux n'en dépend avant d'archiver ; sinon lui donner un périmètre plus large plutôt que l'archiver (préférence de l'utilisateur : réutiliser un profil neutre déjà rodé).

## Commandes utiles

- `hermes profile list` — vue d'ensemble (modèle, gateway, alias, warnings).
- `hermes profile rename <old> <new>` — renommée ET déplacement physique du dossier.
- `hermes -p <nom> skills list` / `cron list` / `cron runs <job_id>` — vue locale au profil.
- `hermes cron run <job_id>` depuis `HERMES_HOME=<profil>` (ou `-p <nom>`) pour tester sans attendre l'échéance.
- `hermes project create --primary <path> --use` — ancre un workspace sans worktree (utile pour profils `worktree: false`).