#!/bin/bash
# Weekly "which images have updates" push: update-check.sh [--print]
# Compares each running container's image digest with the registry's current
# digest for the same tag. Nothing is pulled or restarted: updating stays a
# manual, one-service-at-a-time job (.cursor/skills/update-homelab-service).
# Run by update-check.timer (scripts/setup-update-check-timer.sh).
# --print shows the result instead of pushing it.
#
# ponytail: only detects a moved tag. Pinned tags (vaultwarden:1.37.3,
# nextcloud:30-apache, cal.com:v6.2.0) never move, so newer releases of those
# are invisible here, and a patch looks the same as a major jump (jellyfin
# :latest moving 10.x -> 12.x). Always read release notes before pulling.
# Upgrade path: a GitHub-releases lookup per pinned image, or Renovate.
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
IGNORE="documents-to-calendar"                          # container names to skip, a|b (TravelSync: may be retired)
newer=() unchecked=()
declare -A names                                         # image ref -> its container names
while read -r img name; do names[$img]+="${names[$img]:+, }$name"; done < <(docker ps --format '{{.Image}} {{.Names}}' | grep -vE " ($IGNORE)\$")

# Registry digest of a tag, "missing" (no such public image), or the failure reason.
# HEAD requests on purpose: Docker Hub does not count them against its 100 pulls
# per hour, while `docker buildx imagetools inspect` spends several per image and
# left ~20 images unchecked (log 2026-12-28). Anonymous, public images only.
remote_digest() {
    local ref=${1%@*} tag=latest host url out auth realm token
    [[ "${ref##*/}" != *:* ]] || { tag=${ref##*:}; ref=${ref%:*}; }
    host=${ref%%/*}
    if [[ "$ref" == */* && "$host" == *[.:]* ]]; then ref=${ref#*/}; else host=docker.io; fi
    [ "$host" != docker.io ] || { host=registry-1.docker.io; [[ "$ref" == */* ]] || ref=library/$ref; }
    url="https://$host/v2/$ref/manifests/$tag"
    local get=(curl -sS --max-time 20 --retry 3 --retry-max-time 60)
    local head=("${get[@]}" -I -o /dev/null -w '%{http_code} %header{docker-content-digest} %header{www-authenticate}'
        -H 'Accept: application/vnd.oci.image.index.v1+json, application/vnd.docker.distribution.manifest.list.v2+json, application/vnd.oci.image.manifest.v1+json, application/vnd.docker.distribution.manifest.v2+json')
    out=$("${head[@]}" "$url" 2>/dev/null)
    if [[ "$out" == 401* ]]; then
        auth=${out#*realm=\"}; realm=${auth%%\"*}; auth=${out#*service=\"}
        token=$("${get[@]}" -G "$realm" --data-urlencode "service=${auth%%\"*}" --data-urlencode "scope=repository:$ref:pull" 2>/dev/null | jq -r '.token // .access_token // empty' 2>/dev/null)
        [ -n "$token" ] || { echo "no registry token"; return; }
        out=$("${head[@]}" -H "Authorization: Bearer $token" "$url" 2>/dev/null)
    fi
    case "$out" in
        "200 sha256:"*) out=${out#200 }; echo "${out%% *}" ;;
        401*|403*|404*) echo missing ;;
        [1-5][0-9][0-9]\ *) echo "HTTP ${out%% *}" ;;
        *) echo "no answer" ;;
    esac
}

# Locally built image (paperless-webserver:local): compare the running container's
# inherited revision label with the registry's for its Dockerfile's FROM base.
# ponytail: first FROM only, linux/amd64 only (lemongrab); a base without a revision
# label lands in "could not check".
check_local_build() {
    local ref=$1 c=${names[$1]%%,*} dir base have want
    dir=$(docker inspect -f '{{index .Config.Labels "com.docker.compose.project.working_dir"}}' "$c")
    base=$(awk 'toupper($1)=="FROM" {print $2; exit}' "$dir/Dockerfile" 2>/dev/null)
    [ -n "$base" ] || return 0
    have=$(docker inspect -f '{{index .Config.Labels "org.opencontainers.image.revision"}}' "$c")
    want=$(timeout 30 docker buildx imagetools inspect "$base" --format '{{index (index .Image "linux/amd64").Config.Labels "org.opencontainers.image.revision"}}' 2>/dev/null)
    if [ -z "$have" ] || [[ ! "$want" =~ ^[0-9a-f]{7,}$ ]]; then unchecked+=("• ${names[$ref]} (local build of ${base##*/})")
    elif [ "$have" != "$want" ]; then newer+=("• ${names[$ref]} (local build: base ${base##*/} moved, rebuild with docker compose build --pull)"); fi
}

for ref in $(printf '%s
' "${!names[@]}" | sort); do
    # bare image ID: its tag moved to a newer pulled/built image, the container wasn't recreated
    [[ ! "$ref" =~ ^[0-9a-f]{12,}$ ]] || { newer+=("• ${names[$ref]} (newer image already here: docker compose up -d --force-recreate)"); continue; }
    have=$(docker image inspect -f '{{join .RepoDigests " "}}' "$ref" 2>/dev/null)
    [ -n "$have" ] || { check_local_build "$ref"; continue; }   # built locally, never pulled
    want=$(remote_digest "$ref")
    case "$want" in
        sha256:*) [[ "$have" == *"$want"* ]] || newer+=("• ${names[$ref]} (${ref##*/})") ;;
        missing) check_local_build "$ref" ;;   # local build that got a digest (buildx)
        *) unchecked+=("• ${names[$ref]} (${ref##*/}): $want") ;;
    esac
done

[ ${#newer[@]} -gt 0 ] || [ ${#unchecked[@]} -gt 0 ] || { [ "${1:-}" = --print ] && echo "all up to date"; exit 0; }

msg="📦 ${#newer[@]} container(s) have a newer image"
[ ${#newer[@]} -eq 0 ] || msg+=$'\n\nUpdate:\n'"$(printf '%s\n' "${newer[@]}")"
[ ${#unchecked[@]} -eq 0 ] || msg+=$'\n\nCould not check, may hide an update (retry: update-check.sh --print):\n'"$(printf '%s\n' "${unchecked[@]}")"
msg+=$'\n\nNext: one at a time, read release notes, follow the update-homelab-service runbook. Pinned versions: see the Renovate PRs.'

if [ "${1:-}" = --print ]; then echo "$msg"; else NTFY_PRIORITY=default "$SCRIPT_DIR/ntfy-push.sh" "$msg"; fi
