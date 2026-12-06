---
name: orgo-desktop-computer-use
description: "Use when showing a page on the ORGO desktop. Vision capture."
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

## Pièges

- Desktop arrêté : le plugin relance tout seul (fichier `/opt/data/.orgo/start-request`, jusqu'à 120 s). Attendre, ne pas diagnostiquer avant.
- Erreur persistante « Operation refused or named desktop unavailable » : le relais est côté hôte ORGO, hors de portée de l'agent. Dire quoi vérifier côté hôte, ne rien réinitialiser.
- Bandeau Chrome « --no-sandbox » : bénin.
- Fenêtre Chrome sur la moitié gauche de l'écran : pour voir 390 px de large, réduire le zoom ou utiliser une page responsive plutôt que redimensionner.
- La capture de `shop_browser_exec` (fenêtre de 780 px) est un complément, mais ne remplace pas le bureau quand Quentin demande « ton bureau ».
