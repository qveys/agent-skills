---
name: fidelite-redactionnelle
description: Use when testing a rewrite against a personal voice.
version: 1.0.0
author: Hermès
metadata:
  hermes:
    tags: [writing, style, validation]
    related_skills: [thinking-partner, wait-what]
---

# Vérifier la fidélité d’une réécriture

## When to Use

Pour comparer des variantes, tester un référentiel de style ou vérifier qu’une reformulation conserve le sens et la voix de l’auteur.

## Procédure

1. Annoncer le but : vérifier si Quentin aurait pu écrire le texte lui-même. Distinguer ce but du sujet de l’exemple. Si le sujet nécessite une explication, choisir un passage familier du registre visé : pour tester une voix personnelle, préférer une réflexion vécue à une définition technique.
   - Choisir pour le test une note technique ou méthodologique, sans contenu intime ni de tiers : une note sensible sur la vie personnelle ne se soumet pas à la comparaison, même si elle est la plus représentative.
2. Lire l’extrait autorisé et le référentiel de style disponible. Séparer les observations sur la voix des consignes propres à un genre. Ne pas déduire le style d’auteur d’un texte déjà remanié par une IA.
3. Appliquer les deux registres validés par Quentin. Utiliser le référentiel comme guide, sans reproduire mécaniquement des tournures de messagerie.
   - **Réflexions personnelles, journal et bilans** : écrire au « je » naturel. Partir du vécu concret et laisser le cheminement de pensée se dérouler en paragraphes courts, avec les hésitations et les contrastes présents dans la source.
   - **Notes de connaissances (Garden)** : reprendre le vocabulaire et le rythme de Quentin en gardant la neutralité factuelle et les termes techniques précis. Ne pas ajouter de vécu ni d’opinion pour personnaliser le texte.
4. Comparer les affirmations une à une. Préserver faits, fréquence, causalité, degré de certitude, sources et liens. Ne pas transformer une absence d’action en absence d’occasion ni ajouter une habitude à un constat ponctuel. Retirer les détails identifiants inutiles et signaler les coupes.
5. Présenter l’original puis la variante séparée, section par section si le texte est long. Ne pas orienter le choix par une critique préalable. Demander quelle version Quentin aurait écrite, en laissant ouverte la possibilité qu’aucune ne convienne. Ne pas remplacer l’original pendant le test.
6. Consigner la préférence et son registre, sans copier le récit privé dans le suivi. Distinguer le choix constaté des raisons supposées. Une préférence comparative ne valide ni chaque tournure ni une règle générale. Distinguer l’accord sur les registres de l’approbation d’un exemple particulier. Ne demander que la décision encore manquante, sans rouvrir le choix des registres.
   - Sur une note de connaissances, retoucher peu : ne corriger que ce qui gêne la lecture, garder listes et structure, ne pas oraliser. Un resserrage du rythme (phrases plus directes, négation retournée en affirmation) est accepté quand la note reprend les mots de l'auteur ; jamais de « je » ni de vécu ajouté. Un test sur une note ne valide pas de réécriture rétroactive.
   - Consigner dans le référentiel de style (via le worktree du vault, commit puis intégration) le choix constaté, le nombre de notes testées et la limite du test, sans modifier la note testée.
7. Si l’intégration est demandée, vérifier le référentiel et la règle « Ton » dans leur version effectivement utilisée. Suivre le lien depuis la règle et contrôler que le guide accessible contient la distinction validée : un commit en branche de travail ne prouve pas sa publication. Ne pas réécrire les notes existantes sans demande explicite.
8. Cette skill est publiée dans le dépôt partagé de skills (`skills/fidelite-redactionnelle/`) : toute évolution passe par une PR (voir `github`). Y garder des règles générales, jamais un journal de session daté ni une préférence privée de test.
