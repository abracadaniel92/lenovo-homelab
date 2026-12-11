# Phone: Galaxy A10 out-of-band node

**Status (2026-12-11):** bootloader unlocked, TWRP in recovery, LineageOS 21
GSI boots reliably, charge cap on (`store_mode`). No root (see below). No SIM,
so SMS alerts are parked. Termux with key-only SSH starts on boot. Monitoring
both ways and a status page on the screen (below). Log: `troubleshooting-log.md` (this folder).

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
| Recovery | TWRP 3.7.0_11-0-a10 (official, dl.twrp.me), header patch level rewritten 2099-12 → 2023-02 (`twrp-3.7.0_11-0-a10-p202302.img`) |
| Encryption | **off**: `fileencryption=ice` removed from `/vendor/etc/fstab.exynos7884B` (original in `~/phone-flash/backup/`). Data on the phone is readable by anyone holding it |
| Charge cap | `phone/system/store-mode.rc` in `/system/etc/init/`: sets Samsung `store_mode=1` at boot; the kernel then holds the battery around 60-70% |
| Root | none. Magisk-in-recovery hangs (boots Android on TWRP's kernel); `adb root` kills the phone's USB until a restart |
| Userspace (Linux) | Termux 0.118.3 + Termux:Boot 0.8.1, GitHub `armeabi-v7a` debug builds (termux/termux-app, termux/termux-boot). Mirror pinned to `packages-cf.termux.dev` |
| SSH | `ssh -p 8022 192.168.1.62` (Termux user `u0_a212`), keys only: owner's key + `goce@lemongrab`. Started by `~/.termux/boot/start-sshd` (`termux-wake-lock; sshd`). IP reserved on the router (static lease "samsung-phone", hardware MAC `fc:de:90:27:c1:ad`) |
| System | LineageOS 21.0 TrebleDroid GSI by AndyYan, `a64_bvN` (SourceForge `andyyan-gsi`, folder `lineage-21-pre-qpr2-td`) |
| vbmeta | blank, `--flags 2`, made with AOSP `avbtool.py` |
| Knox | tripped (warranty bit 1). KG STATE was `Checking` after unlock |

Flashing files and `SHA256SUMS` live on lemongrab in `~/phone-flash/`
(outside the repo; nothing under `/opt/homelab`).

## Monitoring

- **Phone → lab:** `phone/termux/lab-watch.sh` (copied to `~/lab-watch.sh` on
  the phone), Termux `crond` every 5 min. Pings internet (1.1.1.1), lemongrab,
  Pi; reads `ups.status` from lemongrab's NUT (`nc` to port 3493, no login).
  ntfy push on state change only, to the same topic as lemongrab
  (`~/.ntfy_topic_url` on the phone, never in the repo). Pushes that fail
  (internet down) retry each run, so outages are reported once it's back.
- **lemongrab → phone:** `scripts/health.d/75-phone.sh` (hourly): SSH port
  8022, battery and `store_mode` over USB adb. 🚨 if unreachable or battery
  under 40%, ⚠️ if the charge cap is off.
- Boot script `~/.termux/boot/start-sshd` starts `sshd`, `crond` and
  `busybox httpd -p 127.0.0.1:8080 -h $HOME/www` (phone-local only, not on the LAN).

## Status page

**Main screen since 2026-12-11:** `index.html` is a launcher: Lemmy + lemongrab
health (`http://192.168.1.97:8103/pet`, `docker/labscreen/`) when all is well,
else the dashboard below, now `status.html`.

Landscape dashboard written by `lab-watch.sh` to `~/www/` each run (phone in a
holder, screen locked to landscape: `accelerometer_rotation 0`,
`user_rotation 1`):
- `index.html`: overall chip, clock, four tiles (Internet, lemongrab, Pi, UPS)
  with ping ms or UPS volts/load, a 3-hour line, and a strip with one tick
  per check. JS only for the clock and an amber "no new data" warning after
  12 min.
- `d-<name>.html`: tapping a tile opens the last 3 hours of that check. The
  lemongrab/Pi pages link to their Uptime Kuma (`:3001`), the UPS page lists
  every NUT variable. Detail pages return to the dashboard after 2 min.

Shown full-screen in Webview Kiosk (`uk.nktnet.webviewkiosk` 0.26.29, GitHub
release, sha256 in `~/phone-flash/SHA256SUMS`), home URL
`http://127.0.0.1:8080/`: Appearance → Address Bar Mode "Hidden",
Immersive Mode "Always On"; set as default launcher; App pinning on, pinned
with the control panel's Lock, Web Lifecycle → Lock on Launch. Control panel:
hold Back, or tap the top-left corner 10 times. Screen stays on while plugged in
(`stay_on_while_plugged_in 7`).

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
- **Never boot Android through recovery** (Magisk recovery mode, `adb reboot recovery`
  with a patched image): it hangs, and with mismatched patch levels it also
  spoils the data keys.
- **Do not run `adb root`**: USB drops until a phone restart.
- The GSI's system fs had `shared_blocks` (read-only). It was unshared in
  TWRP with `e2fsck -fy -E unshare_blocks`; to change files, mount it in TWRP
  with `mount -t ext4 -o rw /dev/block/by-name/system /mnt/gsi` and set
  `chcon u:object_r:system_file:s0` on new files.
- `ro.adb.secure=0` on this GSI: adb needs no "Allow" tap. Keep wireless
  debugging off.
- Termux packages can be driven from lemongrab without touching the phone:
  the GitHub builds are debuggable, so `adb shell run-as com.termux ...` works
  (set `HOME`, `PREFIX`, `PATH` to the Termux paths).
- Termux and Termux:Boot are on the battery-optimisation whitelist
  (`dumpsys deviceidle whitelist +com.termux`, `+com.termux.boot`) and allowed
  to run in the background (`cmd appops set ... RUN_ANY_IN_BACKGROUND allow`).
- Writing system from TWRP: `adb exec-in dd` drops the last few MB of the
  stream, and toybox `dd` needs `conv=notrunc` on a block device. Always
  compare the SHA-256 of the written partition before rebooting
  (log 2026-12-11).
