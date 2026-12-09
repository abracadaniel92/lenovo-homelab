# Troubleshooting Log: Terra (offsite backup box)

Changes, incidents and fixes on the Terra. Newest first. Same format as the
lemongrab log at [`docs/reference/troubleshooting-log.md`](../docs/reference/troubleshooting-log.md);
the Pi has its own at [`pihole/troubleshooting-log.md`](../pihole/troubleshooting-log.md).

## 2026-12-09: Terra and offsite HDD dropped; no damage found

**Symptom:** the owner dropped the Terra with the USB HDD attached at about
09:17 while it was running.

**Timeline (journal, `last -x`):**
- Boot from 11-29 06:00 ran until **09:17:01** (last line: hourly cron), then
  stopped with no shutdown: power lost in the drop. Journal marked dirty on
  next start, as expected.
- 09:19 boot: the **HDD was not detected at boot**. It reappeared at 09:21:51
  on USB port `2-3` (it was `2-4` before), so the drop pulled the enclosure's
  cable and the owner plugged it back into another port. `/mnt/offsite` stayed
  unmounted that boot (`nofail`); the guards worked and nothing was written to
  the SSD.
- 09:26 clean power-off by the owner, 09:26:45 boot: HDD found at boot,
  `/mnt/offsite` mounted 09:27:12, rest-server on `10.8.0.4:8000`.

**Check (read-only; root parts via `~/drop-diag.sh`, which the owner ran;
output in `~/drop-diag.out`):**
- **Toshiba (offsite):** SMART PASSED. Free-fall stats **Overlimit Shock
  Events 0**, G-Sense 0, Disk_Shift 0, Load_Friction 0, load retry 0,
  mechanical start failures 0. Reallocated / pending / offline-uncorrectable /
  reported-uncorrectable all 0, UDMA CRC 0, SATA phy counters all 0, error log
  empty. Power-Off_Retract 11 -> **12** (= high-priority unload events 12):
  the one emergency park from today's power loss. LCC 7471 (4448 on 11-18,
  ~144/day, unchanged). 31 C. Read Recovery Attempts 3 (no earlier baseline;
  record it now and watch it). APM still 254 on the new port.
- **Internal SSD:** SMART PASSED, error log empty, CRC 0, 0 % endurance used.
- **Filesystems:** ext4 superblock `clean` on both `sdb1` and `sda2`, no
  recorded errors. No I/O, USB reset, `EXT4-fs` error or MCE lines in any of
  the three boots.
- **Rest of the box:** no failed units, CPU 49 C, RAM fine, Wi-Fi 0 % loss to
  `10.8.0.1` (~16 ms), watchdog timer firing.
- SMART short self-test on the Toshiba: **passed** (09:42), 0 bad sectors.

**Not explained:** the 11-29 06:00 reboot (no shutdown, previous boot started
11-25). Power-Off_Retract did not rise for it (still 11 until today), so the
HDD kept power: a freeze plus `wdat_wdt` reset, not a power cut, like 11-16.

**Outcome:** no damage found. Follow-ups: confirm tonight's restic snapshot
lands (lemongrab health check) and that the next weekly `restic check` is
clean; compare Read Recovery Attempts and LCC at the ~12-18 monthly check.
Optional: a full read-only surface scan (`smartctl -t long`, a few hours) if
anything above moves.

## 2026-11-18: Weekly review: open items

First Terra weekly review. Lessons and blog candidates were done in lemongrab's
review the same day (3 lessons applied, `pending/` queues empty).

**Closed:**
- Uptime Kuma reboot survival (from log 11-06): Kuma answered on
  `127.0.0.1:3001` after the owner's reboot at 10:43 today.
- Snapshot integrity / `restic check` (from log 10-20): closed in lemongrab's
  review; the health-check log shows a fresh Terra snapshot every night
  11-10 to 11-18, and a weekly `restic check` now runs.
- Nightly snapshots since 10-28 (from log 11-04): covered by the same
  lemongrab check plus no watchdog `backup` stamp.
- Terra watchdog half of the unplug test (carried in lemongrab's review): was
  already done, see the 10-21 entry (backup push sent 09:11:56). lemongrab's
  next review can close it.
- Monthly `Load_Cycle_Count` check (from log 10-26, due ~11-26), done early
  at owner's request: udisks2 at 13:39 reads **4448** (2389 on 11-04 09:01,
  so ~145/day, steady); reallocated, reallocated-event, pending,
  offline-uncorrectable and load-retry all 0; 32 C. Next check ~2026-12-18.
- Older items (udev APM rule, `BindsTo=`, noisy wg/site alerts, parking cause,
  10-22 run): closed by later entries.

**Dropped:**
- Cause of the 10-30 04:31 unclean reboot (from log 11-04): owner says it
  was an office power outage.

**Carried over:**
- Ethernet into `eno1`, then `nmcli radio wifi off` (from log 11-12, decided
  11-18): pending, the office Ethernet ports don't work for now. Wi-Fi was
  clean at 13:35 (0 % loss to `10.8.0.1`, ~16 ms).
- Uptime Kuma first-run setup (from log 11-06), open since 11-06: still
  redirects to `/setup-database`; owner will create the admin user, monitors
  and the ntfy alerts later.

**Also noted:** the 10:43 reboot today was the owner's.

**Reverse conditions:** the 11-12 (evening) "Reverse if it still asserts"
triggered on 11-18; already acted on (Ethernet decision, blocked above). No
other triggered: LCC ~145/day, reallocated/pending 0, no line drop over 10 min.

