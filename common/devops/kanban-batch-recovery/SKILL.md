---
name: kanban-batch-recovery
description: "Use when recovering batches of blocked Kanban cards."
version: 1.1.0
author: Hermes Agent
license: MIT
platforms: [linux, macos, windows]
metadata:
  hermes:
    tags: [kanban, dispatch, recovery, batch, profiles]
    related_skills: [kanban-orchestration, kanban-worker-dispatch]
---

# Kanban batch recovery

## When to Use

- Plusieurs cartes d'un board sont `blocked` par une même panne fournisseur/profil/dispatch et l'utilisateur demande une reprise ciblée.
- Utiliser aussi pour une seule carte qui bloque tout un lot par sa dépendance ou son verdict. Pour une panne isolée de lancement, voir `kanban-worker-dispatch`.

Use this when many cards on one board are blocked by a shared provider/profile/dispatch fault and the user asks for a targeted batch recovery. The goal is to restore only recoverable work while preserving real `needs_input` blocks.

## Procedure

### 1. Snapshot and classify before writing

Read the board database in read-only mode and classify every `blocked` task by `assignee`, `block_kind`, `last_failure_error`, latest `task_events.payload`, and, for crash cases, the per-task run log.

```python
import sqlite3
from pathlib import Path
DB = Path('<KANBAN_ROOT>/kanban/boards/<board>/kanban.db')  # KANBAN_ROOT=/opt/data ou $HERMES_KANBAN_HOME ; board default : <KANBAN_ROOT>/kanban.db
conn = sqlite3.connect(f'file:{DB}?mode=ro', uri=True)
conn.row_factory = sqlite3.Row
```

Avant de classer un échec après livraison, exécuter `SELECT id, profile, outcome, summary FROM task_runs WHERE task_id=? ORDER BY id` sur la connexion en lecture seule. Distinguer le producteur du relecteur avec `task_runs.profile` : `tasks.assignee` indique l’affectation actuelle, pas l’auteur des essais précédents. Si `review_requested` précède des échecs, retrouver la branche et le SHA remis, vérifier les objets Git et rechercher une revue déjà en cours. Reprendre uniquement le contrôle manquant avec un relecteur indépendant, sans relancer la rédaction. Un incident de prise en charge ne vaut ni refus de fond ni validation.

Use categories that drive different actions:

| Category | Signal | Action |
|---|---|---|
| transient provider | `Model is unavailable`, `BadRequestError`, HTTP 400 and no `needs_input` | candidate for requeue after profile smoke test |
| Préchargement | `Unknown skill(s)` ou `kanban_skills_unavailable` dans le journal du worker enfant | Regrouper par profil **et voie de reprise** ; appliquer la procédure « préchargement en revue » de `kanban-worker-dispatch` pour les dépendances implicites avant le test du §4. |
| missing venv in worktree | run log contains `ModuleNotFoundError` inside `.worktrees/*` | fix tool backend discovery to traverse parent directories up to repo root |
| human decision | `needs_input` awaiting approval | record only the decision actually given; reconcile the mandate before resuming (§2) |
| review rejection | substantive defect | route the correction before revalidation (§2 bis) |
| timeout | `elapsed ... > limit ...` / `timed_out` | do not mix with provider recovery; inspect runtime profiling & loops first |

### 2. Preserve `needs_input` as work, not noise

Ne jamais inclure `needs_input` dans une relance technique en masse. Lire le motif, le mandat et le verdict : l’étiquette seule ne prouve pas qu’une décision de Quentin manque. Après réparation du dispatch, poursuivre dans le même tour les corrections déjà autorisées (§2 bis), sans s’arrêter à un bilan ni les reproposer comme pistes. Un `needs_input` dont le motif est un verdict de fond négatif ne demande rien à Quentin : créer aussitôt les cartes de reprise et de contrôle, puis ne le solliciter que sur un vrai arbitrage personnel. S’arrêter sur « bloqué » ou sur « recommandé » est l’erreur qu’il corrige le plus. Isoler les seuls points qui exigent un arbitrage humain ou un accès supplémentaire ; faire avancer les lots indépendants. Distinguer dans le compte rendu la reprise technique, le verdict sur le contenu et l’autorisation d’intégrer.

**Reprendre après une décision de Quentin**

