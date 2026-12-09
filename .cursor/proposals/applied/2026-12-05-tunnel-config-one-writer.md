# Proposal: tunnel config has one writer (live), the repo copy is a mirror

**Targets:**
- `.cursor/skills/add-homelab-service/SKILL.md` step 5 (line 19) and the
  "NEVER `cp` one config over the other" box (line 76 onward)
- `CLAUDE.md` "New-route restart sequence" paragraph and the sacred-files line
  (`~/.cloudflared/config.yml` (+ repo `cloudflare/config.yml`))
- `.cursor/rules/homelab-governance.mdc` wherever it says to edit both copies

**What misled:** the guidance says to edit both tunnel configs separately and
never copy one over the other. Two hand-edited copies drifted anyway: on
2026-12-05 the repo copy was missing 3 live hostnames (`portfolio`,
`daka-dragan.mk`, `www.daka-dragan.mk`) and still listed 2 removed ones
(`files`, `shopping`). Idea taken from the Stiki "one writer per field" rule.

**Change already made (log 2026-12-05):** `scripts/mirror-live-compose.sh` now
copies `~/.cloudflared/config.yml` to `cloudflare/config.yml`, and the repo
copy was synced from live.

**Suggested wording:**
- Step 5: "Add the ingress rule to the live `~/.cloudflared/config.yml` only.
  Then run `scripts/mirror-live-compose.sh` and commit the repo copy it
  refreshes."
- Keep the warning, but one direction only: "Never copy the repo file over the
  live one (`cp cloudflare/config.yml ~/.cloudflared/config.yml`): the repo is a
  mirror and may lag. Live → repo is what the mirror script does."
- Sacred files: the append-only rule applies to the live file; the repo copy
  follows it automatically.
