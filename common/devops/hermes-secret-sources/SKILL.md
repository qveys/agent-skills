---
name: hermes-secret-sources
description: "Use when moving Hermes credentials out of .env into a vault."
version: 1.1.0
author: Hermes Agent
license: MIT
platforms: [linux, macos, windows]
metadata:
  hermes:
    tags: [hermes, secrets, credentials, vault, 1password, bitwarden, security]
    related_skills: [hermes-plugin-env-config, hermes-agent]
---

# Sources de secrets Hermes

Migrer les credentials de `$HERMES_HOME/.env` vers une source externe (1Password, Bitwarden,
helper shell), sans casser les profils ni le runtime.

## When to Use

Credentials must move out of a Hermes `.env` into an external secret source, a mapped vault reference does not resolve at runtime, or an external source must be propagated across several Hermes profiles.

- L'utilisateur veut que les clés API/tokens sortent du `.env` en clair
- Une clé doit être ajoutée à un vault puis consommée par Hermes
- Une variable `op://` / vault est mappée mais « ne résout pas » à l'exécution
- Il faut propager une source externe à plusieurs profils Hermes

## Règles permanentes

0. **Un même fournisseur peut exister sous deux noms/variables.** Un provider peut être défini à la fois comme plugin `model-providers` (ex: `opencode-go`, env `OPENCODE_GO_API_KEY`) ET dans le catalogue `models_dev` affiché par le sélecteur (ex: `opencode`, env `OPENCODE_API_KEY`, endpoint différent). Mapper la variable attendue par **l'interface que l'utilisateur regarde** (le catalogue/la liste), pas seulement celle du plugin ; les deux pointent vers le même item 1Password. Diagnostic si « le fournisseur n'apparaît pas dans ma liste » : retrouver sa variable d'env dans le code/catalogue (`grep OPENCODE /opt/hermes/agent/models_dev.py` ou l'inspecter via le cache `/opt/data/models_dev_cache.json`), mapper cette variable, puis recharger la session (l'env des processus lancés AVANT le mapping est figé — un redémarrage du service/session est nécessaire pour voir le fournisseur).

1. **`.env` porte les valeurs, `config.yaml` porte la configuration.** La commande d'un helper
   (`secrets.command.command`) va dans `config.yaml`, jamais dans `.env`. Seul le token
   d'amorçage de la source (`OP_SERVICE_ACCOUNT_TOKEN`, `BWS_ACCESS_TOKEN`) reste dans `.env` —
   c'est par conception.
2. **Ne jamais afficher une valeur de secret.** Comparer par égalité de chaînes et n'afficher que
   `True`/`False` et la longueur. Ne jamais coller une valeur dans le chat : les messages de
   session sont persistés (`state.db`, transcripts).
3. **Sauvegarder avant de retirer.** Copie horodatée de chaque `.env` et `config.yaml` dans un
   dossier `700` contenant des fichiers `600`, avec un `MANIFEST.txt` portant l'horodatage.
4. **Vérifier avant de supprimer.** La valeur résolue par la source doit être *identique* à celle
   du `.env`. Tant que l'égalité n'est pas prouvée, ne pas retirer la ligne en clair.
5. **Ne pas déduire l'héritage.** Vérifier par un test réel qu'une section `secrets:` descend (ou
   non) dans les profils — voir `references/profile-propagation.md`.
6. **Un secret qui existe dans le coffre n'est pas « trouvé tout seul » par un profil.** Chaque profil
   ne reçoit que les variables listées dans son propre `secrets.onepassword.env` ; l'item peut exister
   et le profil rester muet. Quand un profil doit consommer un secret déjà rangé (jeton d'API d'un
   outil, couple d'en-têtes d'accès), chercher l'item (`op item list --vault <V>`), lire le nom exact
   du champ (`op item get <item> --vault <V> --format json`, sans révéler), ajouter le mapping dans ce
   profil, puis prouver la résolution par longueur uniquement et par un appel réel qui renvoie 200.

7. **Une clé ajoutée au coffre n'active pas une fonction dont le fournisseur est figé ailleurs.** Après le mapping, relire le sélecteur de la fonction (ex. `stt.provider`) : un fournisseur épinglé sur une passerelle indisponible l'emporte sur la présence d'une clé. Passer par `hermes config set <clé> <valeur>` (le patch direct de `config.yaml` est refusé aux agents), puis prouver par un appel réel (ex. `transcribe_audio` sur un fichier, avec la clé hydratée par `hydrate_profile_secret_sources`), et annoncer que seul le profil modifié est concerné : les autres profils ont leur propre `config.yaml`.

