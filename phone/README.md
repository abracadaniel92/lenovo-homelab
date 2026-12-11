# Phone: Galaxy A10 out-of-band node

**Status (2026-12-11):** bootloader unlocked, TWRP in recovery, LineageOS 21
GSI booted. Not done yet: root (Magisk), charge limit, Debian chroot, SMS
alerts, NUT client, monitoring. Log: `troubleshooting-log.md` (this folder).

## What it is for

1. Out-of-band SMS alerts when the internet, the Cloudflare tunnel or
   lemongrab is down (ntfy and healthchecks.io can't reach anyone then).
2. A third monitor on hardware separate from lemongrab and the Pi.
3. NUT client of lemongrab's Green Cell UPS (`greencell@192.168.1.97`).
4. Later: full-screen status page.

## Hardware and software

| | |
|---|---|
| Model | Samsung Galaxy A10, SM-A105FN/DS, Exynos 7884B, 2 GB RAM, 32 GB |
| Stock before flashing | Android 11, A105FNXXS9CWB2, bootloader revision 9 |
| Userspace | 32-bit (`armeabi-v7a`), so GSIs must be `a64` (not `arm64`) |
| Treble | yes, system-as-root, VNDK 30, not VNDK-lite. No dynamic partitions |
| Recovery | TWRP 3.7.0_11-0-a10 (official, dl.twrp.me) |
| System | LineageOS 21.0 TrebleDroid GSI by AndyYan, `a64_bvN` (SourceForge `andyyan-gsi`, folder `lineage-21-pre-qpr2-td`) |
| vbmeta | blank, `--flags 2`, made with AOSP `avbtool.py` |
| Knox | tripped (warranty bit 1). KG STATE was `Checking` after unlock |

Flashing files and `SHA256SUMS` live on lemongrab in `~/phone-flash/`
(outside the repo; nothing under `/opt/homelab`).

## Gotchas

- `adb reboot download` hides the status text (KG STATE, OEM LOCK). Enter
  download mode with the buttons to see it: power off, unplug, hold
  Vol Up + Vol Down, plug USB in, **tap** Vol Up (a long press opens the
  unlock menu).
- After the unlock the Developer options "OEM unlocking" toggle disappears.
  That is normal; check KG STATE in download mode instead.
- Recovery: from download mode hold Vol Down + Power, and the instant the
  screen goes black switch to Vol Up + Power. Holding Vol Down into the
  Android boot gives safe mode instead.
- Heimdall partition names: `BOOT`, `RECOVERY`, `VBMETA`, `SYSTEM`, `USERDATA`.
- Writing system from TWRP: `adb exec-in dd` drops the last few MB of the
  stream, and toybox `dd` needs `conv=notrunc` on a block device. Always
  compare the SHA-256 of the written partition before rebooting
  (log 2026-12-11).