1. Si `kanban_show` ne trouve pas la carte, rechercher son identifiant exact sur les autres tableaux en lecture seule. Sur le tableau confirmé, suivre `unsatisfied_parents` depuis la racine `todo` jusqu’au blocage réel ; une décomposition automatique peut avoir déplacé la décision sur une autre carte.
2. Distinguer autorisation de reprise, périmètre et validation du livrable. Consigner chaque réponse avec `kanban_comment` sur la carte de décision ; ne redemander que les points manquants. Une relance ne vaut pas accord éditorial.
3. Avant de libérer la dépendance, relire les mandats de la racine et des étapes concernées. Corriger les clauses périmées avec `hermes kanban --board <board> edit <id> --body "<mandat complet réconcilié>"` et aligner le titre si nécessaire. Conserver les protections et validations ultérieures : un commentaire seul peut laisser le worker appliquer une ancienne exclusion. Pour un référentiel du style actuel de Quentin, cadrer toutes les sources autorisées disponibles, toutes périodes, écrits originaux de Quentin seuls, priorité au récent et comparaison par registre ; documenter les lacunes sans élargir les accès.
4. Relire chaque carte avant et après édition : le dispatcher peut avancer entre deux écritures. Ne pas rouvrir une étape terminée ; si une étape est déjà lancée, vérifier le périmètre réellement pris en compte avant validation. Débloquer uniquement la carte encore `blocked` dont le motif est levé, puis vérifier au §6 la prise en charge de la première étape de production, pas seulement celle du cadrage.

### 2 bis. Réparer la chaîne sans effacer le verdict

Pour un lot documentaire, lire le rapport et les liens réels avant de relancer. Distinguer une suite bloquée par sa propre consolidation, un refus de fond et une décision réservée à Quentin. Dans ce dernier cas, laisser la carte bloquée.

