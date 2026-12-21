---
name: alert-verify
description: Use when verifying a Grafana/Telegram alert is real.
version: 1.0.0
metadata:
  hermes:
    tags: [grafana, prometheus, alerting, my-supervision, verification]
---

# Vérifier une notification d'alerte (my-supervision)

## When to Use

Quentin colle une notification Telegram/Grafana (ou un chiffre de dashboard) et demande si elle est vraie, bien calculée, ou du bruit. Aussi pour qualifier une alerte avant de proposer un changement de seuil.

Répond à 3 questions : **A** la notification est-elle réelle, **B** est-elle bien calculée, **C** reflète-t-elle la machine (hors périmètre : nécessite un accès hôte, que Quentin n'accorde pas par défaut — proposer la commande exacte à lancer sur l'hôte plutôt que demander un shell).

## Accès (lecture seule, prouvé 403 sur toute écriture)

- Compte de service Grafana `sa-1-hermes` (Viewer). Secrets dans 1Password, vault `Hermes` :
  - `Grafana Hermes Token` → champ `credential`
  - `Hermes Cloudflare Service Token` → `username` = Client-Id, `credential` = Client-Secret
- Le service account 1Password exige `--vault Hermes` sur `op item get`.
- Helper : `scripts/gq` (sélectionne `scripts/gq.<profil>.env` selon `HERMES_HOME`, sans repli vers un autre profil) → `scripts/gq.sh`. Les `.env` ne contiennent que des références `op://`.
- Profils : `default` → compte `sa-1-hermes` ; `vigie` → item `Grafana Hermes Token` (le seul qui existe ; `Grafana Vigie Token` n'existe pas, ne pas l'attendre). Utiliser `gq_get` ci-dessous dans Bash : le sous-shell exporte les variables vers `op run` sans laisser l’authentification dans le shell appelant. Utiliser le helper du profil courant et une requête encodée dans `Q`, jamais de secret dans la commande ou la sortie.
- Un profil = un compte de service + son propre `gq.<profil>.env` (audit Grafana distinct, révocation indépendante) ; ne pas réutiliser le jeton d'un autre profil.
- Vérifier les droits Viewer avec les métadonnées autorisées en GET. Ne pas tenter d’écriture pour prouver un refus : si les droits ont changé, la sonde pourrait réussir. Ne jamais déclencher un test d’envoi.

```bash
S=/opt/data/shared-skills/supervision/alert-verify/scripts
G="$S/gq"   # choisit gq.<profil>.env selon HERMES_HOME
gq_get() ( set +x; set -a; source "$HERMES_HOME/.op.env" || exit 1; set +a; exec sh "$G" GET "$1" )
P=/api/datasources/proxy/uid/synology-prometheus/api/v1
# Capturer la réponse localement et extraire uniquement les champs autorisés.
gq_get "$P/query?query=$Q"
```
Dernière ligne de sortie = `HTTP <code>` (retirer avec `sed '$d'`). Ne jamais `op read` / afficher un secret.

## Procédure

1. Trouver la règle : `git fetch -q origin main` puis `git grep -n "<titre>" origin/main -- stack/grafana/provisioning/alerting/` (titre = alertname). Le checkout de `/workspace/Git/my-supervision` peut être en retard de plusieurs dizaines de commits : un `grep` sur le disque rate des règles et dashboards déjà fusionnés, et fait croire à un écart avec Grafana.
2. Gabarit : `stack/grafana/provisioning/alerting/contactpoints.yml` (`nas.telegram.firing`) — emoji = severity, `🕒` = StartsAt local.
3. Logique : `sh stack/tests/test-alert-logic.sh` (promtool, cas dans `stack/tests/alert-logic-cases.yml`).
4. Valeurs réelles : rejouer l'expr de la règle **et ses sous-termes** (ex. numérateur, filtre de volume) en query_range autour de StartsAt (convertir avec `ZoneInfo('Europe/Brussels')` pour respecter l’heure d’hiver et d’été).
5. Croiser avec `activeAt` de `/api/prometheus/grafana/api/v1/alerts` et lire les audits `docs/alerting/`.
6. Verdict en tableau : réel / calcul juste / actionnable, chaque ligne PROUVÉ ou SUPPOSÉ.

