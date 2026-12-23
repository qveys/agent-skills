---
name: git-worktree-workflow
description: "Use when changing a git repo: worktree, then review."
version: 1.1.0
author: Hermes Agent
license: MIT
platforms: [linux, macos, windows]
metadata:
  hermes:
    tags: [Git, Worktree, Isolation, Review, Merge, Multi-Agent]
    related_skills: [github]
---

# Git Worktree Workflow

Standing rule for this user: **any operation that can modify a git repository happens in a
dedicated worktree.** The canonical checkout is conceptually read-only, a reference point and
a sync target for the remote. Work reaches the canonical branch only after the user has
reviewed and validated it.

Load this skill for any task that edits tracked files, changes branch state, or touches git
history, including "just update this file in my repo".

## When to Use

- Toute tâche qui édite des fichiers suivis, change l'état d'une branche ou touche l'historique git (y compris « juste mettre à jour ce fichier »).
- Revue/merge d'un changement, purge de worktrees, push rejeté ou divergence, hooks pre-commit.

## Workspace rule (Quentin, 29/10/2026 — stricte)

In `/workspace`, every Git worktree lives in `/workspace/.worktrees/` — never at the
workspace root, never anywhere else. Create with
`git worktree add /workspace/.worktrees/<name> -b <branch>`, move with `git worktree move`
(a bare `mv` leaves orphanned `gitdir` pointers), prune with `git worktree prune` from the
canonical repo. The canonical repo stays at `/workspace/<repo>`. Hermes subagent trees
(`<repo>/.worktrees/`) are product behaviour and stay where the code creates them; this rule
covers manual/Kanban/review worktrees of the workspace. A rule card lives in
`/workspace/.worktrees/README.md`.

## Core rules (always on)

1. **Never edit, stage, or commit in the canonical checkout, whatever the size of the change.** A one-line status fix counts. The canonical stays clean because it is the only reference for the remote sync; a small direct commit there breaks that guarantee and cannot be reviewed as a branch. Create a worktree first.
2. **Put the worktree outside the repo**, or make sure the repo already ignores the worktree
   directory (`wt/`, `.worktrees/`). An untracked worktree directory permanently dirties the
   canonical status you rely on to prove the canonical is untouched.
3. **Resolve the default branch from the remote. Never assume `master`.**
4. **Merge gate = independent review OK + green CI, then `--ff-only` (or the repo's PR merge).**
   Standing rule from this user: a PR may be merged without asking again once (a) a neutral
   reviewer subagent that did not write the change returns OK, and (b) CI on the exact head SHA
   is green. Either missing, leave it unmerged and say so. Merging to a deploy-on-tag `main` is a
   production action: the gate replaces a per-PR approval, it does not remove the gate.
5. **Deliver working artifacts with evidence, not a summary of findings.** This user pushes
   back on knowledge-only outcomes: when they raise a problem they are asking you to resolve
   it. If a decision is genuinely theirs, state that clearly and still deliver the part you can.
   **Write the result in the reply itself.** Quentin has no access to the server's files: a handoff
   made only of paths, branches and commit SHAs is unreadable for him. Say what changed, what was
   verified and how, and the exact undo command — the paths are the evidence, not the message.
6. **Isolation is explicit, not config-driven.** `worktree: false` is the standing setting at the
   root and in every profile, because Quentin launches `hermes` from arbitrary directories,
   including outside any git repo; config-driven isolation makes those sessions unusable (see the
   `worktree: true` pitfall). The guarantee comes from this skill's procedure — create the worktree
   yourself before touching a repo — never from the `worktree` config key.
7. **Quand l'utilisateur écarte une suite possible (pas de PR amont, pas de fork, pas de
   remontée), la décision s'écrit dans l'artefact lui-même**, pas seulement dans le compte rendu :
   une note de décision dans le README/UPSTREAM du dossier concerné, et le retrait du mode
   d'emploi devenu faux. Sans cela, la session suivante re-dérive l'option écartée et propose à
   nouveau ce qui vient d'être refusé. Le matériel préparé pour cette voie (prompt, script, note)
   est retiré de la circulation ou explicitement laissé en réserve avec son motif.
8. **Push policy is set per repo by the user, not by this default.** When the user has stated a
  push rule (the brain vault: commit then push every time, without asking), follow it and do not
  wait for a go. Without such a rule, hand back the branch and the patch and do not push. A push
  is the only way the remote stays in sync: an unpushed canonical silently drifts from the other
  machines that sync the same repo.
