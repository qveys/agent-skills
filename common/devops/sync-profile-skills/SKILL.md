---
name: sync-profile-skills
description: "Aligner une skill du profil sur sa source workspace."
---

# sync-profile-skills

## Rôle

Dans le runtime Hermes, les skills du vault ne se dupliquent jamais : un **seul symlink de dossier** `/opt/data/shared-skills/common/vault` pointe vers l'unique source du workspace (`/workspace/brain/.agents/skills`). Tous les profils le chargent par `skills.external_dirs` (`/opt/data/shared-skills/common`). Plus de copie, plus de dérive possible. Pour qu'un profil ne voie pas toutes les skills du vault, on les masque dans sa `config.yaml` (`skills.disabled`), on ne multiplie pas les liens. Seules les skills propres au profil (catégories `apple`, `creative`, `research`…) restent des vrais répertoires.

Déclencheurs : l'utilisateur signale qu'une procédure qu'il a déjà corrigée réapparaît, qu'une skill nouvellement publiée n'apparaît pas dans Hermes, ou une skill du crew va être suivie pour une tâche à écriture.

Une copie en retard est plus dangereuse qu'une skill absente : l'agent applique une procédure déjà remplacée, sans aucun signal, et l'utilisateur découvre l'écart en la voyant à l'œuvre.

## Le script du workspace

Quand le dépôt brain est accessible, ne pas comparer skill par skill à la main : `scripts/sync-profile-skills.sh` à la racine du workspace fait la passe complète.

- `check` (mode par défaut) — compare récursivement chaque skill (`SKILL.md`, `references/`, `scripts/`, `templates/`), sortie 1 dès qu'un écart : rapporteur, aucune écriture, utilisable en contrôle.
- `sync` — copie le workspace vers le profil pour ce qui a dérivé, puis revérifie ; sortie 1 seulement si une copie a échoué. Inactif quand le lien partagé `common/vault` est intact : rien n'est copié, une copie locale réelle est seulement signalée `COPIE-LOCALE`.
- Le dossier du profil est détecté (`~/.hermes/profiles/compagnon/skills`, puis `/opt/data/profiles/compagnon/skills`) ; le forcer par `SKILLS_DST` ou par un second argument pour travailler sur une copie jetable.
- Ce qui n'existe que dans le profil est signalé (`RESIDU`, `PROFIL-SEULE`), jamais supprimé ni compté comme une dérive.

Résoudre les chemins réels au lieu de les supposer : racine du workspace par `git rev-parse --show-toplevel`, dossier du profil par détection. Les chemins donnés plus bas sont ceux de l'installation d'origine et varient selon l'environnement.

## Détecter un écart

```bash
./scripts/sync-profile-skills.sh check   # depuis la racine de /workspace/brain
```

Avec les symlinks en place, `check` compare au travers des liens : profil à jour signifie liens intacts. Un lien cassé ou un dossier revenu à l'état de copie réelle est un écart à signaler.

Séparer trois vérifications : version publiée, contenu présent dans le clone et source chargée par le profil. Même empreinte locale ne prouve pas que le clone suit la dernière version distante. Une copie privée identique masque aussi les futures mises à jour.

## Cohérence skill / fiche process

**Règle de lot : modifier une skill du vault, c'est modifier sa fiche process dans le même lot.** La skill vit dans `.agents/skills/` (partagée par tous les profils via `common/vault`). Dans le même lot, modifier la skill, répercuter le changement dans la fiche (worktree vault), actualiser `skill_sha` si l’empreinte du `SKILL.md` a changé, puis intégrer et relancer `check` pour vérifier qu’il ne reste aucun écart. Ce contrôle est opt-in : `check` ne remonte `FICHE-DESALIGNEE` que pour une fiche qui déclare `skill` et `skill_sha` et dont l’empreinte actuelle du `SKILL.md` diffère de la valeur enregistrée dans `skill_sha`. Une modification d’annexe seule ne change pas cette empreinte et ne dispense pas de mettre la fiche à jour.

`check` vérifie aussi que la fiche `06_OUTILS/Process/**/process_<skill>.md` du vault n'est pas restée sur une version antérieure de sa skill. Le test est **opt-in** : il ne porte que sur les fiches qui déclarent, dans leur frontmatter, le nom de la skill et l'empreinte de son `SKILL.md` au moment de l'alignement.

```yaml
---
type: process
skill: daily-review
skill_sha: 5a155d91c10bf51b0b8d4c8803f52c66c798792e   # git hash-object du SKILL.md
---
```

