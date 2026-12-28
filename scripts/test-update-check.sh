#!/bin/bash
# Self-check for update-check.sh. Run directly: bash scripts/test-update-check.sh
# docker and curl are replaced by stubs on PATH, so no registry is contacted.
set -uo pipefail

CHECK="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/update-check.sh"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$TMP/bin"
cat > "$TMP/bin/docker" <<'EOF'
#!/bin/bash
# ps -> running images; image inspect -> local digests; curl (below) -> registry digests
case "$1" in
    ps) printf '%s\n' "$STUB_IMAGES" ;;   # "image name" per line
    image) case "${@: -1}" in
        caddy:latest) echo "caddy@sha256:old" ;;
        postgres:16) echo "postgres@sha256:same" ;;
        ghcr.io/x/app:1) echo "ghcr.io/x/app@sha256:a" ;;
        ghcr.io/x/down:1) echo "ghcr.io/x/down@sha256:a" ;;
        mine:local) echo "mine@sha256:b" ;;
        esac ;;
esac
EOF
cat > "$TMP/bin/curl" <<'EOF'
#!/bin/bash
# HEAD without a token -> 401 challenge; token endpoint -> token; HEAD with token -> digest
a="$*"
case "$a" in
    *" -G "*) echo '{"token":"t"}' ;;
    *Bearer*library/caddy/manifests/latest) echo "200 sha256:new " ;;
    *Bearer*library/postgres/manifests/16) echo "200 sha256:same " ;;
    *Bearer*library/mine/manifests/local) echo "401  " ;;
    *Bearer*ghcr.io/v2/x/app/manifests/1) echo "429  " ;;
    *Bearer*ghcr.io/v2/x/down/manifests/1) echo "000  curl: (28) timed out"; exit 28 ;;
    *) echo '401  Bearer realm="https://auth.test/token",service="reg.test"' ;;
esac
EOF
chmod +x "$TMP/bin/docker" "$TMP/bin/curl"
export PATH="$TMP/bin:$PATH" STUB_IMAGES

fail=0
check() {
    if [ "$2" = "$3" ]; then echo "  ok: $1"; else echo "  FAIL: $1 (expected '$3', got '$2')"; fail=1; fi
}

echo "update-check:"
NEXT=$'\n\nNext: one at a time, read release notes, follow the update-homelab-service runbook. Pinned versions: see the Renovate PRs.'
STUB_IMAGES=$'postgres:16 db\nlocal-build:dev lb\ntravelsync-app ts'
check "nothing moved, untagged local build not flagged" "$("$CHECK" --print)" "all up to date"

STUB_IMAGES=$'caddy:latest caddy\npostgres:16 db1\npostgres:16 db2\ncf78e76683b9 stale\nmine:local m\nghcr.io/x/app:1 app\nghcr.io/x/down:1 down\ncaddy:latest documents-to-calendar'
check "moved tag + bare image ID listed, same digest and local builds and ignored names skipped, failures reported with reason" \
    "$("$CHECK" --print)" "📦 2 container(s) have a newer image

Update:
• caddy (caddy:latest)
• stale (newer image already here: docker compose up -d --force-recreate)

Could not check, may hide an update (retry: update-check.sh --print):
• app (app:1): HTTP 429
• down (down:1): no answer$NEXT"

if [ "$fail" -eq 0 ]; then echo "PASS"; else echo "FAILED"; exit 1; fi
