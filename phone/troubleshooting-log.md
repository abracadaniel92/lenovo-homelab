# Troubleshooting Log: Phone (Galaxy A10)

Changes, incidents and fixes on the Galaxy A10 out-of-band node. Newest first.
Same format as the lemongrab log at
[`docs/reference/troubleshooting-log.md`](../docs/reference/troubleshooting-log.md).
The IMEI and serial number are kept out of this public repo.

## [2026-12-21] Correction: the outage was the phone's Wi-Fi, not Pi-hole

The "Off Wi-Fi" entry below blames DNS. Wrong: DNS failed only because nothing
got through. Evidence:
- `~/.lab-watch/*.hist` on the phone: internet (1.1.1.1), lemongrab and Pi
  pings by IP all `fail` from 13:30 to 14:35, `ok` again from 14:40 (after the
  Wi-Fi off/on). UPS `unknown` in the same window.
- `dumpsys wifi`: the phone kept rejoining POSOHIN (RSSI about -40) and got a
  DHCP lease every few minutes (`CMD_IP_CONFIGURATION_SUCCESSFUL`), then lost
  it again (`CMD_IP_CONFIGURATION_LOST`, Android's neighbour-reachability check).
  So it could join the router but could not reach any host on the LAN.
- Reconnecting many times did not help; one Wi-Fi off/on (a full reset of the
  Wi-Fi chip) fixed it at once. Points at the phone's Wi-Fi driver getting
  stuck, not at the router or Pi-hole. Same pattern on 2026-12-18 about 09:00
  (blocklist entries plus a 🚨 at 09:21).

The auto Wi-Fi off/on in `75-phone.sh` is therefore the right fix. The Pi-hole
log was not read: lemongrab's key is not authorised on the Pi (port 222 says
`Permission denied (publickey)`), and it was not needed.

## [2026-12-21] Health check turns Wi-Fi off/on when the phone is unreachable

**Change (lemongrab, live via /opt/homelab):** `scripts/health.d/75-phone.sh`:
if port 8022 does not answer but `adb get-state` says `device`, it turns the
phone's Wi-Fi off and on over USB and rechecks for 60 s. Back up: ⚠️ "Lab
phone was off Wi-Fi". Still down: the usual 🚨. Adds up to ~2 min to the
hourly run, and only while the phone is down (the unit has no start timeout).

**Verification:** shellcheck clean. Real phone: "SSH up, battery 67%, charge
cap on", no toggle. Copy with fake IP 192.0.2.1: toggled, then 🚨 after 1m57s;
the real phone was back on POSOHIN and the check passed again afterwards.

## [2026-12-21] Off Wi-Fi: Android blocked the router after DNS failures

**Symptom:** "🚨 Lab phone unreachable". Phone on, USB adb fine, sshd and
crond running, but Wi-Fi was "enabled, not connected" and the IP did not answer ping.

**Cause:** from about 13:30, Android's connectivity probes failed because DNS
lookups via Pi-hole (192.168.1.98) failed (`UnknownHostException`). Each
failure put the only access point (POSOHIN, `d6:92:5e:23:a9:09`) on Android's
blocklist (`REASON_NETWORK_VALIDATION_FAILURE`), for longer each time. The
last block ran to 00:56 the next day. At 14:30 Pi-hole answered normally from
lemongrab, so the DNS problem had passed but the block was still on. Why DNS
failed is unknown (no SSH to the Pi on port 22 from lemongrab to check its log).

**Fix (live, over USB adb from lemongrab):**
`adb shell 'cmd wifi set-wifi-enabled disabled; sleep 3; cmd wifi set-wifi-enabled enabled'`
(turning Wi-Fi off and on clears the blocklist).

**Verification:** Wi-Fi connected to POSOHIN, network VALIDATED; port 8022
open; `75-phone.sh` with stub notifiers: "Phone: SSH up, battery 67%, charge cap on".

## [2026-12-11] Main screen is now Lemmy (lab pet) on lemongrab

**Change:** `lab-watch.sh` writes the four-tile dashboard to `~/www/status.html`
(reloads to `/` every 5 min) and a tiny launcher as `~/www/index.html` (the
kiosk home URL, unchanged): it opens `http://192.168.1.97:8103/pet` when the
phone's own checks are all fine and lemongrab answers within 4 s, otherwise
`status.html`. Detail pages go back to `status.html`. Footer buttons Heartbeat
and Lemmy. The pet page hands back to `/` every 5 min and jumps to
`status.html` if lemongrab stops answering for 90 s; the heartbeat page
returns to `/` after 10 min. Server side: lemongrab log, same date.