8. **Un item 1Password avec plusieurs champs secrets : ne pas deviner par essais répétés.** Lister d'abord libellés, types et longueurs sans révéler (`op item get <item> --vault <V> --format json`, affichage `label | type | len`). Le champ nommé comme le service (ex. `imaps.<domaine>`) n'est pas forcément le mot de passe de la boîte, et le champ `password` d'un item dont l'URL est un manager (OVH) peut être celui de la boîte ou celui du compte : tenter UNE connexion en lecture seule (IMAP `LIST`) par champ, en s'arrêtant au premier refus pour demander lequel est le bon. Pourquoi : des échecs d'authentification répétés peuvent verrouiller la boîte. Passer identifiant et mot de passe par variables d'environnement du processus (`export` dans la même commande), jamais en argument ni en sortie.

## Procédure

### 1. Inventorier sans lire les valeurs

Compter les clés et classer secret / non-secret par nom seul :

```bash
awk -F= '/^[[:space:]]*#/||/^[[:space:]]*$/ {next}
        /^[[:space:]]*[A-Za-z_][A-Za-z0-9_]*[[:space:]]*=/ {print $1}' "$ENV" \
  | sed 's/[[:space:]]//g' | sort -u |
  grep -E '(API_KEY|_KEY|_TOKEN|_SECRET|_PASSWORD)$'
```

Ne classer secret que ce qui porte un suffixe de credential. `*_TIMEOUT`, `*_DEBUG`, chemins et
IDs de canal sont des réglages : ils restent en clair dans `.env`.

### 2. Vérifier l'accès vault avant tout mapping

```bash
op whoami                          # confirme Type: SERVICE_ACCOUNT
op vault list                      # un service account ne voit QUE ses coffres
op item list --vault <V> --format json
```

Un **service account exige `--vault`** sur toute lecture d'item : sans lui, `op item get` échoue
sur « a vault query must be provided ». Tester une permission d'écriture avant de planifier une
création d'item — voir `references/op-cli-gotchas.md`.

### RÈGLE ABSOLUE : JAMAIS AFFICHER UN SECRET 1PASSWORD

Toute valeur récupérée via `op item get --reveal`, `op read`, ou `op item get --fields <field> --reveal`
**ne s'affiche jamais** — ni dans le chat, ni dans les logs, ni dans les fichiers de sortie, ni dans
les captures d'écran terminales.

- Comparer par égalité de chaînes et n'afficher que `True`/`False` et la longueur.
- Ne jamais coller une valeur dans le chat : les messages de session sont persistés (`state.db`, transcripts).
- Si un `curl`/`terminal` contient un secret résolu via 1Password, masquer la valeur dans la commande
  (ex: `KEY=$(op ...)` puis `curl -H "Authorization: Bearer $KEY"`) et ne jamais `echo $KEY`.
- Sortie terminale : rediriger vers fichier si le secret pourrait apparaître, puis lire le fichier
  sans l'afficher (ex: `read_file` avec offset/limit pour ne pas voir le secret).

### 3. Mapper, dans le bon fichier

Racine puis **chaque profil concerné**, un par un :

```bash
hermes secrets onepassword set VAR "op://<Vault>/<Item>/<field>"
# forme équivalente, qui ré-applique les sources dans la foulée et confirme le compte :
hermes config set secrets.onepassword.env.VAR "op://<Vault>/<Item>/<field>"
hermes -p <profil> secrets onepassword set VAR "op://<Vault>/<Item>/<field>"
hermes -p <profil> config set secrets.onepassword.enabled true
hermes -p <profil> config set secrets.onepassword.binary_path /usr/local/bin/op
```

**Préférer l'UUID d'item au nom** dans la référence `op://` : `op://<Vault>/<UUID>/credential`.
Le nom d'item (`VPS-DOKPLOY Cloudflare Service Auth`) change au renommage (coquille corrigée, etc.)
et casse le mapping silencieusement — `status` reste vert, `op read` échoue. L'UUID est stable.

Mapper exactement les clés que le profil utilisait, ni plus ni moins : déduire la liste depuis la
sauvegarde de son `.env`, pas depuis le config racine.

### 4. Prouver la résolution AVANT de retirer quoi que ce soit