9. **Name the repository, branch and commit owner in every hand-back.** Quentin works across
  several repos and forges; a bare "PR #353" or "the branch" forces him to ask which one it was.
  Write `owner/repo`, the branch, and the remote host on the first mention of each artefact in
  any report or status answer — and if he asks "de quel dépôt ?", that ambiguity was in the
  previous report: fix the reference there first, then answer. **When another skill still says a push may be deferred or is
   "never urgent", that older rule is abrogated — the most recent standing user rule wins, and a
   stale deferral in a sibling skill is a defect to fix there, not a licence to leave work local.**

## Procedure

### 0. Vérifier les worktrees existants avant d'en créer

Avant de créer un nouveau travail, lister les worktrees existants avec
`git worktree list`. Si un worktree dédié existe déjà pour la branche cible,
l'utiliser plutôt que d'en créer un nouveau. Nettoyer les inutilisés après usage
avec `git worktree prune`.

### 1. Read the repo's state before touching anything

- `git status --porcelain`, `git branch --show-current`, `git worktree list`, and the remote's
  default branch (`git symbolic-ref refs/remotes/origin/HEAD`, `git remote show origin`). If no
  remote/default ref exists, do not guess: record `git rev-parse HEAD` and use it only when it is
  the intended base; otherwise ask.
- **Check status after every edit batch and before handoff.** Another agent or the user may be
  writing the same repo concurrently. Files you did not touch showing as modified or staged are
  not yours: keep them, never clobber them, and report the collision rather than committing
  someone else's in-flight change. If a commit must sit next to foreign edits, name them in the
  commit message.
- If a requested target file is already modified in the canonical checkout, a clean worktree from
  `HEAD` omits that edit. Preserve it and keep your patch isolated; ask before incorporating it
  unless the user's request explicitly scopes a reconciliation. For that named scope, merge only
  those in-flight diffs in the worktree and compare the combined files against the canonical
  versions so neither side is lost. After importing a patch, verify the target before retrying it:
  replaying an already-applied Git delta fails or creates duplicate/conflicting state.
- If git refuses with `dubious ownership`, the checkout belongs to another uid:
  `git config --global --add safe.directory <path>`.
- If `git push`, `fetch`, or `pull` asks for an HTTPS username in a non-interactive session, inspect the credential
  helper and credential-file permissions before retrying. A helper path that exists but is not
  readable by the current uid makes Git behave as if no credentials exist — group membership
  alone does not bypass a `600` mode, the group read bit (`640`) must be set; otherwise retry
  from an environment that owns the credentials or fix ownership/permissions outside the agent
  session.

Done when: you know the canonical branch, its cleanliness, every existing worktree, the intended
base SHA, and the real default branch (or have recorded that no remote default exists).

### 2. Create the isolated worktree

- Session-level: `hermes -w` (or `--worktree`). In-session: `/worktree new <name>`. Manual:
  `git worktree add <path> -b <branch>`.
- Record the intended base SHA before creation; afterward confirm the worktree `HEAD` matches it
  and recheck canonical `HEAD` before final review. If canonical advanced, sync the agent branch
  to that tip in the worktree (`git merge --ff-only <canonical-branch>` when it is behind and the
  changes permit it; otherwise rebase or recreate), then rerun the affected tests. A stale base
  can hide same-file changes even when the original test suite passed.
- Prefer a path outside the repo unless the repo ignores the directory.
- `git worktree move <old> <new>` requires the destination's parent directory to exist first.

See `references/worktree-isolation-in-hermes.md` for the Hermes commands, the config keys that
govern them, and how to exercise worktree behaviour from a spawned session.

### 3. Work, then verify with proof

- Reproduce before fixing. State the exact line or mechanism where the behaviour originates.
- When the repo uses submodules, initialize them inside the worktree before running repo checks:
  `git submodule status` shows a leading `-` for uninitialized modules, and checks that read
  files inside the submodule will otherwise fail for the wrong reason.
- Repo-owned gates (`scripts/*check*`, `*verify*.mjs`, `--self-test`/`--check` pairs, content
  budgets, provenance markers) are the acceptance criteria for that repo. Read the checker's
  source before rewriting a file it measures, and add assertions to its self-test when you change
  it: `references/repo-owned-gates.md`.
- **Prove the test is RED without the fix and GREEN with it.** Stash only the source files and
  keep the tests, so the failing run proves the test binds to the change rather than to the
  environment. A test that has never failed proves nothing.
- For sibling suites, an unrelated failure is only "pre-existing" once you have reproduced it on
  the base with the change set aside. Run that comparison; do not assert it.
