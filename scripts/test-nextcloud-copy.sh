#!/bin/bash
# Self-check for the Nextcloud part of backup-immich-terra.sh: normal files are
# mirrored, .mega, trash, versions and previews never are, and a failed
# Immich backup still fails the run. Uses dummy files and a stubbed restic.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
t=$(mktemp -d)
trap 'rm -rf "$t"' EXIT
mkdir -p "$t/bin" "$t"/src/u/{files/{Docs,.mega,Sub/.MEGA},files_trashbin/files,files_versions/.mega} "$t/src/appdata_x/preview"
for f in files/Docs/a.txt files/.hidden files/.mega/secret files/Sub/.MEGA/secret files/Sub/b \
    files_trashbin/files/secret files_versions/.mega/secret; do echo x > "$t/src/u/$f"; done
echo x > "$t/src/appdata_x/preview/secret"
# shellcheck disable=SC2016  # expands inside the stub
printf '#!/bin/sh\ncase "$*" in *immich*) exit "${IMMICH_RC:-0}";; esac\n' > "$t/bin/restic"
printf '#!/bin/sh\nexit 0\n' > "$t/bin/mountpoint"
chmod +x "$t"/bin/*
run() { PATH="$t/bin:$PATH" NC_SRC="$t/src" NC_DST="$t/dst" bash "$here/backup-immich-terra.sh"; }

run
got=$(cd "$t/dst" && find . -type f | LC_ALL=C sort | tr '\n' ' ')
[ "$got" = "./u/files/.hidden ./u/files/Docs/a.txt ./u/files/Sub/b " ] || { echo "FAIL copied: $got"; exit 1; }
[ -z "$(find "$t/dst" -iname '.mega*' -o -name secret)" ] || { echo "FAIL excluded folder copied"; exit 1; }
[ "$(stat -c %a "$t/dst")" != 755 ] || { echo "FAIL mirror is world-readable"; exit 1; }
rm "$t/src/u/files/Docs/a.txt" && echo y > "$t/src/u/files/c"
if IMMICH_RC=3 run; then echo "FAIL Immich error was hidden"; exit 1; fi
if [ -e "$t/dst/u/files/Docs/a.txt" ] || [ ! -e "$t/dst/u/files/c" ]; then echo "FAIL not mirrored"; exit 1; fi
echo PASS
