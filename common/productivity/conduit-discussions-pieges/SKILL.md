---
name: conduit-discussions-pieges
description: Use when creating Conduit Discussions by RPC. Pitfalls.
---

# Création native de Discussions : pièges prouvés

- Créer via les RPC natifs `session.create` (source `desktop`, `messages` seedés) : un fil vide reste « lazy », sans ligne en base.
- Un processus Python éphémère archive ses fils à la sortie (`atexit` -> `end_reason=tui_shutdown`). Terminer par `os._exit(0)`.
- Le titre est UNIQUE, archivés compris (titles.py `_resolve_title_conflict`). `session.list {title}` ignore les archivés : l'anti-doublon ne les voit pas. Le refus est avalé (debug) : la ligne reste sans titre. Un fil archivé ne se réactive ni ne se recrée : choisir un autre titre.
- Norme de titre (22/12/26) : tout titre de Discussion commence par un emoji pertinent au sujet. `conduit_create_discussion` refuse sinon. Les renommages auto (`hermes-auto-titler` via `custom_instructions`, et le patch runtime `0004-title-leading-emoji` du générateur natif) imposent la même forme.
- Un résultat `uncertain` n'a pas de lien : ne jamais ouvrir un lien non confirmé.
- `projects.create` : `folders` = liste de chaînes, pas de dictionnaires.
- Tests du plugin : `PYTHONPATH=/opt/hermes` requis (hermes_constants).
- Déploiement : `bash /workspace/brain/scripts/plugin-deploy.sh <plugin> status|deploy|remove` ; édite seulement `plugins.enabled` ; un profil sans ce bloc donne le code 3 et reste intact.
- Appel depuis un script (ex. transport Coach) : préférer la fonction `create_discussion(args)` à l'outil (pas de modèle, pas de retry). Dossier à tiret = non importable : `importlib.util.spec_from_file_location` sur `/opt/data/plugins/conduit-discussions/__init__.py`. Le profil du lien vient de HERMES_HOME : sous `/opt/data/profiles/coach` => `profile=coach`.
- Tests d'un code qui appelle `create_discussion` : toujours remplacer le chargeur du plugin par un faux (`patch` sur la fonction d'import) dans `setUp`, AVANT le premier test. Un test non neutralisé crée de vraies Discussions dans le profil à chaque envoi simulé et peut bloquer sur le RPC. Contrôle : compter par titre dans `state.db` du profil (lecture seule) avant/après.
- Nettoyage de fils créés par erreur : `session.set_hidden {hidden:true}` puis `session.archive {archived:true}` via `_default_rpc` (script terminé par `os._exit(0)`, `HERMES_HOME` du profil), puis relire `archived`/`hidden` en base. Réversible, ne jamais supprimer.
- Ne pas lancer `pkill -f` sur un motif qui matche la commande shell courante (le runner s'auto-termine) : cibler un PID.
- Appel depuis un processus éphémère sans `os._exit` (il couperait la suite du script) : `atexit.unregister(tui_gateway.server._shutdown_sessions)` après la création évite l'archivage `tui_shutdown` ; non prouvé contre un vrai Hermes, à valider par une création réelle contrôlée.
- Création AVANT envoi + retrait (masquer/archiver) seulement sur refus certain ; résultat ambigu (502, timeout) = garder le fil, aucun retry ; création en échec = repli sur une note dans le Bot Chat (`cron_bot_chat.bot_chat_note`, clé unique), jamais de fil vide.
- Une notification ne mène au nouveau fil que si son `session_id` pointe dessus : créer APRÈS l'envoi ne change pas la cible du clic.
- Tests sans pytest : lanceur maison fournissant `monkeypatch`, `tmp_path` et `pytest.importorskip` (stub), scratch sous /opt/data/cache/scratch (workspace-guard refuse `$TMPDIR` non développé dans /workspace).
- Preuve de bon fonctionnement : création, relecture après 60 s (base, liste, réouverture, projet), second appel = `reused`.
