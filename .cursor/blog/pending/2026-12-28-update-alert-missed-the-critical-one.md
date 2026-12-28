# My update alert listed 14 updates and missed the critical one

**Angle:** An alert that says "could not check" needs as much attention as one
that says "update me", and a digest check can be free of Docker Hub's limit.

**Story beats:**
- The weekly push listed 14 images. Most were rebuilds of the same version.
- The one that mattered, a critical upload RCE fix in Immich, sat below in
  "could not check (registry busy)".
- Re-running the check made it worse: 20 images unchecked, because each lookup
  spent several of the 100 requests per hour.
- Fix: HEAD requests return the same digest and don't count. Three runs in a
  row, 0 unchecked.
- Lesson: keep the error text. The script threw it away, so why Immich failed
  that morning is still unknown.

**Evidence:** lemongrab log 2026-12-28 (Immich 3.4.3; weekly update check).

**Public check:** leave out the home IP shown in Docker Hub's rate-limit headers.

**Outline:** (filled in at approval)

**Effort:** (filled in at approval: `TIL` or `post`)

**Priority:** (filled in at approval: `next`, `soon`, `someday`)

**Published:** (URL, once live)
