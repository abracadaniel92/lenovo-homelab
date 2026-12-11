# An old Galaxy A10 as the homelab's third pair of eyes

**Angle:** A drawer phone can become an always-on lab monitor and status screen in an
afternoon, without root and without Docker, if you let the kernel and plain HTML do the work.

**Image:** `assets/2026-12-11-phone-dashboard.png` (copy in portfolio_v2 `public/blog/galaxy-a10-dashboard.png`) (the landscape dashboard in the kiosk
app, owner's screenshot). Shows only hostnames already public in the repo; no IPs.

**Story beats:**
- The goal: a device separate from lemongrab and the Pi that notices when they (or the
  internet) go away, reads the UPS, and shows it all on a screen next to the server.
- Flashing: unlocked bootloader, official TWRP, a LineageOS 21 GSI. The phone turned out
  to be 32-bit userspace, so the usual `arm64` image would never have booted
  (`a64` instead). The first system write silently lost its last 4 MB; only a checksum of
  the written partition caught it.
- The boot loop with three suspects (see the separate candidate
  `2026-12-11-phone-boot-loop-three-suspects.md`; fold it in as one section or keep it as
  its own post): Magisk, a 2099 patch date in TWRP, and the real cause, Samsung's hardware
  file encryption that the GSI can set up but never unlock again.
- No root in the end: Magisk-in-recovery hangs, `adb root` kills USB. The charge limit came
  from Samsung's own shop-display mode (`store_mode`), set by a three-line init rule. The
  kernel now holds the battery instead of an app.
- Linux userspace: Termux with key-only SSH started at boot. Debuggable Termux builds let
  lemongrab configure it over `adb run-as` without touching the phone.
- Monitoring both ways: the phone pings lemongrab, the Pi and the internet and reads NUT
  every 5 min, pushing ntfy only on state changes (and retrying after an internet outage);
  lemongrab's hourly health check watches the phone and its battery over USB.
- The screen: plain HTML written by the same shell script, served on localhost by busybox,
  shown full-screen in an open-source kiosk app. Sparklines on a fixed scale, tap a tile
  for details, pages fall back to the dashboard on their own.
- Lessons that transfer: check the CPU ABI before picking a GSI; verify the written image,
  not the command's exit code; test the second boot; look for the vendor's own knob before
  reaching for root.

**Evidence:** Phone log 2026-12-11 (all entries); commits 6642074, 1a44ccb, 01d76dc,
78e7660, d16eabd, 72ad358, cfd1997.

**Public check:** device serial and download-mode DID (visible in the owner's photos of
the download screen: do not use those photos), the ntfy topic URL, home IPs and the Wi-Fi
name. The dashboard image is fine as is.

**Outline:** 1. Unlocking (vanishing toggle, hidden KG state, safe mode by accident) ·
2. The flash (32-bit `a64`, 4 missing MB) · 3. The boot loop that wasn't Magisk ·
4. No root, so `store_mode` · 5. Watching both ways · 6. The screen · 7. What I'd do differently.
Merged in `2026-12-11-phone-boot-loop-three-suspects` (now section 3).

**Effort:** post (~1300 words)

**Priority:** next. Draft written 2026-12-11: `portfolio_v2/blog/drafts/galaxy-a10-homelab-status-screen-without-root.md` (one open QUESTION: where `store_mode` holds the battery).

**Published:** https://gmojsoski.com/blog/galaxy-a10-homelab-status-screen-without-root (2026-12-11)
