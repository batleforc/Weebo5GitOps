#!/usr/bin/env bash
# Prints the manifests of this directory, each one annotated with the id of the
# NetBird object it takes over (netbird.weebo.io/import-pending), read from the
# NetBird API. Fails, printing nothing, unless every CR matches exactly one object.
# Usage: NETBIRD_TOKEN=nbp_... ./paused.sh > paused.yaml
set -euo pipefail
cd "$(dirname "$0")"
: "${NETBIRD_TOKEN:?a NetBird personal access token}"
url="${NETBIRD_URL:-https://vpn.batleforc.fr}"

# The token goes through stdin: an argument would show in the process list.
get() { printf 'header = "Authorization: Token %s"\n' "$NETBIRD_TOKEN" | curl -fsS -K - "$url/api/$1"; }

objects="$(jq -n \
  --argjson g "$(get groups)" --argjson k "$(get setup-keys)" --argjson p "$(get policies)" \
  --argjson r "$(get routes)" --argjson d "$(get dns/nameservers)" --argjson n "$(get networks)" \
  --argjson a "$(get accounts)" --argjson i "$(get identity-providers)" '
  def named($kind): map({kind: $kind, key: .name, id});
  ($g | named("NetbirdGroup")) + ($k | map(select(.revoked | not)) | named("NetbirdSetupKey"))
  + ($p | named("NetbirdPolicy")) + ($d | named("NetbirdNameserverGroup"))
  + ($n | named("NetbirdNetwork")) + ($i | named("NetbirdIdentityProvider"))
  + ($r | map({kind: "NetbirdRoute", key: "\(.network_id) \(.network)", id}))
  + ($a | map({kind: "NetbirdAccountSettings", key: "account", id}))')"

out="" bad=0
for file in account dns exit-node-base exit-node-user groups home-assistant lab rift-ci; do
  while IFS= read -r cr; do
    kind="$(jq -r .kind <<<"$cr")"
    key="$(jq -r 'if .kind == "NetbirdRoute" then "\(.spec.networkId) \(.spec.network)"
      elif .kind == "NetbirdAccountSettings" then "account"
      else .spec.displayName // .metadata.name end' <<<"$cr")"
    ids="$(jq -c --arg kind "$kind" --arg key "$key" \
      '[.[] | select(.kind == $kind and .key == $key) | .id]' <<<"$objects")"
    if [ "$(jq length <<<"$ids")" -ne 1 ]; then
      echo "$kind \"$key\" ($file.yaml): $(jq length <<<"$ids") NetBird objects, expected 1" >&2
      bad=1
      continue
    fi
    out+="$(jq --argjson ids "$ids" \
      '.metadata.annotations["netbird.weebo.io/import-pending"] = $ids[0]' <<<"$cr")"$'\n'
  done < <(yq -o json -I0 "$file.yaml")
done
[ "$bad" -eq 0 ] || exit 1
jq -s '{apiVersion: "v1", kind: "List", items: .}' <<<"$out"
