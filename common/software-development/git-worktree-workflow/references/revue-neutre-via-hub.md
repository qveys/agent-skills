# Revue neutre quand delegate_task échoue (HTTP 429)

Symptôme : `delegate_task` (omniroute/OpenRouter) renvoie 429 après ~10 min, sans analyse. Ne pas relancer en boucle.

Contournement éprouvé : appel direct à l'API du fournisseur `cliproxyapi-hub` (voir `/opt/data/config.yaml`, clé via `CLIPROXY_API_KEY` ou 1Password, jamais affichée), modèle `gpt-6.2-sol` (famille différente de l'assistant), `chat_completions`.
- `hermes chat ... --run-budget` est refusé (« Unsupported gateway CLI options ») ; sans lui la session n'a rien produit. Préférer l'API directe depuis un script `.tmp/`.
- Le relecteur n'a pas de shell : lui envoyer diff + sortie des tests + extraits de code, puis reproduire chaque défaut annoncé par un test rouge avant de corriger.
- Demander un verdict « APPROUVÉ / CHANGEMENTS REQUIS » et ne bloquer que sur : fichier publié ou perdu, dépôt sain bloqué. Remarques de perf ou de message = non bloquantes. Sinon chaque tour trouve un cas plus rare (7 revues sur un seul garde-fou).
- Après N revues sans « APPROUVÉ », s'arrêter et faire trancher Quentin (A : corriger et relire, B : fusionner avec son feu vert explicite, C : laisser la branche) au lieu de boucler. Écrire dans le prompt « ne bloque que sur un défaut atteignable avec une configuration git ordinaire » (performance, message, course avec un autre processus, accès en écriture à la config locale = non bloquant) ; la dérive vers des cas exotiques est le signe qu'il faut arrêter.
- Avant de fusionner sur feu vert : vérifier sur les vrais dépôts chaque hypothèse qui sert à classer un défaut « hors périmètre » (`.gitmodules`, `git config --get-regexp remote`), car l'une d'elles peut être fausse ; regarder si la CI du dépôt couvre vraiment le changement (un workflow filtré par chemins ne le couvre pas : le dire au lieu de parler de « CI verte »).
- Après fusion et feu vert de suppression : `git merge-base --is-ancestor <branche> origin/main`, `git status` vide dans le worktree, puis `git worktree remove`, `git branch -d`, `git push origin --delete <branche>`, et contrôler par `ls-remote`.
- Vérifier chaque garde par mutation (le retirer, constater un test rouge, restaurer le fichier à l'identique).
