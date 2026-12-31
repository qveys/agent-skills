# Évaluation d'une offre — pièges de décision

À relire avant de rédiger un rapport `modes/oferta.md` à partir d'un élément de `pipeline.md`. Le mode reste la référence ; ce fichier isole les pièges qui ont déjà produit un mauvais rapport ou un mauvais statut.

## Éligibilité formelle vs Priority Override

- La Priority Override List de `modes/_brief.md` joue au triage : elle force PASS et empêche qu'une entreprise soit filtrée. Elle ne remplace pas l'évaluation complète et ne neutralise pas une condition d'éligibilité écrite.
- Lire la section « Tes qualifications » / « Ton profil » et la phrase de clôture (par exemple « Seules les personnes répondant aux qualifications… »). Distinguer trois niveaux : condition d'éligibilité, compétence exigée, atout (une expérience « constitue un atout » n'est pas une condition d'éligibilité).
- Une qualification exigée absente du CV — diplôme, expérience minimale — est un hard stop factuel, même si elle n'apparaît pas dans la liste des hard DQ de `_brief.md`. Alors score ≤ 2,5, `Decision: Skip`, et l'écrire dans le lead, le bloc B, le bloc C et `hard_stops` du Machine Summary. Ne jamais supposer une équivalence que l'annonce ne mentionne pas.
- Ne pas confondre entreprise publique (Priority Override) et cible prioritaire de `modes/_profile.md` : figurer dans `portals.yml` ou dans l'override n'en fait pas une cible.
- Si Quentin veut creuser, proposer A (rester sur Skip) / B (demander l'éligibilité avant la date limite) ; le brouillon de question reste un brouillon, jamais un envoi. S'il décide explicitement de candidater malgré le Skip, garder `Decision: Skip` et le score (ne pas requalifier la condition), noter l'override dans le tracker et préparer le dossier : voir `references/dossier-candidature.md`.

## Bloc B : découper les puces hétérogènes

- Une même puce du profil peut contenir plusieurs exigences. Dès que leurs issues diffèrent, les séparer : « bases de données relationnelles » (Strong via SQL Server/PostgreSQL) et « bases de données SQL et Oracle » (Partial, Oracle absent) ne peuvent pas partager une ligne. Le regroupement transforme un manque en simple écart.
- Retenir toutes les lignes `critical` et `high` ; classer par importance décroissante puis, à importance égale, non satisfait avant satisfait. Ne supprimer ni `critical` ni `high` à cause du budget de 12 lignes.
- Le Machine Summary `requirement_importance` doit refléter le tableau ligne à ligne, dans le même ordre et avec le même `match`. Vérifier le YAML par script plutôt qu'à l'œil.
- Compter les exigences omises dans la note sous le tableau (« +N exigences de moindre importance non listées : … ») pour que rien ne disparaisse en silence.

## Role-clarity sur une offre en français

- `role-clarity.mjs` apparie des mots-clés anglais. Sur une fiche française, plusieurs `missing` peuvent venir de la langue, pas du texte. Le signaler comme réserve de lecture sans inventer de preuve, et ne pas présenter les six points comme un défaut établi de l'offre.
- Recopier les questions du helper dans « Ask before you commit » et le message type qui les reprend. Ne pas ajouter au message des questions absentes du helper, ne pas envoyer.

## Clôture et vérification

- Un `uncertain` de `check-liveness.mjs` n'est jamais requalifié en `closed`. Une lecture directe de la page officielle (titre, fiche complète, bouton « Postuler ») est une preuve distincte à consigner comme telle.
- L'archive `jds/` et le passage de `posting-guard.mjs` précèdent la rédaction ; noter l'intégrité obtenue. Le bloc `## Keyword Coverage` est le résultat brut de `keyword-match.mjs`.
- Depuis `data/pipeline.md` : retirer la ligne `- [ ]` de Pending et ajouter en Processed `- [x] #NUM | URL | Société | Rôle | score/5 | PDF ❌` (ou ✅) seulement après le rapport et la fusion du tracker. Ne jamais laisser une offre dans les deux sections.
- Terminer par `node verify-pipeline.mjs --no-hints` (0 erreur, 0 avertissement) et `node check-jd-archive.mjs` ; le verrou `pilot.py` reste acquis jusqu'à ces contrôles et à la dernière retouche du rapport.
