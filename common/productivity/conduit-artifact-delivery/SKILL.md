---
name: conduit-artifact-delivery
description: "Use when delivering a file, page or preview in Conduit."
version: 1.2.0
author: Hermes Agent
license: MIT
platforms: [linux]
metadata:
  hermes:
    tags: [Conduit, Artifacts, Delivery, Pages, Media, Preview, Testing]
    related_skills: [conduit_push:drawing-boards]
---

# Livraison d'artefacts dans Conduit

Source canonique unique (tous profils, via `skills.external_dirs: /opt/data/shared-skills/common`). Ne pas copier dans un profil ni dans une mémoire : y renvoyer.

## Règle

Dans Conduit (iPhone/iPad), Quentin n'a pas accès au disque du serveur. Un livrable doit donc **arriver dans l'app**, pas être décrit.

| Interdit comme seul livrable | Pourquoi |
| --- | --- |
| Chemin local **hors de la racine lisible** (`/opt/data/...`, caches du profil : `cache/scratch`, `image_cache`…) | Conduit masque le chemin (📎 + nom) et la route fichiers répond 403 : « Impossible d'ouvrir ce fichier ». Un chemin sous la racine lisible (`/workspace`) est le seul qui s'ouvre — voir la section suivante |
| `::preview{file="..."}` (directive Hermes Desktop) | Ne rend que sous Desktop ; Conduit l'affiche en `🗂 Page` sans contenu garanti |

## Où doit vivre le fichier livré (vérifié le 10/12/2026)

