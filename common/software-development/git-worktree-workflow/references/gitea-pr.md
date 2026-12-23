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
| Attente de la CI sur la tête ; ne pas supposer que le statut combiné prouve la présence de chaque contexte requis : vérifier ces contextes séparément | Fusionner avant la fin de la CI |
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

- **Préserver le code de sortie de `scripts/pr.sh merge`.** Lancer le script seul ou activer `pipefail` dans le shell Bash appelant avant de transmettre sa sortie à `tee` : le `pipefail` interne du script ne s’applique pas au pipeline du shell appelant.
- **Réponse ambiguë à l’ouverture : vérifier avant de réessayer.** Une erreur réseau ou de décodage ne prouve pas que la création a échoué. Rechercher la PR côté forge et vérifier la branche source et la cible avant d’appeler de nouveau `open`.
- **Avant d’annoncer un squash :** relire la PR (`merged`, `head.sha`, `merge_commit_sha`) ; confirmer la tête relue et vérifier que le commit de fusion est ancêtre de la branche cible distante fraîchement récupérée. Si la preuve manque, conserver le worktree et la branche.
- **Échec pendant le checkout CI :** lire le journal du job et distinguer une erreur de runner ou de réseau d’une erreur de configuration. Un contrôle local vert aide au diagnostic mais ne remplace jamais le contrôle CI requis sur la tête relue.

## Vérifier Gitea Actions avant et après fusion

1. Relever les SHA avec `git ls-remote origin refs/heads/main refs/heads/<branche>`. Sous `/api/v1/repos/<owner>/<repo>`, lire `GET /commits/<sha>/status` avec les droits de lecture du dépôt. Exiger `success` et la présence de chaque contexte attendu pour l’événement. Traiter `statuses: null` comme une liste vide, jamais comme un succès. Si `total_count` vaut zéro, vérifier `has_actions`, les workflows au SHA testé et leurs filtres de branches et chemins avant de conclure qu’un job tourne.
2. Pour distinguer deux exécutions du même SHA, filtrer `GET /actions/runs` par `head_branch`, `head_sha` et événement, puis lire `GET /actions/runs/<id>/jobs`. Vérifier le SHA et la `conclusion` de chaque job requis : `completed` indique une fin, pas une réussite. Répéter sur la véritable tête distante après fusion ; une avance rapide peut garder le SHA mais produire un autre run. Ne pas substituer ce diagnostic au script de fusion du dépôt.
3. Pour attribuer un job à un hôte, rapprocher `runner_id` du job de l’`id` de `GET /api/v1/admin/actions/runners` avec un accès administratif autorisé, puis vérifier l’enregistrement côté déploiement. Une liste de runners de dépôt vide n’exclut pas les runners partagés ; un label commun ou un nom de conteneur ne prouve pas l’identité. Distinguer les permissions demandées par le YAML, celles du compte d’audit et celles effectivement accordées au job.
4. Pour une CI documentaire privée, lire uniquement les fichiers nécessaires via `GET /raw/<chemin>?ref=<sha>` sur l’origine Gitea fixe, redirections interdites, `contents: read`, sans clone, action tierce ni journalisation du contenu ou du jeton. Une empreinte épinglée vérifie un instantané, pas la dernière version d’un autre dépôt : contrôler séparément les deux têtes distantes sans élargir les droits du job.

## Dépôt Gitea sans `scripts/pr.sh` (ex. `qveys/brain`)

Sans script de PR ni CI, l'API reste la voie, mais en un seul petit script Python à chemin absolu (sous `/workspace/.tmp/<session>/`, supprimé après), jamais de `curl` improvisé dans une chaîne shell.

