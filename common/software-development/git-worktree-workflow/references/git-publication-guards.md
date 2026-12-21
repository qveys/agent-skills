# Garde-fou de publication git (taille, contenu) : règles de conception

À lire quand on écrit ou relit un code qui empêche un fichier de partir vers un remote (client de sync, hook, script de push). Le 524 de Gitea sur un gros blob et l'historique alourdi à vie sont les motifs : un contrôle posé à un seul endroit se contourne par un autre chemin.

## Trois niveaux, dans cet ordre

1. **Index** : après `git add -A`, mesurer chaque entrée de `git diff --cached --raw --no-abbrev --no-renames -z` (statut, mode, OID complet) et retirer les fichiers trop gros. Taille par `cat-file -s <oid>`, jamais par `:<chemin>` (un nom comme `0:x` est ambigu). Inclure le changement de type (`T`) ; ignorer les suppressions et les gitlinks (mode `160000`).
2. **Après le commit** : un hook `pre-commit` peut réindexer le fichier. Mesurer les blobs de `HEAD`, et si l'un dépasse, annuler le commit (`reset --soft HEAD~1`, puis `reset -q`). Premier commit sans parent : `update-ref -d HEAD` à la place.
3. **Avant chaque push** : `rev-list --objects <sha> --not <base>` puis `cat-file --batch-check='%(objecttype) %(objectsize)'`. C'est le seul niveau qui couvre un commit manuel ou un merge. Une mesure impossible ou une réponse illisible (`missing`) compte comme un dépassement.

## Règles qui évitent les contournements

- **Ref exacte** : `git show-ref --verify --hash refs/remotes/<remote>/<branche>`, pas `rev-parse` (un tag ou une branche locale du même nom la masque). Sans ref de suivi (remote donné en URL, refspec de fetch particulier, branche neuve), lire le sommet de la cible par `ls-remote`, et ne l'utiliser que si l'objet existe localement.
- **Refs de remplacement ignorées** : `GIT_NO_REPLACE_OBJECTS=1` sur tous les appels, car `cat-file` les suit et le transfert non.
- **Destination de push ≠ destination de fetch** : la ref de suivi décrit le fetch. Si `remote get-url --push --all` diffère de `get-url`, l'ignorer et lire le sommet de la destination de push par `ls-remote`. Plusieurs `pushurl` : refuser (aucune base unique n'est fiable, `git push` les alimente toutes).
- **Un push de petite taille ne doit pas être bloqué à vie par un vieux gros blob déjà sur la cible** : la base du rempart est le sommet de la cible, pas l'historique entier.
- **`ls-remote <motif>` filtre par suffixe** : `refs/heads/main` renvoie aussi `refs/heads/archive/refs/heads/main`. Ne retenir que la ligne dont la 2e colonne est exactement la ref voulue.
- **Mesures groupées** : un seul `cat-file --batch-check` pour tous les OID (un processus par fichier prend des minutes sur un gros premier lot). Relever `maxBuffer` de `spawnSync` (1 Mio par défaut) sur tous les appels git, sinon un lot de milliers de fichiers échoue en boucle et bloque un dépôt sain.
- **Environnement calculé à chaque appel** (`{ ...process.env, GIT_NO_REPLACE_OBJECTS: '1' }` dans une fonction), pas figé à l'import : un test qui modifie `PATH` (shim `git` de panne simulée) ne serait plus vu. Si la commande mesurée change (un `cat-file -s` devient `--batch-check`), réaligner le motif du shim, sinon le test de panne passe pour de mauvaises raisons.
- **Mesurer et pousser le même SHA** : capturer `HEAD` une fois, mesurer ce SHA, pousser `<sha>:refs/heads/<branche>`.
- **Chemins en octets** : lire la liste de l'index en `-z`, décoder en UTF-8 strict (`TextDecoder` avec `fatal: true`) ; une séquence invalide lève une erreur et le cycle reste `dirty`. Tester la présence de U+FFFD sur la chaîne décodée bloque à tort les noms valides.
- **`--literal-pathspecs`** pour tout retrait par chemin (`*`, `[` ou `:(` dans un nom).
- **Renommage agrandi** : git ne l'apparie pas toujours ; quand un fichier est retenu, retenir aussi les suppressions du même cycle, sinon l'ancien chemin disparaît du remote sans remplaçant.
- **Échec du contrôle = pas de commit** : cycle `dirty` avec le motif, jamais un commit « au cas où ».

## Preuve

Un test rouge par défaut annoncé, puis une mutation par garde (le retirer, constater au moins un test rouge, restaurer le fichier à l'identique). Procédure de relecture et plafond de tours : `deleguer-sous-agents` → `references/relecture-independante.md`.
