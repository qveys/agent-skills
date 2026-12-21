---
name: gitea-stale-lock-recovery
description: "Use when a push to main hits a stale Gitea .lock."
---
# Gitea : verrou périmé sur `main`

## Symptôme
`git push origin main` ou fusion de PR par l'API (HTTP 409) : `cannot lock ref 'refs/heads/main': Unable to create '.../<repo>.git/./refs/heads/main.lock': File exists` (souvent aussi `HEAD.lock`). Les pushes vers d'autres branches passent.

Autre panne à ne pas confondre : push en `HTTP 524` / `PROTOCOL_ERROR` sans message de verrou → voir `references/push-timeout-524.md`.

## Diagnostic (lecture seule)
1. Charger l'accès 1Password : `set -a; . /opt/data/.op.env; set +a` (sinon `op` est muet).
2. Confirmer : `git push origin main` deux fois à 45 s d'écart ; `git ls-remote origin refs/heads/main` ne bouge pas.
3. Écarter les autres causes : `GET /api/v1/repos/<o>/<r>` (permissions.push, archived), `/branches/main` (protected, user_can_push), `/hooks`, `/branch_protections`.
4. Vérifier que le retard est un fast-forward pur : `git rev-list --left-right --count main...origin/main` = `N 0`.

## Contournement réversible (sans force, sans rien renommer)
Le NAS n'est pas monté dans le conteneur : impossible de supprimer les `.lock`. Un fork serveur n'hérite pas des verrous.
1. Sauvegarde : `git push origin main:refs/heads/agent/<profil>/<objet>` (branche, pas main).
2. `POST /api/v1/repos/<o>/<r>/forks` avec `{"name":"<r>-fork-tmp"}` ; attendre ~15 s.
3. `git push https://<hôte>/<o>/<r>-fork-tmp.git main:main`.

Le travail est alors sauvegardé sur la forge, récupérable même si le verrou ne tombe jamais.

## Bascule sur le nom d'origine : STOP, accord de Quentin requis

**Ne pas exécuter les étapes 4 à 6 de sa propre initiative.** Renommer le dépôt canonique casse, pour tout ce qui pointe dessus : les clones existants (`remote` mort), les URL de PR et d'issues, les webhooks et les jobs CI configurés sur l'ancien nom. Le renommage est réversible, mais les références externes ne se réparent pas toutes seules.

Séquence à préparer puis présenter à Quentin avec : le nom de l'ancien dépôt daté, l'inventaire des webhooks et de la CI à repointer, et la liste des clones connus.

4. Renommer l'ancien : `PATCH /repos/<o>/<r>` `{"name":"<r>-lock-<AAAAMMJJ>"}`.
5. Renommer la copie : `PATCH /repos/<o>/<r>-fork-tmp` `{"name":"<r>","private":true}`.
6. Vérifier : `git fetch origin`, `git push origin main` = `Everything up-to-date`, `rev-list` = `0 0`.

Annulation : renommer les deux dépôts à l'envers.

Alternative sans aucun renommage : attendre la libération du verrou côté NAS (redémarrage du service Gitea), ou faire pousser par une personne qui a accès au volume.

## Garde-fous
- Jamais `--force`, jamais `--admin`/bypass. Jamais de suppression de l'ancien dépôt sans accord explicite de Quentin : il reste en l'état jusqu'au nettoyage du NAS (`DELETE /repos/<o>/<r>-lock-<date>`, irréversible).
- Ne jamais afficher la valeur des identifiants lus (`git-credential-op`) : variables shell seulement, comparer par longueur.
- Écarts à signaler : la copie est marquée « fork » ; PR, issues et webhooks restent sur l'ancien dépôt ; le token n'a que `write:repository` (pas `read:issue`, `read:user`).
- Cause réelle non prouvée (SUPPOSÉ : push interrompu) : chercher `*.lock` dans `/volume1/gitea/gitea-repositories/<o>/<r>.git/` côté NAS.
