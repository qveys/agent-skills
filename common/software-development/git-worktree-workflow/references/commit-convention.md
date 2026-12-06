# Convention de commit des dépôts de Quentin (05/12/2026)

Titre : `<emoji> <type>(<portée>): <description>`

- un seul emoji en tête, **différent de celui du commit précédent** (`git log --format=%s -n 1` avant de rédiger) ;
- type Conventional Commits : feat, fix, docs, style, refactor, perf, test, build, ci, chore, revert ;
- portée facultative en minuscules, `!` après la portée pour une rupture ;
- description en français, sans point final, titre ≤ 100 caractères ; corps libre après une ligne vide ;
- `fixup!`, `squash!` et fusions générées par git acceptés tels quels.

S'applique dès le PREMIER commit d'un dépôt créé : réécrire l'historique ensuite coûte un push forcé.

## Kit d'application (source : `qveys/mailboxes` sur Gitea)

| Fichier | Rôle |
|---|---|
| `scripts/check-commit-msg.py` | Validateur (stdlib) : `<fichier>` pour le hook, `--all` ou `--range A..B` |
| `.githooks/commit-msg` | Refuse le commit avant sa création |
| `.githooks/pre-commit` | Rappelle le pre-commit global (`/opt/data/git-hooks`) masqué par le hooksPath local |
| `scripts/install-hooks.sh` | `core.hooksPath=.githooks` + mémorise le hooksPath global (`hermes.globalHooksPath`) |
| `tests/test_commit_convention.py` | Vérifie tout l'historique à chaque pytest + hook testé dans un dépôt jetable |
| `CONTRIBUTING.md` | Règle écrite |
| `.github/workflows/ci.yml` | Job `check-commit-msg.py --all` avec `fetch-depth: 0`, puis lint et tests |

## Gitea

- Gitea Actions lit `.github/workflows/` ; runner partagé, `runs-on: ubuntu-latest`.
- Contexte de statut d'un job : `<nom du workflow> / <nom du job> (<événement>)` → motif `CI / *` dans la protection de branche.
- Réécriture d'historique sur une branche protégée : la protection bloque le push forcé ; la lever le temps du push (ou l'autoriser au propriétaire), puis la rétablir.
- `qveys/mailboxes` (05/12/2026) : push direct sur `main` désactivé par Quentin → **tout passe par une PR** (branche dans un worktree, CI `CI / *` verte, revue neutre OK, puis fusion). Le titre de PR doit respecter la convention : une fusion squash le reprend comme titre de commit ; les commits « Merge pull request … » sont exemptés. Ouverture et fusion par `scripts/pr.sh` uniquement (vérifie « <titre> (#N) » avant fusion) : `gitea-pr.md`.
