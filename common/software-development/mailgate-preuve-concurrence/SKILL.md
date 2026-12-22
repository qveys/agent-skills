---
name: mailgate-preuve-concurrence
description: Use when changing mailgate proof or stop locking.
---

# Preuve mailgate et arrêt d'urgence

## Verrou

- `fcntl.flock` seul ne sérialise **pas** les threads du même processus : combiner `threading.Lock` (par chemin résolu) **et** `flock` sur `.proof.lock`.
- Après `lock.acquire()`, ouvrir le fichier **dans** un `try/finally` qui appelle toujours `lock.release()` — sinon un `open` en échec bloque tout le processus.
- `confirm`, `emergency_stop` et `resume` doivent prendre le **même** verrou preuve avant toute mutation durable.

## Gel / SQLite

- Écrire le fichier d'arrêt **sous** le verrou, avant ou avec la purge des preuves.
- Si SQLite échoue après le gel : laisser le stop actif, journaliser purge différée, et **re-purger dans `resume` avant** de retirer le fichier d'arrêt.
- Couvrir avec un test à deux `Gate` / threads : confirmation engagée vs gel concurrent ; échec simulé de `_invalidate_proofs` ; `open` du lock file qui échoue.

## Déploiement preuve web

- `request_proof` / page d'autorisation exigent `approval.enabled`, `cookie_secure`, et `public_url` HTTPS dont l'hôte matche `allowed_hosts` (exemples + README MagicDNS).
- MCP ne renvoie qu'un lien opaque ; seul le serveur d'approbation confirme.