**Verification:** deployed with scp, ran `lab-watch.sh` once; `index.html`
launcher present; screenshot after the kiosk's own reload shows the pet page.
`am start` is refused while the kiosk is pinned (error 101): wait for its reload.

## [2026-12-11] Status page on the phone screen

**Change:** `lab-watch.sh` writes `~/www/index.html` (state per check in
`~/.lab-watch/<name>.now`); `busybox` package, `busybox httpd` on
127.0.0.1:8080 added to the boot script; `stay_on_while_plugged_in 7` over
adb; page opened in Jelly with `am start -a VIEW`.

**Gotcha:** `pgrep -f "busybox httpd"` inside an `ssh ... '...'` command
matches the ssh shell's own command line, so the "already running?" guard
skipped the start. Just start it (the boot script does).

**Verification:** fake-outage test (lemongrab = 192.0.2.1): red "DOWN since",
UPS grey "unknown", others green. Real page: four green boxes, screenshot via
`adb exec-out screencap -p`. Port 8080 not reachable from lemongrab (localhost
only).

## [2026-12-11] Monitoring both ways

**Goal:** the phone as a third monitor, and lemongrab watching the phone.

**Change (phone):** `netcat-openbsd`, `cronie`; `~/lab-watch.sh` (repo
`phone/termux/lab-watch.sh`) via crontab `*/5`; `crond` added to the boot
script; ntfy topic URL copied from lemongrab to `~/.ntfy_topic_url` (600).
Android denies Termux read access to `/sys/class/power_supply/battery/*`, so
the battery is checked from lemongrab instead.

**Change (lemongrab, live via /opt/homelab):** `scripts/health.d/75-phone.sh`.

**Verification:** lab-watch self-test with a fake lemongrab IP: no push on
run 1, one 🚨 on run 2, none on run 3, one ✅ on recovery. Real run: all four
checks up, NUT `ups.status "OL"`. One real test push from the phone: HTTP 200.
75-phone.sh sourced with stub log/notify: real phone "SSH up, battery 100%,
charge cap on"; fake IP gives "🚨 Lab phone unreachable". First hourly run
as root (13:48): "Phone: SSH up, battery 100%, charge cap on".

## [2026-12-11] Termux with key-only SSH on boot

**Goal:** a Linux userspace without root, reachable over SSH after any reboot.

**Change:** Termux 0.118.3 (`armeabi-v7a`) and Termux:Boot 0.8.1 from the
projects' GitHub releases; both SHA-256 match the release checksum files
(hashes in `~/phone-flash/SHA256SUMS`). Setup wizard skipped over adb
(`device_provisioned 1`, `user_setup_complete 1`). Configured from lemongrab
via `adb shell run-as com.termux` (debuggable builds):
- The auto-picked mirror (`mirrors.krnk.org`) refused connections, so
  `apt` could not find `openssh`. Pinned `sources.list` to
  `https://packages-cf.termux.dev/apt/termux-main stable main`.
- `openssh`, `termux-services`; `PasswordAuthentication no`,
  `KbdInteractiveAuthentication no`; `authorized_keys` = owner's key +
  `goce@lemongrab` (not the restricted rrsync/tunnel keys).
- `~/.termux/boot/start-sshd`: `termux-wake-lock; sshd`.
- Doze whitelist and background appops for both apps.

**Verification:** after `adb reboot`, with nobody touching the phone,
`ssh -p 8022 192.168.1.62` from lemongrab logs in; password auth gives
`Permission denied (publickey)`. `store_mode=1` survived the reboot.
RAM: 1.7 GB total, ~690 MB available.

**Follow-up (same day):** owner added router static lease "samsung-phone" `fc:de:90:27:c1:ad` → 192.168.1.62 (phone uses its hardware MAC on this network, so the lease matches).

## [2026-12-11] Root attempt, boot loops, encryption off, charge cap

**Goal:** root for an 80/70 charge limit (no SIM, so SMS is parked).

**Magisk (failed):** patched TWRP in the Magisk app ("Recovery Mode"),
flashed to RECOVERY. Phone boot-looped. Two separate problems:
1. TWRP's boot header claims patch level **2099-12**, boot says 2023-02.
   Booting Android via recovery upgraded the keymaster keys to 2099, so the
   normal boot could no longer unlock `/data`. Fix: rewrote the 4-byte
   os_version field in copies of both images to 2023-02
   (`*-p202302.img`, hashes in `~/phone-flash/SHA256SUMS`).
