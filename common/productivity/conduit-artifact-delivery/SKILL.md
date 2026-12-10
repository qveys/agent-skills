---
name: conduit-artifact-delivery
description: "Use when a chat on Conduit must deliver a file, page or preview."
version: 1.0.0
author: Hermes Agent
license: MIT
platforms: [linux]
metadata:
  hermes:
    tags: [conduit, artifacts, delivery, pages, media, preview]
    related_skills: [conduit_push:drawing-boards]
---

# Livraison d'artefacts dans Conduit

Source canonique unique (tous profils, via `skills.external_dirs: /opt/data/shared-skills/common`). Ne pas copier dans un profil ni dans une mémoire : y renvoyer.

## Règle

Dans Conduit (iPhone/iPad), Quentin n'a pas accès au disque du serveur. Un livrable doit donc **arriver dans l'app**, pas être décrit.

| Interdit comme seul livrable | Pourquoi |
| --- | --- |
| Chemin local (`/opt/data/...`, `/workspace/...`) | Inaccessible depuis le téléphone ; Conduit masque d'ailleurs les chemins (📎 + nom) |
| `::preview{file="..."}` (directive Hermes Desktop) | Ne rend que sous Desktop ; Conduit l'affiche en `🗂 Page` sans contenu garanti |

## Choisir le canal

| Livrable | Canal | Mécanisme (source : README plugin conduit_push) |
| --- | --- | --- |
| Fichier (PDF, image, xlsx, audio…) | Pièce jointe native | Ligne seule `MEDIA:/chemin/absolu` dans la réponse ; classé « delivered » dans Artifacts |
| Page HTML durable (tracker, rapport, doc revisité) | Pages | outil `conduit_page_publish` (re-publier avec `page_id` = nouvelle version), puis `::page{id="<page_id>"}` sur sa propre ligne |
| Aperçu / synthèse lisible d'un coup d'œil | Carte | `conduit_show` (voir skill `conduit_push:drawing-boards`) ; jamais de données en HTML `::preview` |
| Rien de ce qui précède vérifiable | Repli chat | Contenu lisible directement dans la réponse (texte, tableau Markdown, extrait), plus la limite constatée |

Un sous-agent ne peut pas publier une page (`subagent`) : il rend le HTML au chat parent qui publie.

## Vérifier avant d'annoncer « livré »

1. Fichier : il existe (`ls -l`), taille > 0, chemin **absolu**, balise `MEDIA:` seule sur sa ligne, hors bloc de code (sinon non interprétée).
2. Page : `conduit_page_publish` a renvoyé un `page_id` ; au besoin `conduit_page_list` le retrouve.
3. Carte : la réponse de `conduit_show` n'a pas de `problems` ; n'écrire la ligne `::conduit-board{id=…}` que si l'outil l'a fournie.
4. Surface hors Conduit (Telegram, CLI, Desktop, cron, worker kanban) : le mécanisme peut différer. Ne pas supposer ; vérifier la surface réelle (`conduit_push` chargé sur le profil ? voir plus bas) avant d'affirmer.
5. Livraison **non vérifiable** (outil absent, erreur, surface inconnue) : le dire explicitement (« non confirmé ») et donner le repli lisible dans le chat. Jamais « envoyé » sur la foi d'une intention.

Une tâche kanban (worker sans chat interactif) : joindre le fichier à la carte (`kanban_attach` / `artifacts` à la complétion) et résumer le contenu dans le rapport.

## Publication publique

Aucun hébergement public (lien partagé, bucket, tunnel, gist, page Internet) sans autorisation explicite de Quentin pour cet artefact. Défaut = privé (PJ native, Pages, carte).

## Pièges

- Profil sans plugin `conduit_push` (`archiviste`, `greffier`, etc. : vérifier `ls /opt/data/profiles/<p>/plugins`) : `conduit_page_publish` / `conduit_show` absents → seuls `MEDIA:` (si la passerelle le gère) puis repli chat.
- Un fichier supprimé ou déplacé après envoi apparaît « missing » dans Artifacts : livrer une copie stable, pas un fichier temporaire.
- Limites Pages : 2 Mo par version, 500 pages par profil.
