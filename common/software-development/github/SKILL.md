---
name: github
description: "GitHub via gh CLI: PRs, issues, reviews, repos, auth."
version: 2.0.0
author: Ben Barclay (benbarclay), Hermes Agent
license: MIT
platforms: [linux, macos, windows]
metadata:
  opencode/autoinvoke: false
  hermes:
    tags: [github, gh, git, pull-requests, issues, code-review, repos, auth, ci]
    category: software-development
    related_skills: [codebase-inspection, requesting-code-review]
---

# GitHub

Work GitHub end to end with the `gh` CLI (REST fallback where noted): auth,
issues, the PR lifecycle, issue-to-PR delivery, code review, and repo
management. This skill consolidates six former skills; each workflow lives
complete in its reference file — ALWAYS read the matching reference before
starting that workflow, the body below only routes.

## Routing

| Task | Read first |
|---|---|
| Auth broken / new machine / token or SSH setup / gh login / install gh without root / GitHub App credentials | `references/auth.md` |
| Create, triage, label, assign, close issues | `references/issues.md` |
| Branch, commit, open PR, watch CI, merge | `references/pr-workflow.md` |
| Carry an ISSUE to a verified PR (full delivery loop) | `references/issue-to-pr.md` |
| Review someone's PR: diffs, inline comments, verdict | `references/code-review.md` |
| Merge refused on a protected branch / merge-method policy / auto-merge | `references/merge-protected-branch.md` |
| Clone/create/fork repos, remotes, releases | `references/repo-management.md` |

**Règle absolue — tout commit poussé sur GitHub est signé.** Les dépôts de Quentin exigent « Commits must have verified signatures » et le bot n'a ni GPG ni clé SSH : jamais de `git commit` + `git push` vers GitHub. Publier toujours par le harnais `gh-sign-commit` (GraphQL `createCommitOnBranch`, committer `GitHub`), via le `terminal` tool, puis vérifier `"verified":true` dans sa sortie. Branche neuve : créer d'abord la ref à `origin/<défaut>` (`gh api repos/<o>/<r>/git/refs -f ref=refs/heads/<b> -f sha=<sha>`). Un commit non signé déjà poussé se remplace : remettre la ref sur la base (`PATCH git/refs/heads/<b>` force), recréer le commit signé. Détails : `references/merge-protected-branch.md`.

**Après chaque fusion de PR : synchroniser le clone local.** Dès la fusion constatée (`gh pr view <n> --json state` = `MERGED`), se placer d'abord sur la branche par défaut (`git -C <clone> switch <défaut>`), rafraîchir le remote réellement suivi (`git -C <clone> rev-parse --abbrev-ref @{u}` : ce peut être `mirror` et non `origin` ; `git fetch` de ce remote, sinon `status` affiche un faux `ahead`), puis invoquer via le `terminal` tool `git -C <clone> pull --ff-only` (avec `--autostash` si des retouches locales existent), puis vérifier que `git -C <clone> log -1 --oneline` montre le commit de fusion et `git status -sb` ni `ahead` ni `behind`. Sinon le clone reste périmé et le prochain commit signé part d'une base obsolète.

**`pull` refusé par des fichiers locaux que la PR vient de publier** (« untracked working tree files would be overwritten » ou fichiers modifiés). Après le `fetch` ci-dessus, lister exactement les fichiers bloquants nommés par le message dans `FILES` (un chemin par ligne ; `<remote>/<défaut>` à substituer, ex. `mirror/master`), puis les comparer tous à la cible via le `terminal` tool :

```bash
ok=1; while IFS= read -r f; do git cat-file -e "<remote>/<défaut>:$f" 2>/dev/null && git show "<remote>/<défaut>:$f" | cmp -s - "$f" || { echo "DIFF: $f"; ok=0; break; }; done <<< "$FILES"; echo "ok=$ok"
```

C'est tout ou rien. Une seule différence, ou un fichier absent de la cible, interdit tout nettoyage, y compris pour les fichiers identiques : sauvegarder d'abord dans `archives/` et traiter ce cas à part. Seulement si `ok=1`, n'agir QUE sur cette liste : `git restore -- <fichiers suivis de FILES>` et `rm -- <fichiers non suivis de FILES>`. Jamais `git checkout -- .` ni `git clean -fd` sur un dossier : ils détruiraient d'autres retouches locales. Refaire ensuite le `pull`.

