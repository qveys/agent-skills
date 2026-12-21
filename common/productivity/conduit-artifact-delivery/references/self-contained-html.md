# Artefact HTML autonome généré

Page locale produite par un script (frise, rapport, tableau de bord) puis livrée à Quentin, qui la lit sur iPhone. Le HTML ne se "regarde" pas sur un serveur : il faut un aperçu et une version à faire défiler.

## Régénérer et committer

- La page est un **artefact de build** : régénérer (`python3 build.py`) puis vérifier que la sortie est à jour (`build.py --check`) **avant** de commiter. Un dépôt qui livre une page périmée oblige à reconstruire depuis zéro la prochaine fois.
- Un graphique ou une page générée qui affiche des données externes (JSON, CSV) se teste sur les données réelles : régénérer, recompter les repères attendus, puis comparer ce que rend la page.

## Vérifier avant de livrer

Passe headless unique par largeur, hors ligne, mouvement réduit :

```bash
PLAYWRIGHT_MODULE=<module playwright local> CHROME_BINARY=<chromium local> node tests/browser.cjs
```

À vérifier par largeur (mobile 320 et 390, bureau) :

- tous les repères attendus sont rendus (compter les noeuds, pas seulement "la page charge") ;
- **zéro requête HTTP** (contexte `offline: true` → aucune ressource externe ne doit être demandée) et **zéro erreur console** ;
- la zone scrollable de la page n'a pas de `scrollTop` propre : c'est la **page** qui défile, sinon l'artefact est inutilisable au doigt ;
- un geste tactile réel (touchStart/touchMove/touchEnd via CDP) fait défiler la page et ne reste pas captif d'un cadre.

Valider le fichier livré, pas seulement son chemin :

- PNG : `PIL.Image.open(p).size` puis `.verify()` ;
- PDF : `pypdf` extrait le texte et on vérifie que **chaque titre attendu** est présent (une page unique, pas un export tronqué) ;
- HTML : le compter de repères dans le DOM de la page servie depuis `file://`.

## Livrable

Trois fichiers, jamais le HTML seul :

1. la page autonome ;
2. un aperçu PNG (scroll sur l'élément principal avant capture, sinon l'image montre l'en-tête et rien d'utile) ;
3. un PDF d'une page à faire défiler, avec les contrôles interactifs masqués (`hidden = true`) et une mention remplaçant la légende interactive.

Les trois passent par le même emplacement (voir la section "Où doit vivre le fichier livré" du SKILL.md) et la même validation de chemin.

## Pièges

- **Ne pas bloquer une livraison sur une confirmation visuelle.** Si l'outil d'analyse d'image échoue (providers saturés), les assertions DOM restent la preuve principale : livrer et dire ce qui n'est pas confirmé (ici : l'ouverture réelle sur l'iPhone), pas attendre.
- Un aperçu capture le viewport du navigateur, pas ce que Quentin verra : cadrer d'abord (`scrollIntoView`) puis photographier.
- Les captures et PDF d'export se régénèrent à chaque itération de style : republier l'aperçu après le dernier patch, jamais celui d'avant.
