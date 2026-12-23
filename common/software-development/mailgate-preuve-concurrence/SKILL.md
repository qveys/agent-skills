---
name: mailgate-preuve-concurrence
description: Use when changing mailgate proof or stop locking.
---

# Preuve mailgate et arrêt d'urgence

## Test réel d'un brouillon D13 (boîte test uniquement)

- `Gate.search()` **masque la quarantaine** : son nombre de résultats n'est pas un décompte du dossier. Pour compter, utiliser `mailbox.uids(dossier)` (IMAP brut) et la table `triage` du ledger (répartition des décisions).
- `draft_reply` exige `decision == model`. Par défaut un expéditeur inconnu part en `quarantine` (sauf `unknown_sender = "model"` ou fil connu). `_ensure_triaged` ne trie que les messages **sans décision** : le tri automatique ne reclasse jamais un message déjà classé (seule une autorisation humaine peut faire passer une décision existante à `model` ; exclusions, règles et `noreply` passent avant la décision par défaut). Déclarer donc l'expéditeur (`known_senders`) **avant le premier tri**, avec un `data_dir` neuf, puis vérifier que la décision vaut `model` avant d'appeler `draft_reply`.
- Le workspace-guard refuse un chemin contenant une variable shell non résolue (`$D`) : utiliser des chemins littéraux.
- `op item get <id> --vault <coffre> --fields label=password --reveal` (compte de service : `--vault` obligatoire) ; supprimer le fichier mot de passe après chaque appel.
- Vérifier en lecture seule : flag `\Draft`, un seul `To`, pas de Cc, Message-ID absent de `Sent`. Laisser l'utilisateur supprimer le brouillon dans son client.

## Verrou

- `fcntl.flock` seul ne sérialise **pas** les threads du même processus : combiner `threading.Lock` (par chemin résolu) **et** `flock` sur `.proof.lock`.
- Après `lock.acquire()`, ouvrir le fichier **dans** un `try/finally` qui appelle toujours `lock.release()` — sinon un `open` en échec bloque tout le processus.
- `confirm`, `emergency_stop` et `resume` doivent prendre le **même** verrou preuve avant toute mutation durable.
- Pour un brouillon D13 : préparer hors verrou (pré-tri, lecture, composition) ; n’acquérir le verrou qu’à la réservation durable, juste avant `APPEND`, et revérifier le gel/`proof_stop_epoch` sous verrou. Ne jamais tenir le verrou pendant un scan IMAP de pré-tri.

## Gel / SQLite

- Écrire le fichier d'arrêt **sous** le verrou, avant ou avec la purge des preuves.
- Si SQLite échoue après le gel : laisser le stop actif, journaliser purge différée, et **re-purger dans `resume` avant** de retirer le fichier d'arrêt.
- Couvrir avec un test à deux `Gate` / threads : confirmation engagée vs gel concurrent ; échec simulé de `_invalidate_proofs` ; `open` du lock file qui échoue.

## Rétention et preuve

- Avant de modifier une purge, suivre les filtres de `quarantined` jusqu’à `snapshot` et `current`. Séparer le masquage (`ignored_at`) et l’expiration de la vue (`point_expired`) de la décision humaine : ne pas écrire `handled_at` ni effacer l’expéditeur ou la clé IMAP pour retirer une ligne du point. Sinon une action MCP sans preuve peut invalider une autorisation en cours.
- Tester avec une horloge contrôlée : masquer, ouvrir la preuve juste avant le seuil de rétention, franchir le seuil sans dépasser la durée de la preuve, purger. Vérifier que le détail disparaît, que `current` renvoie le même instantané et que `confirm` réussit. Tester le parcours TOTP web séparément : `confirm` seul ne vérifie pas le code.

## Déploiement preuve web

- `request_proof` / page d'autorisation exigent `approval.enabled`, `cookie_secure`, et `public_url` HTTPS dont l'hôte matche `allowed_hosts` (exemples + README MagicDNS).
- MCP ne renvoie qu'un lien opaque ; seul le serveur d'approbation confirme.
