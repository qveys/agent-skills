# Relecture indépendante par un sous-agent sur un autre modèle

Cas d'usage : l'utilisateur demande « fais relire par un sous-agent <modèle> pour trancher » une conception, un audit ou un rapport. Il n'y a pas de fan-out Kanban ici : c'est **un seul** relecteur, en lecture seule, lancé en `hermes chat --oneshot`.

## Recette

1. **Vérifier que le modèle existe** sur le fournisseur visé, sans afficher la clé :

   ```bash
   set -a; . /opt/data/.op.env >/dev/null 2>&1; set +a
   K=$(op read "op://Hermes/<item>/password"); echo "len=${#K}"
   curl -s -H "Authorization: Bearer $K" <base_url>/models \
     | python3 -c "import sys,json;print([m['id'] for m in json.load(sys.stdin)['data'] if '<motif>' in m['id']])"
   unset K
   ```

   La clé d'un fournisseur `providers.<nom>.key_env` n'est pas forcément dans l'environnement du shell (`.env` absent ou vide) ; elle peut n'exister que dans 1Password. Le titre de l'item se trouve par `op item list --vault Hermes` filtré sur le nom, et ses champs par `op item get … --format json` (labels seulement).

2. **Copier les entrées dans un dossier scratch**, jamais sous `/workspace` (le garde-fou refuse un fichier à la racine, et `cd` dans un dépôt ne change pas la cible d'une redirection relative pour lui) :

   ```bash
   mkdir -p /opt/data/cache/scratch/revue && cp <dépôt>/*.md /opt/data/cache/scratch/revue/
   ```

   Y ajouter tout code tiers à vérifier (clone à un commit précis), pour que le relecteur cite `fichier:ligne`.

3. **Écrire la consigne dans un fichier** (`query.md`) avec l'outil d'écriture, puis la passer par `--query-file`. Elle doit contenir :
   - le rôle : « relecteur indépendant et contradicteur », et la langue ;
   - les chemins **absolus** des fichiers à lire ;
   - les contraintes : lecture seule, aucun secret, rien hors du dossier sauf la documentation publique ;
   - les questions à trancher, numérotées ;
   - la forme de sortie : verdict en une ligne, tableau des décisions, erreurs factuelles, au plus 5 corrections.

4. **Lancer avec un jeu d'outils minimal** et chemins absolus :

   ```bash
   cd /opt/data/cache/scratch/revue && timeout 900 hermes chat \
     --provider <fournisseur> -m <modèle> -t file,web --max-turns 60 \
     --oneshot --query-file /opt/data/cache/scratch/revue/query.md \
     > /opt/data/cache/scratch/revue/review.out
   ```

   - `-t file,web` : pas de terminal, donc pas de lecture de secrets ni d'écriture par shell.
   - Durée observée : 4 à 5 minutes. Au-delà de 600 s, l'appel terminal passe en arrière-plan : attendre la notification, ne pas relancer.

5. **Ne pas recopier le verdict tel quel.** Revérifier soi-même chaque point factuel du relecteur (`git rev-parse`, `grep` dans le code, docstring de la bibliothèque standard), puis l'accepter ou le rejeter avec une preuve.

6. **Tracer** dans le dépôt de travail un fichier `REVIEW.md` : modèle, date, durée, verdict cité, et un tableau « point / vérifié par moi / suite donnée ». La sortie brute reste dans le scratch ; supprimer le dossier scratch à la fin.

## Pièges

- Un relecteur peut citer la documentation **en ligne** d'un outil alors que la version installée diffère : vérifier dans le code installé, et noter la divergence de version au lieu de trancher.
- Un modèle « relecteur » ne vaut pas approbation humaine : il éclaire une décision, il ne la prend pas.