- **Suite suspendue à la consolidation** : vérifier par code que les identifiants déjà jugés et restants sont disjoints et couvrent exactement l’inventaire. Si la suite a besoin du rapport partiel mais pas du résultat final, vérifier qu’elle y accède. Avant le détachement, réserver le verdict à la consolidation existante dans le mandat de la suite. Avant de créer des tranches, confronter le curseur aux bornes des cartes existantes, y compris celles en attente : un bloc déjà planifié n’est pas un bloc à réattribuer. Découper le reste par somme des tailles réelles en octets sous le plafond du mandat, sans scinder un bloc. Vérifier que les plages commencent au curseur, sont contiguës, disjointes et finissent à la borne prévue. Confier au worker la création des seules tranches manquantes et leurs liens, puis lui faire transmettre les identifiants à l’orchestrateur, qui prend en charge les déblocages. Relire le mandat, puis retirer uniquement l’arête inversée avec `hermes kanban --board <board> unlink <consolidation> <suite>` : la suite peut démarrer immédiatement. Garder la consolidation bloquée jusqu’à vérification des liens. Ne jamais valider le rapport partiel pour débloquer la suite.
- **Reprise après création des tranches** : relire `task_links` et le curseur. Vérifier la chaîne complète, son dernier lot comme parent de la consolidation et le maintien du verdict comme préalable au lot suivant. Depuis la session orchestratrice, appeler `kanban_unblock(board=<board>, task_id=<consolidation>)` si elle est encore bloquée pour ce seul motif. Attendre `todo` si des lectures restent ouvertes. Si la carte d’orchestration est elle-même bloquée uniquement sur ce déblocage, y consigner le résultat par `kanban_comment`, demander un contrôle final sans recréer les tranches, puis la débloquer séparément. Vérifier au §6 la reprise de la lecture et du contrôle, pas seulement la disparition de `blocked`.
- **Refus corrigeable en voie `review`** : prévoir dès le mandat `kanban_request_review(reviewer='relecture')` par Compagnon, puis `kanban_comment` et `kanban_request_changes` par Relecture sur la même carte pour tout défaut corrigeable. Le producteur corrige et soumet le nouveau SHA au même relecteur ; ne pas créer de carte en double ni utiliser `needs_input` pour une itération normale. Ne clôturer qu’après contrôle indépendant de tous les critères.
- **Revue historique relancée en boucle sur un SHA inchangé** (`block_recurrences` qui monte, triage qui repromeut en `review`) : le verdict est déjà rendu, chaque tour le répète. Geler la carte avec `hermes kanban --board <board> schedule <id> "<motif>"` (statut `scheduled`, commentaire inclus) et laisser la nouvelle version à ses cartes de reprise. Ne pas la débloquer ni la recréer.
- **Livrable clôturé par le producteur sans passage en revue** : une carte `done` de correction n'est pas une validation indépendante. Croiser par code les P ou fiches de chaque verdict avec le SHA contrôlé ; pour tout SHA sans verdict de `relecture`, créer une carte de contrôle au SHA exact (lecture seule, parent = carte de correction) plus une consolidation qui en dépend. Une interruption `rc=130` d'un contrôle se relance une fois (`kanban_unblock`) ; la carte n'a produit aucun verdict.
- **Boucle de reprise jusqu'à la fusion, sans pause de bilan** : après chaque vague de contrôles, recompter par code les verdicts par fiche et SHA, créer aussitôt les cartes de contrôle manquantes (y compris pour les reprises que le producteur a faites de lui-même sur une nouvelle branche ou un nouveau commit) puis attendre la vague suivante avec une vérification de vie du worker (PID présent, battement de cœur récent) avant de rendre la main. Ne s'arrêter que sur un vrai arbitrage personnel ou sur la fusion elle-même, qui reste soumise à l'accord. Une carte `blocked` après `rc=130` sans verdict est une interruption : la relancer une fois.
- **Verdict déjà enregistré sur une carte bloquée, terminée ou limitée à la lecture** : ne pas réactiver un mandat qui interdit la correction. Rechercher une reprise existante ; sinon créer des lots idempotents pour le producteur, limités aux identifiants refusés du rapport complet, pas seulement aux alertes reçues. Vérifier par code que leur union égale les refus sans doublons, conformes ni invérifiables. Donner à chaque lot le rapport, les preuves, la branche et le SHA refusé ; enclencher la boucle de revue ci-dessus. Si une validation aval distincte reste à faire et que son mandat accepte la nouvelle version, la lier par `kanban_link(parent_id=<reprise>, child_id=<validation>)`, préciser le nouveau périmètre puis seulement débloquer cette validation. Ne jamais rejouer un verdict sur la même version. Faire dépendre la consolidation de tous les lots validés et vérifier le démarrage réel (§6).
- **Rassembler les branches validées avant fusion** : suivre `references/integration-lot-branches.md` (registre tête → rapport, worktree d'intégration, conflit de front matter qui masque des suppressions, jamais `--ours`/`--theirs`).
- **Préserver les modifications concurrentes** : si `main` a avancé, comparer chaque cible à la base commune, à la proposition refusée et à `main`. Dans un worktree isolé issu de la base actualisée, reporter les corrections justifiées sans remplacer la fiche par l’ancien blob. Conserver les branches de preuve et vérifier aussi les éléments déjà acceptés mais non intégrés. Exiger diff ciblé, contrôle des sources et absence de régression au SHA livré. Garder les preuves détaillées dans les rapports privés et les résumés Kanban anonymes. Une reprise n’est ni une nouvelle anomalie initiale ni une autorisation de fusion.
- **Couverture des sources** : avant de déclarer une source terminée, comparer le SHA du registre à celui de la version lue, puis vérifier par code que les plages couvrent les octets du début à EOF sans trou ni doublon. Une carte `done` avec un curseur de reprise sur le bloc suivant de la même source clôt seulement sa tranche. Si le fichier a changé, retrouver la version indexée avec `git show <révision>:<chemin>` et comparer les octets. Pour un ajout limité au frontmatter, vérifier que retirer uniquement cet ajout restitue l’original et consigner le décalage des lignes ; sinon faire relire les passages modifiés avant verdict.
- **Revue de corrections sur plusieurs branches** : figer le SHA de référence et chaque tête avec `git rev-parse`, puis calculer `git merge-base <référence> <tête>` par lot. Inventorier les destinations avec `git diff --no-renames --diff-filter=AM --name-only -z <base> <tête>` et examiner séparément `git diff -M --name-status -z <base> <tête>` et les suppressions : une réécriture importante peut masquer un déplacement. Rapprocher ancien et nouveau chemin par identité, vérifier les liens entrants et la justification du changement de catégorie. Avant dispatch, comparer l’union des identités à la liste éligible, refuser les chevauchements et isoler les sources manquantes. Donner à chaque tranche le même ordre de tri, ses bornes et les SHA exacts. Faire dépendre la synthèse de toutes les tranches et recompter les verdicts par identité : une revue terminée peut contenir des refus. Recontrôler toute tête modifiée avant intégration.
- **Consolidation** : réunir le rapport initial et les lots complémentaires par identifiant stable de fiche. Remplacer un verdict révisé au lieu de le compter deux fois ; si deux versions divergent sans décision explicite, signaler le conflit. Comparer les identifiants à l’inventaire de la catégorie, pas au seul dénominateur du dernier lot. Distinguer « source manquante » de « non conforme ». Tant que la carte de contrôle n’est pas terminée, qualifier les résultats de provisoires : une lecture complète ne vaut pas verdict.
- **Restitution** : pour une rafale de notifications, vérifier d’abord les cartes signalées `blocked` sur le tableau : les événements peuvent arriver dans le désordre. Signaler immédiatement tout blocage encore actif et son impact ; sinon garder le silence sur les notifications techniques de tranche, même après une reprise réussie. Ne pas confondre ce silence dans le chat avec un filtrage effectif des notifications émises par le système. Rendre un bilan par catégorie après contrôle, sauf point d’étape demandé. Vérifier le statut de la suite avant de l’annoncer : `ready` signifie en attente de démarrage, `running` signifie en cours.

### 3. Fix profiles before requeueing dispatch failures (steps 3–5 only for technical failures)

For each affected assignee profile, correct the shared cause before touching task status:

- set the intended `model.provider` and `model.default`;
- keep `worktree: false` for scratch/non-git worker workspaces;
- ensure every forced skill exists under `/opt/data/profiles/<profile>/skills/<skill>/SKILL.md` (or in a dir the profile lists in `skills.external_dirs`, e.g. `/opt/data/shared-skills/common`), not only in the default root;
- for a zero-cost chain, set `auxiliary.free_only: true` so title/judge/auxiliary calls cannot take a paid fallback lane.

### 4. Smoke-test the exact worker path as a hard gate

Tester chaque couple profil/voie, y compris les skills implicites de revue. Un test CLI confirme le fournisseur, pas la voie `review` : pour une skill réservée à Kanban, utiliser le préchargement en contexte Kanban décrit dans `kanban-worker-dispatch`, puis valider une reprise éligible avant de libérer le reste du lot. Pour les skills accessibles en CLI :

```bash
timeout --signal=TERM --kill-after=10s 90s \
  /opt/hermes/.venv/bin/hermes -p <profile> --cli --accept-hooks \
  --skills <skill-a> --skills <skill-b> \
  chat -q 'Réponds exactement OK, sans outil ni modification.' -Q
```

If the smoke test returns HTTP 429/free quota exhausted, or any non-OK provider failure, **STOP before requeue**. Save the selected task IDs and the quota reset signal, then wait or schedule a retry after reset. Requeueing while the exact smoke path fails just consumes retries and recreates the same blocked batch.

### 5. Requeue only the selected transient cards

For each selected card, re-read its current state, ensure no original worker still owns a live run, and add a short comment explaining the resolved cause and the successful smoke test. Then call the supported `kanban_unblock(board=<explicit-board>, task_id=<id>)` tool. It respects parent gating and resets consecutive dispatch failures while preserving the block-loop counter.

Do not write task statuses directly in SQL, erase errors, or reset `block_recurrences`: bypassing the kernel loses dependency and loop-breaker protection. Keep read-only SQLite for bulk audits only. Do not mark a card done merely because its artifact exists; validate every acceptance criterion and the artifact version first.

Do not delete events, comments, runs, or attachments; they are the audit trail.

### 6. Verify the recovery

After the write, read back counts by `status` and `assignee`, then wait at least one dispatcher tick and verify real pickup via `running` tasks plus logs/PIDs. A SQL update to `ready` is not proof that workers ran.

## Pitfalls

- **Do not batch-unblock everything named `blocked`.** `needs_input` is a substantive verdict and must remain visible; mixing it with provider failures erases the work queue the user actually needs.
- **Do not requeue on a failing smoke test.** The dispatcher is deterministic enough to fail the same way at scale; a single exact smoke failure is cheaper than dozens of auto-blocks.
- **Do not let zero-cost work use paid auxiliaries.** A free main model can still trigger paid auxiliary/fallback calls unless `auxiliary.free_only: true` is set in each affected profile.
- **Do not classify timeouts without logs.** They may come from artifact/completion failures, undersized runtime limits, or repeated provider 429 sleeps. Inspect both provider logs and artifact state; raising runtime limits cannot repair an exhausted quota.
- **Bound smoke tests and inspect their session-specific errors.** A timeout with only `session_id` on stdout can conceal a 429 followed by a long retry sleep. Inspect the emitted session in profile logs before retrying; distinguish the primary provider from every configured fallback. Record only sanitized provider/model/error/limit/reset evidence, not raw account identifiers or credential payloads.
- **Treat the reset header as an earliest retry signal, not proof of recovery.** Convert epoch milliseconds into an explicitly named timezone. Require a new exact-profile smoke test after the reset; never bulk requeue merely because that time passed.
- **Tools executed in git worktrees cannot assume `.venv` at `parents[2]`.** Git worktrees isolate checkouts into `.worktrees/<id>/`; untracked virtual environments stay in the primary repository root. Tool scripts must traverse parent directories recursively to locate `.venv` and `.pdfvenv`.
- **Avoid nested/quadratic parser invocations in document refinement.** Calling a full document extractor inside a per-page refinement loop causes catastrophic timeouts on large files (>500 pages). Open document handles once and query specific pages directly.
- **Keep main and auxiliary availability separate.** Some Hermes versions reject `openrouter/free` under `auxiliary.free_only` because the guard recognizes only `:free` SKUs. Confirm the local warning/source before proposing a verified free auxiliary SKU; do not disable the free-only guard or change a shared profile without authorization.
