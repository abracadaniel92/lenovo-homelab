# Troubleshooting Log: Phone (Galaxy A10)

Changes, incidents and fixes on the Galaxy A10 out-of-band node. Newest first.
Same format as the lemongrab log at
[`docs/reference/troubleshooting-log.md`](../docs/reference/troubleshooting-log.md).
The IMEI and serial number are kept out of this public repo.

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
