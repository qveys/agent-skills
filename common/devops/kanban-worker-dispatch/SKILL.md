---
name: kanban-worker-dispatch
description: "Use when a Kanban worker fails silently or blocks."
version: 1.1.0
author: Hermes Agent
license: MIT
platforms: [linux, macos, windows]
metadata:
  hermes:
    tags: [kanban, dispatch, worker, headless, troubleshooting]
    related_skills: [kanban-orchestration, kanban-batch-recovery]
---

# Kanban worker dispatch

## When to Use

- Une carte reste `ready` sans jamais passer `running`, ou s'auto-bloque après 2 essais (`protocol violation`, `spawn_failed`, `crashed`).
- Avant de créer des cartes pour un profil worker (pré-vol) ; avant de relancer un lot bloqué.
- Un worker a écrit son livrable mais la carte reste `blocked`/`running` (récupération de complétion obsolète).

Diagnose why a dispatched worker never ran, died instantly, or blocked — before concluding the task is wrong.

Most "the card is stuck" reports are dispatch-configuration faults, not task faults. The symptoms are silent: the card sits in `ready`, or it auto-blocks after two attempts with an error that names a violation the task never caused.

## Pre-flight rules (apply BEFORE creating a card)

1. **The assignee must be an existing profile.** The dispatcher calls `profile_exists(assignee)`; a card whose assignee does not resolve is never spawned and never errors — it waits in `ready` forever. Verify the profile directory exists before assigning.
2. **Tester les skills effectives dans le profil qui exécutera chaque étape, revue comprise.** Vérifier les skills explicites et celles ajoutées par la voie de dispatch : `tasks.skills` vide ne signifie pas absence de préchargement. Une skill embarquée ou visible dans le profil par défaut n’est pas nécessairement résolue par un worker. Pour plusieurs profils, privilégier la source partagée déjà déclarée dans `skills.external_dirs`, sans copies privées. Voir [préchargement en revue](references/review-preload.md) avant toute reprise.
3. **The assignee profile must have `worktree: false`.** With `worktree: true` (present in some default configs), the spawned CLI tries to create a git worktree, fails outside a Git repository, prints `--worktree requires being inside a git repository` and exits **rc=0** — with no terminal kanban call, which the dispatcher counts as a protocol violation.
4. **The task workspace must resolve inside the container that runs the dispatcher**, not inside your own. A path only valid in another container yields `spawn_failed` with `workspace: [Errno 13] Permission denied`. Prefer `workspace_kind: scratch` unless you are certain of the target namespace.
5. **Paths in the card body must exist in the worker's container.** Workers run elsewhere; a card citing a path from your own container sends the worker hunting for files it cannot see. State paths in the worker's namespace and expose reference material on a volume both containers mount.
6. **Name the container for every component that must RUN, not just exist.** A worker cannot start a process in another container, and it cannot see the boundary from inside its own. If the deliverable includes a service the *other* container must reach, its placement is part of the spec: state which container it runs in, and scope the worker's deliverable to the mechanism plus the exact procedure — never to "start it yourself". A loopback service started on the wrong side of the boundary is unreachable by design and looks like a working deliverable until someone tries to use it.

## Headless execution constraints

