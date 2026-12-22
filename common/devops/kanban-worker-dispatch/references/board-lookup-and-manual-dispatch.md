# Retrouver une carte et relancer un worker

- Un id de tâche (t_...) absent du board par défaut peut vivre sur un autre board : les bases sont dans `/opt/data/kanban/boards/<board>/kanban.db`. Interroger chacune en lecture seule (sqlite `mode=ro`) puis rappeler `kanban_show` avec `board=<slug>`.
- Une carte débloquée (`ready`) peut rester sans worker : le dispatcher ne la prend pas toujours seul. Tester avec `hermes kanban --board <slug> dispatch --dry-run --max 1 --json`, puis sans `--dry-run`. Vérifier ensuite `status=running` et un `worker_pid`/run id dans la base, pas seulement le retour de l'outil.
- Débloquer une carte attendant une réponse humaine : commenter d'abord la décision de l'utilisateur (carte bloquée et carte aval), puis `kanban_unblock`.
- Avant d'archiver ou de déclarer fini : relire le statut des cartes, le résumé du dernier run et le commit publié (main == origin/main).
