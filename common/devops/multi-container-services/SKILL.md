---
name: multi-container-services
description: "Deploy loopback services across container boundaries."
version: 1.0.0
author: Hermes Agent
license: MIT
platforms: [linux, macos, windows]
metadata:
  hermes:
    tags: [multi-container, loopback-service, sidecar, health-check, deployment, verification]
    related_skills: [kanban-worker-dispatch, hermes-plugin-env-config]
---

# Services multi-conteneurs

Déployer ou vérifier un service loopback (sidecar, health endpoint, API locale) qui doit être joignable par un autre conteneur via `127.0.0.1`.

## Règle centrale

**Le conteneur qui compte est celui qui fait le proxy, pas celui qui déploie.**

Si la WebUI proxyfie `sidecar.origin` vers `127.0.0.1`, c'est dans le conteneur WebUI que le sidecar doit tourner. Un sidecar lancé dans le conteneur agent est injoignable depuis la WebUI par conception — ça « fonctionne » jusqu'à ce qu'on tente de l'utiliser.

## Checklist de déploiement

1. **Qui proxyfie ?** Identifier quel conteneur résout `sidecar.origin` vers `127.0.0.1`. C'est là que le service doit tourner.
2. **Vérifier le namespace PID.** Un pidfile écrit dans un conteneur ne peut pas tuer un processus dans un autre (PID namespaces distincts). Ne jamais faire confiance à un pidfile issu d'un autre conteneur.
3. **Le script de démarrage doit être spécifique au conteneur cible.** Documenter clairement : « ce script tourne dans `hermes-webui`, pas dans `hermes-agent` ».
4. **Tester le health check depuis le conteneur qui proxyfie.** `curl -s http://127.0.0.1:PORT/health` depuis ce conteneur, pas depuis l'hôte.
5. **Vérifier l'injection réelle.** Pas seulement la validité du manifest — vérifier que les balises sont injectées dans la page servie, que les assets sont servis sous `/extensions/`, que les endpoints API existent (`/api/extensions/status`, `/api/extensions/registry`).
6. **Vérifier le comptage.** Si le sidecar annonce N notes mais le vault en contient M, expliquer l'écart (filtrage, doublons, mesure antérieure).

## Démarrage durable

Le conteneur cible ne supervise pas les extensions. Pour qu'un sidecar survive au redémarrage du conteneur, il faut un mécanisme externe :

- **Cron @reboot** dans le conteneur cible : simple, suffisant pour la plupart des cas.
- **Superviseur système** (systemd, supervisord) : si disponible dans le conteneur.
- **Entrypoint du conteneur** : si on contrôle l'image.

Le script de lancement doit être idempotent (ne démarre que si aucun ne tourne dans ce conteneur) et détecter les pidfiles invalides.

## Déploiement par plateforme externe (panneau type ORGO)

Quand l'utilisateur déploie la pile depuis un panneau web qui construit les images puis exécute `docker compose up` :

1. **Sur la plateforme ORGO, ne jamais coder en dur le nom d'une image construite.** Elle renomme les images (`docker.io/<projet>-<service>`), donc le nom du dépôt composé (`monrepo/monservice:1.0`) n'existe pas sur l'hôté. Un script d'administration lit le nom réel dans les labels du conteneur : `docker ps -a --filter label=com.docker.compose.project=<projet>` `--filter label=com.docker.compose.service=<service> --format '{{.Image}}'`, avec le nom de la plateforme comme repli.
2. **Un service `unhealthy` au premier déploiement est un gate, pas un bug de compose.** Si le service dépend d'un volume à initialiser (config, politique, secrets), il refuse de démarrer et toute la chaîne `depends_on: service_healthy` échoue. Corriger le compose ne change rien ; exécuter la procédure d'initialisation sur l'hôté.
3. **Faire porter le diagnostic par le service lui-même.** Le message d'erreur au démarrage doit nommer la commande exacte à lancer (« volume de politique absent : exécuter <script> init … ») : le journal du panneau devient auto-suffisant, sans devinette côté agent.
4. **Diagnostiquer par les logs du service, pas par le message d'échec de la pile.** « dependency failed to start: X is unhealthy » nomme le service en amont ; la cause est dans `docker logs` de ce service (erreur de config fichier manquant, schéma refusé).
5. **Journal de déploiement identique re-collé : le fix sous-jacent n'a pas été exécuté.** Ne pas re-diagnostiquer : vérifier que l'étape d'initialisation sur l'hôté a bien tourné, puis redéployer.
6. **Les fichiers gérés sur l'hôté (RUNBOOK, scripts d'administration) alignés sur le nom réel de l'image**, sinon la restauration et l'audit visent une image absente.

## Pièges

- **Ne jamais embarquer un conteneur Hermes dans le compose d'un projet.** L'agent d'un projet est un *profil* du Hermes existant de l'hôte (`hermes profile create <nom> --no-alias --no-credentials`), jamais une seconde instance (image `nousresearch/hermes-agent`). Le profil est absorbé par la passerelle multiplexée (même PID dans `profiles/<nom>/gateway.lock`) : c'est voulu. Le service du projet doit alors être joignable depuis le conteneur Hermes, qui n'est pas sur les réseaux du projet et n'atteint pas l'hôte directement ; il atteint le tailnet (`*.ts.net:443`). Ce chemin réseau élargit l'accès : le faire valider.

- **Pidfile inter-conteneurs.** Un `sidecar.pid` écrit dans un conteneur désigne un PID sans rapport dans l'autre. Un script qui tue le pidfile hérité peut tuer un process étranger. Vérifier que le PID correspond à un process Python exécutant le bon script dans ce conteneur, sinon ignorer le pidfile.
- **Détection par port trop agressive.** Après un kill, le kernel garde le port en TIME_WAIT. Un script qui détecte le port occupé et refuse de redémarrer peut être bloqué indéfiniment. Préférer la détection par pidfile valide + vérification que le process est vivant.
- **Health check avec pattern JSON rigide.** `grep -q '"status":"ok"'` échoue sur `{"status": "ok", ...}` (espace après `:`). Utiliser `grep -qE '"status"\s*:\s*"ok"'` pour être tolerant des espaces JSON.
- **Kill d'un pidfile périmé.** Si le pidfile contient un PID mort (crash non nettoyé), le script peut tenter de killer un PID inexistant et continuer comme si tout était bon. Toujours vérifier que le PID est vivant (`kill -0`) avant de considérer le pidfile valide.
- **Tester un script shell qui pilote Docker** avec un faux binaire créé au `tmp_path` : il journalise ses arguments dans un fichier et sort en 1 sur les appels à vérifier (`image inspect`), en 0 ailleurs ; injecté via `env={"PATH": f"{tmp_path}:/usr/bin:/bin"}` et invoqué par son chemin absolu (le garde-fou de /workspace refuse les chemins relatifs des commandes shell).

## Références

- Voir le fichier de référence `references/loopback-service-checklist.md` pour la checklist détaillée et le template de script.