Conduit ouvre une pièce jointe par les routes fichiers de Hermes (`/api/fs/download`, `read-data-url`, `read-text`). Sur cette installation le tableau de bord est verrouillé sur une racine — `HERMES_DASHBOARD_FILES_ROOT=/workspace` (variable d'environnement de ce serveur ; le défaut du code, sans elle, est `/opt/data`) — et ces routes répondent **403 `Path is outside the managed read boundary`** pour tout fichier hors de `/workspace`. `/api/media` ne sert que des images (415 sinon). Résultat constaté : la pièce jointe s'affiche (📎), l'appui donne **« Impossible d'ouvrir ce fichier »**.

Mesures du 10/12/2026, sur le serveur vivant, authentifié :
`/opt/data/profiles/compagnon/cache/scratch/test-conduit.txt` → 403 sur les trois routes ; la même copie sous `/workspace/_inbox/default/conduit/test-conduit.txt` → 200, `Content-Disposition: attachment; filename="test-conduit.txt"`, SHA-256 identique.

Donc :

| Emplacement du fichier | Ouverture sur l'iPhone |
| --- | --- |
| Sous `/workspace` (`_inbox/<profil>/conduit/`, `_inbox/default/`, un dépôt…) | ✅ |
| Ailleurs (`/opt/data/...`, caches du profil : `cache/scratch`, `image_cache`, `audio_cache`…) | ❌ 403 → « Impossible d'ouvrir ce fichier » |

Le plugin `conduit-media-stage` (brain `.agents/plugins/`, activé sur `compagnon` et `eclaireur`) fait la correction tout seul : au hook `transform_llm_output`, chaque `MEDIA:` hors racine est **copié** dans `<racine>/_inbox/<profil>/conduit/` (SHA-256 vérifié, homonyme → `nom-<sha8>.ext`, rien pour un nom sensible, un fichier absent ou > 200 Mo) et la balise est réécrite vers la copie ; la réponse stockée porte donc le chemin lisible et l'élément reste ouvrable depuis Artifacts. Il ne court-circuite pas `conduit_push` (même hook) : il lui repasse le texte réécrit.

Sans ce plugin (autre profil, autre surface, artefact antérieur), copier soi-même avant d'émettre, et **vérifier la copie** plutôt que se fier au chemin :

```bash
install -D -m 0600 /chemin/source.pdf /workspace/_inbox/<profil>/conduit/source.pdf   # 0600 : le serveur Hermes tourne sous le même uid
cmp /chemin/source.pdf /workspace/_inbox/<profil>/conduit/source.pdf               # octet pour octet
# puis, sur sa propre ligne :
MEDIA:/workspace/_inbox/<profil>/conduit/source.pdf
```

Valider le contenu de la copie avant de livrer (taille > 0, fichier réellement ouvrable) et confirmer que le chemin résout bien sous la racine lisible :

```bash
python3 - <<'EOF'
from pathlib import Path
from os import environ
from pypdf import PdfReader
root = Path(environ['HERMES_DASHBOARD_FILES_ROOT']).resolve()
p = (root/'_inbox/<profil>/conduit/source.pdf').resolve(strict=True)
assert p.is_relative_to(root) and p.stat().st_size > 0 and len(PdfReader(p).pages) == 1
print('livrable valide sous la racine lisible')
EOF
```

Un PNG se valide pareil (`PIL.Image.open(p).size`, `.verify()`) ; un PDF par son nombre de pages. Cela attrape un tronqué, un export vide ou un chemin hors racine avant que Quentin ne le découvre.

Les artefacts livrés **avant** le 10/12/2026 gardent leur chemin `/opt/data` : ils restent illisibles tant qu'ils ne sont pas livrés de nouveau ou déplacés dans `/workspace`.

## Tester l'ouverture sur iPhone

Trois constats distincts, à ne jamais confondre : **présence** (📎 visible / indexé dans Artifacts), **200 côté serveur** (`/api/fs/download`), **ouverture réelle sur l'iPhone**. Les deux premiers ne prouvent pas le troisième.

1. **Comparer deux envois réels** (un qui s'ouvre, un qui échoue) sur : profil, surface, `MEDIA:` tel que *stocké* dans la réponse, chemin, type, route. Lire le chemin stocké, pas celui qu'on a écrit.
2. **Isoler la variable** : mêmes octets, seul le chemin change (copie sous la racine lisible, `cmp` octet pour octet).
3. **Choisir le test selon la question.** Un envoi direct sous la racine vérifie la lecture, pas la réécriture. Ne pas le répéter s'il est déjà validé. Pour le hook, un essai CLI ne valide pas le fil Conduit. En audit, exploiter les traces existantes, y compris les archives, sans nouvel envoi.
4. **Pour un essai automatique autorisé, réaliser un seul envoi réel.** Désigner un seul profil émetteur équipé dans le fil Conduit cible. Créer dans son `cache/scratch` un TXT neutre au nom unique contenant un mot témoin non divulgué. Émettre une seule ligne `MEDIA:` sur la source hors racine, sans copie manuelle ni page de substitution. Le coordinateur ne réexpédie pas la pièce.
5. **Après la réponse, contrôler la destination réelle.** Dans le `state.db` du profil émetteur, ouvrir SQLite en `mode=ro` et cibler `SELECT content FROM messages WHERE session_id=? AND id=? AND role='assistant'`. Extraire la ligne `MEDIA:` isolée. Ne pas déduire le dossier du nom du bot : `sender_profile()` consulte `HERMES_SESSION_PROFILE`, puis `HERMES_HOME`, avec repli sur `default`. Vérifier aussi un éventuel suffixe de collision. Recouper avec la ligne `conduit-media-stage: source -> destination` du journal du même tour, résoudre la destination sous la racine lisible, puis comparer `cmp -- "$source" "$destination"` et `sha256sum -- "$source" "$destination"`. En cas d'écart, diagnostiquer avant de solliciter l'iPhone ou de renvoyer quoi que ce soit.
6. **Ne demander que le geste iOS restant**, une seule fois, depuis le fil convenu : ouvrir la pièce et indiquer le mot lu ou l'erreur exacte. La balise stockée et la copie identique prouvent la réécriture si la trace concorde, pas le rendu, la réception ni l'ouverture sur l'appareil.

## Choisir le canal

| Livrable | Canal | Mécanisme (source : README plugin conduit_push) |
| --- | --- | --- |
| Fichier (PDF, image, xlsx, audio…) | Pièce jointe native | Ligne seule `MEDIA:/chemin/absolu` dans la réponse ; classé « delivered » dans Artifacts |
| Page HTML durable (tracker, rapport, doc revisité) | Pages | outil `conduit_page_publish` (re-publier avec `page_id` = nouvelle version), puis `::page{id="<page_id>"}` sur sa propre ligne |
| Aperçu / synthèse lisible d'un coup d'œil | Carte | `conduit_show` (voir skill `conduit_push:drawing-boards`) ; jamais de données en HTML `::preview` |
| HTML auto-porteur (page locale, export statique) | PJ native, **jamais seul** | `MEDIA:` sur l'HTML **et** sur un aperçu PNG **et** sur un PDF à faire défiler. Quentin ouvre l'aperçu et le PDF sur l'iPhone ; un `index.html` qu'il faut récupérer et ouvrir dans un navigateur ne lui sert à rien |
| Rien de ce qui précède vérifiable | Repli chat | Contenu lisible directement dans la réponse (texte, tableau Markdown, extrait), plus la limite constatée |

Un sous-agent ne peut pas publier une page (`subagent`) : il rend le HTML au chat parent qui publie.

## Vérifier avant d'annoncer « livré »

1. Fichier : il existe (`ls -l`), taille > 0, chemin **absolu**, balise `MEDIA:` seule sur sa ligne, hors bloc de code (sinon non interprétée). **Le chemin est sous `/workspace`** (voir ci-dessus) — vérifiable en une requête : `curl -s -o /dev/null -w '%{http_code}' '<base>/api/fs/download?path=<chemin>&profile=<profil>'` doit répondre `200`, jamais `403`.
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
