# Proposal: fix the fix-external-access.sh path in CLAUDE.md

- **Scope:** `CLAUDE.md`, "Read-only core" invariant line.
- **What misled:** it lists `scripts/fix-external-access.sh`, which does not exist. The script is at `restart services/fix-external-access.sh` (the `update-homelab-service` skill has it right). Found during the 2026-12-09 lesson review.
- **Proposed change:** replace `scripts/fix-external-access.sh` with `"restart services/fix-external-access.sh"` (quoted: the folder name has a space).
- **Boundaries:** path only; the read-only rule itself is unchanged. Check `homelab-governance.mdc` for the same path.
- **Evidence:** `ls scripts/fix-external-access.sh` fails; `ls "restart services/fix-external-access.sh"` exists (2026-12-09).