- `FICHE-DESALIGNEE : <skill>` : la skill a bougé depuis l'alignement. Relire la fiche, la mettre à jour, puis reporter la nouvelle empreinte (`git hash-object .agents/skills/<skill>/SKILL.md`) **dans le même commit** que la fiche.
- `FICHE-ORPHELINE : <skill>` : la fiche nomme une skill qui n'existe plus. Corriger le nom ou retirer les deux champs.
- Les fiches sans `skill_sha` ne sont pas examinées : le test ne juge pas le contenu, il empêche seulement une fiche de vieillir en silence après une réforme de sa skill.

Le test ne remplace pas la relecture : une fiche peut porter la bonne empreinte et se contredire quand même. Il ferme le cas vu de l'extérieur : la skill corrigée, la fiche qui applique encore l'ancienne règle.

Comparer les dates de commit ne marche pas ici : `monthly-review` a une fiche du 15/11 déjà à jour du renommage appliqué à la skill le 19/11, donc le test par dates crie au retard à tort. L'empreinte de contenu dit la vérité, la date non.

Pour comprendre ce qui a bougé avant d'écraser :

```bash
diff /workspace/brain/.agents/skills/<nom>/SKILL.md \
     /home/hermes/.hermes/profiles/compagnon/skills/<nom>/SKILL.md
```

## Resynchroniser

Pour les skills du vault, vérifier `realpath /opt/data/shared-skills/common/vault`, la présence du répertoire cible et la source `external` dans `hermes -p <profil> skills list`. Si le lien est cassé, réparer la résolution du dossier partagé après contrôle du montage ; ne pas recopier `SKILL.md` dans le profil. Si un dossier local masque la source, préserver ses différences et suivre la procédure de comparaison ci-dessous. Rendre compte du changement de comportement réellement activé.

### Surveiller les versions publiées sans modifier les clones

1. Dans chacun des deux dépôts, relever `git ls-remote --exit-code origin refs/heads/main`. Utiliser les SHA obtenus, pas `HEAD` ni le cache `origin/main`.
2. Pour chaque skill attendue, comparer `git -C "$BRAIN" rev-parse "$sha_brain:.agents/skills/$nom/SKILL.md"` à `skill_sha` du frontmatter de `git -C "$VAULT" show "$sha_vault:$fiche"`. Vérifier aussi `skill` avec un parseur YAML strict refusant les clés dupliquées. Un contrôle épinglé à un ancien commit peut rester vert après une modification de Brain.
3. Relire les deux références après comparaison. Si elles bougent, recommencer une fois sur la nouvelle paire. Objet indisponible localement, erreur réseau, YAML invalide ou références encore instables : signaler « contrôle impossible », jamais une concordance. Ne pas faire de `fetch` pendant un audit strictement en lecture seule.
4. Tester la détection sur une ancienne version dont le blob diffère réellement, puis sur la paire actuelle. Pour une surveillance récurrente, alerter sur dérive ou contrôle impossible, signaler le retour à la normale et rester silencieux si tout reste conforme.

Quand un écart est découvert en cours de tâche, corriger aussi l'ouverture déjà sautée : une revue ou un tri dont l'étape d'ouverture manquait se reprend, pas se rattrape approximativement au point où on s'est arrêté dans la version périmée.

## Sources de vérité, dans l'ordre

1. `/workspace/brain/.agents/skills/<nom>/SKILL.md` — la référence.
2. `/workspace/brain/Second-Cerveau/06_OUTILS/Process/<domaine>/process_<nom>.md` — la fiche process associée ; si les deux divergent, la skill prime pour l'exécution et la fiche se corrige.
3. La résolution effective par le profil : elle doit aboutir à la source partagée, sans copie privée.

Les copies des autres worktrees (`/workspace/brain/wt/*/.agents/skills/`) sont des instantanés anciens, jamais des références.

## Copies divergentes dans les autres profils

Un dossier réel homonyme peut masquer la source partagée. Comparer son contenu avant de restaurer la résolution par le lien commun, sans créer de lien individuel.

