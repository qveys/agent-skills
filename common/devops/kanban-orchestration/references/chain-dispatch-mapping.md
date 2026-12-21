# Dispatch en chaîne — schéma du mapping et procédure de reprise

## Schéma canonique du mapping (Chaîne 3 tiers : Lecteur → Réviseur → Stratège)

Quand un orchestrateur dispatche un lot où chaque source suit une chaîne multi-tiers avec gates d'audit (`lecteur` → `reviseur` → `stratege` → `audit` → `consolidation`), il exporte un artefact complet dans `out/_stray/<timestamp>/` :

```json
{
  "timestamp": "20260926-080117",
  "unique_sources_count": 156,
  "reader_tasks_count": 156,
  "reviewer_tasks_count": 156,
  "strategist_tasks_count": 156,
  "audit_reader_task_id": "t_e7b9dd41",
  "audit_strategist_task_id": "t_5216afac",
  "consolidation_task_id": "t_99e7fddd",
  "corpus_report_task_id": "t_82aa7b6a",
  "sources": [
    {
      "sha256": "b2fa19d4... (64 hex)",
      "filename": "20230806-comment-ouvrir-un-trade-sur-mt4-...txt",
      "duplicates": [],
      "reader_task_id": "t_08a4896b",
      "reviewer_task_id": "t_939c615d",
      "strategist_task_id": "t_be716733",
      "audit_reader_task_id": "t_e7b9dd41",
      "audit_strategist_task_id": "t_5216afac",
      "consolidation_task_id": "t_99e7fddd",
      "corpus_report_task_id": "t_82aa7b6a"
    }
  ]
}
```