- **Single-query (`-q`) workers cannot answer approval prompts.** Flagged-dangerous commands come back as `BLOCKED: Command flagged as dangerous (...) but single-query mode (-q) runs without a user present to approve it`. This covers `python3 -c`, heredocs and other inline-interpreter shapes — i.e. the natural ways to write a file from a shell. Either set `approvals.single_query_mode: approve` on the worker profile, or instruct the worker to create files with the `write_file` tool (one file per call), reserving the shell for plain commands (`mkdir`, `ls`, `chmod`, `curl`).
- **Protected instruction files are a separate wall that no approval setting lifts.** `security.protected_instruction_files` (`AGENTS.md`, `CLAUDE.md`, agent config files) demands a human approval per write and refuses outright in `-q`, so `approvals.single_query_mode: approve` does not help. A card whose deliverable is such a file can never be completed by a dispatched worker: hand it to an interactive session and leave the card blocked with the verified draft path, sha256 and size. Procedure: skill `protected-instruction-writes`.
- **Write scope is a separate gate from approval.** `write_file` and `patch` refuse any path outside `HERMES_WRITE_SAFE_ROOT`, and the agent image ships `ENV HERMES_WRITE_SAFE_ROOT=/opt/data`. A worker then cannot write its own home or workspace, and every write fails with `Write denied: ... is outside HERMES_WRITE_SAFE_ROOT`. Fix the container-level value (a compose `environment:` entry overrides an image `ENV`) rather than patching profiles one at a time; the variable accepts an `os.pathsep`-separated list.
- **Vérifier la transition de fin de tentative selon la voie.** `kanban_request_review` termine la remise du producteur ; `kanban_request_changes` termine une revue avec retour au producteur. Ce sont des transitions normales, pas des crashes. Réserver `kanban_complete` aux critères satisfaits et `kanban_block` à un obstacle réel. Si la sortie du processus contredit l’état de la carte, lire `task_runs.outcome` avant de diagnostiquer une violation de protocole ; pour la suite, appliquer `kanban-batch-recovery` §2 bis.

## Auto-block and retry

Two consecutive spawn failures auto-block the card. Neither `worktree: true` nor a wrong workspace path is a task defect — fix the configuration, then `kanban_unblock` to requeue. Unblocking is the supported retry; do not recreate the card and do not assign it to yourself. Sole exception: a retry that needs a different model or provider (section « Échec du fournisseur de modèle »), because that pin exists only at creation.

## Cartes retenues par le garde-fou (`blocker_auth`)

Symptôme : `WARNING gateway.run: kanban dispatcher stuck: ready queue non-empty for N consecutive ticks but 0 workers spawned. Last tick held back: blocker_auth=***. Check profile health (venv, PATH, credentials) and \`hermes kanban list --status ready\``.

- La phrase « Check profile health (venv, PATH, credentials) » est un **texte générique** de `gateway/kanban_watchers.py`, émis dès que la file `ready` n'est pas vide et que rien n'est parti. Ce n'est **pas** un diagnostic : il n'existe aucun contrôle de venv, de PATH ni de credentials derrière ce message.
- La vraie raison est la clé `blocker_auth`, produite par `hermes_cli/kanban_db_dispatch.py` quand le `last_failure_error` **de la carte** matche `_RESPAWN_BLOCKER_RE` : `quota`, `rate-limit`, `429`, `403`, `auth*`, `unauthorized`, `forbidden`, `billing`, `subscription`, `access/permission denied`, `invalid api key`.
- Intention assumée : une carte qui vient d'échouer sur quota ou authentification n'est pas relancée à l'aveugle. Le garde-fou fonctionne, il ne faut **pas** affaiblir le motif.
- Diagnostic correct : lire l'erreur des cartes concernées plutôt que le message du watcher.

```bash
sqlite3 "$HERMES_KANBAN_HOME/kanban.db" \
  "SELECT id, status, assignee, substr(last_failure_error,1,120) FROM tasks WHERE coalesce(last_failure_error,'')<>'' AND status IN ('ready','blocked');"
```

- Correctif : traiter la cause quota/auth **hors** du board (budget ou crédits du fournisseur, clé expirée), puis constater l'arrêt du garde-fou au tick suivant. Aucune modification de code n'est attendue.
- Symptôme trompeur à ne pas confondre : une rafale de `-15` sur des jobs cron au même instant n'est pas un problème de worker mais un redémarrage de la passerelle (voir `hermes-cron-jobs`, pitfall sur les SIGTERM s6).

## Échec du fournisseur de modèle (exit 78, `terminal_provider`)

Symptôme : `worker crashed (pid gone)` puis `gave up after repeated spawn failures`, avec « exited on a terminal provider error (exit 78): the provider rejected this profile's credential or model ». Le worker n'a exécuté aucune ligne de la carte : la carte est saine, c'est le modèle du profil assigné qui est injoignable.