```bash
/opt/hermes/.venv/bin/python - <<'PY'
import sys, os; sys.path.insert(0, '/opt/hermes')
from pathlib import Path
from hermes_cli.env_loader import hydrate_profile_secret_sources
for k in ('VAR_A', 'VAR_B'):
    os.environ.pop(k, None)          # sinon la valeur déjà présente masque le test
vals = hydrate_profile_secret_sources('/opt/data')
env = {}
for line in Path('/opt/data/.env').read_text(errors='replace').splitlines():
    if '=' in line and not line.strip().startswith('#'):
        k, _, v = line.partition('=')
        env[k.strip()] = v.strip().strip('"').strip("'")
for k, v in sorted(vals.items()):
    print(f'{k:26} dans .env={k in env!s:6} identique={env.get(k) == v!s:6} len={len(v)}')
PY
```

Vider `os.environ` de la clé avant le test : une valeur déjà chargée fait croire à une résolution
qui n'a pas eu lieu.

**Pour 1Password : créer un `.op.env` dans chaque home de profil** (`/opt/data/.op.env`,
`/opt/data/profiles/<nom>/.op.env`) contenant `OP_SERVICE_ACCOUNT_TOKEN=...` — sans lui,
l'hydratation de profil rend `{}` malgré un `status` vert.

### 5. Retirer, puis re-vérifier

Retirer les lignes mappées, remettre le mode `600`, puis relancer l'étape 4 : les clés doivent
toujours résoudre, cette fois uniquement depuis la source externe.

### 6. Diagnostiquer un « ça ne résout pas »

**Lire `enabled` avant le vault.** Des mappings `op://` dans `config.yaml` plus un `op read`
qui rend une longueur non nulle ne prouvent rien : si `secrets.onepassword.enabled` est
`false`, `hydrate_profile_secret_sources()` rend `{}` et `key_env` part vide. `hermes secrets
onepassword status` l'affiche en clair (`Enabled no`, « Run setup to enable ») même quand il
liste les références. Un warning `key_env … is set but the variable is empty/unset` ou
`no resolvable api_key` sur un custom provider pointe ici, pas vers un quota.

Ne pas réactiver (`hermes config set secrets.onepassword.enabled true`, racine **et** chaque
profil) tant que la sonde composée de l'origine n'a pas rendu 200 — voir le diagnostic 302
ci-dessous. Hydrater des en-têtes CF valides vers une origine morte transforme un fallback
en 50 ms en attente de timeout (dizaines à centaines de secondes).

Si `enabled` est `true` et que `hydrate_profile_secret_sources()` renvoie `{}` alors que
`hermes secrets <src> status` annonce « applied N secrets », le problème est l'environnement
passé à la source, pas le mapping. Isoler par A/B sur `apply_all` :

```bash
/opt/hermes/.venv/bin/python -c "
import sys, os; sys.path.insert(0,'/opt/hermes')
from pathlib import Path
from agent.secret_sources.registry import apply_all
cfg={'onepassword':{'enabled':True,'binary_path':'/usr/local/bin/op','env':{'VAR':'op://V/I/field'}}}
for label, extra in (('sans token',{}),('avec token',{'OP_SERVICE_ACCOUNT_TOKEN':os.environ['OP_SERVICE_ACCOUNT_TOKEN']})):
    env={'HERMES_HOME':'/opt/data','HOME':'/opt/data',**extra}
    r=apply_all(cfg, Path('/opt/data'), environ=env)
    print(label, sorted(r.provenance) or 'VIDE', [w[:90] for s in r.sources for w in s.result.warnings])
"
```

Si le cas « sans token » échoue et « avec token » passe, le token d'amorçage est filtré en amont :
voir `references/source-scoping-bug.md`.

## Diagnostic : 302 sur un provider derrière Cloudflare Access

Un `HTTP 302 Found` sur un endpoint LLM privé (`/v1/models` renvoie du HTML
Cloudflare) n'est ni un quota, ni un plafond de routeur, ni un bug de modèle : c'est
**Cloudflare Access** qui redirige vers `*.cloudflareaccess.com/cdn-cgi/access/login`.
Un routeur (Omniroute et assimilés) n'a pas de « quota épuisé » à lire dans ce 302.

Sonder **sans suivre les redirections** (`curl --max-redirs 0`). `urllib`/`requests` suivent
le 302 et rendent un `200` HTML de login — ça n'est pas un succès d'API. Les
`custom_providers[].extra_headers` en `${CF_ACCESS_CLIENT_ID}` ne s'étendent que si ces
variables sont déjà dans l'env du process : source désactivée → en-têtes vides ou
littéraux → 302 identique à l'appel nu.