1. Inventorier : pour chaque profil et pour le profil `default` (`/opt/data/skills`), lister les dossiers réels homonymes d'une skill du vault, hachés par `md5sum` face à la source.
2. Avant de remplacer, asserter que le dossier ne contient que `SKILL.md` et que son empreinte est la copie ancienne connue (identique d'un profil à l'autre) : rien d'annexe ni d'unique à perdre. Sinon, regarder le `diff` d'abord.
3. Vérifier d’abord le lien commun `/opt/data/shared-skills/common/vault -> /workspace/brain/.agents/skills` et la déclaration de `shared-skills/common` dans `skills.external_dirs`. Ne retirer aucun accès tant que la source de remplacement n’est pas disponible.
4. Après autorisation pour le profil concerné, déplacer la copie redondante hors des chemins chargés vers une archive vérifiée et réversible. Contrôler que la skill est désormais `external` et active ; sinon restaurer la copie et diagnostiquer la résolution.
5. Limiter ce que voit chaque profil avec `skills.disabled` dans sa `config.yaml` (liste de noms de skills). Règle de départ : un profil garde les skills du vault qu'il avait avant, les autres sont masquées. Sauvegarder la config avant de la modifier, valider le YAML (`ruamel.yaml`, le venv Hermes n'a pas `yaml`), puis relire la liste par `agent.skill_utils.get_disabled_skill_names` avec `HERMES_HOME` du profil.
6. Contrôle continu : le contrôle `check_skills_drift` de Vigie signale copies locales et liens cassés par profil.

## Règles

