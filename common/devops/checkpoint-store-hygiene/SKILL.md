---
name: checkpoint-store-hygiene
description: Use when a checkpoint store balloons. Diagnose nesting.
version: 1.0.0
author: Hermes Agent
license: MIT
metadata:
  hermes:
    tags: [checkpoint, disk, hermes, diagnosis]
    related_skills: [vigie-healthcheck, workspace-hygiene]
---

# Hygiène du store de checkpoints Hermes

## When to Use

- Un store de checkpoints dépasse le seuil de `vigie-check.py`, ou le disque se
  remplit sans explication.
- `hermes-prune-report`/`checkpoints prune` ne libère rien malgré un store
  énorme.
- Un snapshot de checkpoint pèse plus que le projet qu'il est censé couvrir.

Un store de checkpoints qui grossit n'a presque jamais « trop d'historique » :
il photographie **autre chose que du contenu de projet**. Diagnostiquer avant
de purger — purger ne libère rien quand la cause est la récursion (mesuré :
0 projet éligible à la purge dans deux stores de 626 et 802 Mo).

## 1. Mesurer la composition, pas la taille

Le store est un dépôt git unique (un pack partagé) : raisonner en dossiers par
projet ne dit rien. Ce qui compte, c'est ce que contient l'arbre de chaque ref.

```bash
cd /opt/data/checkpoints/store   # ou /opt/data/profiles/<nom>/checkpoints/store
for r in $(git for-each-ref --format='%(refname)' refs/hermes); do
  pid=${r##*/}
  n=$(git ls-tree -r --long $r | awk '{s+=$4} END {printf "%.0f", s/1024/1024}')
  wd=$(python3 -c "import json;print(json.load(open('projects/$pid.json'))['workdir'])")
  echo "$n Mo  $wd"
done | sort -rn | head
```

Puis, sur le plus gros, la répartition par préfixe — c'est là que le coupable
apparaît :

```bash
git ls-tree -r --long refs/hermes/<pid> \
  | awk '{split($5,a,"/"); s[a[1]"/"a[2]]+=$4} END {for(k in s) printf "%8.1f Mo  %s\n", s[k]/1048576, k}' \
  | sort -rn | head
```

Si `checkpoints/store` domine (> 50 %), c'est la récursion. Cas réels relevés :
610 Mo de store dans un snapshot de 626 Mo (`workdir=/opt/data/profiles/portier`),
517 Mo dans un snapshot de 802 Mo (`workdir=/opt/data/profiles/compagnon`). Un
agent lancé depuis un home de profil photographie le store de ce profil.

## 2. Pourquoi ça ne se referme pas seul

`_store_pathspecs` (`agent/checkpoints/manager.py`) exclut le store **en cours
d'écriture** seulement — jamais celui d'un autre profil, qui est un dossier
ordinaire du point de vue de `git add -A`. `DEFAULT_EXCLUDES` ne contient aucune
règle pour `checkpoints/store/`.

## 3. Corriger sans root

`/opt/hermes` appartient à root et il n'y a ni `sudo`, ni socket Docker, ni
`patch(1)` dans le conteneur : on ne peut pas toucher `DEFAULT_EXCLUDES`.

Deux couches indépendantes, dans **la config locale du store** (que Hermes ne
neutralise pas — il met `GIT_CONFIG_GLOBAL=/dev/null`, pas `--local`) :

1. **`core.excludesFile` → `store/info/hermes-extra-excludes`.** C'est la couche
   durable : Hermes réécrit `info/exclude` depuis `DEFAULT_EXCLUDES` à chaque
   init, mais ne touche jamais `core.excludesFile`. C'est elle qui tient quand le
   verrou ci-dessous cède.
2. **La règle dans `store/info/exclude`, verrouillée `0444`.** L'écriture qu'Hermes
   tente échoue sur un `OSError` volontairement avalé en `logger.debug`. Couvre le
   cas où quelqu'un remet la config locale à zéro.

