# Proposal: drop the stale kitchenowl backup item from CLAUDE.md

**Proposed change:** `CLAUDE.md`, "Known drift / open items": delete the line
"`scripts/backup-all-critical.sh` still lists `kitchenowl` in `SERVICES`."

**Why now:** Found while reading `homelab-backup-restore` against the real scripts.
The item sends the next session looking for a problem that no longer exists.

**Evidence:** 2026-12-09: `SERVICES=("vaultwarden" "nextcloud" "travelsync" "linkwarden")`
in `scripts/backup-all-critical.sh`; kitchenowl was removed in commit 81d7782
(log 2026-10-22, "Backups: KitchenOwl dropped from the nightly run").

**Scope:** `CLAUDE.md` only.

**Boundaries:** Only that line. The leftover `backup-kitchenowl.sh` / `restore-kitchenowl.sh`
scripts and the `docker/kitchenowl` dir are not part of this.
