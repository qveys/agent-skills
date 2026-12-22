---
name: conduit-discussions-pieges
description: Use when creating Conduit Discussions by RPC. Pitfalls.
---

# Création native de Discussions : pièges prouvés (W7, 2026-12)

- Créer via les RPC natifs `session.create` (source `desktop`, `messages` seedés) : un fil vide reste « lazy », sans ligne en base.
- Un processus Python éphémère archive ses fils à la sortie (`atexit` -> `end_reason=tui_shutdown`). Terminer par `os._exit(0)`.
- Le titre est UNIQUE, archivés compris (titles.py `_resolve_title_conflict`). `session.list {title}` ignore les archivés : l'anti-doublon ne les voit pas. Le refus est avalé (debug) : la ligne reste sans titre. Un fil archivé ne se réactive ni ne se recrée : choisir un autre titre.
- Un résultat `uncertain` n'a pas de lien : ne jamais ouvrir un lien non confirmé.
- `projects.create` : `folders` = liste de chaînes, pas de dictionnaires.
- Tests du plugin : `PYTHONPATH=/opt/hermes` requis (hermes_constants).
- Déploiement : `bash /workspace/brain/scripts/plugin-deploy.sh <plugin> status|deploy|remove` ; édite seulement `plugins.enabled` ; un profil sans ce bloc donne le code 3 et reste intact.
- Appel depuis un script (ex. transport Coach) : préférer la fonction `create_discussion(args)` à l'outil (pas de modèle, pas de retry). Dossier à tiret = non importable : `importlib.util.spec_from_file_location` sur `/opt/data/plugins/conduit-discussions/__init__.py`. Le profil du lien vient de HERMES_HOME : sous `/opt/data/profiles/coach` => `profile=coach`.
- Une notification ne mène au nouveau fil que si son `session_id` pointe dessus : créer APRÈS l'envoi ne change pas la cible du clic.
- Tests sans pytest : lanceur maison fournissant `monkeypatch`, `tmp_path` et `pytest.importorskip` (stub), scratch sous /opt/data/cache/scratch (workspace-guard refuse `$TMPDIR` non développé dans /workspace).
- Preuve de bon fonctionnement : création, relecture après 60 s (base, liste, réouverture, projet), second appel = `reused`.
