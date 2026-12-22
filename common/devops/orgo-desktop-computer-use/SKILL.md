---
name: orgo-desktop-computer-use
description: "Use when driving ORGO via screen or Playwright. Check both."
version: 1.0.0
author: Hermes Agent
license: MIT
metadata:
  hermes:
    tags: [orgo, computer_use, bureau, capture, chrome, verification-visuelle]
---

# Bureau ORGO via computer_use

« Mon bureau », « le bureau ORGO », « ouvre la page sur ton bureau » = le bureau graphique **Orgo: hermes-agent** (XFCE, 1920x1080), piloté par `computer_use`. Ce n'est pas un `DISPLAY` local ni le navigateur `shop_browser_exec`. Ne pas conclure « bureau vide » sans suivre la procédure ci-dessous.

## When to Use

- Quentin dit « ton bureau », « le bureau ORGO », « ouvre la page sur ton bureau », ou demande de voir un rendu sur un vrai écran.
- `computer_use` renvoie 0 application ou « no window or AX targets » : suivre la procédure, ce n'est pas une panne.

## Chrome et Playwright sur ORGO

Quand Quentin demande de faire passer Playwright par ORGO, conserver Playwright et raccorder le Chrome du bureau. Vérifier le transport disponible et, s’il manque, construire et tester la liaison dans le périmètre autorisé. Ne pas substituer des clics à l’API : `computer_use.backend` choisit le pilote d’écran, pas le navigateur lancé par les scripts. Repérer les appels `chromium.launch`, `connectOverCDP` et les injections `launchBrowser` avant de choisir le point d’intégration. Exclure tout repli local silencieux.

Distinguer preuve de transport, exécution du vrai script, navigation isolée et persistance après redémarrage. Pour le test interconteneurs sans port TCP, suivre `references/playwright-transport.md`.

## Pourquoi les premiers essais échouent

Le backend est `computer_use.backend: orgo_screen` (plugin `/opt/data/plugins/orgo_screen/__init__.py`, relais `/opt/data/.orgo/screen.sock`). Il n'accepte que :

- `capture` avec `mode=vision` (ou `som`, renvoyé en vision), **sans** `app`, `pid`, `window_id` ;
- des entrées en pixels avec `delivery_mode=foreground` ; ni `element`, ni `modifiers`, ni `focus_app`.

Conséquences : `list_apps` et `list_windows` renvoient 0 par construction, `DISPLAY` est vide dans le conteneur, `app=desktop` et `mode=ax` sont refusés (« Use full-screen capture in vision mode »). Rien de tout cela n'indique un bureau cassé.

## Procédure

1. `capture` `mode=vision`, sans autre paramètre. L'analyse vision incluse donne l'état du bureau.
2. Repérer les icônes du dock en bas (vers y=1056) avec `vision_analyze` sur `screenshot_path` : terminal ≈ (888,1056), navigateur ≈ (984,1056). Estimations à quelques pixels près ; reconfirmer à chaque session.
3. `click` avec `coordinate=[x,y]` et `delivery_mode=foreground`. Le résultat est toujours « unverifiable » : `wait` 5 à 6 s puis `capture` avant de rejouer. Ne jamais répéter un clic sans recapture.
4. Chrome s'ouvre sur « New Tab » avec la barre d'adresse active : `type` l'URL suivie de `\n`, toujours `delivery_mode=foreground`, puis `wait` 3 s et `capture`.
5. Un fichier local se charge par `file:///chemin` : le bureau lit le même volume `/opt/data` (vérifié avec une maquette HTML dans `/opt/data/cache/scratch/`).

## Réglages du bureau : jamais à chaud seulement

Un réglage fait en session (xfconf-query, ~/.config/gtk-3.0, fond d'écran, relance de Chrome avec un flag) ne survit PAS au redémarrage du conteneur du bureau (SUPPOSÉ : $HOME de `agent` non persistant, à confirmer). Le fond écrit dans /opt/data/cache/scratch est en plus purgé après 24 h.

- Pour tout changement durable (mode sombre, fond, thème, flags Chrome) : ne pas bricoler à chaud. Passer par le dépôt/l'image du bureau et livrer un prompt à un agent qui a accès au dépôt et à Docker, avec preuve par redémarrage réel.
- Un essai à chaud reste permis pour montrer un rendu, mais annoncer « temporaire, perdu au redémarrage » et noter les valeurs d'origine (ThemeName=Xfce, xfwm4=Default, fond=/usr/share/backgrounds/wallpaper.jpg) avant de toucher.
- Ne jamais coder en dur le nom du moniteur (monitorVNC-0) dans une config durable.

## Pièges

- Desktop arrêté : le plugin relance tout seul (fichier `/opt/data/.orgo/start-request`, jusqu'à 120 s). Attendre, ne pas diagnostiquer avant.
- Erreur persistante « Operation refused or named desktop unavailable » : le relais est côté hôte ORGO, hors de portée de l'agent. Dire quoi vérifier côté hôte, ne rien réinitialiser.
- Traiter `--no-sandbox` comme une perte d’isolation. Vérifier le lanceur effectif et la sandbox avant toute navigation externe. Ne pas désactiver une protection pour faire passer un test ; si l’isolation reste incertaine, limiter la sonde à du contenu fictif local, sans compte ni secret.
- Le dock peut être masqué par la fenêtre Chrome : ouvrir le Terminal par le menu « Applications » (haut gauche, ≈ (60,14)), entrée « Terminal Emulator ». Ce terminal est un autre conteneur que celui de l'agent : lui faire écrire ses sorties dans /opt/data/cache/scratch/ pour les lire.
- Fenêtre Chrome sur la moitié gauche de l'écran : pour voir 390 px de large, réduire le zoom ou utiliser une page responsive plutôt que redimensionner.
- La capture de `shop_browser_exec` (fenêtre de 780 px) est un complément, mais ne remplace pas le bureau quand Quentin demande « ton bureau ».