Supporting assets: `scripts/gh-env.sh` + `scripts/git-credential-token.py`
(auth helpers), `templates/` (PR bodies, bug report, feature request),
`references/ci-troubleshooting.md`, `references/conventional-commits.md`,
`references/github-api-cheatsheet.md`, `references/review-output-template.md`.

## Core discipline (applies to every workflow)

- **Identité de commit : toujours l'App GitHub `qveys-hermes-bot[bot]`, jamais un commit local.** `gh auth status` doit afficher ce compte (via `GH_TOKEN`, jeton d'installation de l'App). Sur un dépôt qui exige des commits signés, tout changement part par `gh-sign-commit` (harnais `createCommitOnBranch`, committer GitHub, `verified:true`), et le harnais gère aussi les symlinks (mode `120000`) : si un chemin passé est un lien, il bascule seul sur l'API Git (`git/blobs` → `git/trees` → `git/commits` → ref), commit toujours signé `verified:true`, refus si `PARENT` n'est pas le sommet de la branche. Un `git commit` local sort `Hermes (default) <hermes@localhost>`, non signé : la PR reste `BLOCKED` et il faut tout refaire. Avant d'ouvrir la PR, créer la branche au sha de base, puis commiter via le harnais. Après coup, vérifier `author`, `committer` et `verified` du commit avec `gh api repos/O/R/commits/<sha>`.

- **Before adding a commit to an existing PR, re-read `gh pr view <n> --json state`.** The user may merge it meanwhile; a commit pushed to a merged branch is lost — open a fresh PR from the new default tip instead.
- **Resetting a PR branch ref onto its base (to replace unsigned commits) auto-closes the PR** — GitHub sees zero diff. Recreate the signed commit, then `gh pr reopen <n>` and re-check `mergeStateStatus`.
- **`BLOCKED` while a required check is still running: wait with `gh pr checks <n> --watch`, then merge.** Never `--admin`.
- **Test any shell recipe written into a skill on a throwaway repo in the scratch dir before publishing** (identical / modified / absent-from-target / paths with spaces). Reviews read text; only execution caught a false positive (an empty local file passing `cmp` against a missing blob).
- **Never land an unsigned local commit on `qveys/agent-skills` then try to push `master`.** Rules require PR + signed commits; a rejected push leaves the clone `ahead`. Recover with `git reset --soft <remote>/<default>` then `git restore --staged -- <only the files of THIS change>` and `git checkout -- <those paths>` if the same content already rides a signed PR branch — do not `reset --hard` on the shared clone. Publish via worktree + `gh-sign-commit` only.
- **Publishing a backlog of unpublished local skill edits:** archive `git diff` + untracked files to `archives/<date>-<objet>/` first, fan out read-only reviews by batch with a PUBLISH/ABANDON verdict per file, and diff every DELETED line against the default branch — stale local copies silently revert rules merged since. Restore those lines before committing; after merge, verify each pushed file with `cmp` against the remote.
  - Order: archive (literal paths — workspace-guard refuses redirection targets written as `$VAR`) → worktree from the fetched default tip, `git apply` the archived patch → create the remote ref, sign the commit, `gh pr create` → neutral review → `gh pr merge --auto --squash` (once checks are already green and the PR is `clean`, GitHub refuses auto-merge: "Pull request is in clean status" — then run `gh pr merge <n> --squash` directly; either way read `state` back).
  - Then clean the clone: `git checkout -- <only the published paths>` (the working copy otherwise blocks `--ff-only`), `git merge --ff-only <remote>/<default>`, remove worktree and local branch. Re-run `git status --short` after the final cleanup: another session may have edited the shared clone meanwhile — archive those new diffs as a separate batch and publish them the same way instead of reporting the clone as clean. Before discarding a residual diff, archive it and `cmp` it against the patch you just published: identical means it is the published content (safe to `checkout`), different means new foreign work (separate batch). Use literal archive paths in these redirections too. If the residual overlaps content you just published, `git merge --ff-only` is blocked and `stash pop` conflicts: after archiving, `git reset -q && git checkout -- .` the clone, then rebuild the batch in a fresh worktree with `git apply --3way <patch>`, resolve the markers with a small Python script (workspace-guard reads `<<<`/`>>>` in a shell command as a redirection), keep the newer wording, and declare the one original line that changed in the PR body before review.
  - A modified file left out of the batch stays dirty on purpose: archive its patch separately, name it in the report, and ask publish or abandon rather than deciding silently.
