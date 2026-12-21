# Lane review et continuité du pilotage

## Skill obligatoire de la lane review
- Toute carte en statut `review` charge automatiquement `sdlc-review` (gateway/session_kanban.py). Si la skill est absente des répertoires de skills du profil, le worker échoue avec `ValueError: kanban_skills_unavailable` et la carte boucle en « worker crashed (pid gone) ».
- Cause vérifiée : `sdlc-review` n'existait que dans /opt/hermes/skills/devops. Correctif : la copier dans /opt/data/shared-skills/common/devops/sdlc-review (shared skills), puis tester avec `build_preloaded_skills_prompt(['sdlc-review'])` sous le HERMES_HOME de chaque profil (attendu : chargée, aucune manquante).
- Avant d'accuser le dispatcher, lire la fin de profiles/<profil>/logs/managed-worker.log.

## Code de sortie 130
- `exit code 130 [owner admission settled interrupted]` = interruption sans verdict. Relancer une carte en lecture seule est sûr ; ne pas confondre avec un verdict.

## Boucle de blocage
- Carte rouverte en boucle sur un SHA inchangé (`block_recurrences` qui monte) : la geler avec `kanban schedule`, ne pas la redispatcher. Procédure complète : `kanban-batch-recovery`, puce « Revue historique relancée en boucle ».

## Continuité (correction de Quentin, 21/12/26)
- Un défaut corrigeable n'est pas un blocage humain : router vers le correcteur (request_changes), puis contrôle indépendant, sans attendre « continue ». Solliciter Quentin seulement pour un vrai arbitrage personnel.
- Une carte clôturée sans passage par le relecteur ne vaut pas validation indépendante : recompter les verdicts par SHA avant d'annoncer un bilan.
- Ne jamais annoncer « objectifs atteints » avant fusion et archivage vérifiés.
