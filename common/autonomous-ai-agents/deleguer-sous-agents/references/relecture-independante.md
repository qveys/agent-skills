# Relecture indépendante par un sous-agent sur un autre modèle

Cas d'usage : l'utilisateur demande « fais relire par un sous-agent <modèle> pour trancher » une conception, un audit ou un rapport. Il n'y a pas de fan-out Kanban ici : c'est **un seul** relecteur, en lecture seule, lancé en `hermes chat --oneshot`.

## Audits documentaires par lots (Kanban)

1. Figer la base avec `git ls-remote origin HEAD`, confirmer l’objet local avec `git cat-file -t <sha>` et inventorier via `git ls-tree -r --name-only <sha>`. Séparer les notes de branches non intégrées ; ne pas confondre leur absence de la branche principale avec une absence de travail.
2. Pour les sources communes, tenir un registre par SHA-256 du contenu : chemins utilisateurs, plages de lignes LF inclusives, octets, preuves et prochain curseur. Conserver les lignes vides et la dernière ligne même sans LF final. Avant reprise, vérifier l’empreinte et la continuité ; une source modifiée invalide ses anciens repères. Partager la lecture, jamais le verdict. Une empreinte prouve l’identité des octets, pas la fidélité du récit.
3. Contrôler chaque document contre les passages pertinents avant de lire les conclusions du producteur. Séparer fond, pertinence et forme. Vérifier si une attente a reçu une réponse ultérieure, si une heure désigne une consigne ou un événement observé, et si une incertitude est limitée à la source qui la justifie. Ne pas résoudre artificiellement deux dates concurrentes. Pour une daily, distinguer état de la revue et qualité du texte ; une clôture de session ou un horodatage absent ne tranche pas. Recouper le suivi par jour vécu et les compléments ultérieurs.
4. Comparer les ensembles de chemins attendus, jugés, exclus et restant à examiner, vérifier aussi les doublons. Sur un lot corrigé, vérifier `git diff --name-only <base> <livraison>` puis le diff réel contre les sources. Justifier chaque abstention. Garder les réserves distinctes des erreurs démontrées et ne pas les corriger automatiquement.
5. Pour comparer plusieurs corpus, attendre leurs rapports consolidés. Compter une fois par code et document avec dénominateur éligible par corpus. Séparer les erreurs propagées depuis une source commune des occurrences indépendantes. Ne pas attribuer une erreur à un profil sans preuve d’auteur. Produire des exemples anonymisés, des règles préventives et un test par défaut récurrent.

## Recette pour une revue ponctuelle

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

## Quand le sous-agent ou la session CLI ne rend rien

- Les enfants de `delegate_task` utilisent le fournisseur de `delegation:` de la config (pas celui de la session) : une limite de débit (HTTP 429) les fait échouer après plusieurs minutes, sans aucune analyse. Un échec n'est **pas** un verdict : ne pas fusionner, ne pas conclure « rien à signaler ».
- Pour cibler un fournisseur précis (ex. `cliproxyapi-hub` et un modèle d'une autre famille que l'auteur), `hermes chat --provider … -m … --oneshot --query-file` ; `--run-budget` n'y est pas accepté (clé `agent.run_budget_seconds` de la config). Si la session ne rend ni verdict ni erreur claire (« couldn't confirm how this turn ended »), ne pas la relancer à l'identique.
- Repli fiable : un seul appel `POST <base_url>/chat/completions` (clé lue par `op read`, jamais affichée) dont le prompt embarque le **diff complet**, le **résultat réel des tests** déjà exécutés et le contexte de la fonction modifiée. Le relecteur n'a alors aucun accès shell : lui demander de lister ce qu'il n'a pas pu vérifier.
- **Reproduire chaque défaut annoncé par un test rouge avant de corriger** (un relecteur sans shell affirme sans exécuter). Seuls les défauts confirmés justifient du code ; un cas qui se révèle voulu (ex. un fichier retenu qui bloque un merge distant et laisse le cycle en erreur) devient un test qui fige le comportement.
- Après correction, faire relire la **seconde version** par le même relecteur en lui rappelant ses points précédents ; la fusion attend ce second verdict.

## Boucle de relectures : borner et classer

- Une revue ne converge pas d'elle-même : chaque tour trouve des cas limites nouveaux (noms de fichiers, types de changement, formats git). Dans le prompt de chaque tour, imposer le critère bloquant (ex. « CHANGEMENTS REQUIS seulement si un défaut peut faire publier ou perdre des données ; le reste en remarques non bloquantes ») et lister les points du tour précédent pour qu'il vérifie les corrections.
- Corriger la **classe** du défaut, pas le cas cité : relire le code voisin et ajouter les cas frères au même test. Plafonner à environ quatre tours, puis demander à l'utilisateur de trancher plutôt que de boucler.
- Prouver que les tests lient le code : pour chaque garde ajouté, un contrôle par mutation (retirer le garde dans une copie du source, relancer la suite, exiger au moins un test rouge, restaurer et comparer le fichier à l'identique).
- Pour tester l'échec d'une commande git précise sans abîmer le dépôt, mettre dans le `PATH` un faux exécutable `git` qui échoue sur cette sous-commande et délègue le reste au vrai ; vérifier d'abord par une trace que le faux est bien appelé et que le motif de filtrage correspond à la ligne de commande réelle. Le code testé doit relire `process.env` à chaque appel de git : un environnement figé à l'import ignore le `PATH` modifié par le test et le faux n'est jamais atteint.
- Au plafond de tours, présenter les défauts restants en tableau (défaut / réalisme / correction) et trois options chiffrées (corriger puis relire, fusionner en l'état avec limites documentées, laisser en suspens) avec la recommandation en premier. Ne fusionner sans verdict « APPROUVÉ » que sur un accord explicite. Si l'utilisateur choisit de continuer, reproduire d'abord chaque défaut par un test rouge : des cas jugés « très improbables » se sont révélés réels.
- Le script qui envoie le prompt au relecteur le construit souvent en f-string Python : doubler les accolades littérales (`{{sha, big}}`), sinon `NameError` avant tout appel et aucun verdict ne revient. Relire la dernière ligne de la sortie du script, pas seulement « process terminé ».

## Pièges

- Un relecteur peut citer la documentation **en ligne** d'un outil alors que la version installée diffère : vérifier dans le code installé, et noter la divergence de version au lieu de trancher.
- Un modèle « relecteur » ne vaut pas approbation humaine : il éclaire une décision, il ne la prend pas.