2. Even with matching patch levels, the Magisk path never finishes booting
   (it runs Android on TWRP's Android 11 kernel). Plain
   `twrp-3.7.0_11-0-a10-p202302.img` is back in RECOVERY.

**Real cause of the loops:** after every `twrp format data` the first boot
worked and every later boot fell back to TWRP after ~75 s. The vendor fstab
had `fileencryption=ice`; the GSI sets up FBE on first boot and can't unlock
it again. Fix (owner approved, data unencrypted from now on): in TWRP
`sed -i "s/,fileencryption=ice//" /vendor/etc/fstab.exynos7884B`
(original backed up to `~/phone-flash/backup/`, sha256 `0c71599f…`), then
`twrp format data`. Verified: two boots in a row, `ro.crypto.state=unsupported`.

**`adb root` (failed twice):** with or without "Rooted debugging", adbd's
restart as root drops the phone off USB entirely until a restart. Don't use.

**Charge cap (works):** system fs had `shared_blocks`; in TWRP
`e2fsck -fy -E unshare_blocks /dev/block/by-name/system`, mounted rw, added
`/system/etc/init/store-mode.rc` (repo copy `phone/system/store-mode.rc`,
`system_file` label): `on property:sys.boot_completed=1` →
`write /sys/class/power_supply/battery/store_mode 1`.
Verified after reboot: `store_mode=1`, `status=Discharging` at 100% with USB
connected; kernel log shows `store_mode(1)`.

**To verify:** where charging resumes and stops (Samsung default is 60/70,
compiled into the kernel, not logged). Check `capacity`/`status` in a day or two.

## [2026-12-11] Unlock, TWRP and LineageOS 21 GSI

**Goal:** turn the A10 into an always-on lab node (see `README.md`).

**Phase 1, tools and files (lemongrab):** `adb`, `fastboot`, `heimdall-flash`
2.1.0 from Debian (2.1.0 is already Grimler's fork). Files in
`~/phone-flash/dl`, hashes in `~/phone-flash/SHA256SUMS`:

| File | Source | Check |
|---|---|---|
| `twrp-3.7.0_11-0-a10.img` | dl.twrp.me/a10 | SHA-256 matches, TeamWin PGP signature good |
| `lineage-21.0-20261109-UNOFFICIAL-a64_bvN.img.gz` | sourceforge.net/projects/andyyan-gsi | SHA1 + MD5 match SourceForge |
| `Magisk-v31.1.apk` | github.com/topjohnwu/Magisk releases | SHA-256 matches release page |
| `vbmeta-disabled.img` | `avbtool.py make_vbmeta_image --flags 2 --padding_size 4096` (AOSP) | generated |

The phone reported `ro.product.cpu.abi=armeabi-v7a`, so the `a64` GSI was
picked over `arm64`; `ro.vndk.lite` empty, so not the vndklite build.

**Phase 2, unlock (owner):** download mode, long-press Vol Up, confirm.
`ro.boot.flash.locked=0`, verified boot orange. OEM unlocking toggle vanished
afterwards; download mode (button entry) showed `KG STATE: Checking`,
`OEM LOCK: OFF (U)`, so no 7-day Prenormal wait.

**Phase 3, flash:**
`heimdall flash --VBMETA vbmeta-disabled.img --RECOVERY twrp-3.7.0_11-0-a10.img --no-reboot`
(both OK), then straight into TWRP (works on bootloader rev 9 despite the XDA
thread saying "Binary 8"). In TWRP over adb: `twrp format data`, then wrote
the unpacked GSI to `/dev/block/by-name/system`.

**Problem:** `adb exec-in 'dd of=/dev/block/by-name/system bs=4194304' < img`
finished without error but the partition's SHA-256 did not match. Pulling the
tail back showed exactly the last 3,956,736 bytes (the final partial 4 MiB
block) were never written. Rewriting the tail via `exec-in` again lost it
again. Toybox `dd` also rejects `conv=fsync` and aborts on `ftruncate` of a
block device without `conv=notrunc`.

**Fix:** `adb push` the last chunk to `/tmp`, then
`dd if=/tmp/last.bin of=/dev/block/by-name/system bs=4096 seek=<off/4096> conv=notrunc`.
Then `e2fsck -fy` + `resize2fs` (436317 → 868352 blocks of 4 KiB).

**Verification:** SHA-256 of the first 1,815,896,064 bytes of the partition
= image SHA-256 (`74d8cc04…df08`). Booted to LineageOS
`21.0-20261109-UNOFFICIAL-a64_bvN`, `sys.boot_completed=1`, USB charging,
Wi-Fi enabled, `Samsung RIL v4.0` with both `rild` running (no SIM yet).

**Open:** SMS not tested yet (needs a SIM). Root not done.
