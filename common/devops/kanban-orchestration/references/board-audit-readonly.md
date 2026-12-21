# Audit de boards en lecture seule (SQLite)

But : lister les cartes ouvertes de tous les boards avec leur âge, leur dernier commentaire et la raison d'un blocage, sans rien modifier. `sqlite3` CLI est absent : passer par Python avec `mode=ro`.

## Emplacements

- Board `default` : `<KANBAN_ROOT>/kanban.db`.
- Autres boards : `<KANBAN_ROOT>/kanban/boards/<slug>/kanban.db`.
- Liste des slugs : `hermes kanban boards list` (colonne COUNTS = comptes par statut). Chercher aussi les résidus : `find <KANBAN_ROOT> -maxdepth 4 -name kanban.db`.

## Tables et colonnes utiles (vérifiées)

| Table | Colonnes lues |
|---|---|
| `tasks` | `id`, `title`, `status`, `assignee`, `created_at`, `updated_at`, `model_override`, `provider_override`, `body` |
| `task_comments` | `task_id`, `author`, `body`, `created_at` (epoch secondes) |
| `task_events` | `task_id`, `kind`, `payload` (JSON ; `blocked` porte `reason`, `worker_result` porte `last_output`) |
| `task_links` | `parent_id`, `child_id` |

Une colonne peut manquer selon la version : filtrer avec `pragma table_info(tasks)` avant de la sélectionner.

## Gabarit

```python
import sqlite3, time, json

def db(path):
    c = sqlite3.connect(f"file:{path}?mode=ro", uri=True)
    c.row_factory = sqlite3.Row
    return c

c = db("<KANBAN_ROOT>/kanban/boards/<slug>/kanban.db")
now = time.time()
for t in c.execute("select id,title,status,assignee,updated_at from tasks "
                   "where status not in ('done','archived') order by status, created_at"):
    last = c.execute("select body from task_comments where task_id=? order by rowid desc limit 1", (t["id"],)).fetchone()
    print(t["id"], t["status"], t["assignee"], int((now - (t["updated_at"] or now)) / 86400), "j",
          t["title"][:80], "|", (last[0] if last else "").replace("\n", " ")[:110])

# Motif d'un blocage
r = c.execute("select payload from task_events where task_id=? and kind='blocked' order by rowid desc limit 1", ("t_xxxx",)).fetchone()
print(json.loads(r[0]).get("reason", ""))
```

## Règles

- Écrire le script avec `write_file` sous `/workspace/.tmp/<session>/` puis l'exécuter ; supprimer le dossier ensuite. Un `>=` ou un `2>&1` dans une commande shell est lu par `workspace-guard` comme une redirection.
- Ne conclure sur une carte qu'après lecture de son dernier événement `blocked` / `worker_result`, pas seulement du statut.
- Les `parents` d'une carte racine décomposée sont ses enfants : une racine `todo` attend la fin de tous ; ne pas l'archiver seule sans sa chaîne.
