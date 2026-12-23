# Intégrer un lot de branches validées dans `main` (vault)

Cas : plusieurs dizaines de branches `agent/<profil>/*` (corrections de fiches) validées chacune par un contrôle indépendant, à publier ensemble. Écriture vault : protocole `vault-worktree`.

## Procédure

1. **Registre par code avant tout.** Pour chaque branche : SHA livré, commits ajoutés depuis, rapport de contrôle au SHA de la tête. Une tête sans rapport indépendant n'est pas intégrable : créer la carte de contrôle manquante, ne pas déduire une validation d'une carte `done`.
2. **Fusionner dans un worktree dédié** (`vault-worktree.mjs begin --profil <p> --suffixe <objet>`), jamais dans le clone principal : `git merge --no-ff` branche par branche, `merge --abort` sur conflit et noter le fichier. Fusionner d'abord les branches sans conflit.
3. **Conflit sur un fichier réécrit.** Ne jamais trancher par `--ours`/`--theirs` : la branche peut avoir été réécrite depuis une base plus ancienne que `main` et supprimer des sections récentes que `main` a ajoutées. Comparer `git diff <base> main` et `git diff <base> <branche>` sur le fichier, lister les lignes supprimées par la branche, puis fusionner section par section pour garder les deux apports. Contrôle par code : chaque lien daté de `main` reste présent dans le résultat, aucun marqueur `<<<<`.
4. **Contrôle indépendant sur le SHA de l'intégration exacte**, pas sur les branches : périmètre du diff, fiches déjà conformes intactes, YAML, wikiliens, `git diff --check`. Un défaut corrigeable repart au correcteur ; tout nouveau commit exige un nouveau contrôle sur la nouvelle tête.
5. **Publier.** `integrate` rejoue les commits un par un et échoue au premier conflit dès qu'il y en a des dizaines. Alors : `git fetch`, fusionner `origin/main` dans la branche d'intégration (`merge --no-ff`), vérifier que le diff des fichiers contrôlés est vide par rapport à la version validée, puis `merge --ff-only origin/main` et fusion de la branche dans `main`, push sans `--force`.
6. **Branche distante poussée par un autre profil** (un relecteur y a ajouté un correctif) : `integrate` refuse (« contenu différent »). Vérifier `git merge-base --is-ancestor origin/<branche> HEAD`, puis `git push --force-with-lease=<branche>:<sha distant>` ; sinon fusionner la distante d'abord.
7. **Après la publication** : vérifier que le SHA contrôlé est ancêtre de `origin/main`. Conserver les branches et worktrees jusqu’à la fin du contrôle de reliquat ci-dessous.

8. **Contrôler le reliquat.** Avant d’archiver les branches sources, rapprocher la liste des fiches relues (y compris les conformes) et des changements de métadonnées des chemins effectivement intégrés. Comparer, chemin par chemin, la base, la tête relue et la cible : distinguer apports déjà intégrés, apports manquants et conflits. Un historique vide pour un chemin ne prouve pas qu’un apport est unique ; un historique non vide n’exclut pas un reliquat. Ne reporter que les apports manquants, sans annuler les modifications plus récentes ; faire relire le résultat au SHA exact.

## Pièges

- Un fichier temporaire avec une variable non résolue (`$TMPDIR` vide) est refusé par `workspace-guard` : écrire dans `/workspace/.tmp/<session>/`, ou lire la source par `git show <ref>:<chemin>` sans fichier.
- Les noms accentués sortent échappés (`"Coll\303\250gues"`) de `git diff --name-only` : utiliser `-z` avant de relire les fichiers.
- Une branche qui supprime beaucoup de lignes d'un fichier récent demande un contrôle explicite de ces suppressions, même si son rapport la déclare conforme : le rapport ne compare pas forcément à `main`.
