# 20 photos went missing for seven weeks, hidden under their own disk

**Angle:** A forgotten analytics password led to photos that Immich had listed as
missing since November. They sat on the root disk, under the mount point.

**Story beats:**
- Resetting the GoatCounter password turned up an update that had skipped its
  database migrations for three months, while every "is it up" check was green.
- That prompted a scan of all container logs. One line stood out: a single failed
  checksum in Immich.
- All 20 uploads from a 75-minute window were affected, after a reboot.
- Likely cause: `nofail` lets Docker start before the photo disk is mounted, so
  uploads land in the folder underneath. `find` and `du` can't see them there.
- A bind mount of `/` showed all 20, byte for byte. Copied back, verified by SHA-1.
- Fix: Docker waits for the mount, and `chattr +i` on the empty mount point.

**Evidence:** lemongrab log 2026-12-29 (three entries: GoatCounter, Immich, Docker
waits for the photo disk).

**Public check:** leave out photo names, library user IDs, and the account email.
The boot race is likely, not proven; say so unless a reboot confirms it.

**Outline:** (filled in at approval)

**Effort:** (filled in at approval: `TIL` or `post`)

**Priority:** (filled in at approval: `next`, `soon`, `someday`)

**Published:** (URL, once live)
