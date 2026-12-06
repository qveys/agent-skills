#!/usr/bin/env bash
# gh-sign-commit.sh — crée un commit SIGNÉ (verified, committer GitHub) sur une branche via
# GraphQL createCommitOnBranch. La mutation avance elle-même la ref de la branche.
#
# Pourquoi : la protection « Require signed commits » bloque les PR dont les commits sont
# « unsigned » (pushes CLI). Les comptes bot GitHub App ne peuvent PAS recevoir de clé SSH/GPG
# (403 sur POST user/ssh_signing_keys) ; le seul moyen d'avoir des commits verified pour un bot
# est de les créer via l'API (GitHub signe automatiquement, committer=GitHub).
#
# Usage :
#   REF=refs/heads/<branche> PARENT=<sha-parent> MESSAGE="titre" gh-sign-commit.sh path1 [path2 ...]
#   DELETIONS="path1 path2" REF=... PARENT=... MESSAGE=... gh-sign-commit.sh [pathN ...]
# Les fichiers sont lus depuis le répertoire courant ; DELETIONS liste des chemins à supprimer.
# Affiche sha / verified / committer.
# Prérequis : gh authentifié (token de l'App), dépôt courant = repo cible, python3.
#
# Le message et les chemins sont passés comme VARIABLES GraphQL (JSON), jamais interpolés dans la
# requête : guillemets, antislash, retours à la ligne et emoji sont sans danger.
set -euo pipefail

REPO="$(git remote get-url origin | sed -E 's#.*github.com[:/]([^/]+/[^/.]+)(\.git)?$#\1#')"
REF="${REF:-refs/heads/main}"
PARENT="${PARENT:?PARENT (sha du parent, ex. main) requis}"
MESSAGE="${MESSAGE:?MESSAGE requis}"
BRANCH="${REF#refs/heads/}"
[ "$#" -ge 1 ] || [ -n "${DELETIONS:-}" ] || { echo "au moins un chemin (ou DELETIONS) requis" >&2; exit 2; }

REPO_OK="$(gh api "repos/$REPO" --jq .full_name)"

# Symlinks (mode 120000) : createCommitOnBranch n'a pas de champ « mode » et écrirait la cible
# comme un fichier régulier. Si un chemin est un lien symbolique, on passe par l'API Git Data
# (blobs -> tree -> commit -> mise à jour de la ref) ; GitHub signe aussi ces commits d'App.
HAS_LINK=0
for p in "$@"; do [ -L "$p" ] && HAS_LINK=1; done
if [ "$HAS_LINK" = 1 ]; then
  REPO_OK="$REPO_OK" PARENT="$PARENT" MESSAGE="$MESSAGE" BRANCH="$BRANCH" DELETIONS="${DELETIONS:-}" python3 - "$@" <<'PY'
import base64, json, os, subprocess, sys
R = "repos/" + os.environ["REPO_OK"]
def gh(path, data=None, method="GET"):
    a = ["gh", "api", path, "-X", method] + (["--input", "-"] if data is not None else [])
    p = subprocess.run(a, input=json.dumps(data) if data is not None else None, capture_output=True, text=True)
    if p.returncode:
        sys.exit("ÉCHEC API Git Data (%s) : %s" % (path, p.stderr.strip()))
    return json.loads(p.stdout)
parent = os.environ["PARENT"]
head = gh(f"{R}/git/ref/heads/{os.environ['BRANCH']}")["object"]["sha"]
if head != parent:
    sys.exit(f"ÉCHEC : la branche est à {head[:7]}, PARENT={parent[:7]} (base périmée)")
base_tree = gh(f"{R}/git/commits/{parent}")["tree"]["sha"]
entries = []
for path in sys.argv[1:]:
    if os.path.islink(path):
        blob = gh(f"{R}/git/blobs", {"content": os.readlink(path), "encoding": "utf-8"}, "POST")
        mode = "120000"
    else:
        blob = gh(f"{R}/git/blobs", {"content": base64.b64encode(open(path, "rb").read()).decode(), "encoding": "base64"}, "POST")
        mode = "100755" if os.access(path, os.X_OK) else "100644"
    entries.append({"path": path, "mode": mode, "type": "blob", "sha": blob["sha"]})
added = {e["path"] for e in entries}
for d in os.environ.get("DELETIONS", "").split():
    if d not in added:
        entries.append({"path": d, "mode": "100644", "type": "blob", "sha": None})
tree = gh(f"{R}/git/trees", {"base_tree": base_tree, "tree": entries}, "POST")
commit = gh(f"{R}/git/commits", {"message": os.environ["MESSAGE"], "tree": tree["sha"], "parents": [parent]}, "POST")
gh(f"{R}/git/refs/heads/{os.environ['BRANCH']}", {"sha": commit["sha"]}, "PATCH")
v = commit.get("verification", {})
print(json.dumps({"sha": commit["sha"][:7], "verified": v.get("verified"), "reason": v.get("reason"), "committer": "GitHub" if v.get("verified") else "?"}))
PY
  exit $?
fi

BODY="$(REPO_OK="$REPO_OK" BRANCH="$BRANCH" PARENT="$PARENT" MESSAGE="$MESSAGE" DELETIONS="${DELETIONS:-}" python3 - "$@" <<'PY'
import base64, json, os, sys
query = """mutation($input: CreateCommitOnBranchInput!) {
  createCommitOnBranch(input: $input) { commit { oid } }
}"""
additions = [{"path": p, "contents": base64.b64encode(open(p, "rb").read()).decode()} for p in sys.argv[1:]]
deletions = [{"path": p} for p in os.environ.get("DELETIONS", "").split() if p]
file_changes = {"additions": additions}
if deletions:
    # Une même mutation ne peut pas ajouter et supprimer le même chemin.
    paths_added = {a["path"] for a in additions}
    file_changes["deletions"] = [d for d in deletions if d["path"] not in paths_added]
variables = {"input": {
    "branch": {"repositoryNameWithOwner": os.environ["REPO_OK"], "branchName": os.environ["BRANCH"]},
    "message": {"headline": os.environ["MESSAGE"]},
    "expectedHeadOid": os.environ["PARENT"],
    "fileChanges": file_changes,
}}
print(json.dumps({"query": query, "variables": variables}))
PY
)"

OID="$(printf '%s' "$BODY" | gh api graphql --input - --jq '.data.createCommitOnBranch.commit.oid')"
[ -n "$OID" ] || { echo "ÉCHEC : aucun oid retourné par createCommitOnBranch" >&2; exit 1; }

gh api "repos/$REPO/commits/$OID" --jq '{sha: .sha[:7], verified: .commit.verification.verified, reason: .commit.verification.reason, committer: .commit.committer.name}'