1. **Lire quel fournisseur a réellement échoué.** Le message final ne montre que le dernier maillon. Dans `<profil>/logs/agent.log`, les lignes `API call failed … provider=… base_url=… model=… summary=…` de la session donnent la séquence : souvent le fournisseur principal échoue d'abord (3 tentatives), puis le secours renvoie l'erreur affichée. Un avertissement `named custom provider '<nom>' has no resolvable api_key` désigne une clé non résolue.
2. **Mesurer la portée** : relever quels profils partagent ce fournisseur (`model.provider` et `auxiliary.*.provider` de leur `config.yaml`). Tous échoueront de la même façon, y compris leurs outils auxiliaires (vision, compression).
3. **Contourner pour la carte sans toucher aux configurations** : trouver un couple fournisseur + modèle qui répond, le prouver par un essai à blanc **sur le chemin que le worker va vraiment prendre**, puis créer la carte avec ce couple épinglé.

```bash
hermes -p <profil> chat --provider <fournisseur> -m <modèle> -Q -q 'Réponds exactement: OK'
```

   Un ping texte ne prouve pas les outils qui passent par `auxiliary.*`. Si la carte appellera `vision_analyze`, le smoke test est cet outil sur un fichier réel, avec deux valeurs lues dans l'image.

   **`vision_analyze` qui renvoie `success=true` mais « je ne peux pas voir l'image » / « l'image n'est pas transmise »** : le fournisseur `auxiliary.vision` route vers un modèle sans vision (un alias de routeur comme `vision` peut pointer sur un modèle gratuit texte seul, qui invente des titres à partir de l'historique). Ce n'est ni le fichier ni le worker. Prouver par un appel direct `chat/completions` avec la même image en base64 (`image_url` en `data:`), d'abord sur le couple configuré, puis sur un fournisseur sain du profil ; la réponse doit citer des titres réellement présents dans l'image. Corriger `auxiliary.vision.provider` / `model` du profil par `hermes -p <profil> config set` (le patch direct de `config.yaml` est refusé aux agents), après accord puisqu'il touche la config d'un autre profil.

   `kanban_create(..., model="<modèle>", provider="<fournisseur>")` — toujours les deux : un `model` seul est résolu contre le fournisseur du profil, celui qui est en panne. Le fournisseur d'une session qui fonctionne en ce moment (lignes `provider=` récentes de son `agent.log`) est le premier candidat.

   L'épinglage ne concerne **que le tour principal**. Les `fallback_providers` du profil restent actifs : un refus billing/credits du modèle épinglé bascule sur le secours, souvent le même fournisseur déjà mort, et le worker finit en exit 78 après avoir déjà tourné. Si le secours du profil n'est pas sain, ne pas recréer une carte sur le même couple — l'ancienne reste bloquée avec un commentaire, et le travail se fait autrement.
   Variante sans exit 78 : `crashed` rc=1 avec « The model's reply was cut off … output length limit ». Le principal a pris un 403 de limite de débit (`Rate limit exceeded for your tier`) et le secours `free` coupe ses sorties : même remède (épingler un couple sain + demander dans la carte des lots courts et `write_file` au lieu de longues réponses). Une carte du vault doit être créée en `workspace_kind: scratch` : sinon le projet par défaut ajoute un worktree inutile du dépôt `brain`.
4. **Recréer, ici, est le bon geste une fois** : l'épinglage de modèle se fixe à la création et `kanban_unblock` relancerait sur le même modèle mort. Laisser l'ancienne carte bloquée avec un commentaire qui renvoie vers la nouvelle.
5. Faire l'épinglage **d'emblée** et l'annoncer, sans demander quelle voie choisir : Quentin attend que le travail reparte. Signaler à part que le modèle par défaut du profil reste en panne pour ses autres cartes ; réparer la clé ou la configuration partagée reste une décision à lui soumettre.

## Diagnostic order

Work outward from the worker's own stdout; each step answers a different question.