## Vérifier la fraîcheur des sauvegardes Dokploy sans ouvrir les données

1. Interroger le proxy Prometheus en GET instantané avec `urllib.parse.urlencode({'query': expr})` et l’expression `{__name__=~"dokploy_backup_(last_success_timestamp_seconds|last_run_success|enabled_count|expected_period_seconds|exporter_last_run_timestamp_seconds)",host="vps-dokploy"}`. Vérifier HTTP 200, statut Prometheus et fraîcheur du collecteur avant d’interpréter les résultats.
2. Rapprocher les séries par identifiant de sauvegarde et hôte, jamais par position. Exiger une valeur unique par tâche pour succès, statut et période, les mêmes ensembles de clés et un effectif égal à `enabled_count`. Si données manquantes, incohérentes ou périmées, conclure « non vérifiable » pour le périmètre concerné, pas « panne » ni « tout est à jour ».
3. Comparer `time.time() - last_success_timestamp_seconds` à la période propre à chaque tâche. Contrôler séparément `last_run_success` : une réussite récente peut précéder un échec. Convertir les valeurs positives avec `ZoneInfo('Europe/Brussels')`, pas les dates de prélèvement des métriques. Restituer uniquement effectifs, dates extrêmes, échecs et retards. Ces métadonnées ne prouvent pas la restaurabilité.

## Prouver la joignabilité d'un hôte : nommer le point de vue

Une alerte « hôte injoignable » ne se qualifie que depuis un point de vue qui **a** la route vers cet hôte. Le conteneur de l'agent n'en est pas un : sans interface tailnet, tout `ping` ou test de port y échoue **toujours**, y compris vers une machine parfaitement saine. Un échec mesuré depuis là ne prouve rien, et la conclusion qu'on en tire (« daemon mort », « nœud expiré ») est fausse — elle devra être retirée devant Quentin, ce qui coûte plus cher que le silence.

Ordre des sources de vérité :

1. `up{job=…}` et `scrape_duration_seconds` dans Prometheus — PROUVÉ, et donne l'instant exact de la rupture.
2. Une commande lancée **sur l'hôte** : le collecteur répond-il en boucle locale ?
3. Une commande lancée **depuis un pair** du réseau qui a une liaison active : l'IP de l'hôte répond-elle ?

Lecture croisée (hôte derrière Tailscale en mode userspace, cas du NAS) :

- boucle locale OK + pair OK → le problème est côté scrapeur (ACL, routes, Prometheus).
- boucle locale OK + pair KO → nœud vu injoignable par ses pairs : clé de nœud expirée, ou transfert userspace cassé. `tailscale ping <hôte>` départage.
- boucle locale KO → le collecteur est mort, indépendamment de tout réseau.

Un durcissement ancien n'est pas la cause d'une rupture datée : un binding loopback committé des semaines plus tôt et qui a fonctionné depuis n'explique rien. Corréler l'instant de rupture (`up` = 0) aux changements de l'hôte (paquet mis à jour, service redémarré, DSM mis à jour), pas au contenu du fichier de configuration.

## Barème de gravité (règles de Quentin)

Une règle se qualifie contre ce barème, pas contre l'intuition : le délai avant dégât fixe la gravité.

- **1 h, irréversible** (perte de données) → critique.
- **24 h, service ou observabilité perdus** → haute.
- **48 h, santé disque** (remplissage, SMART) → moyenne.
- **7 j, supervision dégradée** → basse.

Deux contraintes de bruit, à vérifier avant de proposer un seuil ou un `for` :

- **Un message par jour et par sujet au maximum.** Une anomalie persistante ne se répète pas ; seul le changement d'état se notifie. Une règle qui re-notifie toutes les 30 min est un défaut, pas un réglage.
- **Distinguer `for` de la fenêtre PromQL.** La fenêtre glissante calcule chaque point ; `for` exige une condition vraie aux évaluations successives de la même série. Tester la continuité, les labels, les trous de données et le retour sous le seuil avant de conclure qu’une règle ne peut pas déclencher.