- Identifiants : `git-credential-op get` (stdin `protocol=https` + `host=…`) lu en Python, jamais affiché ; charger `/opt/data/.op.env` avant, sinon `op` est muet. En-tête `User-Agent` obligatoire (sinon 403 Cloudflare).
- Ouvrir : `POST /repos/<o>/<r>/pulls` (`head`, `base`, `title`, `body`). Fusionner : `POST /pulls/<n>/merge` avec `{"Do":"squash"}`, puis relire `GET /pulls/<n>` et exiger `merged: true`.
- Le script d'API se lit en un fichier `.py` écrit sous `/workspace/.tmp/<session>/` (outil d'écriture de fichier), exécuté puis supprimé : le corps de PR en texte multiligne y reste intact, contrairement à un heredoc shell. Le titre de PR suit déjà la convention de commit (emoji différent du dernier commit de `main`).
- Sans CI configurée, `GET /commits/<sha>/status` renvoie `state: pending` et `statuses: null` : la porte de fusion est alors la revue indépendante seule ; le dire dans le compte rendu au lieu de parler de « CI verte ». Ne pas attendre un statut qui ne viendra jamais : vérifier d'abord qu'un workflow couvre les chemins modifiés (`.gitea/workflows/*.yml`, filtres `paths`). Si aucun ne le fait, la correction de fond est d'ajouter ce workflow (une PR dédiée), pas de poller.
- Un workflow qui lance des tests de plugin doit les exécuter SANS `PYTHONPATH` d'Hermes (le runner ne l'a pas) et ne pas supposer pytest : certains plugins sont en `unittest` (`python -m unittest discover -s tests`), d'autres en pytest. Ajouter une boucle de garde qui fait échouer le job si un dossier `tests/` n'est pas listé, sinon un nouveau plugin n'est jamais testé. Prouver le garde en local : vert, puis rouge avec un faux plugin.
- Un `:` suivi d'un espace dans le `name:` d'une étape YAML casse l'analyse (l'outil d'écriture refuse le fichier) : l'éviter dans les noms d'étapes et les `echo` de blocs `run`.
- L'outil d'écriture refuse d'écraser un fichier que la tâche n'a pas relu, même un script jetable écrit plus tôt ; en cas de refus, écrire sous un nouveau nom plutôt que de le relire.
- **Un workflow se prouve dans les conditions du runner, pas dans l'environnement d'Hermes.** Extraire le bloc `run:` tel quel et l'exécuter avec un vrai `python3 -m venv` + `pip install`, `PATH` réduit à `/usr/bin:/bin`, sans `PYTHONPATH` ni `VIRTUAL_ENV`. Ce que l'interpréteur d'Hermes masque : une dépendance fournie par Hermes (`yaml` via `hermes_yaml`, `hermes_constants`) → l'installer dans le venv de CI ou sauter le test par `pytest.importorskip` / `unittest.skipUnless` ; un test qui lit des fichiers réels (`/workspace/STRUCTURE.md`, la politique réelle) → le sauter quand ils sont absents et garder la même décision couverte sans disque ; un argument par défaut figé à la définition (`def f(path=CONST)`) → tests qui remplacent `CONST` sans effet, donc lire la constante à l'appel. Prouver le correctif par une copie sous `/workspace/.tmp/<session>/` avec le chemin réel remplacé par un chemin inexistant : rouge avant, vert après.
- **Lire le journal d'un job Gitea Actions** quand `GET /commits/<sha>/status` est `failure` : `GET /actions/runs?head_sha=<sha>` → `GET /actions/runs/<id>/jobs` → `GET /actions/jobs/<jobid>/logs` (texte brut, filtrer sur `FAIL`, `ERROR`, `== `). Les statuts portent un contexte par événement (`<workflow> / <job> (push)` et `(pull_request)`) : exiger les deux verts sur la tête relue. Le filtre `paths` d'un workflow limite sa portée : les chemins hors filtre restent sans CI.
- Une revue qui refuse se traite comme un défaut à reproduire puis corriger sur la même branche (nouveau commit, push), puis seconde revue sur la nouvelle tête ; ne fusionner qu'après un verdict APPROUVÉ sur la tête réellement poussée.
- Après fusion : `git fetch && git merge --ff-only origin/main` dans le canonique, retirer le worktree, supprimer la branche locale squash-fusionnée (`branch -D`, `-d` la refuse).
- Un script qui édite des configs de production (déploiement de plugin, `config.yaml`) se revoit avec un bac à sable : variables d'environnement pour la racine de données, le lien et les sauvegardes (`PLUGIN_*_ROOT`), copie des vraies configs sous `/workspace/.tmp/<session>/`, essai `deploy` x2 puis `remove`, diff identique à l'original, bac supprimé. Donner ces variables et des chemins LITTÉRAUX au relecteur : le garde-fou workspace refuse les variables shell non expansées.
- Les bugs qu'un relecteur trouve dans un éditeur de config sont des cas de bord de texte (fichier sans saut de ligne final, liste inline `[]`, même nom dans une autre liste, indentation voisine) : isoler l'édition dans un module Python testable, borné à la clé visée, écriture atomique (`mkstemp` + `os.replace`) et sauvegarde à nom unique ; prouver le test rouge sans le correctif avant de relancer la revue.

## Autre dépôt Gitea

Copier `scripts/pr.sh` + `check-commit-msg.py` (option `--squash-title`) + l'étape CI
« Vérifier le titre de fusion squash » depuis `qveys/mailboxes`, adapter `GITEA_API`, puis
reprendre ses tests (`tests/test_commit_convention.py` : refus, jeton absent de `ps`).