| Step | Where | Answers |
|---|---|---|
| 1 | `<KANBAN_ROOT>/kanban/logs/<task_id>.log` (board `default`) ou `<KANBAN_ROOT>/kanban/boards/<slug>/logs/<task_id>.log` (autre board) | Did the CLI even start? A startup flag error appears here as plain stdout. |
| 2 | `<profile>/logs/managed-worker.log`, puis `errors.log` et `agent.log` | Relever l’exception du worker enfant avant les erreurs relais du client ; séparer préchargement, appel modèle et exécution des outils. |
| 3 | `task_runs` in the board DB | `outcome`, `error`, `metadata` per attempt — separates `spawn_failed` from `crashed`. Comparer `ended_at - started_at` au premier échec horodaté du worker : la clôture du run peut attendre le prochain passage du dispatcher. |
| 4 | gateway profile `logs/agent.log` | The dispatcher's own counters: `spawned=`, `crashed=`, `auto_blocked=`, reaped PIDs. |

`KANBAN_ROOT` = `$HERMES_KANBAN_HOME` s'il est défini, sinon la racine Hermes partagée (`/opt/data` ici) — **pas** le `HERMES_HOME` d'un profil : le board est partagé entre profils par conception (vérifié dans `/opt/hermes/hermes_cli/kanban_db.py::kanban_home`). Une requête sur la mauvaise base renvoie 0 ligne sans erreur.

Run `scripts/kanban_diagnose.py <task_id> [--board <slug>]` to print steps 1–3 in one shot (il résout la racine et le board comme le fait Hermes).

## Pitfalls

- **Carte introuvable ou worker qui ne démarre pas après déblocage** : voir [board-lookup-and-manual-dispatch](references/board-lookup-and-manual-dispatch.md) (autres boards, `dispatch --dry-run`, commentaire avant `unblock`).
- A worker's `os.environ` is fixed at spawn: a config or `.env` fix does not reach a run already in flight. Confirm the fix landed only on a fresh run.
- **A run killed from the outside is not a worker defect.** An exit `rc=130` whose error reads `interrupted` / `owner admission settled interrupted` means the session was cut from outside (gateway restart, orchestrator stop), not that the card body is wrong. Read the run error before rewriting the card: requeue the same card once the interruption is over instead of burning retries diagnosing the card, and keep the previous run's artifacts — they are the worker's real output.
- Reading a directory with the file-read tool returns "not a regular file (directory)" — that is a card-wording problem, not a broken worker.
- `git` inside a shared home can fail with `dubious ownership` when the writer's uid differs from the reader's. `git config --global --add safe.directory <repo>` is read-only and sufficient; `chown` needs root and can break the other container's writes.
- Do not conclude "permissions" from a `Permission denied` on a path that is simply absent in that container — the `ENOENT` from `mkdir`ing a missing parent surfaces the same way.
- **`kanban_skills_unavailable` (crash en boucle, `worker_result` sans verdict).** Le dispatcher ajoute `sdlc-review` à toute carte en lane `review`. Si cette skill n'est dans aucun répertoire de skills du profil (`external_dirs`), le worker plante avant tout travail. Diagnostic : `build_preloaded_skills_prompt(['sdlc-review'], task_id=...)` avec `HERMES_HOME` du profil doit la renvoyer chargée. Remède : copier `/opt/hermes/skills/devops/sdlc-review` dans `shared-skills/common/devops/`, puis relancer une carte et vérifier l'exécution réelle.
- **Boucle `block_loop_detected` sur SHA inchangé.** Une carte de revue historique qui se bloque à répétition sur la même cible ne se relance pas : la mettre en `schedule` avec la raison, et traiter la nouvelle version par une carte distincte au SHA livré.
- **Ne pas augmenter les délais sur la seule cadence des crashes.** Un intervalle régulier peut refléter la détection différée d’un échec immédiat. Exiger un signal d’expiration dans les journaux et identifier la limite effectivement atteinte avant de proposer un changement de profil.

## Stale completion recovery (fiche/synthesis written, card blocked)

Vérifier l’artefact, sa version, le dernier verdict indépendant et les critères de clôture. Un fichier existant ne vaut pas validation. Utiliser uniquement le diagnostic à blanc de `scripts/kanban_fix_stale_completion.py`, jamais `--apply` pour inférer une clôture ou réinitialiser une carte. Reprendre par les transitions Kanban documentées dans `kanban-batch-recovery`.