Sonde en trois appels, secrets uniquement en variables, jamais imprimés :

| Appel | Signal | Conclusion |
|---|---|---|
| Nu | 302 login Access | SSO en place ; clé métier non testée |
| Bearer / clé métier seule | 302 login Access | Idem — Access intercepte avant l'origine |
| CF-Access-Client-Id + Secret (± Bearer) → **200** | Token de service + origine OK |
| Mêmes en-têtes CF → **302** | Token refusé / révoqué / mauvais item |
| Mêmes en-têtes CF → **timeout, 0 octet** | Aucun statut reçu : token, proxy et origine ne sont pas départagés. Comparer `/api/health`, `/v1/models` et une complétion avec un délai borné plus long ; ne pas réactiver les profils avant un test de génération concluant. |

Cause fréquente en multi-profils d'un 302 *avec* hydrate vraie : un profil référence un
**item 1Password périmé** pour `CF_ACCESS_CLIENT_ID`/`CF_ACCESS_CLIENT_SECRET`.

Diagnostic sans fuite : comparer les UUID d'item entre profils
(`grep -n CF_ACCESS /opt/data/profiles/*/config.yaml`), puis tester chaque couple :

```bash
curl -s --max-redirs 0 -o /dev/null -w '%{http_code}\n' \
  -H "CF-Access-Client-Id: $CF_ACCESS_CLIENT_ID" \
  -H "CF-Access-Client-Secret: $CF_ACCESS_CLIENT_SECRET" \
  -H "Authorization: Bearer $KEY" https://<hote>/v1/models
```

Aligner le profil fautif sur l'UUID utilisé par les profils qui répondent, avec la route
sanctionnée — l'outil de patch et l'écriture directe de `config.yaml` sont **refusés aux
agents** (« Agent cannot modify security-sensitive configuration ») :

```bash
hermes -p <profil> config set secrets.onepassword.env.CF_ACCESS_CLIENT_ID 'op://Hermes/<UUID>/username'
hermes -p <profil> config set secrets.onepassword.env.CF_ACCESS_CLIENT_SECRET 'op://Hermes/<UUID>/credential'
```

**Cause plus simple à vérifier en premier : un profil sans mapping `CF_ACCESS_*`.** Un profil qui déclare `extra_headers: ${CF_ACCESS_CLIENT_ID}` dans son `custom_providers` mais n'a ni `CF_ACCESS_CLIENT_ID` ni `CF_ACCESS_CLIENT_SECRET` dans son `secrets.onepassword.env` envoie le littéral `${...}` : Cloudflare répond 302 alors que les autres profils passent. Comparer les clés mappées de tous les profils (`python3 -c` sur `secrets.onepassword.env`) avant de soupçonner le code d'expansion ; une fois le mapping ajouté, la résolution de `get_custom_provider_extra_headers` donne les valeurs et un `hermes -p <profil> chat -q ... --provider omniroute` répond sans 302. Un test avec les variables exportées dans le shell ne prouve rien : il masque l'absence de mapping.

Séparer ensuite les causes : un 302 corrigé peut laisser apparaître un **429**
(quota par clé, pas par modèle) — tester `mid`, `free` et `fast` avant de conclure qu'un
modèle précis est en cause, et ne pas basculer de provider sans avoir vérifié qu'une
complétion réelle passe (une clé qui liste ses modèles en 200 peut renvoyer
`403 AccessDenied.Unpurchased` sur chaque appel).

## Références

- `references/git-credentials-1password.md` — helper Git qui lit un identifiant depuis 1Password,
  vérification sans fuite, usage avec `git push`
- `references/source-scoping-bug.md` — bug `_GLOBAL_ENV_EXACT` / token d'amorçage, repro A/B,
  correctifs suggérés, et le contournement `.op.env`
- `references/profile-propagation.md` — pourquoi la section `secrets:` ne descend pas dans les
  profils, et la commande qui cible vraiment un profil
- `references/op-cli-gotchas.md` — pièges de la CLI `op` (catégorie, `--vault`, permissions
  service account, item renommé)
- `references/source-precedence.md` — `override_existing` par source, échelle de précédence,
  alias de profil

## Voir aussi

- Skill `hermes-plugin-env-config` — variables d'environnement lues à l'import, redémarrage,
  topologie multi-conteneurs
- Skill `hermes-agent` — commandes CLI générales (bundled)
- Skill `1password` — CLI `op`, méthodes d'authentification (bundled)