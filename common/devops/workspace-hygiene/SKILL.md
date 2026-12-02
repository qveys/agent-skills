---
name: workspace-hygiene
description: Use when writing under /workspace. Zones et garde-fou.
---

# Rangement de /workspace

`/workspace` est partagé par tous les profils. Le plugin `workspace-guard` refuse
(`pre_tool_call`) toute écriture hors zones déclarées — création **et** modification
d'un fichier existant dans un dossier non déclaré, `rm`, `sed -i`, `perl -i` et
redirections comprises. Le message d'erreur indique la bonne destination. Ne jamais
contourner (`WORKSPACE_GUARD=off`).

Référence complète : `/workspace/STRUCTURE.md` (contrat : `/workspace/AGENTS.md`).
Politique machine : `/workspace/.agents/workspace-policy.yaml`.
Code du garde-fou (versionné) : `brain/.agents/plugins/workspace-guard/`.

## Où écrire

| Besoin | Destination |
|---|---|
| Brouillon, essai, script jetable | `/workspace/.tmp/<session>/` (purge 7 j) |
| Travail de projet | dans le dépôt (`brain/`, `trading/`, `my-supervision/`, `veille-techno/`, `provider-observability/`) |
| Vault | worktree dédié (skill `vault-worktree`), jamais le clone principal |
| Livrable pour un autre profil | `/workspace/_inbox/<profil>/` |
| Sauvegarde avant opération risquée | `/workspace/archives/<AAAA-MM-JJ>-<objet>/` |
| Script réutilisable | `tools/` du dépôt concerné, ou `/workspace/.agents/tools/` |

## Interdits

- Nouvelle entrée à la racine de `/workspace` (dossier ou fichier) : se déclare dans
  `workspace-policy.yaml` après accord de Quentin.
- Écrire dans un dossier racine non déclaré, même pour corriger un fichier existant :
  on l'archive dans `archives/` d'abord.
- Le contrat (`AGENTS.md`, `STRUCTURE.md`, la policy) se modifie dans
  `brain/.agents/workspace/`, jamais via le lien `/workspace/...` (protégé).
- `backup-*`, `*-old`, `*_bak`, `copie-*` : une sauvegarde va dans `archives/` avec la date.
- Fichier de travail hors dépôt : il ne sera ni versionné ni sauvegardé.

## Débarrasser la racine

Un fichier laissé à la racine par un travail terminé ailleurs n'est pas un rangement à faire plus tard : tant qu'il est là, il bloque tout nouvel agent et l'audit le signale chaque matin.

1. **Vérifier qu'il est orphelin** : `stat -c %y <fichier>` (dernière écriture) + `ps aux | grep -i <nom>` — si un processus l'utilise encore, attendre ou prendre le relais, ne pas archiver.
2. **Archiver avec un dossier daté** : `mkdir -p /workspace/archives/<AAAA-MM-JJ>-<objet>/ && mv <fichier> /workspace/archives/<AAAA-MM-JJ>-<objet>/`. Contenu différent d'une archive existante pour le même objet → **nouveau dossier daté**, jamais d'écrasement : l'ancien snapshot est la trace de l'état antérieur.
3. **Revérifier** : `ls /workspace | wc -l` doit rendre le nombre d'entrées déclarées dans `STRUCTURE.md`, et l'audit doit sortir 0 **en silence** — l'audit n'imprime que les dérives, donc un code 0 muet est le signal « propre ».

## Pièges du garde-fou (analyse statique de la commande)

Le garde-fou lit le texte de la commande **avant** exécution, sans shell :

- **`$VAR` n'est pas résolu** : `mkdir -p $A` avec `A=/workspace/archives/...` est lu comme `/workspace/$A` → refus. Écrire les chemins sous `/workspace` **en littéral absolu**.
- **`2>&1` est lu comme une redirection vers le fichier `1`**, résolu contre le cwd (`/workspace/1` → refus). Ne pas fusionner stderr dans une commande qui touche `/workspace` : laisser stderr tel quel, ou `2>/dev/null` si on veut le taire.
- Refus → corriger l'écriture de la commande, jamais `WORKSPACE_GUARD=off`.

## Diagnostic

```bash
/opt/hermes/.venv/bin/python /workspace/.agents/tools/workspace-audit.py   # dérives
/workspace/.agents/tools/workspace-guard-deploy.sh status                  # état par profil
```

Mode audit sans blocage (maintenance interactive seulement) : `WORKSPACE_GUARD=audit`
au lancement du process Hermes.
