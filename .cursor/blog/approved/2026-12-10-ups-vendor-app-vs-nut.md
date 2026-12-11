# The UPS app that would never have shut my server down

**Angle:** A vendor UPS desktop app looked fine on a headless Linux server reached over RDP, but it would have silently failed at the one job a UPS has: shutting the machine down cleanly. Swapped for NUT, with phone alerts and a Pi as secondary.

**Story beats:**
- Green Cell's GC UPS has a Linux build that isn't on its download page; its installer makes every input device world-readable (0666), so a narrower udev rule was written instead
- First launch: no window, process alive. Root cause: user mode logs to `/var/log/gcups/u/<uid>` and crashes on EACCES before drawing
- The real catch: its shutdown is a plain `shutdown -h` as the user; from an xrdp session polkit answers `challenge`, so on low battery nothing would happen
- "Run as service" exists in the code but its UI toggle was removed in 1.1.10; the app also only runs while someone is logged in
- Two programs can't share the UPS's USB, so it's one or the other: switched to NUT (nutdrv_qx for the 0001:0000 Megatec chip), boot-started, ntfy pushes via NOTIFYCMD
- Pi added as NUT secondary: on FSD it shuts down first, lemongrab follows
- Lesson: test the failure path of a safety tool, not just its dashboard

**Evidence:** lemongrab log 2026-12-10 (three UPS entries), Pi log 2026-12-10; commits 624774f, 766f041, 438a97a, cd245fa.

**Public check:** Leave out the ntfy topic, NUT passwords, and LAN IPs if preferred.

**Outline:**
1. A vendor UPS app on a server I reach over RDP
2. No window: the /var/log crash
3. The check that mattered: `CanPowerOff` says "challenge"
4. Why not both: one USB device, one owner; NUT + ntfy + the Pi as secondary
5. Test the failure path of a safety tool

**Effort:** TIL (about 300 words)

**Priority:** next

**Publish with:** the other one of `2026-12-10-ups-vendor-app-vs-nut` / `2026-12-10-reboot-left-29-containers-without-dns`, in the same push, December 2026. The UPS draft links to the DNS post. Drafts: portfolio_v2 `blog/drafts/ups-app-not-allowed-to-shut-down-server.md` and `blog/drafts/docker-containers-no-dns-after-reboot.md`.

**Published:**