- **Publishing a profile-local skill (a folder under the profile `skills/` that is in no git repo):** `git commit` is impossible there — there is no repo to commit to. Ask publish-or-stay-local; to publish, copy it to `skills/<name>/` of the shared skills repo in a worktree and follow the batch order above. Before the first commit, strip what the neutral review will reject: dated session journals, quoted user preferences, a private `license:` field; end the file with a newline. Run `npm run skills:validate` in the worktree (symlink `node_modules` from the main clone). CI checks may only appear after the PR is opened, so read `gh pr checks` again before merging.
- **Poller CI en arrière-plan : se fier au code de retour de `gh pr checks <n> -R <o/r> --required`, jamais à un grep de sa sortie.** Code 8 = checks en attente, 0 = verts, 1 = échec ; une boucle sur le texte confond état et conclusion et sort trop tôt. Lancer avec `terminal(background=true, notify=true)`, trace dans le scratch.
- **`gh api -X PUT repos/<o>/<r>/pulls/<n>/pull/update-branch -f expected_head_sha=<sha>`** (ou `gh pr update-branch`) met la PR à jour par un commit créé par GitHub, donc signé (`verified:true`), sans harnais. `expected_head_sha` protège d'une poussée concurrente. Le nouveau head invalide toute revue antérieure et relance la CI : relire la PR sur le nouveau SHA.
- **Auto-merge armed, checks green, PR still `OPEN` with `mergeStateStatus: BEHIND`:** another PR landed on the default branch meanwhile. `gh pr update-branch <n>` (no force), confirm with `git diff --stat` that the PR diff is unchanged, then re-run the neutral review on the new head SHA (the earlier OK covered the old head) and merge once checks are green on it.
- Preflight once per session: `gh auth status` — if it fails, go to
  `references/auth.md` before anything else.
- Prefer `gh` over raw REST; drop to `gh api` only for endpoints the
  porcelain lacks (the cheatsheet lists them).
- Never report CI green without checking `gh pr checks` yourself; never
  claim merged without verifying `state,mergedAt`.
- **An API snapshot is not the current state.** Remote state moves while you
  write: `mergeStateStatus` read at the start of a turn goes stale, and a PR
  the API said was still open can be merged minutes later. Re-read the PR (and
  the merge commit) as the LAST step of every status answer, never quote a
  snapshot from earlier in the conversation. `mergeStateStatus: BLOCKED` with
  green checks usually means the ruleset saw the commits before the merge,
  not that the merge failed.
- **When the user asserts a state, reconcile instead of re-asserting yours.**
  "It is already merged" against your own snapshot is a signal to re-read, not
  a claim to defend: fetch `state,mergeStateStatus,mergeCommit` immediately
  and let the fresh read decide the answer.
- Read full context before writing: `gh issue view --comments` /
  `gh pr view --comments` — decisions live in threads, not titles.
- Sweep for duplicates before creating anything:
  `gh pr list --search` / `gh issue list --search`.
- A PR that stays `mergeStateStatus: BLOCKED` with green CI means the branch
  ruleset rejected the commits, not the code: check
  `gh api repos/O/R/branches/<base>/protection` (fields `required_signatures`,
  `enforce_admins`, `required_status_checks`). Do this check BEFORE opening the
  PR on a repo you have not pushed to before.
- **Self-hosted runner queuing is not a CI failure.** When one busy runner
  serialises every run, later jobs sit `queued` and the finished run reports
  pending steps (e.g. a post-run step left `pending` while the whole run ended
  `success`). Read the run/job `conclusion` before calling an interrupted run
  red, and never report a long queue as a broken merge — it is the same run
  the merge needed, just not started yet.