## Pièges

- **DSM n'expose pas les outils Linux attendus.** `ss` est absent → `sudo netstat -ltnp`. `ps w` sans `sudo` ne montre pas les processus root, donc l'absence de `tailscaled` n'est pas une preuve qu'il est mort. `iptables -t nat` répond « No chain/target/match by that name » : la sortie vide signifie que la table n'est pas interrogeable, **jamais** qu'une règle a disparu.
- **`BIND_IP=127.0.0.1` sur les collecteurs du NAS est volontaire**, pas un défaut à corriger : DSM fait tourner Tailscale en userspace (pas d'interface `tailscale0`) et le trafic tailnet entrant est ramené sur la boucle locale. Proposer `0.0.0.0` ou l'IP tailnet dans le `.env` rouvrirait le port sur le LAN et casserait le scrape. Vérifier `collectors/nas/CLAUDE.md` avant de toucher à un binding.

- Un « nouveau » message peut être une ré-émission après un creux bref sous le seuil (ex. pic de trafic qui fait baisser un ratio) : regarder la série, pas seulement l'instant.
- Les règles sans annotation `description` n'envoient aucune valeur : la vérification exige Prometheus.
- Ne jamais conclure « bruit » ni « vrai problème réseau » sur l'instant : remonter 14 j (query_range step 1h) et corréler le début avec les tags/merges (`git log --tags --simplify-by-decoration --format='%ci %d %s'`). Un audit antérieur peut s'être trompé ; les données du jour priment.
- Cas A+B (`stack/tests/alert-logic-cases.yml`) : une `input_series` à valeur unique (`values: '1000'`) crée un échantillon à t=0 ; un `eval_time` à 5m (limite du lookback promtool) renvoie `got nil` même si la logique est correcte. Utiliser `eval_time: 1m` pour une expression instantanée, ou une rampe (`0+100x10`) pour couvrir l'instant.
- Pour le swap VPS, retrouver `vps-swap-high` dans `rules-vps.yml` et `stack/tests/alert-logic-cases.yml`, puis vérifier la règle déployée si accessible. Distinguer occupation, débit de pagination et fraction de RAM disponible sur le même hôte ; l’occupation seule ne prouve ni incident ni absence de pression.
- Un même saut simultané sur plusieurs hôtes au même collecteur = cause déployée par nous, pas le réseau.
- TCP retransmits : ventiler en `TcpExt_TCPTimeouts` / `TCPSynRetrans` / fast retrans, `node_sockstat_TCP_orphan`, ICMP out vs in. TCPTimeouts ≈ RetransSegs + orphelins > 0 + ICMP out = in ⇒ un REJECT local (iptables `-m owner` sans `--syn`) rejette les FIN de sockets orphelines, qui n'ont plus de propriétaire.
- Échec d'un canal de notification (Telegram, Ntfy/webhook) : `grafana_alerting_notifications_failed_total{integration=...}` vs `_total` (un `_total` qui monte sans échec = livraison rétablie), et les logs Grafana dans Loki (`Notify for alerts failed`). `connection refused` = rien n'écoute côté cible (service/daemon tombé), pas un problème de jeton ou de payload. Un canal de secours sans alerte sur ses propres échecs peut rester en panne des jours : le vérifier.
- Profil `vigie` : qualifie les alertes en silence (jamais de notification, Grafana est le seul canal vers Quentin) et écrit un verdict JSONL par alerte dans `/opt/data/profiles/vigie/workspace/alert-verdicts/<AAAA-MM>.jsonl` ; lire ce fichier d'abord quand Quentin transmet une notification.
- Jeton du profil absent (`gq.<profil>.env` manquant) : ne pas emprunter celui d'un autre profil. Si Quentin ouvre Grafana dans le Chromium du bureau du profil, interroger en GET à travers sa session (skill `grafana-dashboard-review`, `scripts/cdp_get.py`).
- Diagnostic lourd (14 j, ventilation, Loki) : déléguer à un sous-agent en lecture seule avec le helper ci-dessus et exiger un rapport PROUVÉ/SUPPOSÉ + commandes hôte pour trancher.
