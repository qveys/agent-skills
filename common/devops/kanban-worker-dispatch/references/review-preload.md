# Préchargement des skills en revue Kanban

1. Dans la base du board ouverte avec `mode=ro`, lire `SELECT id, profile, outcome, started_at, ended_at FROM task_runs WHERE task_id=? ORDER BY id`. Corréler chaque tentative avec `<profil>/logs/managed-worker.log` par heure et session, puis PID du processus enfant si disponible. `Kanban execution unknown; retained by owner` décrit le reçu du client, pas l’exception initiale. Un `ValueError: kanban_skills_unavailable` dans `_run_task_turns` signale un échec avant le premier tour modèle.
2. Pour la version installée, examiner `gateway/session_kanban.py` et comparer les voies des essais réussis et échoués. Quand disponible, utiliser `hermes_cli.kanban_db._retry_status_for_run(conn, task_id, run_id)` sur cette connexion en lecture seule avec `sqlite3.Row`. La voie `review` ajoute `sdlc-review` aux skills de la carte. Tester cette voie même si la production ou une revue documentaire lancée en `ready` réussit. Un titre contenant « revue » ne détermine pas la voie.
3. Dans un processus neuf par profil, renseigner `PROFILE_HOME`, `BOARD`, `TASK` et passer la liste effective en arguments. Exemple pour une revue sans autre skill :

```bash
HERMES_HOME="$PROFILE_HOME" HERMES_KANBAN_BOARD="$BOARD" HERMES_KANBAN_TASK="$TASK" \
PYTHONPATH=/opt/hermes /opt/hermes/.venv/bin/python - sdlc-review <<'PY'
import sys
from agent.skill_commands import build_preloaded_skills_prompt
_, loaded, missing = build_preloaded_skills_prompt(sys.argv[1:], task_id='smoke')
print('chargées:', loaded, 'absentes:', missing)
assert loaded and not missing
PY
```

4. Si le test échoue, contrôler `tools.skills_tool.skill_search_dirs()`, les restrictions d’environnement et de toolset du `SKILL.md`, les skills désactivées et la source officielle de la version installée. Une liste partiellement chargée peut masquer un manque. Ne pas ajouter une skill sans rapport pour contourner le contrôle. Ne pas élargir le chemin de recherche à tout le catalogue pour une seule dépendance.
4 bis. `skill_search_dirs()` ne couvre que le dossier du profil et `skills.external_dirs` : une skill embarquée sous `/opt/hermes/skills/` n'y figure pas, donc la voie `review` échoue pour tout profil. Correctif durable : copier la skill officielle (`cp -aT`, sans écraser, `diff -qr` ensuite) dans le répertoire partagé déjà déclaré en `external_dirs`. Écriture hors `/workspace` : demander l'accord avant. Ne pas simuler la résolution en surchargeant `skill_search_dirs` : cela ne prouve que l'hypothèse, pas l'installation.
5. Après correction autorisée, répéter le test sans substitution de chemins. Exiger ensuite un passage réel en `review` sur un livrable éligible, avec verdict enregistré. Une résolution simulée ne valide ni l’installation ni la reprise. Si le SHA a déjà été refusé, conserver le verdict et suivre `kanban-batch-recovery` plutôt que rejouer cette carte comme test.
