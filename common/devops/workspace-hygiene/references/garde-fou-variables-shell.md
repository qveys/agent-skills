# Garde-fou /workspace et variables shell

- Le plugin workspace-guard analyse la commande **avant** expansion du shell. Un chemin d'écriture construit avec une variable (`> $A/x.patch`, `mkdir -p $A`, `cp ... $D/`) est lu littéralement comme `/workspace/$A/...` et refusé, même si la variable vaut un chemin autorisé.
- Règle : pour toute écriture sous /workspace (redirection, mkdir, cp, mv, rm, git worktree remove), écrire le **chemin complet littéral** dans la commande. Les variables restent utilisables pour la lecture.
- Le refus ne laisse rien d'écrit : relancer avec les chemins littéraux suffit.
- Archiver avant de retirer un worktree : `git -C <worktree> diff HEAD > /workspace/archives/<AAAA-MM-JJ>-<objet>/<nom>.patch` (chemin littéral), puis `git worktree remove`. Un worktree sans remote `origin` n'a qu'une seule copie : ne jamais le retirer.
