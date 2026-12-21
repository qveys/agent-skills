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
| Travail de projet | dans le dépôt : `brain/` ou `Git/<dépôt>/` (`Git/my-supervision/`, `Git/veille-techno/`, …) |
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
3. **Revérifier** : `workspace-audit.py --quiet` doit sortir 0 **en silence** (sans `--quiet`, il imprime un en-tête et « RAS » même quand tout est propre). Ne pas compter `ls /workspace | wc -l` : des zones déclarées peuvent ne pas exister sur disque.

## Pièges du garde-fou (analyse statique de la commande)

Le garde-fou lit le texte de la commande **avant** exécution, sans shell :

- **`$VAR` n'est pas résolu** : `mkdir -p $A` avec `A=/workspace/archives/...` est lu comme `/workspace/$A` → refus. Écrire les chemins sous `/workspace` **en littéral absolu**.
- **Toute redirection de stderr dans une commande qui écrit est refusée** : le `2` de `2>&1` ou de `2>/dev/null` est lu comme un argument chemin (`/workspace/1`, `/workspace/2` → refus sur `mkdir`, `touch`, `tee`, `rm`…). Ne pas rediriger stderr dans une commande d'écriture ; la passer seule, et ne rediriger que les lectures (`ls`, `stat`).
- **`mv`/`cp … 2>/dev/null` passe, mais à tort** : seul le dernier argument est contrôlé, donc la vraie destination échappe au contrôle. Ne jamais s'en servir comme contournement.
- **Un `cd <dépôt> && … >> fichier` relatif est lu depuis la racine** : la cible devient `/workspace/<fichier>` → refus, même si le `cd` mène à un worktree autorisé. Passer des chemins absolus (ou ajouter au fichier par un petit script Python à chemin absolu) plutôt que de compter sur le répertoire courant.
- Refus → corriger l'écriture de la commande, jamais `WORKSPACE_GUARD=off`.
- **Un heredoc n'est pas analysé comme une suite de commandes — mais ses `>` le sont.** Le garde-fou saute le corps jusqu'au terminateur (`_split_lines`, `guard.py` l. 197-201) : `mkdir /workspace/x` écrit dans un heredoc ne déclenche rien. En revanche les redirections sont cherchées sur le texte **brut** (l. 340-343), corps compris : `echo > /workspace/x` dans un heredoc est refusé, et un simple `if a >= b:` produit un refus sur `/workspace/=` (le `>` est lu comme une redirection vers `=`). Écrire le script avec `write_file` dans une zone autorisée, puis l'exécuter par son chemin absolu. Même piège hors heredoc : un `grep -E "==|>="` ou `awk '$1>=2'` dans une commande ordinaire est lu comme une redirection vers `/workspace/=` ; mettre ces motifs dans un petit script `.py` sous `/workspace/.tmp/<session>/`, à supprimer ensuite.
- **Dépôt déplacé sous `Git/` → chercher les chemins en dur dans son code**, pas seulement dans les wrappers cron. Un chemin par défaut resté sur l'ancien emplacement (base SQLite, dossier `data/`) recrée silencieusement l'ancien dossier à la racine, et le programme y travaille sur des données vides. `grep -rn '/workspace/<ancien>' <dépôt>` puis remplacer par un chemin calculé depuis `__file__` / `dirname "$0"`.

## Diagnostic

```bash
/opt/hermes/.venv/bin/python /workspace/.agents/tools/workspace-audit.py   # dérives
/workspace/.agents/tools/workspace-guard-deploy.sh status                  # état par profil
```

Mode audit sans blocage (maintenance interactive seulement) : `WORKSPACE_GUARD=audit`
au lancement du process Hermes.
