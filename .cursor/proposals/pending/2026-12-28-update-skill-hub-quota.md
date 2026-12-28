# Proposal: update skill no longer needs the "run update-check.sh once" warning

**Proposed change:** `.cursor/skills/update-homelab-service/SKILL.md`, "Updates
proposed by Renovate", Docker Hub paragraph: replace "`update-check.sh` still
queries Docker Hub directly (~15-30 requests per run), so run it once, not
repeatedly." with "`update-check.sh` uses HEAD requests, which don't count
against that limit, so it can be re-run freely."

**Why now:** the script changed on 2026-12-28; the sentence is out of date.

**Evidence:** lemongrab log 2026-12-28 (weekly update check): three runs in a
row with 0 images unchecked.

**Scope:** that one sentence.

**Boundaries:** the `mirror.gcr.io` pull advice stays.
