# The phone that booted once: three suspects for one boot loop

**Angle:** When an old phone with a GSI boots fine once and then loops, check the pattern
(first boot after a format vs every boot after) before trusting the most recent change.

**Story beats:**
- Symptom: a Galaxy A10 on a LineageOS GSI booted, then after a Magisk root attempt it
  looped into TWRP.
- Suspect 1, Magisk: real but partial. TWRP's image header claims security patch 2099-12,
  the boot image 2023-02; booting Android through the patched recovery upgraded the
  encryption keys to "2099", and the normal boot then counted as a downgrade.
- Suspect 2, the patch date: fixed by rewriting 2 bytes, yet the loop came back.
- Actual cause: the vendor fstab's Samsung hardware file encryption (`fileencryption=ice`).
  The GSI sets it up on the first boot after a format and can't unlock it on the next one.
  Every "fix" looked good because each came with a format.
- How it was found: a plain restart with no Magisk involved also looped.
- Fix: drop the flag, format once more; two boots in a row. Then the charge limit without
  root: Samsung's own `store_mode` set by a 3-line init rule.
- Lesson: test the *second* boot. A fix that comes with a wipe proves nothing on boot one.

**Evidence:** Phone log 2026-12-11 (both entries).

**Public check:** device serial and download-mode DID, home IPs. Otherwise nothing.

**Outline:** (filled in at approval)

**Effort:** (filled in at approval: `TIL` or `post`)

**Priority:** (filled in at approval: `next`, `soon`, `someday`)

**Published:** (URL, once live)
