# Push Gitea qui échoue en 524 / PROTOCOL_ERROR (pas un verrou)

Gitea est derrière Cloudflare : une requête `git-receive-pack` qui dépasse ~100 s renvoie `HTTP 524` ; un gros envoi peut aussi couper en `curl 92 HTTP/2 PROTOCOL_ERROR`. Les lectures (fetch, API, ls-remote) restent rapides : ne pas conclure « Gitea va bien ».

## Diagnostic (lecture seule, ordre)
1. `git log origin/main..main` + `git rev-list --objects origin/main..main | git cat-file --batch-check='%(objecttype) %(objectsize) %(rest)' | sort -k2 -nr | head` : repérer les gros blobs (zips, médias) dans les commits en attente (souvent des commits de sync automatique).
2. Écarter le réseau : `curl -X POST --data-binary @<8Mo> https://speed.cloudflare.com/__up` et le même vers l'hôte Gitea (un 401/403 suffit) ; si le débit est ~20 Mo/s, le goulot n'est pas le client.
3. Mesurer le serveur : pousser des commits-test de 2/8/16/30 Mo (octets aléatoires, `git add -f`) vers `refs/heads/tmp/push-<n>mb`, chronométrer. Un temps qui croît avec la taille alors que l'envoi réseau dure <1 s = traitement serveur lent (disque NAS / gros packs), pas Cloudflare.
4. Confirmer avec `GIT_TRACE_CURL=1 GIT_TRACE_CURL_NO_DATA=1 git push ...` : l'écart entre `Send header: POST .../git-receive-pack` et le `Recv header: HTTP/2 200` suivant donne le temps serveur.
5. Écarter : `/hooks` vide, dépôt ni archivé ni protégé, `permissions.push` vrai.
6. Nettoyer : supprimer les branches `tmp/*` distantes une par une, retirer le worktree de test.

## Pièges
- Worktree et blobs de test : sous `/workspace/.tmp/<nom>` uniquement ; le garde-fou ne résout pas `$VAR` dans une redirection → écrire via `python3 -c` avec chemin littéral, ou `git -C`. Lancer `git worktree add` seul, pas dans un script composite.
- Si Quentin veut versionner les gros fichiers, ne pas proposer de les ignorer ou retirer de l'historique : la cause est serveur, le correctif aussi.
- Pistes de fond (accès serveur requis) : I/O du NAS pendant un push, logs Gitea, `git gc` du dépôt, push par SSH/LAN sans Cloudflare.