- Local `git commit` + `git push` on such a repo is guaranteed to fail the
  merge: a GitHub App / bot token can never register an SSH or GPG signing key
  (`403` on `POST user/ssh_signing_keys`), so its commits are always unsigned.
  Use the bundled harness `scripts/gh-sign-commit.sh` instead — it calls
  GraphQL `createCommitOnBranch`, which makes GitHub itself the committer, so
  the commit is `verified=true` and the branch advances with the mutation.
  Recipe: create the branch ref at the base sha first (`POST /git/refs`) —
  `createCommitOnBranch` refuses an unknown branch — then run
  `REF=refs/heads/<branch> PARENT=<base-sha> MESSAGE="..." scripts/gh-sign-commit.sh <paths...>`
  from a worktree holding the final content, and confirm the printed
  `verified:true`. Supprimer des fichiers : `DELETIONS="p1 p2" REF=… PARENT=… MESSAGE="…" gh-sign-commit <paths à ajouter>` — `fileChanges.deletions` est transmis par le harnais (un même chemin ne peut pas être ajouté et supprimé dans la même mutation). Le fichier du dépôt est en mode `644` : lancer `gh-sign-commit …` (wrapper exécutable dans `/opt/data/bin/` qui fait `bash` sur le script), ou `bash <chemin>/gh-sign-commit.sh …` directement. Le mode ne peut pas être corrigé par une PR ici : `required_signatures` interdit tout commit non signé, et `createCommitOnBranch` ne porte pas de champ `mode` — inutile de tenter une « PR de mode ». Fallback when the harness is unavailable: one
  `PUT /repos/O/R/contents/<path>` per file (committer `web-flow`). Either way
  this rewrites history — the old PR becomes obsolete, so open a fresh PR and
  close the blocked one with a pointer comment.
- Landing a follow-up change after a signed-commit merge: `git fetch && git rebase
  origin/<default>` in the worktree first, and take the new tip as the API commit's base/PARENT
  (a stale parent duplicates already-merged content into the diff). Keep any out-of-repo
  canonical copy in step with the repo copy, edit the canonical then copy it into the worktree
  before running the harness — two copies that only ever receive one edit are a divergence
  waiting to be merged.
- Le garde-fou est installé : `core.hooksPath=/opt/data/git-hooks` (global, tous
  profils) ; son hook `pre-commit` interroge la protection du dépôt GitHub et
  refuse le commit local si `required_signatures` est actif, en renvoyant vers
  `gh-sign-commit` (symlink dans `/opt/data/bin/`). Politique mise en cache 12 h
  dans `$GIT_DIR/hermes-signature-policy`. Il bloque aussi les miroirs sans
  fusion : `HERMES_ALLOW_UNSIGNED=1 git commit ...` est le contournement
  explicite (aucun autre chemin légitime).
- Required check reported as `SKIPPED` (e.g. CodeRabbit refusing bot-authored
  PRs: "bot user not eligible for review") is treated as passing by GitHub —
  `mergeStateStatus` goes `CLEAN`. Don't hunt a phantom blocker: read the check
  run's `output.summary` first, then trust `mergeStateStatus`.
- Re-sending a revoked/limited `GH_TOKEN` to `rerun` or `workflow_dispatch`
  needs Actions **write**: without it the API answers
  `Resource not accessible by integration` (403).
- Credentials: never ask for, read, print or store a long-lived secret (PAT,
  GitHub App private key) in chat, context or files. Ask for the vault item
  NAME only. Prefer a GitHub App with short-lived installation tokens minted by
  a helper that reads the key inline (`op read` at signing time) and keeps only
  the token; a PAT in the vault is the fallback. Why: any secret that reaches
  the context is replayed in logs and is shared by every profile on the box.
- Scope before granting: install the App only on the chosen repos and grant the
  minimum permissions (Contents, Pull requests, Issues R/W; Metadata R).
- Shared install: when several profiles must use `gh`, install the binary in
  the shared HERMES_HOME (see `references/auth.md`, "User-space install"), not per profile.
- Prove access with a reversible write before reporting it as granted. The
  `permissions` field of a repo is not a reliable source for installation tokens.
- Grant-then-test: after the user changes an App's permissions, re-mint the token
  (drop the cache) before testing, because a token keeps the permissions it was minted with.
- Verify a merged result by reading `main` itself — the merge commit sha, its
  verification flag, and the landed content through `repos/O/R/contents/<path>?ref=main`
  (base64-decoded). A raw.githubusercontent URL returns 404 for a private repo
  and proves nothing; the contents API is the check that works.
- Queued CI on a merged commit is not a reason to defer a status: the merge is
  already the fact. Report the merge and what follows the commit (queued runs)
  separately, and keep the one action the user owns distinct from what is
  already done.
- Two forges, two accounts: GitHub and Gitea are different hosts with different
  credentials. Check the host of every remote before pushing or cloning.
- **Name the repo, not just the number.** A PR number is only meaningful with
  its repository: "353" is ambiguous when several repos have PRs open, and the
  user has to ask which one. Say `owner/repo#n` (or a link) the first time you
  mention any PR, issue, branch or commit you did not just create in front of
  them.

## Verification

- The workflow's own reference file defines done for that task.
- Cross-cutting: every claim about remote state (CI, merge, release,
  issue state) is backed by a fresh `gh` read, never memory.
