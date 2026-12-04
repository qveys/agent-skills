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
- Profils : `default` → compte `sa-1-hermes` ; `vigie` → item `Grafana Hermes Token` (le seul qui existe ; `Grafana Vigie Token` n'existe pas, ne pas l'attendre). Accès `op` du profil : sourcer `$HERMES_HOME/.op.env` (OP_SERVICE_ACCOUNT_TOKEN) avant tout `op`, sinon « No accounts configured » faussement.
- Un profil = un compte de service + son propre `gq.<profil>.env` (audit Grafana distinct, révocation indépendante) ; ne pas réutiliser le jeton d'un autre profil.
- Toute nouvelle prise d'accès : prouver le moindre privilège devant Quentin (lecture `200`, tentatives d'écriture folders/dashboards/alert-rules → `403`) avant de s'en servir. Ne jamais appeler un endpoint qui écrit ou envoie (ex. test de contact point).

```bash
S=/opt/data/shared-skills/supervision/alert-verify/scripts
G="$S/gq"   # choisit gq.<profil>.env selon HERMES_HOME
$G GET /api/user                      # identité
$G GET '/api/prometheus/grafana/api/v1/alerts'   # états + activeAt
P=/api/datasources/proxy/uid/synology-prometheus/api/v1
$G GET "$P/query_range?query=<urlencoded>&start=<unix>&end=<unix>&step=300"
```
Dernière ligne de sortie = `HTTP <code>` (retirer avec `sed '$d'`). Ne jamais `op read` / afficher un secret.

## Procédure

1. Trouver la règle : `grep -rn "<titre>" stack/grafana/provisioning/alerting/` (titre = alertname).
2. Gabarit : `stack/grafana/provisioning/alerting/contactpoints.yml` (`nas.telegram.firing`) — emoji = severity, `🕒` = StartsAt local.
3. Logique : `sh stack/tests/test-alert-logic.sh` (promtool, cas dans `stack/tests/alert-logic-cases.yml`).
4. Valeurs réelles : rejouer l'expr de la règle **et ses sous-termes** (ex. numérateur, filtre de volume) en query_range autour de StartsAt (heures CEST = UTC+2).
5. Croiser avec `activeAt` de `/api/prometheus/grafana/api/v1/alerts` et lire les audits `docs/alerting/`.
6. Verdict en tableau : réel / calcul juste / actionnable, chaque ligne PROUVÉ ou SUPPOSÉ.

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
- **`for` ≤ fenêtre d'interrogation de la règle.** Un `for` plus long que le lookback ne déclenchera jamais : la série repart de zéro entre deux évaluations et la condition n'est jamais continue sur la durée exigée. Allonger un `for` « pour réduire le bruit » sur une fenêtre courte crée une règle morte.

## Pièges

- **DSM n'expose pas les outils Linux attendus.** `ss` est absent → `sudo netstat -ltnp`. `ps w` sans `sudo` ne montre pas les processus root, donc l'absence de `tailscaled` n'est pas une preuve qu'il est mort. `iptables -t nat` répond « No chain/target/match by that name » : la sortie vide signifie que la table n'est pas interrogeable, **jamais** qu'une règle a disparu.
- **`BIND_IP=127.0.0.1` sur les collecteurs du NAS est volontaire**, pas un défaut à corriger : DSM fait tourner Tailscale en userspace (pas d'interface `tailscale0`) et le trafic tailnet entrant est ramené sur la boucle locale. Proposer `0.0.0.0` ou l'IP tailnet dans le `.env` rouvrirait le port sur le LAN et casserait le scrape. Vérifier `collectors/nas/CLAUDE.md` avant de toucher à un binding.

- Un « nouveau » message peut être une ré-émission après un creux bref sous le seuil (ex. pic de trafic qui fait baisser un ratio) : regarder la série, pas seulement l'instant.
- Les règles sans annotation `description` n'envoient aucune valeur : la vérification exige Prometheus.
- Ne jamais conclure « bruit » ni « vrai problème réseau » sur l'instant : remonter 14 j (query_range step 1h) et corréler le début avec les tags/merges (`git log --tags --simplify-by-decoration --format='%ci %d %s'`). Un audit antérieur peut s'être trompé ; les données du jour priment.
- Cas A+B (`stack/tests/alert-logic-cases.yml`) : une `input_series` à valeur unique (`values: '1000'`) crée un échantillon à t=0 ; un `eval_time` à 5m (limite du lookback promtool) renvoie `got nil` même si la logique est correcte. Utiliser `eval_time: 1m` pour une expression instantanée, ou une rampe (`0+100x10`) pour couvrir l'instant.
- La règle VPS swap est composée depuis 30/10 : `VPS : swap >75 % et RAM >85 %` (pression réelle exigée). Un taux de swap plein seul = résidu inoffensif, pas une alerte ; croiser avec MemAvailable avant de qualifier un bruit.
- Un même saut simultané sur plusieurs hôtes au même collecteur = cause déployée par nous, pas le réseau.
- TCP retransmits : ventiler en `TcpExt_TCPTimeouts` / `TCPSynRetrans` / fast retrans, `node_sockstat_TCP_orphan`, ICMP out vs in. TCPTimeouts ≈ RetransSegs + orphelins > 0 + ICMP out = in ⇒ un REJECT local (iptables `-m owner` sans `--syn`) rejette les FIN de sockets orphelines, qui n'ont plus de propriétaire.
- Échec d'un canal de notification (Telegram, Ntfy/webhook) : `grafana_alerting_notifications_failed_total{integration=...}` vs `_total` (un `_total` qui monte sans échec = livraison rétablie), et les logs Grafana dans Loki (`Notify for alerts failed`). `connection refused` = rien n'écoute côté cible (service/daemon tombé), pas un problème de jeton ou de payload. Un canal de secours sans alerte sur ses propres échecs peut rester en panne des jours : le vérifier.
- Profil `vigie` : qualifie les alertes en silence (jamais de notification, Grafana est le seul canal vers Quentin) et écrit un verdict JSONL par alerte dans `/opt/data/profiles/vigie/workspace/alert-verdicts/<AAAA-MM>.jsonl` ; lire ce fichier d'abord quand Quentin transmet une notification.
- Jeton du profil absent (`gq.<profil>.env` manquant) : ne pas emprunter celui d'un autre profil. Si Quentin ouvre Grafana dans le Chromium du bureau du profil, interroger en GET à travers sa session (skill `grafana-dashboard-review`, `scripts/cdp_get.py`).
- Diagnostic lourd (14 j, ventilation, Loki) : déléguer à un sous-agent en lecture seule avec le helper ci-dessus et exiger un rapport PROUVÉ/SUPPOSÉ + commandes hôte pour trancher.