- Détecter les liens cassés avec `find <skills> -maxdepth 2 -xtype l`, pas avec `os.walk` : un lien pendant y est classé comme fichier et n'apparaît pas dans `dirs`. Un lien dont la cible n'existe pas dans le conteneur courant (autre point de montage du vault) rend la skill invisible sans aucune erreur ; pointer vers le chemin qui résout réellement (`readlink -f`).
- Résoudre `realpath` sur le chemin rendu par `skill_view`. Pour `common/vault`, modifier `.agents/skills/<nom>/` dans un worktree **Brain** et la fiche process dans un worktree **Second-Cerveau** via `vault-worktree.mjs begin`. Ne pas éditer via le lien partagé : il cible le clone principal. Ne pas créer de copie privée, qui masquerait la source externe.
- Après chaque actualisation des branches, comparer `git -C "$BRAIN_WT" rev-parse "HEAD:.agents/skills/$nom/SKILL.md"` au champ `skill_sha` de `git -C "$VAULT_WT" show "HEAD:$fiche"`. Même sans conflit, une fusion automatique peut changer le contenu de la skill. Relire le fond, réaligner la fiche et revérifier les deux commits avant revue.
- Distinguer publication et activation : vérifier les deux SHA distants avec `git ls-remote`, puis la revue et la CI séparément pour chaque tête. Sur Gitea, `GET /api/v1/repos/{owner}/{repo}/commits/{sha}/status` peut renvoyer `statuses: null` : lire `data.get('statuses') or []` et `total_count`. Zéro contrôle ne prouve ni succès ni exécution en cours. Après fusion et synchronisation des clones, exécuter `./scripts/sync-profile-skills.sh check` dans Brain et vérifier la source externe chez chaque profil concerné.
- Comparer les empreintes au début d'une tâche gouvernée par une skill du crew, pas à la fin : une fois les questions posées et les notes écrites, la resynchronisation n'efface pas ce qui a déjà été produit de travers.
- Une skill que le runtime dit manquante alors que son entrée existe dans le dossier du profil est un symlink à cible morte, pas une skill absente : la racine du workspace a bougé. Diagnostiquer par test d'existence du lien, repointer sur la racine courante, relancer `check`, et seulement ensuite reprendre la tâche : lire le `SKILL.md` à la main depuis la source sort la session du contrôle du sync et fait patcher une copie que personne ne resynchronise.
- Avec le lien partagé intact, le script ne recopie plus rien : une skill absente du dossier du profil est servie par le lien, et une copie locale réelle est signalée `COPIE-LOCALE` (à retirer, jamais à resynchroniser par `cp`, ce qui recréerait la duplication). Le mode `sync` n'a plus d'effet sur elles.
- Pour partager une nouvelle skill propriétaire hors vault, conserver une source unique dans `skills/<nom>/` du dépôt partagé. Depuis la racine du worktree isolé, exposer le dossier avec `ln -s "../../skills/$nom" "common/$cat/$nom"` après vérification de l’absence de cible. Versionner ensemble source et lien relatif (mode `120000`). Ne pas copier depuis `default` vers plusieurs emplacements : une copie locale peut masquer le partage.
- Avant revue, rechercher aussi les consignes concurrentes dans les skills locales et leurs références par déclencheur et par action, pas seulement par nom. Faire renvoyer les consignes autorisées à la règle commune et faire recontrôler toute contradiction corrigée.
- Pour une livraison à tous les bots, poursuivre au-delà du brouillon et des tests locaux jusqu’à la publication et à l’activation autorisées. Après synchronisation, lancer un processus Python Hermes distinct par `HERMES_HOME`, profil racine compris. Avec `tools.skills_tool`, contrôler la présence du nom exact dans `skills_list()`, puis décoder `json.loads(skill_view(nom, preprocess=False))`. Exiger `success`, comparer `Path(skill_dir).resolve()` au dossier canonique et `content.strip()` au `SKILL.md` publié sans espaces de bord. Rapporter le nombre vérifié sur le nombre ciblé et les exceptions. La découverte et la lecture ne prouvent pas le déclenchement spontané.
- Le contrôle de dérive de Vigie et le script ne regardent que le premier niveau de `<profil>/skills/` : une copie rangée dans une catégorie locale (`<profil>/skills/<catégorie>/<skill>`) y échappe et masque la skill partagée du même nom. L'inventorier à la main avec `find <profil>/skills -mindepth 2 -maxdepth 3 -name SKILL.md` avant de déclarer le profil propre.
- Ne jamais supprimer une skill du profil pour « nettoyer » : sans elle, la classe de tâche perd son mode d'emploi. Une copie locale d'une skill qui a un équivalent partagé se remplace par ce partage, elle ne se supprime pas à l'aveugle.
- Contrôler tout le dossier de la skill (`references/`, `scripts/`, `templates/`), pas seulement son `SKILL.md` : la comparaison récursive est le seul moyen de voir une référence ou un script resté en arrière.
- Classifier avant de corriger : un fichier présent seulement dans la copie du profil est un résidu, pas un écart. Le signaler et le laisser en place ; le compter comme une dérive rend le `check` bruyant et pousse à supprimer du travail propre au profil.
- Un fichier de la source absent du profil est un cas à part de l'écart : le signaler distinctement (« manque au profil »), car un simple `cp` du fichier suffit là où une dérive de contenu demande qu'on regarde le `diff` avant d'écraser.
- Vérifier après la copie, pas avant : recompter les écarts une fois le `sync` passé, car le compte d'avant ne dit rien de ce qui a échoué en route.
- Tester un script de synchronisation sur une copie jetable de l'arborescence avant de le lancer sur le profil vivant : la copie écrase sans confirmation, et un bug de boucle ne se voit qu'en exécution.
- Sous `set -euo pipefail`, un `grep` ou `grep -v` qui ne conserve aucune ligne sort en code 1 et tue la boucle avant l'action correctrice : terminer ces pipelines par `|| true`.
- Le clone `/opt/data/shared-skills` est lu **depuis le disque** par tous les profils, pas depuis l'historique git : `git merge --ff-only origin/master` y répond « Already up to date » alors que des fichiers modifiés ou non suivis (travail d'un autre agent) masquent les versions fusionnées. Avant de conclure qu'une règle est active, comparer le fichier sur disque au `HEAD` (`git diff HEAD -- <fichier>`). Ne jamais `reset`/`checkout` un clone sale : sauvegarder d'abord (`git diff HEAD > …/tracked.patch`, `tar` des non suivis, sous `/workspace/archives/<date>-<objet>/`), puis publier le travail en cours par PR avec revue indépendante, ou demander à Quentin (publier / remettre sur `master` depuis l'archive).
- Un skill rangé dans `vendor/` du dépôt shared-skills reste invisible pour tous les profils, quel que soit son contenu : `skills.external_dirs` ne liste que `common/`. Exposer le skill en committant un symlink `common/<nom-exposé> -> ../vendor/<source>` (mode `120000`, le harnais `gh-sign-commit` le gère), jamais en copiant dans `common/`, qui recréerait une seconde source à resynchroniser. Le vendor reste la source unique (mise à jour pilotée par `sources.yaml`/`sources.lock.yaml`), `common/` n'est qu'une vitrine. Après fusion, vérifier que le skill est listable (`hermes skills list | grep <nom>`) et que le chemin est bien un lien (`ls -l common/<nom>`, ou mode `120000` dans `git ls-tree`) : un skill qu'on croit publié mais resté dans `vendor/` est invisible sans aucune erreur.

## Quand déléguer

- Modifier le fond d'une skill du crew : passer par la skill de gestion des skills du profil, ou demander à l'utilisateur.
- Douter qu'une skill soit la bonne pour la demande : lister les skills et vérifier les déclencheurs avant d'agir.
