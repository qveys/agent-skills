# Cycle de PR Gitea : `scripts/pr.sh` (source : `qveys/mailboxes`, 06/12/2026)

Sur `qveys/mailboxes` (Gitea `gitea.quentinveys.be`), **toute PR s'ouvre et se fusionne par
`scripts/pr.sh`**. Pas de `curl` à la main ni de script ad hoc sous `cache/scratch/` : c'est ce qui a
produit les deux incidents ci-dessous.

```bash
cd /workspace/.worktrees/<sujet>                    # worktree de la branche, arbre propre
set -a; . /opt/data/.op.env; set +a                 # op connecté (jeton lu en 1Password, jamais affiché)
scripts/pr.sh open "✨ feat(x): description" corps.md [--base BRANCHE]
# … revue neutre OK …
scripts/pr.sh merge <N>                             # attend la CI, puis squash « <titre> (#N) »
```

## Ce que le script garantit

| Garde-fou | Incident évité |
|---|---|
| `set -euo pipefail` : un commit refusé, un push ou un appel API en échec arrête tout | PR #10 fusionnée **sans son dernier commit** : le hook avait refusé le commit (emoji répété), la chaîne ad hoc a continué jusqu'au merge |
| `merge` refuse si des fichiers suivis sont modifiés (les non suivis ne bloquent pas), si HEAD local ≠ `origin/<head.ref>` ≠ tête de la PR ; fusion liée à `head_commit_id` | Fusionner une tête différente de celle revue et testée |
| `check-commit-msg.py --squash-title "<titre>" --pr N --base origin/<base.ref>` avant la fusion (et en CI sur chaque PR, relancé sur `edited`) | PR #8 : titre squash « … (#8) » de 101 caractères → test d'historique rouge sur `main` protégée, exception par SHA obligatoire |
| Attente du statut combiné `success` sur la tête **et** d'au moins 2 statuts `CI / * (pull_request)` ; échec ou délai (`CI_WAIT_S`, 900 s) = arrêt | Fusionner avant la fin de la CI |
| Tout HTTP hors 2xx = arrêt avec le corps d'erreur ; base et branche lues sur la PR | Réponses ambiguës ignorées |
| Jeton passé à curl sur stdin (`-K -`), jamais en argument ni affiché | Jeton visible dans `ps` |

## Règles d'usage

- **Le titre de la PR = futur titre du commit squash.** Il doit passer la convention une fois
  « (#N) » ajouté (≤ 100 caractères au total) et porter un emoji **différent du dernier commit de
  `main`**, pas seulement du dernier commit de la branche. Renommer la PR relance la CI.
- **Code de sortie ≠ 0 = arrêt, pas forcément « rien fusionné »** : lire le message `pr.sh : …`.
  Si l'échec est survenu pendant la fusion (`POST /pulls/N/merge`, réseau, `HTTP 000`), vérifier
  d'abord `merged` sur `GET /pulls/N` : la PR peut être fusionnée malgré l'erreur. Sinon corriger la
  cause (commiter, pousser, renommer la PR) et relancer. Ne jamais contourner par un `curl` de fusion.
- `merge` est long (attente CI) : le lancer en arrière-plan avec notification, pas en boucle de
  sondage.
- La fusion reste soumise à la porte habituelle : revue neutre OK **avant** `pr.sh merge`.
- Après fusion confirmée (`merged: true`) : `git pull --ff-only` dans le canonique,
  `check-commit-msg.py --all`, puis `git worktree remove` + `git branch -D` de la branche locale
  (la distante est supprimée par la fusion ; son contenu est dans le commit squash de `main`).

## Pièges Gitea connus (ce que le script contourne)

- `urllib`/`requests` sans User-Agent de navigateur → **403 Cloudflare** sur les écritures ; curl passe.
- `POST /pulls` peut répondre un corps vide alors que la PR est créée ; `POST /pulls/N/merge`
  peut renvoyer `HTTP 000` côté client alors que `merged: true`. `pr.sh` relit `GET /pulls/N` après
  un merge réussi ; sur échec réseau il s'arrête sans relire → vérifier `merged` soi-même avant de relancer.
- `GET /user` → 403 avec un jeton valide (portée) : ne prouve pas un jeton mort ; tester une route de dépôt.

## Autre dépôt Gitea

Copier `scripts/pr.sh` + `check-commit-msg.py` (option `--squash-title`) + l'étape CI
« Vérifier le titre de fusion squash » depuis `qveys/mailboxes`, adapter `GITEA_API`, puis
reprendre ses tests (`tests/test_commit_convention.py` : refus, jeton absent de `ps`).