- **Say what you could not verify, and why.** Never present an unverified path as validated.

### 4. Commit on the agent branch

- Add files explicitly, one path at a time. Never `git add .` or `git add -A`.
- Follow the repo's own commit convention: read its `AGENTS.md` and, when it ships one, run its
  message validator before committing rather than after.
- Some validators also enforce variety across consecutive commits (emoji pools): read the last
  subject first (`git log --format=%s -n 1`) and draft a message that differs from it.
- **Default convention for Quentin's repos: `<emoji> <type>(<portée>): <description>`, emoji
  different from the previous commit's, from the FIRST commit.** Rules, enforcement kit and Gitea
  notes: `references/commit-convention.md`.
- When the user's git identity is unknown, commit with a neutral author and tell them to amend
  it before publishing.

### 5. Merge after review

- **Neutral review:** spawn a separate reviewer that gets the PR number, the repo rules and the
  acceptance criteria, but not the author's reasoning or advocacy, so it cannot inherit the
  author's blind spots. Prefer a model from another provider than the author (Kanban card with
  `model`/`provider`): subagents from `delegate_task` inherit the parent model, so a
  same-model reviewer shares its blind spots and burns the same quota.
- **Un contrôle qui s'assouplit se justifie dans le corps de la PR.** Un test dont l'égalité stricte (`==`) devient un plancher (`>=`), ou dont une exemption s'élargit, est un affaiblissement même quand la PR annonce un autre objectif : le relecteur neutre le signale NON OK tant que le corps de la PR ne le justifie pas et que Quentin ne l'a pas validé. Pourquoi : un surplus auparavant refusé passe en silence.
- **Une doc ou un commentaire de test ne doit pas promettre plus que ce que le test vérifie.** Avant de pousser la correction d'un défaut signalé par le relecteur, grep dans TOUTE la PR (CLAUDE.md/README, commentaires des fichiers de contrat, docstrings, en-têtes de scripts, corps de la PR) la même affirmation (« avec la valeur mesurée », « devient le lien », « plancher »…) et corrige-les toutes d'un coup, en relisant le code ou le gabarit qui fait foi. Pourquoi : un correctif qui ne traite qu'une occurrence coûte une nouvelle ronde de revue par occurrence restante. Quand le code change de sens en cours de revue (plancher vers égalité), réécrire aussi le corps de la PR pour qu'il décrive le code poussé. Relire le corps comme un texte à vérifier : le nombre de commits (« un seul commit » devient faux au premier correctif), les garanties absolues (« impossible », « ne peut plus diverger » : les restreindre au cas sans surcharge manuelle) et les verbes de résultat (« déclenche une alerte » quand le test ne vérifie que l'expression). Un libellé qui suit la convention des cas voisins du même fichier reste mineur : le dire dans le corps de la PR et au relecteur plutôt que de le réécrire.
- **La revue neutre se lance d'office, sans demander.** Dès que la PR est ouverte, vérifier la SHA de tête (et sa signature là où le dépôt l'exige), puis créer immédiatement la carte `relecture` avec la SHA de tête, le diff attendu et le cadrage ci-dessous. Ne jamais demander « je lance la revue ? » : l'accord de Quentin est acquis une fois pour toutes. Avant de fusionner, exiger un verdict OK de la revue indépendante et la réussite des contrôles CI requis, tous sur le SHA exact de la tête. Dans le [cas Gitea documenté sans CI](references/gitea-pr.md), le verdict OK sur cette tête reste requis, sans attendre de CI.
- **Cadrer la revue neutre pour qu'elle converge.** Dans la consigne : (1) la SHA de tête à relire, et dire de la relire par `git rev-parse origin/<branche>`, pas une SHA supposée ; (2) la règle de classement « bloquant = faux, test affaibli ou contredit le code ; le reste = mineur », avec sortie en `verdict` / `bloquants` / `mineurs` ; (3) la liste des remarques mineures déjà vues et volontairement non appliquées, à ne pas reclasser. Sans cadrage, chaque tour remonte une nuance de formulation en bloquant et coûte une CI complète. Avant de fusionner, revérifier que la tête de la branche est encore celle qui a été relue (`git ls-remote`), puis `gh pr merge <n> --auto --squash` : l'auto-merge attend la CI requise au lieu de la poller. Si GitHub répond « Pull request is in clean status » (CI déjà verte), l'auto-merge est refusé : `gh pr merge <n> --squash` direct, puis relire `state`. Hors consigne : quand le correctif réécrit volontairement un texte déjà publié (et pas seulement un ajout), le dire dans le corps de la PR avant la revue : le relecteur classe sinon l'altération en bloquant, et la seconde revue sur la même tête passe OK une fois le corps corrigé (`gh pr edit <n> --body`).
- **Un commit signé sur une branche neuve demande d'abord la ref distante.** `gh-sign-commit` avance une branche existante (`PARENT` = sa tête) : créer la branche à `origin/<défaut>` par `gh api repos/<o>/<r>/git/refs -f ref=refs/heads/<b> -f sha=<sha>`, puis lui appliquer le commit. Un `git commit` local échoue sans `gpg` : l'arbre testé localement se publie par ce script, puis `git diff --cached origin/<b>` doit être vide.
- **`qveys/agent-skills` : jamais de push direct sur `master`.** Le dépôt impose PR, 2 contrôles CI et commits signés (push direct refusé, GH013). Procédure : worktree isolé depuis `origin/master`, commit signé via `gh-sign-commit`, PR, **revue indépendante** (sous-agent neutre) puis CI verte ; la fusion n'est actée qu'après ces deux preuves (`gh pr merge --auto --squash`). Un commit local seul n'est pas une publication.
- **La revue indépendante se lance d'office dès l'ouverture d'une PR**, sans que Quentin la demande (règle 21/12/26) : sous-agent neutre en lecture seule, verdict OK + CI verte avant fusion. Relancer la revue si la tête de la PR change.
- **Ne jamais enchaîner une édition après `git merge`/`git reset` par `&&` sans relire le diff** : si le merge échoue, l'édition est sautée et `gh-sign-commit` crée un commit vide sans erreur. Contrôler `git diff --stat` avant de signer, puis `gh pr view --json files` après.
- **A reviewer that fails is not a review.** A 429 or a timeout from the review subagent returns no verdict: the merge gate stays closed. Retry on another provider (see `deleguer-sous-agents` → `references/relecture-independante.md`) instead of merging on your own read. That reference also covers the review loop: reproduce each claimed defect with a red test before fixing, cap the rounds, and prove the tests bind to the guards by mutation.
- **Gitea repo shipping `scripts/pr.sh` (`qveys/mailboxes`): open and merge only through it**
  (`pr.sh open "<titre>" corps.md`, then `pr.sh merge <N>` after review OK). Never hand-rolled
  `curl` or scratch scripts: they let a refused commit slip through (PR #10 merged without its
  last commit) and skip the squash-title check (PR #8, 101 chars). Non-zero exit = stop: if it
  failed during the merge call, check `merged` on the PR first (Gitea can merge despite an HTTP
  error), otherwise fix the cause and rerun. Procedure and Gitea pitfalls: `references/gitea-pr.md`.
- **CI check with the GitHub bot:** `gh run list --branch <branch> --json status,conclusion,headSha`
  and match `headSha` to `gh pr view <n> --json headRefOid`; the checks/status/branch-protection
  APIs may return 403 for the integration token while Actions reads work.
- **Attendre une CI longue sans bloquer le terminal.** Une boucle de polling en avant-plan dépasse le timeout de l'outil (≈10 min) alors que la CI en dure 15 ou plus : armer `gh pr merge <n> --auto --squash`, puis lancer le suivi (`gh pr view` / `gh pr checks` toutes les 30 s) en `background=true` avec `notify=true`, et finir le tour. Après la fusion, relire les checks sur la tête fusionnée : un check dépendant d'un autre (`sign-contract` après `validate`) peut encore être `pending` quand l'auto-merge part, donc le contrôler sur `main`.
- **Order dependent PRs:** merge the root-cause fix before a threshold/noise PR that depends on
  it, so the alert keeps signalling until the cause is gone.
- Repos without a PR script (local or direct-push branches): from the canonical checkout,
  `git merge --ff-only <branch>`, only once the gate above is met. A protected branch merged
  through PRs (`qveys/mailboxes`: `scripts/pr.sh`) never takes a local merge.
- A `--ff-only` merge needs the canonical branch to still be an ancestor of the agent branch.
  If the remote default moved, **rebase the agent branch onto `origin/<default>` in the clean worktree first**, then ff-merge into a canonical that is an ancestor of that rebased tip.
- If the canonical working tree has **unrelated uncommitted work**, do not `reset --hard` it. Push the rebased tip from the clean worktree (`git push origin HEAD:<default>` when HEAD descends from `origin/<default>`), or update only the ref after a successful remote ff.

### 6. Clean up

- `hermes worktree list|audit|prune` reclaims accumulated trees; worktrees are pruned on exit
  unless they hold unpushed commits.
- Remove throwaway sandboxes and scratch repos you created, and verify the canonical is clean.
- **Purge accumulated agent worktrees without losing uncommitted work.** `git worktree remove`
  keeps branch commits but destroys uncommitted tracked edits and untracked files. Before
  purging a tree, compare each tracked-modified file against the canonical branch
  (`git -C <wt> diff <canonical> -- <file> | wc -l`): a non-zero delta is unmerged work, zero
  means the canonical already has it. Preserve non-zero trees as a WIP commit on their branch
  first (`--no-verify` when a repo hook blocks the transient mid-task state; the WIP is local
  and reversible), then `git worktree remove --force <path>`. Untracked artifacts regenerable
  from sources are expendable; keep all branches afterwards (exception: a branch whose PR is
  confirmed squash-merged, `merged: true`, may be deleted locally) — dropping others is a separate,
  reviewed decision. Verify with `git worktree list` and the branch list.

## Pitfalls

- **Worktree setup writes into the canonical checkout.** Creating a tree appends `.worktrees/`
  to the canonical repo's `.gitignore`, which contradicts a read-only-reference workflow.
  Refuse the write via `worktree_gitignore: false`, or commit the ignore entry yourself so the
  membership check becomes a no-op.
- **`worktree: true` hard-fails outside a repository.** Config-driven isolation must degrade to
  running in place when there is no repo, otherwise a plain session becomes unusable in any
  non-repo directory. An explicit `-w` should still fail loudly, because the user asked for
  isolation there.
- **Only the chat path creates the worktree.** The global one-shot form (`hermes -z`) skips
  worktree setup entirely, so a config-driven worktree silently does not happen and looks like
  a broken feature. Use `hermes chat -q` when the worktree is what you are testing.
- **A script that hardcodes `master` breaks on a `main` repo** with
  `fatal: couldn't find remote ref master`. Grep the repo for `master` before touching branch
  logic, and resolve the default branch from the remote rather than from habit.
- **Fix a script's test scaffold in the same change.** Scaffolds usually recreate the branch
  name the script assumed, so leaving them behind means the suite tests a repo that no longer
  resembles the real one and stays green over the bug.
- **`qveys/agent-skills` : check `housekeeper` rouge « Tip is N commit(s) behind master » = branche en retard**, pas un vrai échec (une autre PR a été fusionnée entre-temps). Remède sans forcer : `gh api -X PUT repos/qveys/agent-skills/pulls/<n>/update-branch`, puis relancer la revue neutre sur la NOUVELLE tête (SHA relu = SHA de la PR) et attendre la CI. Pour l'éviter : `git fetch` et partir du sommet de `mirror/master` juste avant d'ouvrir la PR.
- **Clone `/opt/data/shared-skills` : certains chemins de `common/` sont des liens symboliques, la plupart non.** Liens (mode 120000, vérifiés par `git ls-tree -r origin/master --format='%(objectmode) %(path)'`) : `common/mattpocock`, `common/pbakaus-impeccable`, `common/vault` et `common/productivity/conduit-discussions` (→ `skills/conduit-discussions`). Pour ceux-là, `git add common/...` échoue (« beyond a symbolic link ») : passer par le chemin cible (`skills/<skill>/...`). Les autres skills de `common/` (`devops/`, `software-development/`…) sont de vrais dossiers : édition et `git add` directs, sans `skills/`. Le clone est souvent sale (travaux d'autres sessions) : jamais de `reset --hard` ni de commit local dedans ; créer un worktree sur `mirror/master`, appliquer l'édition, publier par `gh-sign-commit` + PR. Un `reset --hard` y a déjà effacé des modifs d'autres sessions (restaurées de justesse depuis l'autostash).
- **Never delete the shell's own working directory.** Removing the directory you are standing in
  breaks later relative-path commands; `cd` somewhere valid first.
- **Ephemeral checkouts eat deliverables.** When the workspace or install tree can be rebuilt,
  keep the patch/branch somewhere persistent and tell the user its exact path; a patch left in a
  scratch workspace is gone at the next rebuild.
- **Protected instruction files need the platform approval path.** If editing `AGENTS.md` or a
  similar protected prompt file is blocked by an approval timeout, stop and ask the user to
  approve the UI prompt; do not retry through shell or another write path, because the guard has
  explicitly withheld consent. Interactive path: draft the exact full new content, show it, get the
  prompt approved, then re-read the file to confirm the bytes landed, and commit + push immediately
  (a periodic sync client can otherwise absorb the edit into its own commit). A refusal that instead names a path restriction
  (`outside HERMES_WRITE_SAFE_ROOT`) is not a withheld consent: the repo simply lives outside the
  write-safe root, and the sanctioned path is staging the edit as a script plus `terminal`. Recipe:
  `references/repo-owned-gates.md`.
- **Un worktree sale fait croire à une dérive dans une PR.** `git diff --stat origin/main` exécuté dans un worktree inclut les éditions **non commitées** laissées par d'autres agents ou par un chantier précédent : attribuer ces fichiers à la PR est une fausse alerte, et elle sera crue tant que personne n'a ouvert le commit. Le contenu réel d'une PR se lit `git diff origin/main...origin/<branche>` (triple point = depuis la base de divergence) plus `git show <head-sha> --stat`. Réflexe avant toute accusation de « hunk hors périmètre » : `git status --short` dans le worktree, puis comparer la branche **poussée**, pas l'arbre de travail.
- **Do not reuse a sibling worktree whose tree already has unrelated edits.** Copying this task's files onto it overwrites another agent's in-flight work. Create a fresh worktree from the intended base instead.
- **Pour annuler un commit local sur un clone sale, jamais `git reset --hard`** : utiliser `git reset --soft HEAD~1` (ou `git branch -f`), qui garde l'arbre. Le `--hard` efface aussi les éditions non commitées d'autres sessions (restaurables seulement via l'autostash d'un `pull --autostash` précédent). Mieux : ne pas commiter dans le clone partagé du tout, partir d'un worktree.
- **Never `git reset --hard` a dirty checkout to unblock ff-only.** Uncommitted inbox drains, notes, or sibling edits are destroyed. If a destructive update is refused or would be needed only to simplify the path, switch to a fresh/clean worktree, rebase the agent branch, and push or ff-merge from there; do not ask again for the destructive shortcut.
- **Un `git stash drop` détruit la seule copie du travail non commité.** La séquence à risque est
  `stash push` → `rebase` → `stash drop` en aveugle : si le contenu réappliqué diffère de ce que
  le rebase a apporté (une correction ajoutée APRÈS le push), l'entrée abandonnée emporte cette
  correction. Faire `git stash pop` et laisser l'arbre propre être la preuve que le contenu est
  déjà dans la base — un pop qui rend un diff vide justifie de laisser tomber l'entrée, pas
  l'inverse. Après le rebase, `git status --porcelain` doit encore montrer les fichiers attendus
  avant de toucher au stash.
- **Une branche locale dont la base a avancé par commit signé via l'API donne une PR en retard et
  un PARENT invalide.** Quand `main` a bougé par `createCommitOnBranch` (harness
  `gh-sign-commit`, fusion d'une PR précédente), le `HEAD` local du worktree reste sur l'ancien
  commit : y appliquer la correction suivante produit un diff qui répète les modifications déjà
  fusionnées. Donc `git fetch && git rebase origin/main` dans le worktree AVANT de copier ou
  corriger les fichiers, puis prendre le nouveau sommet de `origin/main` comme base/PARENT du
  commit signé.
- **PR empilée : corriger la PR parente fait diverger l'enfant, et une branche publiée par commit signé ne se réécrit pas.** Après un correctif sur la parente (nouveau commit signé), un rebase local de l'enfant puis un commit signé par-dessus produit le bon contenu mais un historique qui ne contient pas le nouveau sommet de la parente : GitHub garde `CONFLICTING` et l'API de merge répond 409. Donc : (1) publier le correctif de la parente, laisser sa CI finir, la fusionner ; (2) seulement après, reconstruire l'enfant depuis `origin/<défaut>` avec son seul commit (nouvelle branche, ancienne PR fermée avec commentaire) ; (3) en attendant, isoler le diff de l'enfant par `gh pr edit <n> --base <branche-parente>`, à repasser sur la branche par défaut à la fusion. Ne pas empiler de commit de rattrapage sur l'enfant en espérant que GitHub recalcule.
- **Un compteur de contrat (nombre de règles, de cibles) est une égalité stricte, pas un plancher.** Une constante recopiée à la main qui diverge se règle en la dérivant des fichiers dans le test lui-même et en gardant UNE valeur attendue comparée par `==` ; passer à `>=` accepte en silence un surplus. Prouver par trois exécutions : verte à la bonne valeur, rouge à N-1, rouge à N+1.
- **workspace-guard lit `>=`, `>` ou `==` dans une commande shell comme une redirection** (« écriture refusée — '/workspace/=' »). Même piège pour `>>>`/`<<<` (marqueurs de conflit dans un `awk`/`sed`) et pour une cible de redirection écrite `$VAR/fichier` (« '/workspace/$A/…' ») : écrire le chemin LITTÉRAL. Mettre ces motifs (regex de grep, comparaisons, résolution de conflit) dans un script Python sous `/workspace/.tmp/<session>/`, l'exécuter, puis supprimer le dossier.
- **Le client de sync ne commite plus un fichier de plus de 5 Mo** (`maxFileBytes`, `scripts/sync-client.mjs`) : il le laisse sur disque et le signale dans le détail du cycle (« N fichier(s) trop gros non commité(s) »). Si un fichier lourd doit vraiment être versionné, le commiter à la main après accord de Quentin, ou relever le seuil du dépôt dans `config.json`.
- **Un client de sync lancé à la main ne survit pas au redémarrage du conteneur.** Après la fusion d'un correctif du client, mettre à jour le clone surveillé (`git merge --ff-only origin/main`), puis lancer `scripts/sync-client-hermes.sh loop` en arrière-plan avec persistance, et contrôler `ps` et `status`. Le job cron `default · sync-client-relance` (wrapper versionné `scripts/sync-client-relance.sh`, copie dans `/opt/data/scripts/`) le relance s'il est arrêté : après une recréation du conteneur, recopier le wrapper (voir `hermes-cron-jobs`). Un dépôt `dirty` à cause d'une modification d'un autre agent reste bloqué : la signaler, ne pas la commiter à sa place ; si Quentin demande de la commiter, le faire sur `main` puis pousser, le client repasse `uptodate`.
- **Concevoir ou relire un garde-fou de taille ou de contenu avant publication** (sync, hook, script de push) : contrôler à trois niveaux (index, après commit, avant push) avec des refs exactes et le SHA poussé égal au SHA mesuré, voir `references/git-publication-guards.md`.
- **Ne jamais éditer `/opt/data/shared-skills` (clone partagé de `qveys/agent-skills`) directement.** Toute modification de skill passe par un worktree depuis `origin/master` puis PR (`github` → lot de modifications) : une édition directe laisse un diff « fantôme » que la session suivante croit sien, bloque `--ff-only` et se republie en double. Contrôle : `git -C /opt/data/shared-skills status --short` doit être vide hors de ta propre session. Le job cron `default · shared-skills-dirty-watch` (script `/opt/data/scripts/shared-skills-dirty-watch.py`, qui n'écrit que son journal et reverrouille le clone s'il redevient inscriptible, toutes les 2 min) journalise dans `/opt/data/logs/shared-skills-watch.log` chaque passage propre/sale, les fichiers touchés, leur heure de modification et les sessions actives alors (candidates, pas une preuve) : y lire l'auteur d'un diff inconnu. Retrait : `hermes cron remove <id>` (id dans `hermes cron list`).
- **Le clone `/opt/data/shared-skills` est verrouillé en lecture seule (2026-12-21).** Ses fichiers suivis sont en `chmod a-w` : une écriture directe échoue en `PermissionError` au lieu de salir le clone en silence. Les hooks `post-merge`, `post-checkout` et `post-rewrite` (`core.hooksPath` local = `/opt/data/git-hooks-shared-skills`, qui reprend le `pre-commit` global) reverrouillent après `merge`, `checkout`, `rebase` et `commit --amend`, mais **pas après `git reset`** (git ne lance aucun hook sur `reset`) : le job cron `shared-skills-dirty-watch` (toutes les 2 min, `/opt/data/scripts/shared-skills-dirty-watch.py`) relance `lock` si le clone est redevenu inscriptible et le note dans `/opt/data/logs/shared-skills-watch.log` (« reverrouille (reset ?) »). Le relancer à la main reste possible. Les worktrees ne sont pas verrouillés. Les liens symboliques sont ignorés. Outil : `python3 /opt/data/scripts/shared-skills-lock.py lock|unlock|status`. Pour mettre à jour le clone : `git fetch mirror && git merge --ff-only mirror/master` (le hook reverrouille seul). Si une modification du clone est vraiment nécessaire : `unlock`, la faire, puis `lock`. Contourner le verrou pour y écrire reste interdit par la puce ci-dessus. Installation sur un autre clone : `python3 /opt/data/scripts/shared-skills-lock-hooks.py <repo> <dossier-hooks>`.
- **Genuine collisions between two agents' branches** are not this skill's job: do not let either
  side self-adjudicate. Keep both branches intact, name the conflicting paths and both SHAs in the
  hand-back, and ask the user which side wins before merging.
- **Hook files in `.husky/<name>` are not active by default.** `.husky/` ships template scripts
  with a repo, but they only fire after `husky install` sets `core.hooksPath`. Before that, the
  hook files are inert decoration. When deploying a Git safety net (pre-commit guard,
  message-validator wrapper, etc.) and you cannot guarantee `core.hooksPath` is configured,
  install the executable into `.git/hooks/` directly and `chmod +x` it. Verify by running a
  known-bad input through `git commit` — a script that does not fire is worse than no script.
- A pre-commit checker that reads working-tree files can validate different bytes from the commit
  when staged and unstaged content diverge. Validate sources, manifests and the checker itself
  from an index snapshot; reject symlink/non-regular modes on every checked path. Match accepted
  source types and nesting to scanner coverage (a non-recursive scanner requires flat sources).
  Include rename/type-change statuses (`R`/`T`) and test staged deletion, rename, worktree
  divergence and a permissive unstaged checker; see `references/repo-owned-gates.md`.
- Before refreshing an installed `.git/hooks/*` copy, compare it with the tracked source and
  preserve its existing rules; installed hooks are separate files and may be shared across
  worktrees. If a hook invokes repository tooling, ensure that implementation is present in the
  target checkout too: Git runs the hook against that checkout, not a sibling worktree. Never
  install an older worktree copy over a newer active hook: reconcile first, test a known-bad staged
  change through a real `git commit` in an isolated repo, then verify installed bytes and mode.
- **Un client de sync périodique peut avaler ton commit explicite.** Un service qui fait `git add -A` + commit toutes les N minutes (ici `scripts/sync-client.mjs` sur `/workspace/brain`, toutes les 5 min) ramasse tout ce qui est sale, y compris les fichiers d'instructions d'agents, et signe le tout d'un `chore(sync)` : le commit perd sa traçabilité et son message. Deux gestes : commiter et pousser **immédiatement** après l'édition, et exclure structurellement les chemins sensibles via l'option `excludePaths` du client (`{"excludePaths": [".agents"]}`). Un chemin exclu laisse les fichiers sales sans créer de commit vide, ce qui oblige à les commiter explicitement — vérifier par un dépôt jetable avant de l'appliquer au dépôt réel.
- **A repo-owned sync helper is scoped to one repo and to one subtree.** Before running one (a
  script that fetches/merges the default branch and then commits only a named subdirectory), read
  its guard clauses: it may refuse unless the current branch matches a pattern (e.g. `agent/*`),
  and its `save` step adds only that subtree. If that subtree is git-ignored in the repo you run
  it from — the common shape when a sibling vault is checked out separately — `sync` still works
  but `save` is a permanent no-op that only prints `rien à commiter`. Confirm with
  `git check-ignore -v <subtree>` and run the script from the repo it was written for.
- **Credential helpers that fail silently block pushes with `could not read Username`.** Inspect
  `git config --show-origin --get-all credential.helper` first. To use a specific helper for one
  push without editing config, reset the list then set the sanctioned one:
  `GIT_TERMINAL_PROMPT=0 git -c credential.helper= -c credential.helper=<helper-path> push origin <branch>`.
  Keep `GIT_TERMINAL_PROMPT=0` so a missing credential fails fast instead of hanging. Never print
  or copy the returned secret; check only that the helper returns a `username=` line.
- **A push rejected as non-fast-forward when the remote has commits from another machine:** fetch,
  `git merge --no-edit origin/<branch>` (or rebase if the user prefers linear history), verify the
  merge touches only expected paths, then push normally. Never force-push to resolve it.
- **A `--ff-only` pull that fails on a diverged branch is signalled, never forced.** When the
  local branch has its own commits AND the remote has moved (both `ahead` and `behind` non-zero),
  `git pull --ff-only` cannot fast-forward: report the divergence instead of forcing it. The
  sanctioned recovery is `git pull --rebase` then `git push`, never `--force`; on a rebase
  conflict, abort and surface it. **Re-fetch immediately before deciding:** a background or
  multi-host sync can advance the remote, and even absorb your local commits onto `origin`,
  between your first fetch and your decision, so a stale `ahead N / behind M` reading misleads.
  A `504`/RPC failure from the remote is transient: retry the push rather than reworking history.

## Verification

- `git worktree list` shows the agent tree on its own branch; the canonical still sits on its
  own branch and `git status --porcelain` shows no unexpected entry.
- The change's tests are red on base and green with it, demonstrated, not asserted.
- The canonical branch received the work only through the reviewed `--ff-only` merge.
- The hand-back names: branch, commit(s), where the patch lives, what was verified, what was not.