Conventions :
- **Indexé par hash canonique** (64 hex), pas par filename — les doublons par nom de fichier sont fréquents et le hash tranche.
- **Tableau sous clé `"sources"`**, avec métadonnées globales de campagne (IDs des gates d'audit et de consolidation).
- **Toujours horodater le répertoire** : `out/_stray/<YYYYMMDD-HHMMSS>/corpus_pass2_kanban_map.json`.
- **Création en lot rapide** : utiliser `/opt/hermes/.venv/bin/python` et importer `hermes_cli.kanban_db` (`create_task`, `link_tasks`, `recompute_ready`) pour instancier des centaines de cartes atomiquement sans dizaines d'allers-retours séquentiels.

## Détection de doublons après dispatch

```python
from collections import defaultdict
groups = defaultdict(list)
for entry in mapping:
    groups[entry["sha256"]].append(entry)
collisions = {h: entries for h, entries in groups.items() if len(entries) > 1}
if collisions:
    # deux cartes ou plus traitent le même livre — investiguer avant de relancer
```

Une collision valide (deux paths équivalents dans l'inventaire qui résolvent au même hash) → on garde la carte de reader la plus avancée (statut `done`) et on archive l'autre. Une collision invalide (même hash déclaré, deux fichiers PDF distincts) → fiche inventaire à corriger.

## Procédure de reprise depuis l'artefact

Si le board est reconstruit ou si la chaîne se casse au milieu, l'artefact permet de rejouer la suite sans recalculer :

1. Charger `_dispatch_history_<date>.json`.
2. Pour chaque entrée où `strat_task_id is None` et `already_done == false` : créer la carte `stratege` enfant du reader avec `parents=[entry["reader_task_id"]]` et `priority = priority_base - len(done)`.
3. Pour chaque entrée avec collision : choisir la carte reader canonique (statut `done` ou hash du body == entry.sha256), archiver les autres avec `kanban_complete(summary="doublon de <canonique>")`.

## Relecture par segments et reprise bloquée

1. Construire un registre durable dans la zone de sortie autorisée : identifiant stable de fiche, version, sources et empreintes, plages à lire, preuves, cartes et verdict. Indexer aussi les sources partagées vers leurs fiches. Réutiliser la lecture d’une source inchangée, pas le verdict d’une autre fiche.
2. Pour une source trop longue, découper par plages contiguës de messages ou de lignes. Vérifier la première et la dernière borne, l’absence de trou et de doublon. Faire dépendre le verdict de tous ses segments et la consolidation de tous les verdicts. Un précontrôle automatique ne remplace pas la lecture.
3. En reprise, comparer les identifiants de l’inventaire avec les lignes de verdict effectives, pas les simples mentions du rapport. Isoler les doublons, les fiches modifiées et les identifiants inconnus. Reprendre uniquement le reste en conservant les preuves valides.
4. Si la suite attend la clôture du rapport qu’elle doit compléter, relire les deux cartes avec `kanban_show`, leurs liens, les livrables et les processus actifs. Vérifier que la suite est autonome et ne contourne aucune validation. La cadrer par commentaire avant de retirer uniquement le lien inversé : `hermes kanban --board "$BOARD" unlink "$CONSOLIDATION" "$SUITE"`. La suite peut démarrer immédiatement. Ne pas libérer les corrections.
5. Vérifier qu’aucun chemin résiduel ne crée de cycle. Avec `kanban_link`, placer les derniers lots en amont de la consolidation. Si elle reste bloquée uniquement pour ce motif, appeler `kanban_unblock` après raccordement. Relire les parents, vérifier la prise en charge du premier lot et la mise en attente de la consolidation. Ne jamais déclarer le rapport partiel terminé pour faire avancer la chaîne.

## Comparer deux audits documentaires

1. Figer la révision de chaque inventaire. Pour un audit Git en lecture seule, relever `git ls-remote origin HEAD`, vérifier `git cat-file -t "$SHA"`, puis lire `git ls-tree -r --name-only "$SHA"` et `git show "$SHA:$CHEMIN"`. Un clone en retard peut déjà contenir l’objet distant. S’il manque, suspendre le contrôle plutôt que certifier la copie locale.
2. Créer une synthèse avec `parents=[consolidation_dailies, consolidation_personnes]`. Vérifier les deux liens par `kanban_show`, même si la réponse de création ne cite qu’un parent bloquant. Conserver les rapports de référence avant corrections pour ne pas comparer des versions différentes.
3. Vérifier par code l’égalité des ensembles de chemins attendus et jugés, puis l’unicité des lignes. Croiser état et verdict : une note ouverte est un sous-ensemble des verdicts, pas une catégorie à additionner. Rattacher chaque proposition au chemin et aux lignes de preuve, jamais à la position dans une liste triée. Revalider ces repères avant toute correction.
4. Comparer les mécanismes, pas les seuls libellés : chronologie du jour vécu, perte de réserves, passage d’intention à action, synthèse périmée après ajout. Compter une fois par document et mécanisme avec dénominateur éligible par corpus. Distinguer invérifiable, non applicable et contradiction établie. Vérifier les conventions en vigueur lors de la rédaction.
5. Pour chaque anomalie commune, citer un repère anonymisé par rapport, distinguer propagation d’une même source et observations indépendantes. Ne pas attribuer une erreur à Compagnon sans preuve de provenance. Classer par gravité et fréquence, proposer trois règles préventives avec tests de non-régression.

## Anti-patterns

- **Indexer le mapping par task_id** au lieu du hash : perd toute valeur au premier redémarrage, les task_ids sont régénérés.
- **Écrire seulement dans `out/`** sans miroir dans `knowledge/` : `out/` est décrit dans STRUCTURE.md comme « jetable » ; perdre l'artefact au prochain cron `disk-cleanup` rend la chaîne opaque.
- **Oublier de mettre à jour `strat_task_id`** après création de la carte enfant : à la vague suivante, on re-crée la stratège en double. La procédure de création doit inclure `strat_task_id = kanban_create(...)["task_id"]` immédiatement, et l'artefact réécrit avant le `kanban_create` suivant.
