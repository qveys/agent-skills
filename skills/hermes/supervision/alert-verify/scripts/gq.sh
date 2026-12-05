#!/bin/sh
# Lecture Grafana via op run (secrets jamais affichés). Usage: gq.sh METHOD PATH [DATA]
# Env injectés par op run : GF_TOKEN, CF_ID, CF_SECRET
M="$1"; P="$2"; D="$3"
# Garde-fou : le chemin et la methode viennent de l'appelant, les identifiants
# sont ajoutes inconditionnellement. Un chemin qui reecrit l'URL enverrait le
# jeton Grafana et les identifiants Cloudflare a un autre hote.
case "$P" in
  /*) ;;
  *) echo "chemin interdit : doit commencer par /" >&2; exit 2 ;;
esac
case "$P" in
  //*|*@*|*'://'*|*..*) echo "chemin interdit : //, @, :// ou .." >&2; exit 2 ;;
esac
printf '%s' "$P" | grep -q '^/[A-Za-z0-9/._?&=%:+,~*-]*$' || {
  echo "chemin interdit : hors de /[A-Za-z0-9/._?&=%:+,~*-]" >&2; exit 2
}
case "$M" in
  GET|POST|PUT|PATCH|DELETE) ;;
  *) echo "methode interdite : GET, POST, PUT, PATCH ou DELETE" >&2; exit 2 ;;
esac

set -- -s --max-time 20 -X "$M" "${GRAFANA_URL:?GRAFANA_URL non défini (ex. https://grafana.example.com)}$P" \
  -H "Authorization: Bearer $GF_TOKEN" -H "CF-Access-Client-Id: $CF_ID" -H "CF-Access-Client-Secret: $CF_SECRET" \
  -w '\nHTTP %{http_code}\n'
if [ -n "$D" ]; then curl "$@" -H "Content-Type: application/json" --data "$D"; else curl "$@"; fi