```bash
/opt/data/bin/nested-store-guard.py apply    # deux couches, idempotent
/opt/data/bin/nested-store-guard.py check    # code 1 si une couche manque
/opt/data/bin/nested-store-guard.py revert   # rend la main à Hermes
```

Le script balaie `/opt/data` **et** `profiles/*` : c'est la leçon de
`hermes_root()` dans `skill-shadow-audit.py` — un outil lancé depuis un profil
ne voit que sa propre arborescence.

Il exclut aussi `cache/scratch/` : c'est le TMPDIR du profil, purgé à 24 h, donc
jamais du contenu de projet — mais photographié quand même : sur `compagnon`,
un snapshot de 3 138 fichiers / 378 Mo, dont 134 Mo sous `cache/media` et 9 Mo de
`cache/all_messages.json`.

**Vérifier par un vrai checkpoint, pas par la règle.** Créer un dossier avec un
faux `checkpoints/store/objects/pack.bin` de 300 Ko + un `src/app.py`, appeler
`CheckpointManager()._take(...)`, puis `git ls-tree` : `src/app.py` doit être
là, le pack absent. Le test décisif est de **lever le verrou et d'écraser
`info/exclude`** avant de prendre le snapshot : si le pack reste dehors, c'est
`core.excludesFile` qui travaille, pas le `chmod`.

> ⚠️ **Ce test ne se fait que sur un store jetable.** Sur un store de production,
> si `core.excludesFile` ne prenait pas (git ancien, chemin erroné), le snapshot
> photographierait le store et créerait exactement la récursion qu'on veut
> éviter. Construire le store de test dans `/opt/data/cache/scratch/` et le
> supprimer après.

## 4. Récupérer l'espace déjà perdu

Le garde-fou empêche la récidive, il ne défait rien.

```bash
/opt/data/bin/reclaim-nested-store.py           # simulation
/opt/data/bin/reclaim-nested-store.py --apply   # réécrit + git gc
```

Il réécrit l'arbre des snapshots concernés **sans `checkpoints/`** (le vrai
contenu — config, skills — est conservé), puis compacte. Rendu mesuré :
1 263 Mo → 300 Mo sur deux stores, disque 78 % → 77 %.

**Irréversible** (les commits d'origine disparaissent). Vérifier avant :
aucun agent actif, aucun `*.lock` de store. Vérifier après : `git fsck` sans
erreur, et un rollback réel (modifier un fichier après le checkpoint, puis
relire le blob — il doit porter l'ancien contenu).

## 5. Surveiller la protection elle-même

Une mise à jour d'image, un store recréé ou un `chmod` manuel effacent la règle
en silence. `check_nested_store` dans `vigie-check.py` (clé
`checkpoints:imbrique:<profil>`) lit l'état réel des stores. Test :
`nested-store-guard.py revert` → le contrôle doit alerter ; `apply` → silence.

## Pièges

- Ne pas confondre **volume** et **défaut** : après correction, un store de
  358 Mo est légitime (médias du scratch). Un seuil de taille qui alerte sur du
  travail normal fabrique du bruit et masque le vrai signal.
- **Un snapshot peut être la seule copie de son contenu.** Avant de le supprimer
  ou de le réécrire, chercher les fichiers ailleurs, par couple (nom, taille) :
  sur `compagnon`, le snapshot de `cache/scratch` contenait 3 138 fichiers, et
  **1 766 d'entre eux (178 Mo) n'existaient nulle part hors du store**. Le
  scratch avait été purgé. « C'est du TMPDIR donc c'est jetable » est faux après
  coup.
- L'espace est partagé entre snapshots : `du` sur le store ≠ somme des arbres.
- Un `git gc` dans un store écrit par un agent concurrent peut corrompre :
  vérifier `ps` et les verrous avant `--apply`.
- Le rollback des snapshots réécrits fonctionne (commit unique au même contenu
  utile) : le prouver, ne pas le supposer.