**Drift:** `/mnt/offsite` mounted (131 G of 1.8 T), `restic-rest-server` and
docker active, `terra-watchdog.timer` on its 10-min schedule, no watchdog
stamps. Checkout on `feature/2026-11-18-terra-wifi-asserts` (main merged in).

## 2026-11-18: Wi-Fi firmware asserting nonstop again; 11-16 reboot was a power loss

**Check (read-only; journal and SMART via a root script the owner ran):**
- **Packet loss is back:** 2 min of pings, **62 % loss** to both `10.8.0.1`
  (over WireGuard) and `1.1.1.1`, RTT up to 1.2 s; signal -45 dBm, power save
  still `disable`. The watchdog set `net-strike` at 10:08.
- **iwlwifi `SYSASSERT` storm from 09:43 today**, still running at 10:19
  (about 5-24 matching lines per minute, highest during the ping test). None
  between the 11-12 15:44 boot and 09:43 today, so power save off held for
  ~5 days and is not the fix. Start matches the first SSH session of the day;
  heavier traffic looks like the trigger (not proven).
- **11-16 reboot was not a hung shutdown:** the 11-12 15:44 boot's journal
  stops mid-routine at 11-16 11:23:04 with no shutdown and no iwlwifi error;
  new boot 11:25. Offsite Power-Off_Retract_Count 10 -> 11, so most likely a
  power loss (or a freeze then `wdat_wdt` reset).
- **Healthy otherwise:** load 0.17 on 2 cores, PSI ~0, RAM 1.0/7.4 G, no swap,
  CPU 46 C, `/` 21 %, `/mnt/offsite` 131 G, no failed units, iwlwifi IRQ
  thread negligible. SMART PASSED on both; Toshiba 0 realloc/pending/uncorr.,
  33 C, LCC 4425 (~145/day, unchanged).

**Decision (owner):** plug Ethernet into `eno1`. `Wired connection 1` (DHCP,
autoconnect) gets route metric 100 vs Wi-Fi 600, so it wins with no config;
nftables only matches `wg0`, so nothing else changes. Once wired is proven,
turn the radio off (`nmcli radio wifi off`) so the asserting card can't hang
shutdowns. Verify: `ip route | head -1` shows `dev eno1`, ~0 % loss to `10.8.0.1`.

## 2026-11-12 (evening): Wi-Fi power save off; firmware is already the last release

**Change (live, Terra, owner ran it):** `nmcli con mod "<office SSID>"
802-11-wireless.powersave 2` + `con up`. It stays on Wi-Fi for at least this
week (no Ethernet yet).

**Verification:** `802-11-wireless.powersave` reads `disable`; `wlo2`
connected; 10/10 pings to `10.8.0.1`, RTT 10-115 ms.

**Firmware check (read-only):** the card is PCI `8086:31dc` (sub `02a4`), the
Gemini Lake CNVi in the 9000 series (9560/9462 family). The driver loads
`iwlwifi-9000-pu-b0-jf-b0-46.ucode` (the crash dumps show `umac major 0x2E` =
46). `firmware-iwlwifi` 20250410-2 is the trixie candidate, and **-46 is the
last firmware Intel released for the 9000 series**, so no newer package
(backports included) has newer firmware for this card. Module params:
`iwlwifi power_save=N` (already off by default), `uapsd_disable=3`,
`iwlmvm power_scheme=2` (balanced). Nothing in `/etc/modprobe.d/` for iwl.

**Watch:** count asserts over the week with
`sudo journalctl -k --since 2026-11-12 | grep -c SYSASSERT` (expect 0 after
15:44 if power save was the trigger).

**Reverse if** it still asserts: next step is `options iwlmvm
power_scheme=1` in `/etc/modprobe.d/iwlwifi-terra.conf` (always-on radio),
then a USB Ethernet adapter or the cable.

## 2026-11-12 (later): Wi-Fi firmware crashes precede each shutdown; shutdowns hang

**Symptom (owner):** stuck on boot, slow and unresponsive over SSH.

**Check (read-only; system journal read via a root script the owner ran):**
- **iwlwifi firmware crashes** (`ADVANCED_SYSASSERT`, "Start IWL Error Log
  Dump") on 10-21 09:11, 11-04 14:13, **11-12 11:03:09** and **11-12 15:42:21**
  (that one adds "Failing on timeout while stopping DMA channel 8"), plus
  regular "missed beacons exceeds threshold" bursts. The two today each came
  **~30 s before an orderly shutdown** (poweroff 11:03:42, shutdown 15:42:50).
- The "crashes" in `last -x` are **not kernel crashes**. 11-11 19:14 was an
  orderly `systemd-reboot` (the hardware watchdog `wdat_wdt`, 10 min, armed for
  the final stage), and both of today's journals end at "Journal stopped" like
  a normal shutdown. They show as `crash` because the final stage never
  finished. At the 15:44 boot the offsite ext4 needed **"recovering journal"**
  (21 s fsck) and the EFI FAT had its dirty bit set, so the final unmount or
  power-off hung, most likely on the wedged Wi-Fi card. The next boots came
  5 min (11-11) and 11 min (11-12 11:03 to 11:14) later. The offsite drive's
  Power-Off_Retract_Count went from 8 (11-04) to 10.
- The watchdog logged curl DNS/connect timeouts every run from 13:57 to 15:41:
  the same Wi-Fi loss as the entry below.
- **Healthy:** on the current boot (15:44), 0 % loss over 20 pings each to
  `8.8.8.8` and to `10.8.0.1`; no failed units; rest-server, Kuma (it came back
  after the reboot), wg0, nftables and ssh all up; RAM 1.6/7.4 G; `/` at 20 %;
  CPU 56 °C, no throttling. SMART PASSED with no errors logged on both disks.
  Toshiba: 0 realloc/pending, 38 °C, LCC 3587 (~144/day, unchanged). The
  latest snapshot is 11-12 04:08.
- The `iwlwifi` IRQ thread used 7-15 % of the 2-core CPU while idle.

**Cause (likely):** the Intel CNVi Wi-Fi (`iwlwifi`, Gemini Lake) firmware
crashes. The link drops or loses packets, SSH crawls, and shutdown can hang
while the driver stops DMA. Not a disk, RAM or thermal problem.

**Open / fix, in order:** (1) plug Ethernet into `eno1` (`Wired connection 1`,
DHCP) so Wi-Fi is no longer the only link; (2) if Wi-Fi must stay, set
`802-11-wireless.powersave 2` and consider `options iwlwifi power_save=0`
(+ `iwlmvm power_scheme=1`); (3) check for a newer `firmware-iwlwifi`.

## 2026-11-12: slow SSH is Wi-Fi packet loss (70-85 %), not sshd

**Symptom (owner):** `ssh` to the Terra takes a long time.

**Check (read-only, Terra, no sudo, ~15:00-15:10):**
- sshd is not the cause. A local handshake to `127.0.0.1` and to
  `10.8.0.4` reaches "Permission denied (publickey)" in ~0.3 s (no client
  key on the Terra). `UseDNS`/GSSAPI are at their defaults (off), the motd
  scripts and bash startup each take <0.04 s, and PAM has nothing slow in it.
- The network is the cause. Running 60 pings at once over 40 s: `8.8.8.8` **75 %
  loss**, `10.8.0.1` over WireGuard **72 % loss**, RTT 7 ms to **2 s**.
  A later 1/s sample got 4 of 30 replies. The loss comes in bursts, so TCP
  over the tunnel spends its time on retransmits. `gmojsoski.com` timed out
  after 28 s. The gateway `10.10.20.1` answers ARP but never ICMP
  (filtered, so that tells us nothing).
- Radio looks fine: `wlo2` on `Intertec -Employees` 5 GHz ch 36, signal
  -49 to -51 dBm, 0 RX/TX errors, 219 RX dropped, 98 missed beacons.
  NM `802-11-wireless.powersave` is `default` (no override in `conf.d`),
  so Wi-Fi power save is likely on; not confirmed (`iw` not installed).
  `eno1` is DOWN: no cable.
- The watchdog set `net-strike` at 15:00, so it saw the drop too.
- Everything else is healthy: no failed units; `/mnt/offsite` mounted
  (131 G); rest-server on `10.8.0.4:8000`; Kuma 302 on `127.0.0.1:3001`;
  sshd on `:22`.

**Also seen:** `last -x` shows another **crash** (the 10-30 boot ended
11-11 ~19:14, no shutdown record) and then a clean reboot 11-12 11:03-11:14.
Cause not read (needs root: `sudo journalctl -b -2 -n 30`).

**Open:** either the office network or the Terra's Intel CNVi radio
(`iwlwifi`, Gemini Lake). A laptop on the same Wi-Fi tells which. Fixes in
order: plug in Ethernet (`Wired connection 1` is DHCP, no setup); or turn off
power save (`802-11-wireless.powersave 2`) and recheck.

## 2026-11-06: Uptime Kuma installed for outside-in monitoring

**Why:** lemongrab's and the Pi's Uptime Kuma sit behind the home line they
check, so a dead line, tunnel or DNS looks fine to them. The Terra checks
from the office.

**Change (live, Terra):** `sudo bash terra/setup-uptime-kuma.sh` installed
`docker.io` + `docker-compose` (trixie), `/etc/docker/daemon.json`
(`"iptables": false`, `"bridge": "none"`, local logs 10 MB) so Docker never
touches `nftables.conf`, and `louislam/uptime-kuma:2` from
`/opt/uptime-kuma/docker-compose.yml` (host network,
`UPTIME_KUMA_HOST=127.0.0.1`, `restart: unless-stopped`). Data in
`/opt/uptime-kuma/data` on the OS SSD (owner's choice), nothing on
`/mnt/offsite`. No firewall change.

**Verification:** `curl http://127.0.0.1:3001` gives 302 (to first-run
setup); `ss -tln` shows `127.0.0.1:3001` only, rest-server still on
`10.8.0.4:8000`; no `docker0` link; docker, restic-rest-server, nftables,
wg-quick@wg0 all active.

**Open:** owner creates the admin user over
`ssh -J lemongrab -L 3001:localhost:3001 goce@10.8.0.4`, adds HTTPS
monitors for the `verify-services.sh` SUBDOMAINS (200/302/307) and points
alerts at the Terra's ntfy topic, not lemongrab's. Reboot survival not yet
tested (docker enabled, container `unless-stopped`).

## 2026-11-04: no errors or failed uploads; unclean reboot on 10-30 04:31

**Check (read-only, Terra, no sudo):** no failed units.
`restic-rest-server` active since 10-30 04:33, 0 restarts, listening on
`10.8.0.4:8000`. `terra-watchdog` runs every 10 min, `Result=success`, no
`backup` stamp in `/run/terra-watchdog` (stamps reset at boot, so this covers
10-30 onwards). A single `net-strike` at 08:56 was cleared by the 09:06 run,
the usual line blip, no push. WireGuard ping to `10.8.0.1` ~8 ms;
gmojsoski.com 200. `/mnt/offsite` 130 G of 1.8 T (129 G on 10-26).
Snapshot file times and the system journal were not read: both need root.

**Unclean reboot:** `last -x` shows the boot from 10-19 ended in `crash`
(no shutdown record) and a new boot at **10-30 04:31**. Likely an office
power cut and BIOS power-on after AC loss; not confirmed without root
(`sudo journalctl -b -1 -n 30`). It came back close to the ~04:06 backup
window, but the watchdog's 36 h backup check never alerted after boot, so a
recent snapshot was present.

**SMART** (udisks2 D-Bus, updated 09:01): `Load_Cycle_Count` **2389** (1061
at 10-26 10:29, so +1328 in ~8.9 days, **~149/day**, steady). Temperature
32 °C; Reallocated, Reallocated_Event, Current_Pending, Offline_Uncorrectable
and Load_Retry all 0. Power-on 386 h, Power_Cycle_Count 10,
Power-Off_Retract_Count 8.

**Open:** confirm each nightly snapshot since 10-28 and the crash cause with
root (`sudo ls -l --time-style=+%F_%T /mnt/offsite/restic/lemongrab/snapshots | tail -8`).
Monthly LCC check still due about 2026-11-26.

## 2026-10-26: backups fine; Load_Cycle_Count ~152/day over 4 days (at the line)

**Check (read-only, Terra, no sudo):** `terra-watchdog` runs every 10 min,
last at 10:27:46 `Result=success`. `/run/terra-watchdog` has no `backup`
stamp, so a snapshot landed within the last 36 h. Its only stamps are the old
`site` (10-20) and `wg` (10-21). The dir mtime of 01:37 is a single
`net-strike` that was set and then cleared: the nightly line drop, so no push.
rest-server is listening on `10.8.0.4:8000`; `/mnt/offsite` 129 G of 1.8 T.
Snapshot times were not listed: the repo dirs need root.

**SMART** (read through udisks2 D-Bus `SmartGetAttributes`, no root needed,
updated 10:29:40): `Load_Cycle_Count` **1061** (448 at 10-22 ~11:00, so +613
in ~96.5 h, **~152/day**, ~6.3/h). Temperature 33 °C; Reallocated,
Reallocated_Event, Current_Pending, Offline_Uncorrectable and Load_Retry all
0. Power-on 172 h, heads loaded 29 h.

**Closes** the recheck promised in the entry below. The rate holds steady at
~150-160/day, right on the udisks2 reverse line (~56k/yr, ~11 years to
600k).

**Decision (owner): keep as is**, udisks2 keeps polling. Check monthly; next
check about **2026-11-26** (expect ~5.7k by then at this rate).

**Reverse if:** the rate climbs clearly past ~200/day, or any of the
reallocated/pending counters move off 0.

## 2026-10-22: nightly backup landed; Load_Cycle_Count +161 in 24 h

**Check (read-only, Terra):** snapshot file in `snapshots/` written 04:06:47
(third nightly in a row: 10-20 04:11, 10-21 04:06); 5 packs, ~0.06 GiB in
`data/` since 10-21 20:00. Watchdog silent overnight. `/mnt/offsite` 128 G
used of 1.8 T.

**SMART (~11:00):** `Load_Cycle_Count` **448** (287 at 10-21 10:44, so
+161 in ~24 h, ~6.7/h). Temperature 33 °C (min/max 21/43); Reallocated,
Reallocated_Event and Current_Pending all 0.

**Open:** +161/day is just over the ~150/day reverse line in the udisks2
entry below. One day isn't a trend: recheck about 11:00 on 10-23; if still
over 150/day, revisit that decision.

## 2026-10-21: cause of the wg/site dips: home internet line, not lemongrab

**Closes** the open cause from "watchdog network alerts need two failed runs
in a row" (below). Found from lemongrab (owner's lemongrab session).

**Findings:**
- 10-20 05:25: every external `*.gmojsoski.com` check timed out at once while
  the local Caddy check stayed up; the Cloudflare tunnel lost all 4
  connections at 05:26:50 and was back at 05:27:04 (~2 min in total).
- lemongrab's journal for the window: no link drop, NIC errors or WireGuard
  messages; the 05:30 health check ran clean. The server kept its LAN link;
  the path out to the internet went down. WireGuard dipped too because the
  Terra reaches lemongrab over the same line via the DDNS name.
- A nightly drop at about **02:20** (10-21 3 min, caught by Kuma; 10-20 14 s;
  09-24): a scheduled router restart or a provider-forced reconnect, likely
  with a new public IP. The 05:25 one was a one-off.

**Decision (owner): ignore.** Drops are 2-3 min, far from the 04:05 backup,
and recover on their own. The two-strike watchdog already keeps them quiet:
a dip shorter than the 10-min interval can fail only one run.

**Not checked:** the router's log (WAN/PPPoE reconnect, DDNS IP change).

**Reverse if:** a drop lasts over 10 min, or one starts overlapping the
04:00-04:15 backup window: then move or disable the router's restart.

## 2026-10-21: smartd warnings push to ntfy; Terra gets its own topic and priorities

**Symptom:** smartd mailed root, but the Terra has no MTA (`10mail` hook:
"does not have /usr/bin/mail"), so SMART warnings went nowhere.

**Change (live, Terra):**
- `terra/smartd-ntfy.sh` → `/etc/smartmontools/run.d/05ntfy` (runs before
  `10mail` via smartd-runner): pushes "SMART warning on <sdX>: <type>".
  By-id paths are resolved to the kernel name so the serial never reaches
  the public topic. `setup-offsite.sh` installs it.
- `/etc/terra-watchdog/ntfy_topic_url` now holds a **Terra-only** ntfy.sh
  topic (owner subscribed). lemongrab's topic also carries Uptime Kuma, and a
  test push got lost there. Topic name stays out of the repo.
- `terra/watchdog.sh` (installed 11:21): priorities per alert: `urgent`
  lemongrab offline, `high` no backup in 36 h, `default` site or WireGuard
  alone. The owner sets up the phone's notification sounds per priority.

**Verification:**
- `smartd -q onecheck` with a `-M test` config: push "SMART warning on sdb:
  EmailTest" arrived on the new topic. The first test (old topic) did not
  show up on the phone, though smartd shows `05ntfy` exited cleanly.
- `bash terra/test-watchdog.sh` PASS (now also checks the priority header).
- Live `05ntfy` and `/usr/local/bin/terra-watchdog.sh` match the repo
  (apart from a header comment edited afterwards).

**Reverse if:** the separate topic gets missed; put lemongrab's URL back in
the topic file.

## 2026-10-21: udisks2 SMART polling can't be switched off per drive; ~6 parks/h accepted

**Goal:** stop udisks2's 10-min SMART poll on the offsite drive (entry below)
without masking udisks2.

**Tried (both live on the Terra, both reverted):**
1. `ENV{UDISKS_IGNORE}="1"` for serial `56HRP1HST` in `99-offsite-apm.rules`,
   `udevadm trigger --action=change`: udisks2 set `HintIgnore=true` but still
   polled at 11:05:41. It only hides the drive from desktop tools.
2. `ENV{ID_ATA_FEATURE_SET_SMART}="0"` (+ `_ENABLED`), then `systemctl
   restart udisks2`: `SmartSupported` stayed true and the restart itself
   polled (11:09:39). udisks2 asks the drive itself, not udev.
Reverted: repo rule restored, reinstalled, `change` trigger; live rule ==
repo, SMART properties back to 1.

**Why not mask udisks2:** the Terra boots `graphical.target` (lightdm), and
`fwupd-refresh.timer` is enabled; fwupd uses udisks2 to find the ESP
(`/dev/sda1`).

**Decision (owner): accept ~6 parks/h** (udisks2 ~6/h; smartd now 3 h).
~53k/yr, about 11 years to a ~600k rating; lemongrab's review called 5/h fine.
Last readings: `Load_Cycle_Count` 280 (09:44) → 287 (10:44), before smartd
went to 3 h. Parking watch stopped.

**Reverse if:** `Load_Cycle_Count` grows past ~150/day (check it monthly), or
the Terra goes headless (then mask udisks2 and point fwupd at the ESP).

## 2026-10-21: parking traced to SMART polling; smartd every 3 h

**Symptom:** at APM 254 the offsite drive still parks: `Load_Cycle_Count`
280 → 287 from 09:44 to 10:44, with **zero** block reads or writes the whole
hour (`/sys/block/sdb/stat` flat at 1644/5; minute log + hourly smartctl,
`io-watch.sh` in the session scratchpad).

**Ruled out:** EPC (unsupported, entry below); ext4lazyinit (finished);
atime (mounted `noatime`); the watchdog: after its first run following the mount,
its `find` over `snapshots/` is served from cache (runs at 09:42, 09:53 did
no I/O).

**Cause:** SMART polls are drive accesses that block stats don't count. Each
access after idle loads the heads; they park again soon after.
- **udisks2** refreshes SMART every 10 min (`SmartUpdated` on its D-Bus drive
  object: 10:45:41, then 10:55:41): ~6/h.
- **smartd** on the default 30 min: ~2/h.
That's ~8 accesses/h against 7 parks/h.

**Change (live, Terra):** `/etc/default/smartmontools` gets
`smartd_opts="--interval=10800"` (backup `.bak-20261021`), `systemctl
restart smartmontools`; running as `/usr/sbin/smartd -n --interval=10800`.
`terra/setup-offsite.sh` does the same.

**Found on the way:** smartd alerts go nowhere. It mails root (`-m root`,
`10mail` hook) but the Terra has no `sendmail`/`mail`.

**Not changed:** udisks2. Masking it would break fwupd (firmware updates use
it to find the EFI partition) plus gvfs/thunar/gnome-disk-utility. The targeted
option, `ENV{UDISKS_IGNORE}="1"` for this serial in `99-offsite-apm.rules`, is
untested: it may only hide the drive from the desktop and keep polling it.

**Expected:** ~6/h until udisks2 is dealt with (~53k/yr, fine for a ~600k
rating); under 1/h after.

**Still open:** udisks2 polling (try `UDISKS_IGNORE`, check `SmartUpdated`
stops moving); smartd alerts to ntfy via `-M exec`.

**Reverse if:** a SMART problem should be caught within the hour: drop the
`smartd_opts` line and restart smartmontools.

## 2026-10-21: watchdog network alerts need two failed runs in a row

**Symptom:** short WireGuard/site dips pushed alerts (10-20 02:27 wg, 05:27
site; the `site` stamp in `/run/terra-watchdog` is dated 10-20 05:27), often
enough to train the owner to ignore pushes.

**Cause: not found.** Nothing in lemongrab's cron or timers (repo) runs near
those times, so "lemongrab's daily restarts" in the entry below was a guess.
Likely a home public IP change (WireGuard waits for the router's No-IP update
and the 5-min `terra-wg-reresolve` cron). Not confirmed: lemongrab refuses SSH
on 10.8.0.1, so its journal wasn't checked from here.

**Change:** `terra/watchdog.sh`: the first failed network check only touches
`$STATE/net-strike`; the wg/site/home push fires if the next run (10 min
later) fails too; a passing run clears it. Backup-staleness alert unchanged.
Installed live: `sudo install -m 0755 terra/watchdog.sh /usr/local/bin/terra-watchdog.sh`
(10:15; the installed copy matched the old repo version before).

**Verification:** `bash terra/test-watchdog.sh` PASS (new case: first
failure doesn't push, second does). Live run 10:24:18: `Result=success`,
exit 0, no `net-strike` left, `ping 10.8.0.1` up.

**Reverse if:** a real outage gets noticed late. Then drop the strike block
(alerts go back to the first failed run).

## 2026-10-21: second unplug test: udev APM rule and BindsTo both verified

**Goal:** test the two fixes from the entry below with a real cable pull
(power cut to the enclosure), not a simulated `udevadm trigger`.

**Test (on the Terra):**
- 09:24:36 `sync && umount /mnt/offsite`: `restic-rest-server` went
  **inactive** at once (on the first test it kept running). `BindsTo=` works.
- Cable pulled about 09:24:40 (`sdb` gone), replugged 09:26:48.
- Before anything touched the drive: `hdparm -B` read **APM_level = 254**, so
  the udev rule worked after a cold power-up (it came back as 128 on the first test).
  rest-server was still **inactive**, so it did not start on its own.
- `mount /mnt/offsite && systemctl start restic-rest-server`: ext4 rw, active,
  listening on `10.8.0.4:8000` by 09:27:18.

**Outcome:** both permanent fixes are proven. The I/O watch for the parking
pattern stopped when the drive went away; restart it to continue that.

**Still open:** why it parks ~5/h at APM 254; noisy wg/site alerts; confirm
the 2026-10-22 04:05 run.

## 2026-10-21: APM udev rule and rest-server BindsTo applied

**Goal:** permanent fixes for the two problems the unplug test (entry below) found.

**EPC ruled out:** `openSeaChest_PowerControl --showEPCSettings` says "not
supported on this device" (through the enclosure it reports as "Portable USB
3.0"; features list APM only). So EPC isn't why it parks at APM 254.

**Change (live on the Terra, copied from the repo):**
- `terra/99-offsite-apm.rules` → `/etc/udev/rules.d/`: on `add` of the disk
  with `ID_SERIAL_SHORT=56HRP1HST`, run `hdparm -B 254`.
- `BindsTo=mnt-offsite.mount` appended to
  `/etc/systemd/system/restic-rest-server.service.d/override.conf`,
  `daemon-reload`. rest-server now stops when the drive goes, and does not
  start by itself when it comes back (`mount /mnt/offsite && systemctl start
  restic-rest-server`; a reboot also does it).
- `terra/setup-offsite.sh` installs both.

**Verification:** `hdparm -B 128` (as after a power-up), then `udevadm trigger
--action=add --sysname-match=sdb`: APM back to **254**. `systemctl show
restic-rest-server`: `BindsTo=mnt-offsite.mount`, active, port 8000 listening.

**Still open:** why it parks ~5/h at APM 254 (watching disk I/O for the
watchdog's 10-min and smartd's 30-min pattern); `BindsTo=` not yet tested by an actual unplug.

## 2026-10-21: unplug test passed on both sides; APM lost on replug

**Goal:** README "Verify": unplug the drive, both sides must alert.
lemongrab's half is in its log (2026-10-21): restic exit 10, ntfy push
arrived, and the Mattermost alert was found dead (Cloudflare 403) and fixed.

**Before the test (read-only):** snapshots `77c31ffd` (10-20 04:11) and
`c64ea872` (10-21 04:06), 6 + 5 new packs (85 + 66 MB), repo 128 GB.
SMART clean, but `Load_Cycle_Count` **263** (28 on 10-19) and +2 in 3 min
idle with `APM_level = 254`: the drive parks anyway (~5/h). Suspect
Toshiba EPC idle timers, which APM does not control.

**Test (on the Terra):**
- 09:00:28 `sync && umount /mnt/offsite` (after clearing the watchdog's
  `backup` stamp), then cable pulled.
- 09:01 watchdog run: pushed only "WireGuard to lemongrab down". The office
  Wi-Fi was dropping packets then (WireGuard ping and DNS failing on and off,
  signal 73), so the backup push most likely failed to send. No stamp, so it retried.
- **09:11:56 backup push sent** ("No new lemongrab backup on the Terra in
  36 h"). The stamp is only written after ntfy accepts it. Terra half passed;
  this closes the item lemongrab's entry left open.
- Replugged, `mount /mnt/offsite`: ext4 mounted clean, rest-server on 8000.
- Backup re-run by hand on lemongrab after the replug: `restic snapshots`
  shows **5 snapshots** (4 before the test), so backups work again.

**Problems found:**
- **rest-server kept running after `umount`** (up since 10-19).
  `RequiresMountsFor` only stops it when systemd stops the mount, not on a
  manual `umount` or a yanked cable. Harmless here: the bare mountpoint is
  root 0755, so rest-server could not write onto the root disk, and lemongrab
  got "repository does not exist". Fix: `BindsTo=mnt-offsite.mount`.
- **APM came back as 128 after the replug.** Debian's hdparm udev hook skips
  APM on USB disks (`hdparm_try_apm` returns 1 for `pci-*-usb-*`), so
  `/etc/hdparm.conf` never applies to this drive. The 10-19 "survives reboot"
  result was a warm reboot that kept the enclosure powered; a power cut
  would reset it too. Fix: a udev rule on `ID_SERIAL_SHORT=56HRP1HST` that
  runs `hdparm -B 254`, plus the EPC check above.
- Watchdog alerts from lemongrab's daily restarts (10-20 02:27 wg, 05:27
  site) arrive often enough to train the owner to ignore pushes.

**Still open:** udev APM rule + EPC (openSeaChest `--showEPCSettings`);
`BindsTo=`; noisy wg/site alerts (find the daily restart, or alert only
after 2 failed runs in a row); confirm the 2026-10-22 04:05 run.

## 2026-10-20: first scheduled nightly backup landed

**Goal:** confirm lemongrab's `backup-immich-terra.timer` (04:00) pushed
a snapshot on its own the first night after Part B.

**Check (on the Terra, read-only):** the repo is `restic-rest-server`-only
(0700), so it needs `sudo`: `sudo ls -la --time-style=full-iso
/mnt/offsite/restic/lemongrab/snapshots/` and
`sudo find /mnt/offsite/restic/lemongrab/data -type f -newermt '2026-10-20 00:00' | wc -l`.

**Verification:** 3 snapshot files:
- `254ffab1` 2026-10-17 (seed on lemongrab)
- `b97ab177` 2026-10-19 10:36 (manual run during Part B)
- `77c31ffd` **2026-10-20 04:11:31** (the timer's run)

The run took ~11 min. 6 new pack files since midnight, so incremental as
expected. `journalctl -u restic-rest-server` shows nothing for the night;
normal, since rest-server does not log requests by default.

**Still open:** this proves a snapshot was written, not its integrity. Run
`restic snapshots` / `restic check` from lemongrab (the repo password lives
there).

## 2026-10-19: APM 254 survives reboot through the USB enclosure

**Goal:** confirm the head-parking fix (same as lemongrab, log 2026-10-17)
persists across a reboot; the reboot test below did not check it.

**Verification (after the reboot):**
- `sudo hdparm -B /dev/sdb`: `APM_level = 254`, so `/etc/hdparm.conf` is
  applied at boot through the Verbatim enclosure. No udev rule needed.
- `Load_Cycle_Count` **28** (baseline 14 in the entry below). Expected some
  growth from the setup work and the reboot (power-off retract + spin-up),
  so this is not yet a sign of parking.

**Still open:** recheck `Load_Cycle_Count` after a week of normal running and
after the first full backup. Steady growth of ~1 per reboot is fine; dozens
per day would mean APM is being lost at runtime.

## 2026-10-19: reboot test with the drive passed; lemongrab reaches the repo

**Goal:** close the "reboot test" and "curl gives 200" open items from the
entry below.

**Test:** owner rebooted the Terra. Checked about 1 min after boot.

**Verification:**
- `findmnt /mnt/offsite`: `/dev/sdb1` ext4 `rw,noatime`, mounted by fstab.
- `restic-rest-server`, `wg-quick@wg0`, `terra-watchdog.timer` all active.
- `ss -tlnp`: listening on `10.8.0.4:8000` only.
- From lemongrab: `curl -u lemongrab http://10.8.0.4:8000/lemongrab/config`
  gives **200**.

**Problem hit:** the first curl got **401**. Not the server:
`sudo htpasswd -v /etc/restic-rest-server/users.htpasswd lemongrab` said the
Vaultwarden password is correct, and the same curl with `-u lemongrab` (curl
prompts for the password) got 200. The password inline on the command line
was mangled. Lesson: in a 401, check the password with `htpasswd -v` first,
then let curl prompt instead of quoting it inline.

**Still open:** Part B on lemongrab; `claude logout`.

## 2026-10-19: offsite drive mounted, rest-server and watchdog running

**Goal:** README Part A steps 2, 4, 6 with the drive seeded on lemongrab
(lemongrab log 2026-10-17).

**Change (live on the Terra), via `sudo bash terra/setup-offsite.sh`:**
- Toshiba MQ04ABD200 2 TB in the Verbatim USB enclosure, `sdb1` ext4 label
  `offsite`, UUID `0bf3f4b3-60ac-472e-a054-fc45a39629a8`. fstab by UUID with
  `nofail,noatime,x-systemd.device-timeout=30s`, mounted at `/mnt/offsite`.
  Nothing formatted; only `chown -R restic-rest-server` on `restic/`.
- `hdparm -B 254` accepted through the enclosure (`APM_level = 254`); block
  appended to `/etc/hdparm.conf`.
- `restic-rest-server` 0.13.0 (trixie package): `LISTEN = 10.8.0.4:8000`,
  `--append-only --private-repos`, htpasswd user `lemongrab` (bcrypt). Drop-in
  `override.conf`: `Wants/After=wg-quick@wg0`, `RequiresMountsFor=/mnt/offsite`.
  The password went to the owner (Vaultwarden); the temp file on the Terra was
  deleted.
- `terra-watchdog.timer` (5 min after boot, every 10 min). Topic URL in
  `/etc/terra-watchdog/ntfy_topic_url`: lemongrab's ntfy.sh topic.

**SMART baseline (2026-10-19):** PASSED. Power_On_Hours 3, Load_Cycle_Count
14, Start_Stop_Count 8, Temperature 33 °C (min/max 21/43), Reallocated,
Pending, Offline_Uncorrectable and UDMA_CRC all 0. Recheck Load_Cycle_Count
and the temperature after the first full backup and after a week.

**Problem hit:** the topic prompt got a bare name (`goce-pi-alerts`) instead
of a URL, so curl could not post and alerts would have failed silently. Fixed
by writing the full `https://ntfy.sh/...` URL. Lesson: the file must hold a
full URL.

**Verification:**
- `ss -tlnp`: `restic-rest-ser` on `10.8.0.4:8000` only.
- `systemctl start terra-watchdog.service`: phone got "No new lemongrab
  backup on the Terra in 36 h" (expected, the seed snapshot is from 2026-10-17;
  it repeats every 6 h until Part B lands a snapshot).
- `bash terra/test-watchdog.sh`: PASS (4/4).
- `df -h /mnt/offsite`: 1.8T, 127G used.

**Still open:** reboot test (drive mounts, rest-server back on 10.8.0.4:8000);
from lemongrab `curl .../lemongrab/config` gives 200; Part B on lemongrab;
`claude logout`.

## 2026-10-05: BIOS "restore on AC power loss" set to On

**Change:** set in the BIOS by the owner, at the box. It boots by itself
after an office power cut.

**Still open:** drive, rest-server and watchdog (README Part A steps 2, 4, 6).

## 2026-10-05: reboot test passed, comes back unattended

**Goal:** close the "reboot test" open item from the base setup entry below.

**Test:** rebooted at 09:53, booted 09:55. Nobody logged in at the box.

**Verification (after boot, over SSH from 10.8.0.1, i.e. through the tunnel):**
- `wg-quick@wg0`, `nftables`, `ssh`, `unattended-upgrades` all active.
- `sleep.target` / `suspend.target` still masked.
- `ping 10.8.0.1`: 0% loss, about 13 ms.
- Wi-Fi `Intertec -Employees` joined at boot without a login (system-wide
  NetworkManager profile, no per-user permissions).

**Notes for a move to another office/network:** see README "Moving to
another network". Short version: the tunnel is outbound to the DDNS name,
so the local IP doesn't matter, but the new Wi-Fi must be saved first.

**Still open:** BIOS "restore on AC power loss" (can't be checked from the
OS); drive, rest-server and watchdog (README Part A steps 2, 4, 6).

## 2026-10-05: base setup and WireGuard to lemongrab (no data drive yet)

**Goal:** make the Terra (hostname `cricket`, kept) reachable remotely before
the 1 TB drive arrives. README Part A steps 1, 3, 5. No rest-server yet.

**Change (live on the Terra):**
- `terra/setup-base.sh`: full-upgrade; installed openssh-server,
  wireguard-tools, nftables, unattended-upgrades, smartmontools, tmux;
  key-only SSH (`ssh/10-key-only.conf`); firewall `terra/nftables.conf` (SSH
  and 8000 only on `wg0`); masked sleep/suspend targets (GNOME suspended after
  15 min idle, which would make the box unreachable); WireGuard key pair in
  `/etc/wireguard/terra.key` (public `vFiy9IqrhAV+jIkbApPKh5uP5vYXK9gHOTKZmxJu+hs=`).
- `~/.ssh/authorized_keys` for `goce`: `goce@lemongrab` and the phone's
  Termius key (`phone-termius-2026-10-05`; an older phone key was removed).
  Phone access: Termius host `10.8.0.4:22` with lemongrab as jump host.
- `terra/setup-wg.sh <DDNS name>`: `/etc/wireguard/wg0.conf` from
  `terra/wg0.conf` (address `10.8.0.4/32`, `AllowedIPs = 10.8.0.1/32`,
  keepalive 25), `wg-quick@wg0` enabled, and
  `/etc/cron.d/terra-wg-reresolve` re-resolving the endpoint every 5 min.

**On lemongrab:** the Terra was added as a peer, `AllowedIPs = 10.8.0.4/32`.

**Problems hit:**
- The first try dialed a raw home IP read off another client's config. The
  home IP had changed (the No-IP name resolved to a different address). Fix:
  dial the No-IP hostname (kept current by the home router), never an IP.
  wg-quick resolves the name only at start, hence the cron.
- lemongrab's public key copied from a screenshot had I/l swapped twice.
  Copy keys as text.

**Verification:** `setup-wg.sh` printed `OK: lemongrab answers on 10.8.0.1`.
`ping -c 3 10.8.0.1` from the Terra: 0% loss, about 27 ms.
`ssh goce@10.8.0.4` from lemongrab logs in.

**Still open:** reboot test (comes back unattended?); BIOS "restore on AC
power loss"; drive, rest-server and watchdog (README Part A steps 2, 4, 6).
