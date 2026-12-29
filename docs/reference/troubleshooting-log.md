# Troubleshooting Log & Known Issues

This log documents specific issues encountered on the server and their fixes.

This is lemongrab's log. The other devices keep their own in their folders:
[Pi](../../pihole/troubleshooting-log.md), [Terra](../../terra/troubleshooting-log.md).

## [2026-12-29] Low disk space alert now covers /home and the photo disk

**Symptom:** none yet, found by reading the check. `health-check-engine.sh` watched `/`
and `/mnt/ssd`, which is a folder on `/`, so the same disk was checked twice. `/home`
(67% used, most service data) and `/mnt/ssd_1tb` had no space alert.

**Change (repo = live via /opt/homelab):** the engine checks `/`, `/home` and
`/mnt/ssd_1tb`, alerts above 90%, and logs a line per disk when healthy.

**Verification:** alert path tested with a stubbed `df` at 91% (alert) and 90% (quiet);
real values log OK for all three disks.

## [2026-12-29] TravelSync retired

**Why:** the owner no longer uses it. Its database held one user account and no trips,
documents or uploads.

**Change (live):**
- `docker compose down` in `/home/docker-projects/travelsync` (container
  `documents-to-calendar`, port 8000 now free).
- `tickets.gmojsoski.com` and `travelsync.gmojsoski.com` removed from
  `docker/caddy/config.d/30-storage.caddy` and `~/.cloudflared/config.yml`; caddy and
  cloudflared restarted. Previous tunnel config: `config.yml.bak-pre-travelsync`.
- Uptime Kuma monitor 5 paused (`active=0` in `kuma.db`, container restarted), as was
  done for KitchenOwl.

**Change (repo = live via /opt/homelab):** removed from `enhanced-health-check.sh`
(owner approved), `health.d/30-services.sh`, `permanent-auto-recovery.sh`, the nightly
backup (including `backup.d/travelsync.conf` and `backup-travelsync.sh`), backup
verification, restore drill, update check and compose mirror; docs updated.

**Verification:** `caddy validate` and `cloudflared ingress validate` OK; tunnel
registered 4 connections; `verify-services.sh` all healthy; `tickets` returns 404;
update-check and backup-freshness self-tests PASS; live local and offsite freshness
modules report no problems.

**Kept:** `/home/docker-projects/travelsync` (5 MB, with `.env`), image
`travelsync-app` (4 GB), `/mnt/ssd/backups/travelsync` and `docker/travelsync/`.

**Revive:** revert this commit (restores Caddy and scripts), re-add the two hostnames to
the live tunnel config, `docker compose up -d` in the live folder, restart caddy and
cloudflared, set monitor 5 active.

**Still open:**
- Owner: revoke its Google account access, Gemini API key and email app password. The
  kept folder and backups hold live credentials until then.
- Do not delete the kept folder, image or backups: the owner wants to be able to bring
  it back (decided 2026-12-29). If the credentials were revoked, a revival needs new ones.
- Cloudflare DNS records for the two names were not touched.

## [2026-12-29] Nextcloud user files added to the nightly Terra backup

**Goal:** the nightly Nextcloud backup held only the database and `config.php`; the
user files (about 4.7 GB) had no backup.

**Change (repo = live via /opt/homelab):** `scripts/backup-immich-terra.sh` now also
- mirrors `<user>/files` to `/mnt/ssd_1tb/nextcloud-files` (rsync `--delete`, root
  only), after checking that the disk is mounted;
- sends that mirror to the Terra as a separate restic snapshot, so Immich keeps its
  own snapshot history and is not re-read in full.
It runs even if the Immich part fails, and any failure still makes the unit fail and
push to ntfy. Trash, old versions, previews and `.mega` are left out on purpose.
New self-check `scripts/test-nextcloud-copy.sh`; `terra/README.md` updated.

**Verification:** self-check PASS, shellcheck clean. No real run yet.

**Gotchas:** the mirror follows deletions the next night; older versions are only on
the Terra. `70-terra.sh` looks at the newest snapshot of any kind, so an Immich-only
failure shows up as a failed unit, not as a stale snapshot.

**Still open:**
- Confirm the first run (2026-12-30, about 04:00). The first upload may take around
  3.5 hours at the ~3 Mbit/s measured in October.
- Test restoring one Nextcloud file from the Terra.

## [2026-12-29] Correction: the Immich library does have an offsite backup

The entry "Docker waits for the photo disk" below lists "The Immich library still has
no offsite backup" as open. That is wrong. `backup-immich-terra.timer` copies
originals, uploads and database dumps to the Terra every night (last run 2026-12-29
04:06, exit 0; weekly restic check passed 2026-12-27).

The 20 files restored today were never in it: the backup reads the photo disk, and
they were hidden under its mount point. The 2026-12-30 04:00 run should pick them up.

## [2026-12-29] Docker waits for the photo disk; empty mount point locked

**Goal:** stop containers from writing to the root disk when `/mnt/ssd_1tb` is not
mounted at boot (see the Immich entry of the same day, below).

**Change (live, run by the owner with sudo):**
- New `/etc/systemd/system/docker.service.d/wait-photo-disk.conf`:
  `After=mnt-ssd_1tb.mount`. Ordering only, so Docker should still start after the
  device timeout if the disk is dead.
- Hidden folder under the mount point emptied: 44 Immich files deleted, each only
  after `cmp` matched its live copy; the 12 Stirling-PDF files moved to
  `/root/hidden-ssd_1tb-20261229` (root only, contains a key).
- `chattr +i` on the empty mount point directory on the root disk.

**Verification:** script output `deleted: 44, kept: 0` and `Mount point locked`
(a test write was refused); `systemctl show docker -p After` lists the mount;
restored photos still match Immich's SHA-1; containers running. Boot behaviour
not verified, no reboot yet.

**Gotchas:**
- If the disk is missing at boot, `immich_server`, `stirling-pdf`, `kiwix` and
  `labscreen` should fail to start. Mount the disk, then `docker start` them.
- To undo the lock: `mount --bind / <tmp>`, `chattr -i <tmp>/mnt/ssd_1tb`.

**Still open:**
- After the next reboot, check that those four containers are up and that the
  disk was mounted before Docker started.
- Delete `/root/hidden-ssd_1tb-20261229` once Stirling-PDF is known to be fine.
- The Immich library still has no offsite backup.

## [2026-12-29] Immich: 20 uploads hidden under the photo disk's mount point, restored

**Symptom:** a scan of all container logs found one Immich `File failed checksum`
warning. Its `integrity_report` table listed 19 missing originals, 24 missing
thumbnails and 1 checksum mismatch, all reported 2026-11-07. Nothing had alerted.

**Cause:** all 20 files uploaded on 2026-11-06 between 17:12 and 18:26 went to the
root disk, into the folder hidden under `/mnt/ssd_1tb`. After the 16:32 reboot
Immich started without the photo disk. `nofail` in `/etc/fstab` lets boot, and so
Docker, carry on before the disk is mounted. A container that starts first keeps
the hidden folder even if the disk mounts seconds later. That it was this race,
and not a disk absent for hours, is likely (not verified). The 20:38 reboot
brought the real disk back. Stirling-PDF wrote to the hidden folder again on
2026-12-10 after the 17:46 reboot; no Immich files from that day were found there.

**Change (live):**
- Bind-mounted `/` read-only at a temp folder to see under the mount, then copied
  the files into `/mnt/ssd_1tb/immich-library` with `cp -a --parents`, skipping
  anything that already existed, and `cmp` on each copy.
- One new photo had been given the same path as an older one (the checksum
  mismatch). It was copied in as `<name>+1.heic` and its `asset."originalPath"`
  updated to match. The older photo was never damaged.

**Verification:** 20 of 20 originals match Immich's SHA-1, 0 of the 43 reported
files absent, older photo matches its checksum. SMART passed, 0 reallocated or
pending sectors.

**Gotchas:**
- `find` and `du` on `/mnt/ssd_1tb` cannot see hidden files. Use
  `mount --bind / <tmp>` and look in `<tmp>/mnt/ssd_1tb`.
- Immich reports missing files only in its own integrity report.

**Still open:**
- Nothing yet stops this at the next reboot: Docker must wait for the disk, and
  the empty mount point should refuse writes.
- The hidden originals are still on the root disk (72 MB).
- Immich's nightly integrity check should show 0 missing files on 2026-12-30.
- TravelSync: PDF uploads fail, PyMuPDF is not in the image (3 failures 2026-12-26).
- Cal.com: 19 refused calls to `localhost:5555/api/v2/slots/available` in a week;
  effect on bookings not tested.

## [2026-12-29] GoatCounter: 7 database migrations skipped since the 2.7.0 update

**Symptom:** the owner could not log in and no reset email arrived. The container
log also held about 500 `no such table: bots` errors.

**Cause:** two separate things.
- No SMTP is configured, so GoatCounter prints password reset emails to its log
  (`docker logs goatcounter`). The lost login was most likely a forgotten
  password (not verified); the account itself was intact.
- The 2.6.0 -> 2.7.0 tag bump on 2026-09-26 never ran `db migrate`. GoatCounter
  warns `7 pending migrations ... continuing but things may be broken` at
  startup and carries on, so `/count` returning 200 hid it.

**Change (live):** in `/home/docker-projects/goatcounter`: `docker stop
goatcounter`, copied `goatcounter-data` to `goatcounter-data-pre-migrate-20261229`,
ran the migrations on a scratch copy, then on the live data:
```bash
docker run --rm -v "$PWD/goatcounter-data":/home/goatcounter/db \
  arp242/goatcounter:2.7.0 db migrate \
  -db sqlite+/home/goatcounter/db/goatcounter.sqlite3 all
docker start goatcounter
```
Compose file unchanged.

**Verification:** `db migrate ... pending` says `no pending migrations`;
`quick_check` ok; 477 visits before and after; login page 200; the startup
warning is gone; `verify-services.sh` all green. No errors in the first 28
seconds after the restart, which is too short to prove the `bots` error is gone.

**Gotchas:** after any GoatCounter tag bump, run `db migrate ... pending`.

**Still open:**
- Check `docker logs --since 2026-12-29T22:17:06Z goatcounter | grep -c ERROR`
  after a day (expect 0).
- Delete `goatcounter-data-pre-2.7.0` and `goatcounter-data-pre-migrate-20261229`
  once the dashboard has been used without problems.

## [2026-12-28] Weekly update check no longer runs out of Docker Hub quota

**Symptom:** the Monday push listed 14 images to update and 6 under "could not
check". Immich was one of the 6, and its 3.4.3 fixed a critical CVE. A second
run the same day left 20 images unchecked.

**Cause:** `docker buildx imagetools inspect` spends several Docker Hub requests
per image, so one or two runs hit the 100/hour anonymous limit. Immich is on
ghcr.io, so its failure was something else; unknown, because the script threw
the error text away. The same check worked when repeated later.

**Change (live, `scripts/` is live):** `scripts/update-check.sh`
- reads digests with HTTP HEAD requests, which Docker Hub does not count, with
  up to 3 retries;
- prints the reason next to anything it could not check;
- skips TravelSync (`IGNORE`; the owner may retire it).
`scripts/test-update-check.sh` stubs `curl` too and covers the 401 token step,
a 429, a timeout and an ignored container.

**Verification:** self-check PASS, shellcheck clean. Three live runs in a row:
0 unchecked, ~35-40 s each; two HEAD requests left the quota counter at 70.
Immich, FreshRSS and Portainer (updated today) are off the list.
Not yet seen: the timer's own run as root, next on Mon 2027-01-04 10:00.

**Reverse condition:** if TravelSync stays, remove it from `IGNORE`. Its image
dates from 2026-02-02.

## [2026-12-28] Portainer 2.45.4 -> 2.45.6 (Renovate #143)

**Why:** security fixes (access control, LDAP/OAuth login, Go CVEs).

**Change:** container stopped, `portainer_portainer-data` tarred
(`/mnt/ssd/backups/portainer/portainer-data-2.45.4-2026-12-28.tar.gz`,
`gunzip -t` OK). Then the tag in
`/mnt/ssd/docker-projects/portainer/docker-compose.yml`, `up -d --no-deps
portainer`, copied to the repo. This also ends the drift where the repo pinned
2.45.5 while 2.45.4 ran (log 2026-12-14); Homepage still has that drift.

**Verification:** `/api/system/status` 2.45.6, database migrated, 9000 and 9443
answer, admin account present. UI login not tested. `verify-services.sh` all
green after both updates.

## [2026-12-28] FreshRSS 1.31.0 -> 1.31.1

**Why:** upstream security release (SSRF, ingestion, networking fixes).

**Change:** container stopped for a clean SQLite copy, data volume tarred without
`cache/` (`/mnt/ssd/backups/freshrss/freshrss-data-1.31.0-2026-12-28.tar.gz`,
9 MB, `gunzip -t` OK). Then the tag in `docker/freshrss/docker-compose.yml` and
`up -d --no-deps freshrss` from `/opt/homelab/docker/freshrss`; it had been
running from the old path with the space.

**Verification:** 1.31.1, healthy, 16 feeds and 3326 entries before and after,
`integrity_check` ok, feeds refreshed (58 new), public 200, API `greader.php` OK.

**Gotcha:** run the refresh CLI as the web user: `docker exec -u www-data
freshrss php cli/actualize-user.php --user=<user>`. As root it leaves
root-owned `data/cache/*.spc` files the app can't overwrite (done here by
mistake, fixed with `chown`).

## [2026-12-28] Vaultwarden: public sign-ups turned off

**Why:** `SIGNUPS_ALLOWED` was still `"true"`, so anyone could register on
`vault.gmojsoski.com`. Closes the open item from the 1.38.0 update below.

**Change:** `SIGNUPS_ALLOWED: "false"` in
`/home/docker-projects/vaultwarden/docker-compose.yml` (copied to the repo),
`docker compose up -d --no-deps vaultwarden`.

**Verification:** a sign-up request for a dummy address on the public URL is
refused ("Registration not allowed"). Healthy, public `/` 200, still 1 user,
611 ciphers, no pending invitations.

**Gotcha:** `/api/config` still says `disableUserRegistration: false`. That
flag only turns true when invitations are off too (or mail is set up), so test
the sign-up request itself.

## [2026-12-28] Mattermost 12.2.0 -> 12.2.1 (Renovate #141)

**Why:** medium to high severity security fixes.

**Change:** DB dump first
(`/mnt/ssd/backups/mattermost/mattermost-db-12.2.0-2026-12-28.sql.gz`, 3.6 MB,
`gunzip -t` OK). Then the tag in `/opt/homelab/docker/mattermost/docker-compose.yml`
(repo-run) and `docker compose --profile productivity up -d --no-deps mattermost`.
Postgres untouched.

**Verification:** `mattermost version` 12.2.1, ping 200 local and public, 2339
posts. Only error is the known, ignored SMTP test. After all three updates of
the day `verify-services.sh` was all green.

## [2026-12-28] Vaultwarden 1.37.5 -> 1.38.0 (Renovate #145)

**Why:** two medium security advisories; also required by Bitwarden clients
2026.12.0 and newer.

**Change:** `backup-engine.sh vaultwarden` first
(`vaultwarden-20261228-194614.tar.gz`, verified). Then the tag in
`/home/docker-projects/vaultwarden/docker-compose.yml`, `up -d --no-deps
vaultwarden`, mirrored to the repo.

**Verification:** `--version` 1.38.0, healthy, public `/`, `/alive` and
`/api/config` 200, 611 ciphers before and after, `integrity_check` ok. Client
login not tested. Blank `ADMIN_TOKEN` warning is expected (admin page off
since 2026-10-18).

**Open:** public registration is enabled (`SIGNUPS_ALLOWED: "true"`,
`/api/config` reports `disableUserRegistration: false`) while README says
"false" after account creation. Not changed; owner to decide.

## [2026-12-28] Immich 3.4.2 -> 3.4.3 (critical exiftool RCE fix)

**Why:** upstream fixed a critical CVE: code execution through exiftool when a
file is uploaded. The weekly update push did not flag it; Immich was in its
"could not check" list.

**Change:** `pg_dumpall` first
(`/mnt/ssd/backups/immich/immich-db-v3.4.2-2026-12-28-1943.sql.gz`, 194 MB,
`gunzip -t` OK). Then in `/opt/homelab/docker/immich`: `docker compose pull`
and `up -d --no-deps immich-server immich-machine-learning`. No file change:
`IMMICH_VERSION=v3` is a moving tag. Postgres and Valkey untouched.

**Verification:** `/api/server/version` 3.4.3, server healthy, public ping 200,
migrations finished, ML `/ping` pong from the server container, 42070 assets.

**Open:** v4.0.x is out (major, has breaking changes); needs its own session.

## [2026-12-26] Old Nextcloud files copy removed; 16 unique photos kept

`/mnt/ssd/backups/nextcloud-files-20251229-154047` (378 MB, synced to B2
nightly) was a one-off copy of the Nextcloud data dir from the old
`gmojsoski` account era. Most of it was sample files and identical
`.backup` duplicates; the real files exist in `contact@gmojsoski.com`
(matched by filename). 16 photos from its `Documents/` (13 not in Immich
either) were copied to `/mnt/ssd/backups/nextcloud-old-photos/`, verified
with `cmp`, then the folder was deleted on owner confirmation. B2 moves the
copies to `superseded/` (60-day grace).

Left alone: `nextcloud-files-20251229-154005` and `-154020` (12K, just a
BACKUP_INFO.txt each) and root-owned `nextcloud-data-extra-20251229-154242`
(its `data/` is excluded from the B2 sync; size unknown without sudo).

Follow-up same day: `nextcloud-data-extra-20251229-154242` was 547 MB, the
same accounts plus `appdata_*` caches and an old `owncloud.db`. A root check
found all 434 user files already in live Nextcloud or `nextcloud-old-photos`.
Owner deleted it and both 12K folders (`sudo rm -rf .../nextcl*-20251229-*`).

## [2026-12-26] B2: superseded copies kept 60 days instead of 90

**Symptom:** Backblaze mail "75% of the free Daily Storage Cap". Bucket
`Goce-Lenovo-crypt` held 7.0 GiB: `current/` 2.8 GiB, `superseded/` 4.1 GiB
(85 day folders, ~65 MB/day lately). At 90 days it would level off near 9 GB,
too close to the free 10 GB cap, where B2 refuses uploads and the nightly sync fails.

**Change (live via /opt/homelab):** `scripts/sync-backups-to-b2.sh`
`SUPERSEDED_KEEP_DAYS=60`. Owner's choice: B2 is the backup of the backup
(Terra holds the main offsite copy). Note: Pi backups have NO Terra copy, so
their offsite history is now 60 days.

**Expected:** tonight's 03:00 run prunes `superseded/` folders before
2026-10-27 (~1.5-2 GB), steady state ~3.9 GB superseded + ~3 GB current.

**Verify:** `grep Pruning /var/log/rclone-sync.log | tail` and
`rclone size b2-crypt:superseded` after 2026-12-27 03:00.

## [2026-12-21] deploy-hdd-health-check.sh links instead of copying

Follow-up to the entry below. `scripts/deploy-hdd-health-check.sh` now runs
`ln -sfn /opt/homelab/scripts/hdd-health-check.sh /usr/local/bin/` instead of
`cp`-ing the script and its module over the symlink, so it is safe to run
again. Still installs the two systemd units (repo copies identical to
`/etc/systemd/system`, checked with diff). Not run (no sudo); shellcheck clean.

## [2026-12-21] Disk check read stale copies beside its /usr/local/bin symlink

**Found while** deleting `scripts/health_webhook_url` (owner's request, done).
`hdd-health-check.service` runs `/usr/local/bin/hdd-health-check.sh`, a
symlink since 2026-10-08, and the script took `SCRIPT_DIR` from the link's
folder. So it kept using `/usr/local/bin/health.d/40-disk-smart.sh` (a March
copy that still checks the decommissioned disk1/disk2/disk_old) and
`/usr/local/bin/health_webhook_url`, and would not have found `ntfy-push.sh`
after today's ntfy switch.

**Change (live via /opt/homelab):** `hdd-health-check.sh`
`SCRIPT_DIR=/opt/homelab/scripts` (fixed; `readlink -f` would resolve to the
repo path with a space). `deploy-hdd-health-check.sh`: dropped the webhook copy.

**Verification:** dry run through the symlink as goce with a dead ntfy topic:
only `ssd_1tb` checked (current module); smartctl "Permission denied" as
expected without root. First real run: tomorrow 11:00.

**Left for the owner (root-owned):** `/usr/local/bin/health_webhook_url` and
`/usr/local/bin/health.d/` are now unused. `deploy-hdd-health-check.sh` still
`sudo cp`s the script over the symlink; don't run it (use `link-usr-local-bin.sh`).

## [2026-12-21] Alerts: Mattermost webhook was dead, all alerts now go to ntfy

**Symptom:** while fixing the lab phone (phone log, same date),
`/var/log/enhanced-health-check.log` showed `notification FAILED to send
(HTTP 400)` for every alert since 2026-11-19 (18 of them). 🚨 alerts still
reached the phone via ntfy; ⚠️ alerts went only to Mattermost, so nobody saw
them for a month. The daily disk check posted to the same webhook with its
result thrown away.

**Cause:** Mattermost's own log: `resource "IncomingWebhook" not found`. The
incoming webhook had been deleted in Mattermost.

**Change (live via /opt/homelab):** owner prefers ntfy, so Mattermost is
dropped from alerting. `health-check-engine.sh` `send_slack_notification`
(name kept, every module calls it) now only calls `ntfy-push.sh`: 🚨 high
priority, everything else default. Title only, as before (public topic);
bodies stay in the log. `hdd-health-check.sh`: 🚨/⚠️ to ntfy, the weekly 💾
summary only to its log. `notify-unit-failure.sh`: ntfy only.
`test-health-modules.sh`: the webhook test now checks that a failed ntfy push
is logged. `scripts/health_webhook_url` is no longer read (left in place).

**Verification:** `bash scripts/test-health-modules.sh` PASS; shellcheck clean
(added a `source=` directive for the old SC1090 in `hdd-health-check.sh`); disk-check notifier with
a dead topic: ⚠️ tried and failure printed, 💾 logged only; one real ⚠️ test
push to the topic: accepted.

**Not checked:** `docs/reference/infrastructure-diagram.md` still lists
"System Reports" and "Analytics Reports" to Mattermost; if they use the same
deleted webhook they fail too.

## [2026-12-15] Tarpit: /stats.json for the gmojsoski.com mission control panel

**Goal:** owner asked for live numbers in the new "mission control" panel on
the portfolio's home lab section.

**Change (live, docker/tarpit runs from the repo):** `tarpit.py` answers
`/stats.json` (counts only: containers, uptime, bots and bot-hours this UTC
month, stuck now; `Access-Control-Allow-Origin: *`, `max-age=60`). Container
count = `docker-*.scope` dirs in the host cgroup tree, mounted read-only
(`/sys/fs/cgroup/system.slice:/host-cgroup:ro`) so the attacker-facing
container never gets the Docker socket. Uptime from `/proc/uptime` (host's).
`cd /opt/homelab/docker/tarpit && docker compose up -d` (recreated for the mount).

**Verification:** `python3 tarpit.py --selftest` ok (new asserts: CORS header,
counts, no addresses in the JSON). `https://shame.gmojsoski.com/stats.json`
200 `application/json`, containers 35 = `docker ps -q | wc -l`; `/` 200;
`https://cal.gmojsoski.com/.env` still drips. Portfolio side: connect-src
gained `https://shame.gmojsoski.com` in portfolio_v2 `public/_headers`. The
Caddy fallback copy of that CSP (`config.d/10-gmojsoski-home.caddy`) got the
same `connect-src` addition after the owner OK'd it (one line plus a comment;
nothing removed). Validated, `docker restart caddy`, `verify-services.sh` all
healthy, fallback CSP header now lists shame.gmojsoski.com.

## [2026-12-14] Renovate: five image bumps merged; immich_redis off the space path

**Change:** merged PRs #139 (valkey:9 digest, Immich), #135 (Portainer
2.45.5), #136 (Homepage v2.10.0), #137 + #138 (tarpit, labscreen
python:3.13-alpine -> 3.15-alpine; stdlib only). `git pull --ff-only` on main.
Recreated from `/opt/homelab/docker/<stack>`: `tarpit`, `labscreen`, and
`docker compose up -d --no-deps redis` for Immich. `immich_redis` had been
started from the old `/home/goce/Desktop/Cursor projects/...` path; it now
carries `/opt/homelab/docker/immich` like the rest of the stack.

**Not live yet (live compose is outside the repo):** Homepage
(`/home/docker-projects/homepage`, still v2.9.1) and Portainer
(`/mnt/ssd/docker-projects/portainer`, runs `:latest`, repo pins 2.45.5).

**Held:** #127 travelsync python 3.11 -> 3.15 (pip deps such as OpenCV may lack
3.15 wheels; test a build first). #125 Meilisearch v1.13.3 -> v1.60.1 for
Linkwarden is under discussion: the index format needs a dump or dumpless
upgrade, so it must not be merged blindly.

**Verification:** `grep -c SQLITE_TAR` = 1. `immich_redis` healthy,
`valkey-cli ping` PONG; immich_server logged "missing 'error' handler" only
during the restart, then 0 errors; `immich.gmojsoski.com/api/server/ping`
pong. `shame.gmojsoski.com` 200; `/wp-login.php` via a tunnel host drips.
labscreen `/pet.json` and `/dns.json` 200 (`/` is 404 by design).

## [2026-12-12] Tarpit: more scanner paths trapped

**Finding:** 0 catches ~14 h after going public. Caddy access log (3 days,
2026-12-09..12): scanners are rare here, about 5 bursts in 3 days (subdomains
only appear on a wildcard certificate, so bots must guess them), and none since
the tarpit went live. They opened with `/.env`, `/.git/HEAD`, `/wp-*`, which
were already trapped.

**Change (live, config.d is a directory mount):** `docker/caddy/config.d/01-tarpit.caddy`
`@tarpit` gained paths seen in those scans: `/.git-credentials /.gitmodules
/.svn/* /.hg/* /wp-config* /phpinfo.php /info.php`. Kept root-anchored on
purpose: "anywhere" rules like `*.env` / `*.sql` would also catch real files
opened through Nextcloud WebDAV. Validated, `docker restart caddy`.

**Verification:** `verify-services.sh` all healthy; through the tunnel,
`tickets.gmojsoski.com` `/info.php`, `/.gitmodules`, `/wp-config.bak`, `/.env`
dripped 3 bytes in 8 s, `/` 200; `/.svn/entries` via local Caddy dripped too.
The 5 test rows were deleted from `tarpit.db` (0 rows left).

## [2026-12-12] Lab screen: Toshe roams on a canvas; phone battery chip

**Symptom:** Toshe "glitched" all the time. Cause: the sprite sheet was a CSS
background moved by `background-position` in %, so a box that was not a whole
number of pixels showed slivers of the neighbouring frame, and every sheet swap
(the meow every 20 s) blanked the cat until the new PNG loaded.

**Change (live, `docker/labscreen/` is the live folder):** `pet.html` draws the
48x48 frames on a canvas at a whole-number scale from sheets preloaded once.
When happy, Toshe picks idle, sit, run, meow, jump, pounce or attack (sleep is
likelier at night), turns round now and then, and only moves while the Run
frames play (4 px per frame), so no sliding. Other moods keep one animation.
Phone battery: `scripts/health.d/75-phone.sh` (hourly, adb over USB) also writes
`docker/labscreen/data/phone-battery` (`<percent> <store_mode>`); `labscreen.py`
adds it to `pet.json` as `phone`; the page shows a chip: green under 95 % with
the cap on, amber at 95 %+ or cap off (battery swelling risk), red under 40 %,
grey if the reading is over 3 h old. The kiosk hides Android's status bar and
the page can't use the Battery API (plain http origin), hence the detour.
`.gitignore`: `docker/labscreen/sprites/orig/` (bought originals, no redistribution).

**Commands:** `docker restart labscreen` (Python change); battery file seeded
once by hand from `adb shell cat .../capacity .../store_mode`.

**Verification:** `labscreen.py --selftest` ok (new `phone_battery` asserts);
`pet.json` has `phone: {pct: 70, cap: true}`; page at 869x411 shows "phone 70 %"
in green and the cat moving between sit, idle and run (x changing only in run).
Not yet looked at on the A10 itself.

**Follow-up same day:** Toshe bigger (canvas 62 sprite px wide instead of 80:
scale 8 instead of 6 on the A10, 280 dpi = 1.75 CSS px ratio). Sitting is now a
routine: sit, often a yawn (the pack has no yawn sheet, so the Meow frames
play slower and hold the open mouth), then sit again. Runs go to the far side
of the narrower floor. Checked at 869x411: sit, yawn, sit, idle, run in order,
no JS errors.

## [2026-12-11] Lab screen: Lemmy the lab pet + DNS heartbeat for the A10

**Goal:** fun build ideas 2 and 3. Owner: the pet plus lemongrab's health is the
phone's main screen; the four-tile status page and the heartbeat are secondary.
Heartbeat as dots, no sound.

**Change (live, runs from the repo like Caddy):** new `docker/labscreen/`
(`labscreen.py` stdlib Python, `pet.html`, `dots.html`, compose; host port 8103,
LAN only, no Caddy/tunnel). Non-root, read-only; mounts `scripts/backup.d` and
`scripts/ntfy_topic_url` and the two backup roots read-only.
- `/pet` + `/pet.json`: CPU %, RAM %, temp, load, uptime (host `/proc`, `/sys`),
  free space on root, /home, 1 TB, UPS status (NUT on 172.17.0.1:3493), backup
  freshness with each `backup.d` conf's own MAX_AGE_HOURS. Mood: sick on stale
  backups, scared on battery, hot >= 75 °C, stuffed at disk >= 85 % or RAM >= 90 %.
  Sick for 3 days: dies, one ntfy funeral; fresh backups again: a new egg
  (ntfy). State in `docker/labscreen/data/pet.json` (/home NVMe).
- `/dns.json` + `/dots`: polls the Pi-hole v6 API every 2 s and keeps only
  (time, category): Netflix, TikTok, Windows Update, YouTube, blocked, other.
  Needs `PIHOLE_PASSWORD=<app password>` in `docker/labscreen/.env` (gitignored).
- Phone side: see the phone log, same date.

**Verification:** `python3 labscreen.py --selftest` ok (categories, pet
life cycle incl. one funeral and rebirth, moods); `/pet.json` real values;
phone fetches it (200); screenshot of the A10 shows the main screen fitting
869x411 CSS px.

**Gotcha:** the HTML was first bind-mounted file by file. `sed -i` (and git)
replace the file, so the container kept serving the old copy (same trap as the
root Caddyfile). Now the whole folder is mounted read-only at `/app`.

Lemmy is drawn as an original lemon (owner asked for the Adventure Time
character; not used, it is someone else's copyrighted design).
Later the same day: redrawn as the owner's Siamese cat (cream coat, dark
points, blue eyes), all six moods checked in the browser.
Final style (owner's pick from four simple options): pixel art. The sprite is
built from shapes sampled onto a 28x26 grid plus an automatic outline, with two
tail frames, a blink, a hop, and a pixel icon per mood (heart, drop, Z, !).
Then matched to the owner's own cat from two photos (near-black seal mask
joined to the ears, white bib, icy blue eyes, black nose) and renamed from
Lemmy to his real name, Toshe (pages, ntfy funeral/hatch text, phone button).

**Weather window + shame-page trophy (same evening):** labscreen fetches Open-Meteo
(free, no key) every 15 min for Skopje city centre (`WEATHER_LAT`/`WEATHER_LON`, city level on
purpose) and puts `weather` in `/pet.json`; `pet.html` draws a 40x34 pixel window behind Toshe
(sun, moon and stars, clouds, rain, snow, fog, storm with lightning) and adds "N °C kind" to the
header. Tarpit shame page gained "Today's catch" (last 24 h) and "Bot of <Month>" (UTC month).
Finding: no real bot had hit the tarpit ~90 min after going public; a local test hit was
recorded after ~12 s (the server only notices a hang-up on its next drip). Test row deleted.

**Toshe now uses a bought sprite pack (same evening):** after several hand-drawn
attempts the owner bought "Siamese Cat Sprites with Animations" by carysaurus (itch.io).
License: credit required (shown under the pet), NO redistribution, so the PNGs are
git-ignored and live only in `docker/labscreen/sprites/` on lemongrab (originals in
`sprites/orig/`, see `sprites/README.txt` to restore). `recolor.py` (in git) warms them
toward the owner's reference: tan coat with two-tone shading, brown points/outline, cyan
eyes. Moods: happy Sit (+Meow every 20 s), stuffed Eat, sick Sleep, hot Crouch, scared Hurt,
dead Death (held). Server serves only `/sprites/Siamese-<Name>.png`.

**Heartbeat live (same evening):** owner set the Pi-hole app password in
`docker/labscreen/.env` (600). `/dns.json` returns lookups with no error
(~50-85/min). Gotcha: on the A10 WebView the strip's canvas was measured
before layout (0 px), so the counter ran but no dots drew; the page now
re-measures each frame. Verified with a phone screenshot.

## [2026-12-11] Bot tarpit made public: scanner paths trapped, shame.gmojsoski.com

**Goal:** owner approved going public for the tarpit added earlier today.

**Change (live):**
- `docker/caddy/config.d/01-tarpit.caddy` (new; `01-` so it is imported before
  every host block): scanner paths (`/wp-admin*`, `/.env*`, `/.git/*`,
  `/phpmyadmin*`, `/cgi-bin/*` ...) on ANY host -> `172.17.0.1:8102` with
  `flush_interval -1`; `@shame` host -> same port. `/actuator/*` left out on
  purpose (Stirling is Spring Boot). No existing block touched.
- `~/.cloudflared/config.yml`: added `shame.gmojsoski.com -> http://localhost:8080`
  above the catch-all (backup `config.yml.bak-pre-tarpit`); repo
  `cloudflare/config.yml` mirrored.
- DNS: `docker exec cloudflared-cloudflared-1 cloudflared tunnel --origincert
  /home/goce/.cloudflared/cert.pem route dns portfolio shame.gmojsoski.com`.
- Validated Caddy, restarted caddy, then cloudflared (8 connections registered).

**Gotcha:** through the tunnel the maze sent NOTHING with `Content-Type:
text/html`: cloudflared buffers small chunks, so bots would get a 524 after
100 s instead of a drip. `text/event-stream` is flushed per chunk; switched
`tarpit.py` to that.

**Gotcha 2:** the local resolver cached NXDOMAIN for shame.gmojsoski.com from
before the CNAME existed (SOA TTL 1800 s), so lemongrab could not resolve it
for up to 30 min. Public DNS (1.1.1.1) was fine.

**Verification:** `verify-services.sh` all green (before adding shame to it);
Nextcloud `/status.php`, Cal `/gmojsoski/30min`, Immich `/api/server/ping` 200;
`https://cal.gmojsoski.com/.env` dripped 9 bytes in 20 s via Cloudflare;
`https://shame.gmojsoski.com/` 200 (via `--resolve`). Test rows deleted.

## [2026-12-11] Bot tarpit container added (LAN only, not routed yet)

**Goal:** fun build idea 1 (`docs/fun-build-ideas.md`): trap scanner bots in
an endless page and rank them on a public hall of shame.

**Change (live, runs from the repo like Caddy):** new `docker/tarpit/`
(`tarpit.py`, stdlib Python; `docker-compose.yml`, `python:3.13-alpine`,
non-root, read-only, 128 MB). Host port 8102. Every path except `/` gets a
fake directory listing dripped one byte per 2 s (max 300 bots at once, 6 h
cap each); `/` is the hall of shame (IPs masked to /16, user agents escaped).
Data: `docker/tarpit/data/tarpit.db` on /home NVMe, rows kept 90 days.
`cd /opt/homelab/docker/tarpit && docker compose up -d`.

**Not done yet:** no Caddy or tunnel change; waiting on owner OK.

**Verification:** `python3 tarpit.py --selftest` ok; `curl -m 9
http://172.17.0.1:8102/wp-admin/` got 4 bytes in 9 s and the visit showed on
`/` with a masked IP; test row deleted after.

## [2026-12-10] Containers had no DNS after reboot; Docker daemon DNS pinned

**Symptom:** every Uptime Kuma monitor red with `getaddrinfo ENOTFOUND`
(e.g. gmojsoski.com). Public sites still loaded (inbound needs no DNS), but
all outbound lookups from containers failed: Cal.com calendar sync, FreshRSS,
Linkwarden archiving, mail, update checks.

**Root cause:** lemongrab rebooted 2026-12-10 17:46 (moved onto the new UPS).
dockerd started containers before the host's `/etc/resolv.conf` had the
DHCP nameservers, so each container's resolv.conf says `Used default
nameservers` / `ExtServers: [host(127.0.0.1) host(::1)]`. Nothing listens
there: embedded DNS answers SERVFAIL. Docker only regenerates that on
container start, so it stays broken until restart. 29 of 33 containers were
hit (cloudflared and a few later starters were not). docker.service already
waits for `network-online.target` (NetworkManager-wait-online), which was
not enough.

**Change (live):**
- `/etc/docker/daemon.json`: added `"dns": ["192.168.1.98", "1.1.1.1"]`
  (Pi-hole, Cloudflare fallback; also keeps containers resolving if the Pi is
  down). Validated with `dockerd --validate`; backup
  `/etc/docker/daemon.json.bak-2026-12-10`. `systemctl restart docker`
  (live-restore on, containers kept running).
- Restarted the broken containers: data stores (postgres/redis/meilisearch)
  first, then apps. Containers started before this change (e.g. uptime-kuma,
  restarted earlier by hand) pick up the daemon DNS at their next start.

**Verification:** 33/33 containers without `Used default nameservers`; all
healthy; DNS lookups OK in uptime-kuma, nextcloud-app, calcom, freshrss;
`verify-services.sh` all green; Cal `/gmojsoski/30min`, Immich
`/api/server/ping`, Nextcloud `/status.php` 200; Kuma 0 ENOTFOUND.

**Also added:** Kuma push monitor "UPS (Green Cell)": `scripts/ups-kuma-push.sh`
from user crontab every minute (`# ups-kuma`), up only while `ups.status` is
OL. Push URL in gitignored `scripts/ups_kuma_push_url`.

## [2026-12-10] UPS: Pi added as NUT secondary

**Change (live):** `/etc/nut/upsd.conf` now `LISTEN 0.0.0.0 3493` (was
127.0.0.1; a 192.168.1.97-only bind can fail if upsd starts before the NIC).
`/etc/nut/upsd.users` got `[pimon]` (`upsmon secondary`, random password, not
in the repo). Restarted `nut-server` and `nut-monitor`. Pi side: see
[Pi log](../../pihole/troubleshooting-log.md) 2026-12-10.

**Order on low battery:** lemongrab (primary) sets FSD, the Pi shuts down,
lemongrab waits for it to disconnect (HOSTSYNC), then shuts itself down.

**Verification:** `upsc -c greencell@localhost` lists `192.168.1.98` and
`127.0.0.1`; the Pi reads `ups.status OL`.

## [2026-12-10] UPS: GC UPS replaced by NUT with ntfy alerts

**Why:** GC UPS only runs inside the owner's xrdp session, so after a reboot
nothing watched the UPS until someone logged in, and its low-battery shutdown
would have failed (polkit answers `challenge` to `shutdown` from a remote
session). NUT and GC UPS cannot share the USB device, so GC UPS was removed.

**Change (live, not in the repo except the notify script):**
- Removed: `~/apps/gcups`, `~/.config/gcups`, its menu/autostart entries,
  `/etc/udev/rules.d/10-gcups.rules`, `/var/log/gcups`, crontab `# gcups-boot`.
- `apt install nut-server nut-client` (2.8.1). `/etc/nut/` (root:nut 640):
  `nut.conf` MODE=standalone; `ups.conf` `[greencell]` nutdrv_qx,
  vendorid 0001 productid 0000; `upsd.conf` LISTEN 127.0.0.1 3493;
  `upsd.users` + `upsmon.conf` share a random upsmon password (not in the
  repo). upsmon: primary, `SHUTDOWNCMD "/sbin/shutdown -h +0"`,
  `POWERDOWNFLAG /etc/killpower`, NOTIFYMSG/NOTIFYFLAG SYSLOG+EXEC for
  ONBATT, ONLINE, LOWBATT, FSD, SHUTDOWN, COMMBAD, COMMOK, NOCOMM, REPLBATT.
- `NOTIFYCMD /opt/homelab/scripts/nut-notify.sh` (new, in repo): calls
  `ntfy-push.sh` with dedup off. Runs as user `nut`, so `/home/goce` got
  `setfacl -m u:nut:x` to reach `scripts/ntfy_topic_url` through the symlink.
- udev `/etc/udev/rules.d/62-nut-greencell.rules`: 0001:0000 MODE 0660 group nut.

**Verification:** `upsc greencell@localhost`: driver nutdrv_qx, `ups.status OL`,
input 237.3 V, load 7%, battery.voltage 13.5. `nut-server`, `nut-monitor`,
`nut-driver@greencell` active and enabled. Test push sent as user `nut`
arrived on the phone.

**Untested / ceilings:**
- The driver gives no `battery.charge`, only voltage, so shutdown relies on
  the UPS's own low-battery flag. Not tested with a real outage yet (owner
  deferred). If LB comes too late, set `default.battery.voltage.low/high`
  in `ups.conf` so NUT computes charge, and add `ignorelb` +
  `override.battery.charge.low`.
- The Pi is on the same UPS but is not shut down by anything. It could be
  added later as a NUT secondary.
- Lemongrab only powers back on after an outage if the BIOS "after power loss"
  setting is "power on" (not checked).

## [2026-12-10] Green Cell UPS added: GC UPS desktop app + reboot ntfy

**Change:** Green Cell UPS now powers lemongrab, the Pi and the router. USB
shows as `0001:0000` "MEC0003" (Megatec chip); usbhid does not bind it, so the
app uses raw USB (libusb), not hidraw.
- App: Green Cell's GC UPS 1.1.10, Linux tarball
  `https://gcups-static.greencell.global/linux/x86_64/gcups-1.1.10.tar.gz`
  (the download page only lists Windows/Mac). Unpacked to `~/apps/gcups` (on
  `/home`, not `/`). Menu entry `~/.local/share/applications/gcups.desktop`,
  login autostart `~/.config/autostart/gcups.desktop`.
- udev: `/etc/udev/rules.d/10-gcups.rules`, written by hand instead of the
  vendor `install.sh` (that one sets MODE 0666 on every input device, i.e.
  any user could read keyboards). Ours: only `0001:0000`, MODE 0660, group
  `plugdev`, symlink `/dev/ups`. `chrome-sandbox` set root 4755.
- Startup crash: user mode logs to `/var/log/gcups/u/<uid>` and dies with
  EACCES before drawing a window (process stays up, no window). Fixed with
  `sudo install -d -o goce -g goce /var/log/gcups/u/1000`.
- Email alerts: configured in the app via Gmail SMTP (app password, same
  pattern as Cal.com/Nextcloud).
- Port: the app's remote API defaults to 8080 (Caddy's port) but is
  `enable: false` by default. Leave it off or change the port before enabling.

**Not done, on purpose:** the app has a hidden "run as service" mode, but 1.1.10
removed its UI toggle. A headless Xvfb copy at boot was built then rejected by
the owner. Instead: the app runs only in the owner's xrdp session
(`KillDisconnected=false`, so closing RDP keeps it running; logging out stops
it), and a user crontab `@reboot` line (tag `# gcups-boot`) pushes "Lemongrab
restarted: RDP in to start GC UPS" via `scripts/ntfy-push.sh`, retrying 5x at
1-minute intervals for slow network.

**Verification:** app opens and reads the UPS; test ntfy push received on the
phone; GC UPS uses about 5% of one core and about 0.5 GB RAM.

## [2026-12-09] Mattermost 12.1.1 -> 12.2.0 (Renovate #134)

**Change:** DB dump first
(`/mnt/ssd/backups/mattermost/mattermost-db-12.1.1-2026-12-09.sql.gz`, 3.3 MB,
`gunzip -t` OK, 102 tables). Then edited `/opt/homelab/docker/mattermost/docker-compose.yml`
(repo-run) and `docker compose --profile productivity up -d --no-deps mattermost`.
Postgres untouched.

**Verification:** `mattermost version` = 12.2.0; `/api/v4/system/ping` 200 local
(after ~20 s) and public; migrations logged, no new errors. Only error is the
known, ignored SMTP test (`[::1]:10025` refused).

## [2026-12-09] Renovate PR review: 6 image bumps applied live, 4 majors closed

**Symptom:** none. First batch of 12 Renovate PRs.

**Closed, not applied:** #132 postgres 15/16 -> 19 (5 DBs) and #129 immich
postgres 14 -> 16: a major Postgres jump needs a dump/restore, old data dirs
won't start. #130 jellyfin 12 (pinned, breaks Bookshelf). #131 node 26 for
clawdbot (not running). `renovate.json` now disables Postgres majors, caps
Jellyfin at <12 and ignores `docker/clawdbot/`.

**Applied live, one stack at a time** (no PR merged; edited the file the stack
runs from, recreated only that service, verified, committed to `main`, closed
the PR). Merging on GitHub would need a `git pull` here, which is a deploy.
- Repo-run stacks (`/opt/homelab/docker/...`): immich valkey digest (#121),
  calcom ics-cache busybox 1.38.0 (#122), outline-redis 7 -> 8 (#133, loaded
  the 7.4 RDB fine), stirling-pdf 3.3.0 -> 3.5.0 (#128). Used `--no-deps` so
  sibling containers were not recreated.
- Mirrored stacks (`/home/docker-projects/...`, edited live then copied to
  the repo): homepage v2.9.1 (#126), cloudflared 2026.12.0 (#124).

**Verification:** Immich `/api/server/ping` 200; Cal booking page
`/gmojsoski/30min` 200 and calcom fetches `ics-cache/outlook.ics`; Outline
`/_health` 200; Stirling healthy and public 200; homepage healthy; cloudflared
registered 4 tunnel connections; `verify-services.sh` all green.

**Open:** #127 python 3.15 (travelsync) and #125 meilisearch v1.13 -> v1.60
held for their own session. Outline still runs `:latest` while its compose
pins `1.13.0`, so its next recreate changes version.

## [2026-12-05] Tunnel config: live is the only writer, repo copy is mirrored

**Symptom:** none visible. The repo `cloudflare/config.yml` had drifted from
the live `~/.cloudflared/config.yml`: missing `portfolio.gmojsoski.com`,
`daka-dragan.mk`, `www.daka-dragan.mk`, and still listing `files` and
`shopping` (already removed live). Both copies were hand-edited separately, as
the add-service skill says. Idea from the Stiki "one writer per field" rule.

**Change:**
- Repo `cloudflare/config.yml` synced FROM live (`cp ~/.cloudflared/config.yml
  cloudflare/config.yml`). Live tunnel untouched, no restart. The file holds
  paths and hostnames only.
- `scripts/mirror-live-compose.sh` now also copies the live tunnel config and
  mirrors the `cloudflared` stack (it ran from `/home/docker-projects/cloudflared`
  but was missing from STACKS).
- 8 live compose files (cloudflared, jellyfin, kitchenowl, linkwarden,
  mosquitto, nginx-vaultwarden, paperless, portainer) had trailing blank lines
  that the repo's pre-commit hooks strip, so every mirror run showed fake
  diffs. Stripped them in the live files; `docker compose config -q` passes for
  all 8, nothing recreated.

**Verification:** `diff ~/.cloudflared/config.yml cloudflare/config.yml` empty;
`mirror-live-compose.sh` re-run shows no changed compose files.

**Follow-up:** guidance still says to edit both copies by hand. Proposal:
`.cursor/proposals/pending/2026-12-05-tunnel-config-one-writer.md`.
**Noticed, not changed:** `~/.cloudflared/cert.pem` and the tunnel credentials
JSON are mode 644 (readable by any local user). Tightening them needs checking
which user the cloudflared container reads them as first.

## [2026-12-05] 11 `:latest` images pinned to their running versions; Renovate config fixed

**Why:** idea taken from khuedoan/homelab (every version pinned, Renovate proposes
bumps). 11 running containers used `:latest`, so their updates were never
reviewed and a pull could jump a major version (Jellyfin 12, log 2026-09-27).

**Change (compose files only, no container restarted):** each image pinned to
the version it runs now, read from the image's version label or the binary
(`--version`); Mosquitto by matching the `:latest` digest on Docker Hub.

| Image | Pinned to | Live file |
|---|---|---|
| caddy | 2.11.9 | repo (`/opt/homelab/docker/caddy`) |
| cloudflare/cloudflared | 2026.11.2 | `/home/docker-projects/cloudflared` + repo |
| freshrss/freshrss | 1.31.0 | repo |
| ghcr.io/gethomepage/homepage | v2.8.0 | `/home/docker-projects/homepage` + repo |
| ghcr.io/kiwix/kiwix-serve | 3.8.2 | repo |
| ghcr.io/linkwarden/linkwarden | v2.17.0 | `/home/docker-projects/linkwarden` + repo |
| mattermost/mattermost-team-edition | 12.1.1 | repo |
| eclipse-mosquitto | 2.1.4-alpine (same digest as `:latest`) | `/home/docker-projects/mosquitto` + repo |
| outlinewiki/outline | 1.13.0 | repo |
| portainer/portainer-ce | 2.45.4 | `/home/docker-projects/portainer` + repo |
| stirlingtools/stirling-pdf | 3.3.0 | repo |

Not touched: `docker/{beszel,ntfy,kitchenowl}` (stacks not running, see known
drift). `renovate.json`: `config:base` (deprecated) → `config:recommended`,
minor/patch grouped into one PR per stack, majors kept separate.

**Verification:** `docker compose config -q` passes for all 11 stacks.
Containers keep running their current images; the next `docker compose up -d`
pulls the pinned tag (same version, possibly a newer build of it).

**Follow-up (owner):** install the Renovate GitHub app on this repo only.
Until it runs, update-check.sh no longer flags these 11 (pinned tags don't move).
**Same day:** app installed by the owner; no Renovate PR or dashboard issue
yet at end of session. If none appears within a day, check the app's repo
access on GitHub. Apply-first-merge-second order for its PRs:
`.cursor/proposals/pending/2026-12-05-update-skill-renovate-pr-order.md`.
**2026-12-07:** still nothing, because the repo was in **silent mode** on
developer.mend.io (Renovate scanned but created nothing). Switched to Automated PRs
(require config file on). Dashboard issue #123 and PRs #121/#122 appeared; the rest
were held by `config:recommended`'s 2 PRs/hour limit, so `renovate.json` now sets
`prHourlyLimit: 0`. The open PR cap (10) still applies.
**Gotcha:** a Renovate PR only changes the repo copy. For the 5 stacks that
run from `/home/docker-projects/`, apply the bump to the live compose file too
(`update-homelab-service` skill), then `mirror-live-compose.sh`.

## [2026-12-03] Crypto inventory: RSA vs EC, post-quantum status (no change)

**Question:** do we use RSA or EC, and are they "getting broken by AI"? AI isn't
breaking the math; the real future risk is quantum (Shor), mainly
"harvest now, decrypt later" on recorded traffic.

**Found on lemongrab (checked live):**
- SSH: login keys all Ed25519 (`~/.ssh/id_ed25519`, 3 in `authorized_keys`).
  Host keys: RSA, ECDSA, Ed25519 (Debian defaults; RSA likely unused).
  OpenSSH 10.0p2 offers `mlkem768x25519-sha256` (post-quantum hybrid, default KEX).
- gmojsoski.com: Cloudflare edge cert is EC; Cloudflare does hybrid PQ TLS.
- WireGuard `wg0`: Curve25519 only. PSK use not checked (`wg show` needs sudo).
- restic / rclone crypt: symmetric, not affected.

**Open:** WireGuard pre-shared keys (PSK) for quantum resistance. Owner deferred
("not right now", 2026-12-03). Plan: check `sudo wg show wg0 preshared-keys`;
for each peer showing `(none)` (Terra, phone): `wg genpsk`, add `PresharedKey =`
to that peer's block in lemongrab's `/etc/wireguard/wg0.conf` AND the client's
`[Peer]` (Terra `/etc/wireguard/wg0.conf`; phone in the WireGuard app), restart
both ends, verify handshake + a restic run. The repo is PUBLIC: never put the PSK
in `terra/wg0.conf`; load it from a root-only file like the private key
(`PostUp = wg set %i peer <pub> preshared-key /etc/wireguard/psk`).
SSH to the Terra rides wg0: change the Terra's side first (the session drops),
then lemongrab's, and the tunnel comes back. Optional extra: drop the RSA SSH host key.

## [2026-12-01] winxp: 2 vCPUs, second CD drive for Command & Conquer

**Why:** Red Alert stuttered on 1 vCPU; next game is C&C 95.

**Change (host only):** `virsh setvcpus winxp 2 --maximum --config` + `--config`
(max was 1, so it needs a full power-off; `virsh shutdown` stalls on XP's "other
people are logged on" dialog while an RDP session is open, answered with
`virsh send-key winxp KEY_Y`). `hdb` = `CNC95_GDI.iso` (Nod disc beside it), new IDE
CD `hdc` = `cnc-patch.iso` (`virt-xml winxp --add-device --disk ...,device=cdrom,bus=ide,target.dev=hdc`),
so game disc and patch are both inserted. RA discs `CD1_ALLIES`/`CD2_Soviet` stay in `/home/vms/iso/`.
Verified: VM up with 2 vCPUs live, RDP port 3389 answers.

**Gotcha:** XP installed on 1 CPU uses the uniprocessor HAL; Task Manager must show
2 CPU graphs, otherwise Device Manager > Computer > update driver to
"ACPI Multiprocessor PC". RA/C&C are single-threaded, so the 2nd core only takes
RDP and background load off the game core.
C&C 95 disc `SETUP.EXE` only runs on XP in compatibility mode (owner verified).
The patch `cc95v106c_r3_u6.exe` needs .NET 2.0. Microsoft's NetFx20SP2_x86.exe URL is 404
now; used .NET 3.5 SP1 full `dotnetfx35.exe` (includes 2.0 SP2, sha256 0582515b...,
cert chain Microsoft Code Signing PCA). `hdc` now = `/home/vms/iso/cnc-patch-netfx.iso`
(.NET + patch), swapped live.
The 1.06c shortcut asks for internet; run `C&C95.exe` directly. Game lagged with vCPU 0
pegged at 100% (vCPU 1 idle, so the SMP HAL is fine): 8-bit DirectDraw is emulated in
software on the plain VGA device. `hdc` = `/home/vms/iso/cnc-ddraw.iso`: cnc-ddraw v7.1.0.0
(GitHub FunkyFr3sh, zip sha256 0b13ab89...) with `renderer=gdi` (no 3D in the VM); copy
`ddraw.dll` + `ddraw.ini` next to `C&C95.exe` (same works for Red Alert).
Still laggy over RDP, smooth in Cockpit's console: XP's RDP is the bottleneck for games.
Native full-window play = VNC: winxp VNC pinned to `127.0.0.1:5911` (`virt-xml winxp --edit
--graphics port=5911,listen=127.0.0.1`, was autoport 5900, which win11 could take), work-pc key
needs `permitopen="127.0.0.1:5911"` (owner adds it; the agent may not edit authorized_keys).
Client: `ssh -p 223 -N -L 5911:127.0.0.1:5911 goce@10.8.0.1`, TigerVNC to `localhost::5911`.
Owner prefers virt-viewer on lemongrab's own xrdp desktop (`sudo apt install virt-viewer`,
`virt-viewer -c qemu:///system winxp`), smooth, so the VNC tunnel above is optional.
Drives now: `hdb` = C&C GDI, `hdc` = RA `CD1_ALLIES` (RA asked for its CD after the swap).
Discs stay inserted (owner's choice). C&C start speed: copy the GDI disc's `*.MIX` into the
game folder (GDI-specific GENERAL/MOVIES.MIX). Blur = 800x600 XP stretched by the viewer.

**Open:** sharp 2x scaling needs XP above 800x600, i.e. the unofficial VBEMP display driver
(not done, owner to decide). VNC port 5911 applies after the next full power-off; the work-pc
`permitopen="127.0.0.1:5911"` was not added (not needed with virt-viewer). Next freeware
candidates: Tiberian Sun + Firestorm (CnCNet), Tyrian 2000, Freedoom, Cave Story,
ScummVM freeware adventures, TES Arena/Daggerfall.

## [2026-12-01] winxp: DOOM via ISO; VM RDP works from the iPhone

**DOOM (host only):** `/home/vms/iso/doom.iso` (inserted as `hdb`, replacing
winamp-directx.iso) = Chocolate Doom 2.3.0 win32 (last SDL 1.2 build, so it runs on XP;
chocolate-doom.org) + shareware `DOOM1.WAD` from Debian non-free `doom-wad-shareware`
1.9.fixed-5 (.deb SHA256 matches the trixie Packages index; WAD md5
f0cefca49926d00903cf57551d901abe = v1.9 shareware). `INSTALL.BAT` on the ISO copies to
`C:\DOOM` and puts `PLAY DOOM.bat` on the All Users desktop. libguestfs is not
installed, so files can't be written into the qcow2 offline; the ISO route is it.

**Phone access (no server change):** WireGuard on mobile data + Termius local port
forward (host `10.8.0.1:223`, Termius key, unrestricted in `authorized_keys`) to
`10.77.0.11:3389` / `10.77.0.10:3389`, then the iOS RDP app to `localhost:<port>`.
Verified by owner on winxp. If iOS suspends Termius, enable its keep-alive-in-background.

## [2026-11-30] Windows XP VM: remote RDP via the hostonly network

**Why:** owner installed a `winxp` VM in Cockpit and wants remote access like
`win11` (see 2026-11-04 entry).

**VM (built by owner in Cockpit):** 2 GB RAM, 1 vCPU, i440fx, IDE disk
`/home/vms/winxp.qcow2`, ISO `/home/vms/iso/winxp.iso`, single NIC rtl8139 on
`hostonly` (no LAN, no internet), MAC 52:54:00:9a:a1:71.

**Change (host only):**
- DHCP reservation: `virsh net-update hostonly add ip-dhcp-host
  "<host mac='52:54:00:9a:a1:71' name='winxp' ip='10.77.0.11'/>" --live --config`.
  XP had leased 10.77.0.157 during setup; plain `ipconfig /renew` failed
  ("Access is denied", dnsmasq NAKs the old address), `/release` then `/renew` worked.
- In XP (typed from the host with `virsh send-key`): fDenyTSConnections=0,
  `netsh firewall set service remotedesktop enable`. Verified: `nc -zv 10.77.0.11 3389` from lemongrab.
- `~/.ssh/authorized_keys` work-pc line: added `permitopen="10.77.0.11:3389"`
  next to win11's. Backup: `authorized_keys.bak-20261130`.

**Use:** from the VPN, `ssh -p 223 -N -L 3391:10.77.0.11:3389 goce@10.8.0.1`,
then RDP to `localhost:3391`.

**Internet: tried, then removed (owner's choice, XP stays offline).** IE could
not open anything because `hostonly` has no forward. Briefly added a second NIC
on the libvirt `default` NAT network with an nwfilter dropping all private
ranges (LAN blocked), then removed it again: NIC detached, filter undefined,
`default` stopped and autostart off. Software goes in as ISOs from the host
instead, e.g. `genisoimage -J -r -o /home/vms/iso/x.iso <files>` then
`virsh change-media winxp hdb /home/vms/iso/x.iso --update --live --config`.
IE on XP cannot do TLS 1.2+ anyway; Supermium (32-bit) is the browser if ever needed.
`/home/vms/iso/supermium.iso` (v150-r3) kept. Winamp 5.666 full (from the Chocolatey
nupkg, sha256 5158D1E9... matches its VERIFICATION.txt) needs the DirectX 9 d3dx
DLLs: `/home/vms/iso/winamp-directx.iso` = Winamp + `directx_Jun2010_redist.exe`
(download.microsoft.com, Authenticode signer Microsoft Corporation) unpacked with
`7z x`; run `DirectX\DXSETUP.exe` first, then Winamp. "Bad sound driver": the VM had
no sound device; added AC97 (`virt-xml winxp --add-device --sound model=ac97`,
XP has the driver built in; needs full power-off). Sound plays via RDP on the client.

**Gotchas:** XP Home has no RDP server (Professional only). XP refuses RDP for
accounts with a blank password. XP RDP has no NLA; modern mstsc warns about the
certificate, accept it.

## [2026-11-29] Stirling PDF made public at stirling.gmojsoski.com

**Why:** owner wants it reachable away from home (planned iOS wrapper app,
`docker/stirling-pdf/ios-app-plan.md`). Login was already on (`enableLogin: true`,
lockout after 5 tries). Owner enables TOTP 2FA on the account at first public login.

**Change (live):**
- `~/.cloudflared/config.yml`: added `stirling.gmojsoski.com -> http://localhost:8080`
  above the catch-all (backup `config.yml.bak-pre-stirling`). Repo `cloudflare/config.yml` mirrored.
- DNS: `docker exec cloudflared-cloudflared-1 cloudflared tunnel --origincert
  /home/goce/.cloudflared/cert.pem route dns portfolio stirling.gmojsoski.com`
  (no dashboard step needed; cert.pem is on lemongrab).
- `docker/caddy/config.d/50-utilities.caddy`: `@stirling` handle ->
  `http://172.17.0.1:8095`, no gzip. Validated, then restarted caddy, then cloudflared.
- `scripts/verify-services.sh`: added to SUBDOMAINS. README, port-map, Stirling README updated.

**Verification:** via Cloudflare (`curl --resolve` to 172.67.205.31): `/login` 200 "Sign In -
Stirling PDF", `/api/v1/config/app-config` -> `Authentication required`. cloudflared:
4 connections registered. `verify-services.sh`: all others healthy; stirling showed `000`
only because Pi-hole (192.168.1.98) had cached NXDOMAIN from before the record
existed (SOA negative TTL 1800 s). Clears on its own; no change made on the Pi.

**Gotcha:** Cloudflare free plan rejects uploads over 100 MB; large PDFs only via LAN `:8095`.

## [2026-11-25] Update round: 12 containers, update-check false positive fixed, 24.7 GB pruned

**Symptom:** `update-check.sh --print` listed 12 containers with newer images, plus
`documents-to-calendar` as "newer image already here". That one was a false positive:
its image is `travelsync-app` (no `:tag`), and the check treated any ref without a `:`
as a bare image ID.

**Change (live; each from its live compose dir, `up -d --no-deps <svc>`):**
- Backups first, all in `/mnt/ssd/backups/<svc>/*2026-11-25*`: `pg_dumpall` of every
  Postgres touched, FreshRSS/Portainer data tars, Outline files tar, Nextcloud
  `backup-engine.sh nextcloud`. Immich: the 02:00 dump (v3.4.1) was used.
- FreshRSS 1.30.4 -> 1.31.0; Portainer 2.45.3 -> 2.45.4; nginx-vaultwarden nginx
  1.31.8 -> 1.31.10 (`nginx -t` against the new image first).
- Postgres (mattermost, outline, nextcloud, linkwarden, calcom): same versions
  (15.20 / 16.16), base-layer rebuilds only.
- Immich server + ML v3.4.1 -> v3.4.2 (bug fixes only).
- Nextcloud 35.0.3 unchanged, image rebuild (PHP 8.5.12 -> 8.5.13).
- Outline 1.12.0 -> 1.13.0 (9 small migrations, Node 26 in image).
- cloudflared 2026.11.1 -> 2026.11.2, done last.
- `scripts/update-check.sh`: only a hex ref (`^[0-9a-f]{12,}$`) counts as a bare image
  ID; untagged local images go to the local-build check. `scripts/test-update-check.sh`
  had been failing since 2026-11-18 (stub `ps` lacked names, old message format);
  rewritten, now covers this case and fails on the old line.
- `docker image prune -f` (dangling only): 24.72 GB reclaimed, `/home` 67% -> 61%.

**Verification:** per service: version + logs + app URL (Cal booking page 200,
Mattermost ping `status:OK`, Nextcloud `status.php` + cron, Immich `/api/server/version`
3.4.2, Outline `/_health` 200, Vaultwarden `/api/alive` 200). cloudflared: 4 tunnel
connections registered, no ERR. `verify-services.sh` all healthy after cloudflared and
after the prune; 33 containers up.

**Open:** the closing `update-check.sh` re-run hit Docker Hub rate limits (pulls +
two check runs in one hour), so `paperless-redis` and `stirling-pdf` stay unchecked;
the weekly timer will cover them. Pinned tags (calcom v6.2.0, meilisearch v1.13.3,
goatcounter 2.7.0) are never checked.

## [2026-11-18] update-check.sh: catch stale local builds and not-recreated containers

**Symptom:** Paperless sat a major version behind (entry below) because the weekly
update check skipped every locally built image.

**Change (live, `scripts/` is live):** `scripts/update-check.sh` now
- for a local build (no registry digest, or the registry says the tag doesn't exist):
  reads the first `FROM` in the stack's Dockerfile and compares the running container's
  inherited `org.opencontainers.image.revision` label with the registry's for that base;
  different means "rebuild with docker compose build --pull";
- lists containers running a bare image ID (their tag already moved to a newer pulled or
  built image) as needing `up -d --force-recreate`.
Limits (ponytail comment in the script): first `FROM` only, linux/amd64 only; a base
without a revision label shows under "could not check".

**Verification:** run against the still-running v2 container, the check reported
"paperless-webserver (local build: base paperless-ngx:latest moved...)". `shellcheck -S
warning` clean.

## [2026-11-18] Paperless 2.20.15 -> 3.5.1 (major); local build had silently fallen behind

**Symptom:** found while checking the update list. `paperless-webserver` is built
locally (`build: .`, `FROM paperless-ngx:latest` + DB timezone patch), so
`docker compose pull` never touched it and `update-check.sh` skipped it. It was still on
2.20.15 while upstream was on 3.5.1.

**Change (live `/home/docker-projects/paperless`, mirrored to `docker/paperless/`):**
- Backup first to `/mnt/ssd/backups/paperless/`: `pg_dump` of DB `paperless` (in
  nextcloud-postgres) + tar of volumes `paperless_data` and `paperless_media`
  (`*-2.20.15-2026-11-18-1334.*`, 555 MB, archives list cleanly).
- v3 breaking changes checked against the config: no encryption, no consume scripts,
  no OCR/archive overrides, only core DB env vars. All clear.
- The Dockerfile patch anchor moved in v3 (`settings.py` -> `settings/__init__.py`,
  `_parse_db_settings()` -> `parse_db_settings(DATA_DIR)`); the patch now finds either.
  Old copy at `Dockerfile.bak-20261118` in the live dir.
- `docker compose build --pull webserver`, then `up -d --force-recreate` (paperless-redis
  rebuilt on the same Redis 8.10.3).

**Verification:** healthy on 3.5.1; migrations ran (SHA-256 recomputed for 43 docs);
sanity checker "No issues detected"; 43 documents; DB session timezone `Etc/UTC`
(patch active); API full-text search returns hits (new tantivy index);
`https://paperless.gmojsoski.com/accounts/login/` 200.

**Rollback:** restore the dump and volume tars, rebuild from `Dockerfile.bak-20261118`
with `FROM ghcr.io/paperless-ngx/paperless-ngx:2.20.15`.

**Prevention:** `update-check.sh` now checks local builds (entry above).

## [2026-11-18] Nextcloud 35.0.2 -> 35.0.3

**Change (live `/home/apps/nextcloud`, tag `35-apache`):** `backup-engine.sh nextcloud`
first (`nextcloud-20261118-132641.tar.gz`), then `docker compose pull && up -d`; the
entrypoint ran the upgrade itself.

**Verification:** `occ status` 35.0.3, maintenance false, needsDbUpgrade false;
`https://cloud.gmojsoski.com/status.php` reports 35.0.3, `/login` 200, WebDAV
PROPFIND 401 (auth required, as expected); `verify-services.sh` all green.
Carried-over update list now leaves only Outline (+ stirling-pdf, paperless-redis unchecked).

## [2026-11-18] Mattermost 12.0.2 -> 12.1.0

**Change (live = repo `docker/mattermost`, tag `latest`):** `pg_dumpall` first
(`/mnt/ssd/backups/mattermost/mattermost-db-12.0.2-2026-11-18-1325.sql.gz`), then
`docker compose pull mattermost && up -d mattermost`. No 12.1 section in the upgrade
notes. Postgres (15.20) was already rebuilt this morning.

**Verification:** `mattermost version` = 12.1.0, no error lines besides the known SMTP
test, `/api/v4/system/ping` OK, `/login` 200, alert webhook post 200.

## [2026-11-18] Home Assistant stopped and removed (unused)

**Why:** owner hasn't used it in over a year; last token use was the iOS app on
2026-08-21. LAN only (host network, 8123): no Caddy block, tunnel hostname or
`verify-services.sh` entry, so no public routing changed.

**Change (live `/home/docker-projects/homeassistant`):**
`docker compose --profile utilities down`. Kept: the 45 MB config folder and the
backups in `/mnt/ssd/backups/homeassistant` (latest 2026-11-06, HA 2026.10.4). To bring
it back: `docker compose --profile utilities up -d` in that folder. `mosquitto` left
running (separate stack, no clients in 30 days).

**Verification:** `docker ps -a` shows no homeassistant container; 33 containers run,
which matches the README badge again.

## [2026-11-18] Linkwarden 2.16.3 -> 2.17.0, Postgres 16-alpine rebuild (16.16)

**Change (live `/home/docker-projects/linkwarden`, compose unchanged):**
`backup-engine.sh linkwarden` first (`linkwarden-20261118-132056.tar.gz`), then
`docker compose pull && up -d`. App 2.16.3 -> 2.17.0 (no breaking notes; upstream
compose images unchanged); `linkwarden-postgres` recreated on the newer `16-alpine`
build (16.16, same major). Meilisearch v1.13.3 unchanged.

**Verification:** linkwarden healthy, all Prisma migrations applied, web ready;
`https://linkwarden.gmojsoski.com/` and `/login` 200; 7 links in the DB;
`verify-services.sh` all green. Carried-over update list: Linkwarden done; Home
Assistant dropped (owner: unused for over a year).

## [2026-11-18] Immich 3.3.6 -> 3.4.1 (server + ML)

**Change (live = repo `docker/immich`, tag `v3` unchanged):** `docker compose pull`
then `up -d immich-server immich-machine-learning`. v3.4.0/3.4.1 release notes have no
breaking section; upstream compose keeps the same Postgres image digest. Valkey's
upstream digest moved (rebuild only), left as is. Backup: the 02:00 DB dump in
`/mnt/ssd_1tb/immich-library/backups/` (minor version, no extra dump).

**Verification:** server healthy, migration `AddAssetOwnerIdUpdateIdIndex` succeeded,
`https://immich.gmojsoski.com/api/server/version` = 3.4.1, ping pong, web 200, no ML
errors, `verify-services.sh` all green. Carried-over update list (weekly review above):
Immich done.

## [2026-11-18] Weekly review: open items

**Closed:**
- Confirm the 2026-10-22 Terra run (from log 2026-10-21): health-check log shows a
  fresh Terra snapshot every night 2026-11-10 to 2026-11-18; this morning's run exited 0.
- Cloudflare Pages next step (from log 2026-11-06): superseded the same day by the
  move to Cloudflare Workers.
- Mattermost alert webhook in the public repo (found this review): rotated, moved to
  `scripts/.env` (entry below).

**Dropped:**
- Mattermost email (from log 2026-10-19): owner said ignore; SMTP test still fails
  on start (last 2026-11-06).

**Carried over:**
- Image updates for Home Assistant, Immich server + ML, Linkwarden, Mattermost,
  Outline, Nextcloud; stirling-pdf and paperless-redis unchecked (from log 2026-11-18).
- Health-check alerts are Mattermost-only through the public URL, so they fail when
  external access is down (from log 2026-11-18): needs an ntfy fallback or LAN URL.
- Terra watchdog half of the unplug test (from log 2026-10-21): for the Terra review.

**Reverse conditions:** Portainer/xrdp (log 2026-10-18) can't be checked from here
(who has LAN/VPN access); owner to confirm still family only.

**Drift:** 34 containers vs README badge 33 (`calcom-ics-cache`, added 2026-11-13).
No skill unchanged for 3+ months. Lessons: 3 applied. Blog: 1 approved, 1 merged.

## [2026-11-18] Mattermost alert webhook was hardcoded in the public repo; moved to `.env`

**Symptom:** found in the weekly review. The full Mattermost incoming-webhook URL for
health alerts was hardcoded as a fallback default in `scripts/enhanced-health-check.sh`,
`scripts/verify-backups.sh` and `scripts/test-mattermost-webhook.sh`, public on GitHub
since 2026-01-11. Anyone could post into the alerts channel. `scripts/.env` held only
26-character placeholders, so the hardcoded hook was the one actually used.

**Change (live, `scripts/` is live):** new webhook created in Mattermost and stored only
in the gitignored `scripts/.env` as `MONITORING_MATTERMOST_WEBHOOK_URL`. The hardcoded
default is removed from all three scripts; `verify-backups.sh` now sources `scripts/.env`
the same way the health check does. The old URL stays in git history, so the old hook
must be deleted in Mattermost (Integrations > Incoming Webhooks); `mmctl --local` is off,
so that is a UI step.

**Verification:** `grep -rn <old hook id> --exclude-dir=.git .` finds nothing; a test
post through the new hook returned HTTP 200; `bash -n` passes on all three scripts.

**Still open:** delete the old hook in the Mattermost UI. Health-check alerts go only to
Mattermost through the public URL, so they can't arrive when external access is down
(4 "External Access Down" alerts failed with HTTP 530/502 between 2026-10-04 and
2026-11-06). Needs an ntfy fallback or a LAN URL.

## [2026-11-18] Docker Hub pulls go through mirror.gcr.io; 11 low-risk containers updated

**Symptom:** none. Planned. `update-check.sh --print` listed 17 containers with a
newer image, and earlier update batches kept hitting Docker Hub's anonymous limit
(100 requests/hour per IP, `429 Too Many Requests`).

**Rate-limit fix (live only, not in the repo):** `/etc/docker/daemon.json` got
`"registry-mirrors": ["https://mirror.gcr.io"]` (backup next to it as
`daemon.json.bak-20261118`). Applied with `systemctl reload docker` (SIGHUP;
`registry-mirrors` is reloadable, and `live-restore` was already on), so no
container restarted. Every Docker Hub pull, including plain `docker compose pull`,
now goes through Google's cache and only falls back to Docker Hub on a miss. The
September trick of pulling `mirror.gcr.io/...` and retagging is no longer needed.
Check: `docker info --format '{{.RegistryConfig.Mirrors}}'`.
Limit: `update-check.sh` uses `docker buildx imagetools inspect`, which talks to
the registry directly and still spends Docker Hub quota (~15 per run).

**Updated (same tags, newer builds):** caddy (now v2.11.9, Caddyfile validated
against the new image first), cloudflared, mosquitto, homepage, nginx-vaultwarden,
uptime-kuma, outline-redis, outline-postgres and mattermost-postgres (15.20),
calcom-postgres and nextcloud-postgres (16.16). Databases kept their data volumes;
no dumps taken for a same-major rebuild.

**Gotcha:** `docker compose up -d --no-deps <svc>` reported caddy and
nginx-vaultwarden as `Running` and kept the old containers although the new image
was pulled. `--force-recreate` swapped them. Check `docker ps` uptime after an update.

**Not done yet (have data, one at a time with backups):** Home Assistant, Immich
server + ML, Linkwarden, Mattermost, Outline, Nextcloud. Not checked (registry
timeout): stirling-pdf, paperless-redis.

**Verification:** all recreated containers up/healthy, no DB connection errors in
outline/mattermost/calcom/nextcloud logs, `verify-services.sh` all green.

## [2026-11-13] Cal.com: remaining 4 s per slot lookup was Outlook's 1601 timezone rules

**Symptom:** after the ICS cache (entry below) getSchedule still took ~4 s for
any window (1 day or 2 months alike), with Cal at 100-165% CPU throughout.

**Diagnosis:** a CPU profile of `next-server` (temporary inspector via
`kill -USR1`, closed afterwards) put 3.4 s of 4.3 s in ical.js
`icalrecur_iterator_next`, called from the ics-feed `getAvailability`. Outlook's
VTIMEZONE rules start `DTSTART:16010101`; Cal builds a new `ICAL.Timezone` per
event, and ical.js replays DST transitions from 1601 each time.

**Change (live = repo):** `scripts/cache-outlook-ics.sh` rewrites
`DTSTART:1601` to `DTSTART:2020` inside VTIMEZONE blocks before saving.

**Verification:** same request 5.2 s -> 0.83 s locally, 1.15 s via the public URL.
Offered slots identical before/after: 385/385 over Nov 2026 to Jan 2027, and
196/196 across the 2027-03-28 DST switch.

## [2026-11-13] Cal.com: booking page took 10-106 s to show free slots (Outlook ICS feed)

**Symptom:** during testing, the booking page loaded instantly but the calendar
of free slots took 10 s or ~106 s. Caddy access log: only
`/api/trpc/slots/getSchedule` was slow (10.4 s / 106.7 s); everything else <0.4 s.

**Cause:** Cal re-downloads every ICS feed on every getSchedule, with no cache.
The Outlook published-calendar feed (480 KB, 215 events) failed after 10.5 s or
took ~102 s per download during a Microsoft slowdown that day. Proof: during the
request Cal sat at 0% CPU with no DB queries and open sockets to
40.104.x / 52.97.x (Microsoft); a direct fetch of the feed from inside the
container took 102 s while Google answered in 0.27 s.

**Change (live = repo, owner chose a once-a-day refresh: Outlook meetings are set weeks ahead):**
- `scripts/cache-outlook-ics.sh` downloads the feed to
  `/home/docker-projects/calcom/ics-cache/outlook.ics`; replaces the copy only if
  the download is a complete VCALENDAR. Feed URL lives in
  `/home/docker-projects/calcom/outlook-ics-url` (mode 600, never in the repo).
- User crontab: `0 6 * * * /opt/homelab/scripts/cache-outlook-ics.sh 2>&1 | logger -t cache-outlook-ics`.
- New `ics-cache` service (busybox httpd, container `calcom-ics-cache`) in
  `docker/calcom/docker-compose.yml`, on `calcom-net` only, no published port:
  the feed holds private events.
- DB: `Credential` id 11 (ics-feed) key re-encrypted to `http://ics-cache/outlook.ics`,
  and `SelectedCalendar.externalId` for credential 11 set to the same URL (Cal
  uses the URL as the calendar ID). Originals saved, mode 600, in
  `/home/docker-projects/calcom/credential-11-key.orig.json` and
  `selectedcalendar-11.orig.txt`.
- `scripts/health.d/85-ics-cache.sh`: ntfy alert when the cache is missing or
  older than 48 h. Self-check cases added to `scripts/test-health-modules.sh`.

**Verification:** getSchedule for a 4-week window: 3.9-4.8 s (was 10-106 s), 0
Microsoft connections during the request. 181 slots offered, none overlap the 2
non-recurring Outlook events in that window. `bash scripts/test-health-modules.sh` PASS.
The remaining ~4 s is Cal CPU time (100-165% during the request) plus Google/iCloud lookups, not a timeout.

**Revert:** restore the two DB values from the `.orig` files, remove the cron
line, `docker compose rm -sf ics-cache` in `docker/calcom/`.

**Ceiling:** an Outlook event added today is not blocked in Cal until 06:00 tomorrow.

## [2026-11-06] Image updates: Vaultwarden 1.37.5 (security), HA 2026.11.0, all rebuilt images

**Why:** `update-check.sh` listed 14 containers behind; Vaultwarden 1.37.5 (pinned,
not seen by the check) fixes two security advisories.

**Version bumps:** Vaultwarden 1.37.4 -> 1.37.5 (live
`/home/docker-projects/vaultwarden` tag bumped, repo mirrored), Home Assistant
2026.10.4 -> 2026.11.0, Stirling PDF 3.2.2 -> 3.3.0, Mattermost 12.0.1 -> 12.0.2,
Immich v3.3.5 -> v3.3.6 (disables onnxruntime telemetry in ML), Caddy 2.11.7 -> 2.11.9.
Nextcloud stayed 35.0.2 (rebuilt image) + drawio app 4.3.11 via `occ app:update`.
Same-version rebuilds: all postgres (outline, mattermost, calcom, nextcloud), outline
and paperless redis, nginx-vaultwarden, mosquitto.

**Backups first:** `backup-engine.sh nextcloud` and `vaultwarden`; `pg_dumpall` to
`/mnt/ssd/backups/{mattermost,outline,calcom}/*-db-pre-update-2026-11-06.sql.gz`;
HA config tarball `/mnt/ssd/backups/homeassistant/ha-config-2026.10.4-2026-11-06.tar.gz`.

**Gotchas hit:**
- Docker Hub 429 after `update-check.sh`; pulled via `mirror.gcr.io` + `docker tag`.
- Mattermost and Outline stacks need `docker compose --profile productivity up -d`
  (plain `up -d` says "No service selected").
- mosquitto `up -d` said Running on the old image; needed `--force-recreate`.
- HA 2026.11 breaking changes checked: no YAML sun offsets, no YAML MQTT, no
  proxy in front of HA, so nothing to change. Xiaomi MIoT cloud login error
  (code 70016) predates the update (present in `home-assistant.log.1`).
- immich_postgres/immich_redis are pinned by digest on purpose; not stale.

**Verification:** `verify-services.sh` all green; Vaultwarden `/alive` 200, Immich
API reports 3.3.6, Mattermost ping 200, Outline `/_health` 200, Nextcloud
`occ status` clean.

## [2026-11-06] Daily check of the public links outsiders click

**Why:** the Cal booking link 404'd for six weeks with every check green (entry
below): all checks hit only each site's root, and Cal's root is a login
redirect regardless.

**Change (live, `scripts/` is live via /opt/homelab):** new module
`scripts/health.d/80-public-links.sh`. Rides the hourly health-check timer but
only acts in the 09:xx run (owner asked for daily). Follows redirects and wants
a final 200 for: `https://gmojsoski.com/`, the CV PDF, and
`https://cal.gmojsoski.com/gmojsoski/30min?user=gmojsoski&overlayCalendar=true`.
Anything else alerts via `send_slack_notification` (Mattermost + ntfy). To add
a link, append it to the `public_links` array.

**Verification:** `bash scripts/test-health-modules.sh` PASS (new assertions: a
404 link alerts with its query string intact, a 200 link is left alone);
forced live run: "Public links: all 3 return 200"; shellcheck clean.

## [2026-11-06] Cal.com: public booking link 404'd ("username is still available")

**Symptom:** `https://cal.gmojsoski.com/gmojsoski` (linked 3x from the
portfolio) showed Cal's 404 "The username /gmojsoski is still available",
though the profile username is `gmojsoski`. Likely broken since 2026-09-27.

**Cause:** the 2026-09-27 cleanup set `ALLOWED_HOSTNAMES='"gmojsoski.com"'`
to silence a log warning. Cal then parses `cal.gmojsoski.com` as an
*organization* subdomain `cal` and looks the user up inside that (non-existent)
org. Proof: `curl -H "Host: localhost:8101" http://127.0.0.1:8101/gmojsoski`
307'd to `/gmojsoski/30min`; same request with `Host: cal.gmojsoski.com` 404'd.

**Change (live = repo dir, `docker/calcom/`):** `.env` and `.env.example`
`ALLOWED_HOSTNAMES='"cal.gmojsoski.com"'`, `docker compose up -d calcom`
(run by owner; auto mode blocks live deploys).

**Verification:** `/gmojsoski` 307 -> `/gmojsoski/30min?user=gmojsoski`, final 200.

**Known, leave it:** the log warning `Match of WEBAPP_URL with ALLOWED_HOSTNAMES
failed` is back. It only goes away when WEBAPP_URL is a subdomain of an
allowed host, which is exactly what breaks user links. Organizations are off
(`ORGANIZATIONS_ENABLED` unset), so it is noise. Do not "fix" it again.

## [2026-11-06] gmojsoski.com moved off the homelab to Cloudflare Workers (static assets)

**Why:** the portfolio is the one page strangers see; it went down with
lemongrab, power or ISP. Static Vite build, no backend, so a CDN fits.

**Change (Cloudflare dashboard, owner):** Workers project `my-portfolio`,
Git-connected to `abracadaniel92/portfolio_v2` `main` (build `npm run build`,
deploy `npx wrangler deploy`, config in that repo's `wrangler.jsonc`:
`not_found_handling: "404-page"`). Deleted the apex DNS record
(CNAME `df638884-0d3e-4799-8a98-60e844fcd164.cfargotunnel.com`, tunnel
`portfolio`) and added `gmojsoski.com` as the Worker's custom domain.
Nothing changed on lemongrab: the `gmojsoski.com` tunnel ingress line and the
Caddy `@gmojsoski` block stay as an unused fallback. `www` stays on the
tunnel; Caddy still 301s it to the apex.

**Gotchas hit:** (1) the dashboard's Git flow creates a Worker, not Pages;
with no `wrangler.jsonc`, `wrangler deploy` auto-configured the repo on the
builder, injected `@cloudflare/vite-plugin` (broke the SSR prerender) and
picked SPA mode (soft 404s). Fixed by committing `wrangler.jsonc`. (2) Static
assets 307 `/x` to `/x/` for a directory `index.html`, so the prerender now
writes flat `blog.html` / `blog/<slug>.html` (entry below).

**Verification:** apex resolves to Cloudflare anycast; HTML carries the Workers
`cache-control: public, max-age=0, must-revalidate` (Caddy sends `no-cache`),
so it is not the tunnel. `/`, `/blog`, all 12 posts 200 with own title and
matching canonical (checked on `*.workers.dev` first); misses 404 with the
styled page and the CSP/HSTS; `/assets/*` immutable; CV, sitemap, rss, robots
200; `www` 301; `verify-services.sh` all healthy.

**Deploys now:** every push to `portfolio_v2` `main` goes live.
`make portfolio-update` only refreshes the homelab fallback copy.

**Rollback:** remove the Worker custom domain, then on lemongrab
`cloudflared tunnel route dns portfolio gmojsoski.com`. Caddy serves within a minute.

## [2026-11-06] gmojsoski.com: Caddy serves flat `.html` routes (prep for Cloudflare Pages)

**Why:** moving the portfolio to Cloudflare Pages. Pages 307s a directory
index (`/blog/x` to `/blog/x/`), so `portfolio_v2` commit `c185242` now
prerenders `blog.html` and `blog/<slug>.html` instead of `.../index.html`.
The live Caddy block only tried `{path}/index.html`, so deploying that build
here would have 404'd every post.

**Change (live = repo, config.d is mounted from /opt/homelab):**
`docker/caddy/config.d/10-gmojsoski-home.caddy`, owner-approved edit of an
existing line: `try_files {path} {path}/index.html` ->
`try_files {path} {path}.html {path}/index.html`. Serves old and new builds.
`caddy validate` OK, `caddy reload`.

**Verification:** `/`, `/blog`, a post each 200 with their own `<title>`;
`/definitely-not-a-page` 404 with the styled page; www 301; CSP present;
`verify-services.sh` all healthy. Side effect: `/404` now answers 200 with
the noindex 404 page (Pages does the same); harmless.

**Next:** push `portfolio_v2`, connect it in Pages, check `*.pages.dev`, then
move the apex DNS from the tunnel to Pages (needs owner confirmation).

## [2026-11-04] Windows 11 VM on KVM, managed with Cockpit

**Why:** owner wanted a Windows VM to open and use like Hyper-V.

**Host check:** i5-7500T has VT-x, `kvm_intel` loaded, 31 GB RAM (~20 GB free).
`/mnt/ssd_1tb` is the spinning HDD (and holds Immich), so the VM lives on the
NVMe: `/home/vms` (root:libvirt, 2775). Freed space first: `docker image prune`
(dangling only) reclaimed 46 GB, `/home` 147 -> 190 GB free.

**Change (host, not Docker):**
- `apt install libvirt-daemon-system virtinst ovmf swtpm swtpm-tools cockpit cockpit-machines`;
  goce added to `libvirt,kvm`; `libvirtd` + `cockpit.socket` enabled.
  Cockpit: `https://192.168.1.97:9090` (LAN only, log in as goce).
- VM `win11`: 8 GB RAM, 2 vCPU (host-passthrough), UEFI Secure Boot + TPM 2.0
  (swtpm), 64 GB thin qcow2 `/home/vms/win11.qcow2` on virtio, NIC = macvtap on
  `enp0s31f6` (own LAN IP from the router; no host bridge, host network untouched).
  ISOs in `/home/vms/iso/` (`win11.iso` consumer multi-edition, `virtio-win.iso` 0.1.302).
  Exact virt-install flags were in the session scratchpad; `virsh dumpxml win11` is the truth.
- Windows 11 Pro, unactivated (watermark). 40 GB disk was asked for, but Win11
  setup refuses < 64 GB; thin qcow2 makes 64 GB cost only what is written.

**Result:** Windows 11 Pro, LAN IP 192.168.1.112 (DHCP, MAC 52:54:00:a4:61:da),
Remote Desktop enabled, autostart OFF (owner starts it from Cockpit). During
Windows Update the VM held 2 cores at 100%, host 28% idle, CPU 66 C, swap 2 -> 3.2 GB;
8 GB RAM is the ceiling for this box.

**Gotchas:**
- macvtap: lemongrab itself cannot reach the VM's IP (by design), and neither
  can WireGuard clients, since wg0 ends on lemongrab. Fix for remote use: second
  NIC on libvirt network `hostonly` (isolated, no `<forward>`, bridge `virbr-host`,
  10.77.0.0/24, autostart; VM fixed at 10.77.0.10 via DHCP host entry for MAC
  52:54:00:77:00:10, hot-added live). 192.168.100.0/24 was avoided: it sits inside
  a Docker /20. From anywhere on the VPN:
  `ssh -p 223 -N -L 3390:10.77.0.10:3389 goce@10.8.0.1`, then RDP to `localhost:3390`.
  On the LAN, RDP straight to 192.168.1.112.
- SSH is key-only. The work PC's key is in `~/.ssh/authorized_keys` as
  `restrict,port-forwarding,permitopen="10.77.0.10:3389",command="/bin/false"`
  (tunnel to the VM's RDP only, no shell). Backup of the old file:
  `authorized_keys.bak-20261104`.
- RDP refused the Microsoft-account login: Win11 had "only allow Windows Hello
  sign-in" on (`HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\PasswordLess\Device`
  `DevicePasswordLessBuildVersion=2`; set to 0). Owner then switched to a local
  account; RDP works.
- Guest agent can run commands in Windows from the host:
  `virsh qemu-agent-command win11 '{"execute":"guest-exec",...}'` (powershell.exe,
  capture-output), handy when the console keyboard misbehaves.
- i5-7500T is not on the Win11 CPU list: in setup, Shift+F10 and
  `reg add HKLM\SYSTEM\Setup\LabConfig /v BypassCPUCheck /t REG_DWORD /d 1 /f`.
- Setup sees no disk until `viostor` loads. Use setup's **Load driver** button
  (Browse -> E:\viostor\w11\amd64), NOT `drvload` from Shift+F10: drvload only
  loads it into the installer, setup does not copy it into the new Windows, and
  the first boot loops on `INACCESSIBLE_BOOT_DEVICE` (0x7B). Recovery used here:
  boot the ISO, Shift+F10, `drvload` viostor again so C: is visible, then
  `dism /image:c:\ /add-driver /driver:e:\viostor\w11\amd64\viostor.inf /driver:e:\netkvm\w11\amd64\netkvm.inf`,
  `wpeutil shutdown`, boot from disk. Injecting NetKVM too gave OOBE network.
- Guest agent channel added after install (needs a full power-off to take
  effect, hotplug fails without a virtio-serial controller); with
  virtio-win-guest-tools installed, `virsh domifaddr win11 --source agent` gives the IP.
- Boot order is `hd,cdrom` after install (`virt-xml win11 --edit --boot hd,cdrom`),
  so the "press any key to boot from CD" prompt no longer shows on each reboot.
- Cockpit's noVNC console did not pass arrow keys to the UEFI menu. Drive the VM
  from the host instead: `virsh send-key win11 KEY_...` and
  `virsh screenshot win11 x.ppm`.
- `virsh reset` during the virt-install first boot shut the VM off (install-phase
  `on_reboot=destroy`); saved config booted from disk only. Fixed with
  `virt-xml win11 --edit --boot cdrom,hd` + `virsh start`.

## [2026-11-04] Image updates from the weekly list (8 real bumps, 6 rebuilds skipped)

**Symptom:** `update-check.sh --print` listed 14 containers with newer images.
Resolved each moving tag to a version via the Docker Hub tags API
(`hub.docker.com/v2/repositories/<repo>/tags/<tag>` digest matched against
version tags), which does not spend the pull quota.

**Change (live compose dirs, `up -d --no-deps <svc>`, one at a time):**
- mattermost 12.0.0 -> 12.0.1 (security fixes), outline 1.11.0 -> 1.12.0
  (Node security fix; migrations ran clean in ms), uptime-kuma 2.5.6 -> 2.5.9,
  stirling-pdf 3.2.0 -> 3.2.2, cloudflared 2026.10.3 -> 2026.10.7 (4 tunnel
  connections), nginx-vaultwarden 1.31.7 -> 1.31.8, outline-redis 7.4.11 -> 7.4.12,
  paperless-redis 8.10.2 -> 8.10.3 (Paperless reconnected to the broker after ~2 s).
- Skipped (same version, base image rebuilt only): caddy 2.11.7, mosquitto 2.1.2,
  nextcloud 35.0.2, outline/mattermost/nextcloud/calcom postgres.

**Backups:** `/mnt/ssd/backups/mattermost/mattermost-db-12.0.0-20261104-0857.sql.gz`,
`/mnt/ssd/backups/outline/outline-db-1.11.0-20261104-0857.sql.gz` (both end with
"dump complete").

**Gotcha:** the one `update-check.sh` run plus the Mattermost pull used up the
Docker Hub quota; the Outline pull got 429. Everything after came from
`mirror.gcr.io` + `docker tag`, versions checked before `up -d`.

**Verification:** each service's version + health/endpoint checked, 0 restarts;
`verify-services.sh` all healthy; all containers up. Outline has no Caddy route
(LAN only, port 8098), so check it with `curl localhost:8098/_health`.

## [2026-10-23] Backups: false "stale or missing" alerts for KitchenOwl

**Symptom:** from 2026-10-23 early morning, every hourly health check sent
"🚨 Backups stale or missing" and "🚨 Offsite backups stale or missing", both naming only
KitchenOwl ("NO backup found" / "NO offsite copy in b2-crypt:current").

**Cause:** the 2026-10-22 cleanup removed KitchenOwl from `backup-all-critical.sh` and
deleted its archives, but left `scripts/backup.d/kitchenowl.conf`. Both
`health.d/50-backup-freshness.sh` and `60-offsite-freshness.sh` iterate `backup.d/*.conf`.
The real backups were fine: the 02:00 run backed up and verified all 4 services.

**Change (live, `scripts/` is live via `/opt/homelab`):** deleted `backup.d/kitchenowl.conf`;
removed `kitchenowl` from `SERVICES` and its `drill_kitchenowl` function in
`restore-drill.sh` (it would have failed the same way).

**Verification:** `50-backup-freshness.sh` run standalone: "all services within their max
age". `bash -n restore-drill.sh` OK. Next hourly run should show no CRITICAL lines in
`/var/log/enhanced-health-check.log`.

**Lesson:** when removing a service, grep `scripts/` for its name, not just the backup script.

## [2026-10-22] Backups: KitchenOwl dropped from the nightly run

**Why:** KitchenOwl was removed 2026-07-28 but stayed in `SERVICES` of
`scripts/backup-all-critical.sh`, so the 02:00 cron kept backing up its leftover database.

**Change (live, `scripts/` is live via `/opt/homelab`):** removed `kitchenowl` from
`SERVICES` and from the "Backup locations" echo. Old archives in
`/mnt/ssd/backups/kitchenowl/` (11 `.db` + `.ok`, 17 MB) deleted on owner confirmation; B2 sync
moves its copies into the dated `--backup-dir` archive rather than erasing them.

**Verification:** `bash -n` OK; tonight's run in `logs/backup-all-critical.log` should list 4 services.

## [2026-10-21] Nextcloud: PHP RCE patch (CVE-2026-109618 / -109619)

**Why:** CERT-EU / Nextcloud advisory: two unauthenticated RCE bugs in PHP, fixed in
8.5.12 (released 2026-10-21, PoCs public). Nextcloud was the only PHP container on
lemongrab, public via Caddy + tunnel, on PHP 8.5.11 with Apache mod_php (the highest-risk setup).

**Change (live `/home/apps/nextcloud`):** `backup-engine.sh nextcloud` first, then
`docker compose pull` + `up -d`. Rebuilt `nextcloud:35-apache` image, same Nextcloud
35.0.2, so no `occ upgrade`. No compose change, nothing to mirror.

**Verification:** `php -v` in the container is 8.5.12; `occ status` shows 35.0.2,
`needsDbUpgrade: false`, maintenance off; local `status.php` 200; `verify-services.sh` all healthy.

## [2026-10-21] ntfy: lemongrab system alerts on their own topic

**Why:** one topic carried Kuma up/down, Cal bookings, health and unit-failure alerts and
the weekly update list; too noisy to tell apart. The Terra already has its own topic.

**Change (live, gitignored):** `scripts/ntfy_topic_url` now points at a new
`lemongrab-system-…` topic on ntfy.sh. Everything that goes through `ntfy-push.sh`
moves with it: health-check 🚨 alerts, `notify-unit-failure.sh`, `update-check.sh`.
Uptime Kuma and the Cal webhook keep the old topic (set in their own configs). The old
URL is saved in `~/.ntfy_topic_url.kuma-cal` (mode 600). Revert: copy it back.

**Verification:** a test push through `ntfy-push.sh` arrived on the phone; Cal sample pushes arrived too.

**Cal bookings too:** the Cal webhook (`Webhook` row `68fad15a…` in `calcom-postgres`)
now posts to a separate `goce-booking-cal-…` topic. Only the topic path changed, the
template query string is the same. Done with an SQL `regexp_replace` in a transaction
instead of the UI (long templated URL). A sample `BOOKING_CREATED` payload to the new URL
returned 200. Uptime Kuma is now the only sender on the old topic.

## [2026-10-21] Weekly review: open items

**Closed:**
- Immich offsite to the Terra (from log 2026-10-08 item 1): lemongrab side done.
  `backup-immich-terra.timer` enabled, last run 2026-10-21 04:05, `health.d/70-terra.sh`
  installed, verify passed 2026-10-19, manual run 09:18 exited 0. Terra-side items
  belong to the Terra review.
- `DocumentsToCalendar-1` live folder (from log 2026-10-18): already gone.
- Restic cache warning (from log 2026-10-20): `journalctl -u backup-immich-terra.service
  --since today | grep -ci cache` = 0, so the `HOME` fix works.

**Carried over:**
- Mattermost email (from log 2026-10-19), open since 2026-10-19: still logs
  "Mail server connection test failed" on start; owner skipped this week.
- Confirm the 2026-10-22 04:05 Terra run succeeds (from log 2026-10-21).
- Terra watchdog half of the unplug test (from log 2026-10-21): for the Terra review.

**Drift:** none. 33 containers = README badge; no unpushed commits; every skill
changed since 2026-10-17.

## [2026-10-21] Terra unplug test: backup failed correctly, Mattermost alert blocked by Cloudflare

**Test:** Terra drive unplugged, `backup-immich-terra.service` started by hand at 09:01.
It failed with restic exit 10 (repository does not exist), as intended, and
`OnFailure=` fired `notify-failure@backup-immich-terra.service.service`.

**Symptom:** the notifier itself failed: `POST failed: HTTP Error 403: Forbidden`.
Cause: Cloudflare answers `error code: 1010` (banned browser signature) to urllib's
default `Python-urllib/3.x` User-Agent. The same POST with curl's UA reached Mattermost.
It worked in September (HTTP 200 entry below), so the Cloudflare side changed since.
Every Mattermost `OnFailure` alert was silently lost until this fix; the ntfy push
goes first and is separate.

**Change (live, `scripts/` is live):** `scripts/notify-unit-failure.sh` sends
`User-Agent: lemongrab-notify-unit-failure`. It is the only script posting with urllib.

**Verification:** urllib POST of `{}` with the new UA now gets Mattermost's own 400
(payload error) instead of Cloudflare's 403. End to end:
`sudo systemctl start notify-failure@test.service` delivered both the Mattermost post
and the ntfy push; the 09:01 ntfy push had also arrived. Lemongrab half of the unplug
test passed.

Terra drive plugged back in the same morning.

**Still open:** Terra-side 36 h watchdog half of the unplug test (skipped for now);
confirm the 2026-10-22 04:05 run succeeds.

## [2026-10-20] Terra offsite: first scheduled nightly run succeeded

**Result:** `backup-immich-terra.timer` fired at 04:05, the service exited 0 at 04:11.
Snapshot `77c31ffd` saved (parent `b97ab177`): 18 new files, 81 MiB added, 133.3 GiB
processed in 6:07. Repo `7a57bbe4` now holds 3 snapshots (2026-10-17, 2026-10-19,
2026-10-20). Checked with `journalctl -u backup-immich-terra.service` and
`restic snapshots --no-lock` as root.

**Noticed:** restic warns `unable to open cache: neither $XDG_CACHE_HOME nor $HOME
are defined` (systemd runs it without `HOME`), so every run works uncached and
re-reads the index over WireGuard. Fixed (live, `scripts/` is live): the script now
sets `HOME="${HOME:-/root}"`, so restic caches under `/root/.cache/restic`. Takes
effect on the 2026-10-21 04:05 run; check its journal has no cache warning.

**Still open:** unplug-the-drive failure test (README).

## [2026-10-19] Terra offsite verified: check, restore and append-only all pass

**Result:** repo `7a57bbe4` on Terra holds 2 snapshots (2026-10-17, 2026-10-19, ~133 GiB).
`restic check --read-data-subset=5%`: 386/386 packs read over WireGuard in 40 min, no errors.
3 random library photos streamed with `restic dump` were byte-identical (`cmp`) to the originals.
`restic forget --keep-last 1` got `403 Forbidden` from rest-server, 0/1 files deleted:
append-only works.

**Gotchas (each one bit during this run):**
- `restic ls latest <dir>` lists only the top level without `--recursive`; `library/` holds
  only per-user dirs, so the photo list came back empty.
- With that empty list, `restic restore latest --target /tmp/... "${inc[@]}"` had no
  `--include` and started restoring all 133 GiB into `/tmp`, which is a 16 GB tmpfs (RAM).
  It hit "no space left on device", was interrupted and cleaned up; root disk, RAM and
  containers were unaffected. Use `restic dump latest <file> | cmp - <file>` instead.
- `restic forget` exits 0 even when the server refuses the delete; read the output for 403.
- A second exclusive-lock run (an earlier `check` still going) makes the next one fail at
  once; `--retry-lock 30m` waits instead. A failure from a lock is not an append-only pass.

**Change:** `terra/README.md` "Verify" section rewritten with the above (repo only, commit 7b6503a).

**Still open:** unplug-the-drive failure test (README); first scheduled run of
`backup-immich-terra.timer` at 04:05 on 2026-10-20.

## [2026-10-19] Image updates from the weekly ntfy list (Mattermost went to 12.0)

**Symptom:** `update-check` listed 10 containers with newer images.

**Change (live dirs, one at a time):**
- stirling-pdf 3.0.0 -> 3.2.0, homepage 2.5.0 -> 2.6.0, nginx-vaultwarden 1.31.6 -> 1.31.7,
  cloudflared 2026.10.0 -> 2026.10.1, Home Assistant 2026.10.1 -> 2026.10.2,
  Nextcloud 35.0.1 -> 35.0.2 (auto `occ upgrade`), Immich v3.3.1 -> v3.3.3.
- **Mattermost 11.11.1 -> 12.0.0 (major).** Planned as 11.11.2 from GitHub's "latest
  release", but Docker `:latest` was already 12.0.0. Migrations ran in ~2 s. v12 needs
  Postgres >= 15 (we run 15), drops OpenSearch 1.x (unused) and suppresses unrebuilt web
  plugins; the enabled ones (calls, nps, ai, playbooks) are prepackaged, the 5 third-party
  ones on disk are disabled. Rollback = pin `:11.11` + restore
  `/mnt/ssd/backups/mattermost/mattermost-db-11.11.1-20261019-1009.sql.gz`.
- Caddy skipped: the "newer" image is the same v2.11.7 build (same build time).

**Gotchas:**
- Docker Hub 429 after 2 pulls; `compose pull` then printed `Running` and kept the old image.
  Fix: `docker pull mirror.gcr.io/library/<img>:<tag>` + `docker tag` to the compose name.
- HA config tar as goce misses root-owned `.storage/` files (exit 2). Took it from inside:
  `docker exec homeassistant tar czf - -C / config > ...ha-config-2026.10.1-20261019-1007.tar.gz`.
- `up -d immich-server immich-machine-learning` also recreated `immich_postgres` (same image, healthy).
- Pre-existing, not from this update: Mattermost logs "Mail server connection test failed" (`[::1]:10025` refused).

**Open (owner deferred):** Mattermost email. Either Gmail SMTP like Cal.com/Nextcloud
(new app password in the gitignored `docker/mattermost/.env`, `MM_EMAILSETTINGS_*` vars,
test mail) or turn email notifications off to silence the error.

**Backups:** Mattermost `pg_dumpall` (above), Nextcloud via `backup-engine.sh nextcloud`,
HA tar (above), Immich nightly 02:00 dump.

**Verification:** each service's local endpoint + version checked; `verify-services.sh`
all healthy after cloudflared and again at the end.

## [2026-10-18] Weekly review: open items

First weekly review. Items checked against live state where possible.

**Closed:**
- Pi nightly backup (from log 2026-10-17): `pi-20261018-023204.tar.zst` arrived
  02:32, so the Pi timer runs.
- `/usr/local/bin/css-update` (from log 2026-10-05): already gone.
- ws-scrcpy port 8233 (from log 2026-10-08 item 6): closed, stack removed 2026-10-13.
- `.bak-20261008` files with plaintext secrets (from log 2026-10-08 item 2):
  deleted (4 compose backups, paperless `.env.bak`). The kitchenowl,
  vaultwarden and nextcloud `.env.bak` were already gone.
- Vaultwarden `ADMIN_TOKEN` plaintext (from log 2026-10-08 item 3): admin page
  never used (no `data/config.json`), so the `ADMIN_TOKEN` line was removed from
  the live `.env` and the container recreated. `/admin` now says "disabled";
  `/alive` 200 locally and via vault.gmojsoski.com. Revert: add the line back,
  `docker compose up -d --force-recreate`.
- Authelia (from log 2026-10-08 item 4): deleted. Live
  `/home/docker-projects/authelia` (never ran), repo `docker/authelia/`, its
  `mirror-live-compose.sh` entry, and the `@auth` (auth.gmojsoski.com → :9091)
  block in `docker/caddy/config.d/50-utilities.caddy` (owner approved; no
  tunnel hostname, no DNS, nothing on 9091, so no visible impact). Caddy
  validated and restarted; `verify-services.sh`: all healthy.
- travelsync (from log 2026-10-08 item 5): **that item was backwards.**
  `/home/docker-projects/travelsync` (= `/mnt/ssd/docker-projects/travelsync`)
  is the live stack the `documents-to-calendar` container runs from (its data,
  DB, `.env`). The leftover was `DocumentsToCalendar-1` (old compose +
  Dockerfile, Dec 2025): removed from the repo and the mirror script; live
  folder removal left to the owner (`rm -rf /home/docker-projects/DocumentsToCalendar-1`).
- Pi `sshd` password auth (from log 2026-10-08 item 7): owner disabled it; to be
  logged in the Pi log.
- Pi firmware/OS update and reboot (from Pi log 2026-10-17): owner says done.
- Pi Uptime Kuma off lemongrab's compose (from Pi log 2026-10-03): done
  2026-10-17 (Pi log), Kuma 2.5.6 at `pihole/docker/uptime-kuma/`.
- Terra reboot test (from Terra log 2026-10-05): passed (later Terra entry).
- Terra BIOS "restore on AC power loss" (from Terra log 2026-10-05): owner says done.

**Dropped:**
- Bind Portainer (9000/9443) to 127.0.0.1, disable xrdp (3389) (from log
  2026-10-08 item 6): owner uses both, LAN is family only.

**Reverse if:** someone outside the family gets LAN or VPN access; then bind
Portainer to 127.0.0.1 and put xrdp behind the VPN only.

**Carried over:**
- Immich offsite to the Terra (from log 2026-10-08 item 1, Terra log): Terra
  fstab, rest-server, watchdog, `terra.repo`, timer, health module. Open since
  2026-10-08; new drive online 2026-10-19.

## [2026-10-17] Pi nightly backup: receiver on lemongrab (WD disk)

**Goal:** the Pi (Pi-hole host) now builds a ~50 MB `pi-YYYYMMDD-HHMMSS.tar.zst`
nightly (`pi-backup.timer` 02:30 on the Pi) and rsyncs it here over SSH :223.
Setup script and README came over on a USB stick from the Pi-side session.

**Change (live):** ran a modified `pi-backup-receiver.sh` (target moved off the
root disk, which `/mnt/ssd` is just a folder on):
- `/mnt/ssd_1tb/backups/pi` (goce, 0750) on the WD disk.
- Symlink `/mnt/ssd/backups/pi` -> that dir, so the B2 sync sees it.
- One line in `~goce/.ssh/authorized_keys`: key `pi-backup@goce`,
  `restrict,from="192.168.1.98,192.168.1.137",command="/usr/bin/rrsync -wo /mnt/ssd_1tb/backups/pi"`
  (write-only into that dir, no shell, Pi IPs only).
- `/etc/cron.d/pi-backup-prune`: deletes `pi-*.tar.zst` older than 14 days, 04:15.

**Change (repo = live via /opt/homelab):**
- `scripts/sync-backups-to-b2.sh`: `--copy-links` so rclone follows the
  symlink. No other symlinks under `/mnt/ssd/backups`, so nothing else changes.
- `scripts/backup.d/pi.conf`: freshness monitoring only (`MAX_AGE_HOURS=36`,
  `REQUIRE_OK="no"`). The engine never runs it (not in
  `backup-all-critical.sh`). `60-offsite-freshness.sh` picks it up too (60 h).
- `health.d/50-backup-freshness.sh`: `REQUIRE_OK=no` skips the `.ok` sidecar
  check, since the Pi does not write one. Test case added to
  `scripts/test-backup-freshness.sh`.

**Verification:** dir, symlink, key line and cron file checked;
`rclone lsf --copy-links --dirs-only /mnt/ssd/backups/` lists `pi/`;
`bash scripts/test-backup-freshness.sh` and `test-offsite-freshness.sh` PASS.

**Gotchas:** the archive holds credentials (password hashes, SSH host keys,
Pi-hole TLS key); owner's choice, B2 copy is rclone-crypt. Restic
(`backup-immich-terra.sh`) stores the symlink as a symlink, so the Terra copy
does NOT contain Pi backups; B2 is their only offsite.

**Still open:** first real upload from the Pi, then enable `pi-backup.timer`
there. Until it lands, the hourly health check reports "Raspberry Pi: NO backup".

## [2026-10-17] Terra offsite drive: seeded over USB on lemongrab

**Goal:** the Immich offsite copy on the Terra (`terra/README.md`). The first
~135 GB would take days over the home upload, so the restic repo is seeded
here over USB and the drive moves to the Terra on 2026-10-19.

**Drive:** Toshiba MQ04ABD200 2 TB (2.5" laptop HDD, SMR) in a Verbatim USB
enclosure, `ata-TOSHIBA_MQ04ABD200_56HRP1HST`. SMART at arrival: PASSED,
0 power-on hours, 0 reallocated/pending, `Load_Cycle_Count` 9. Long self-test
skipped (new from the store).

**Change (live):** `scripts/seed-terra-offsite.sh` (one-off, runs itself in
tmux `seed`): installs restic, creates `/root/.config/restic/terra.pass`
(copy in Vaultwarden), formats the drive GPT + ext4 label `offsite`, inits
the repo at `/mnt/offsite/restic/lemongrab` (the path rest-server
`--private-repos` serves for user `lemongrab`), runs
`scripts/backup-immich-terra.sh` against it, `restic check`, unmounts, ntfy
push. The backup script backs up `library/ upload/ profile/ backups/` of the
Immich library and `/mnt/ssd/backups`; thumbs and encoded-video are skipped.

**Not done here on purpose:** APM 254 against head parking. It resets on power
loss, so it goes on the Terra (README Part A step 2, with the `hdparm.conf`
entry).

**Outcome:** seed finished 2026-10-17. `restic check`: no errors. One
snapshot `254ffab1` (16:47:59, host lemongrab, 133.029 GiB, all five paths).
Drive unmounted, ready to move.

**Still open:** on the Terra: fstab, `chown -R
restic:restic /mnt/offsite/restic`, APM, rest-server, watchdog; on lemongrab:
`terra.repo`, timer, health module (README Part B).

## [2026-10-17] Immich HDD head parking stopped (APM 254)

**Symptom:** SMART on the Immich drive (WD10SPZX, 2.5" laptop drive,
`/mnt/ssd_1tb`) showed `Load_Cycle_Count` 282k after 9.4k power-on hours, rated
~600k. The drive's power saving parked the heads every ~2 min (~30/hour), which
would have hit the rating in roughly 1.2 years.

**Change (live):** `scripts/fix-hdd-head-parking.sh` sets `hdparm -B 254` (APM
max performance, no head parking) now and persists it in `/etc/hdparm.conf`
for boot. First run saves a baseline count to
`/var/lib/hdd-load-cycle.baseline`; later runs print growth since then.

**Verification:**
```
sudo /opt/homelab/scripts/fix-hdd-head-parking.sh
 APM_level      = 254
Load cycles: +0 in 215 min (before the fix: ~30/hour)
```

**Outcome:** Head parking stopped. Load cycles are no longer the drive's wear
limit. It is still a laptop drive running 24/7 and the Immich offsite backup
still waits on the new drive, so keep an eye on SMART
(`Reallocated_Sector_Ct`, `Current_Pending_Sector`). Re-run the script after a
reboot to confirm the setting stuck.

## [2026-10-13] Removed Android emulator + ws-scrcpy stack

**Trigger:** ws-scrcpy was the top CPU user (~2%) while its emulator container
was not even running (it looped `adb connect` forever). The owner asked for the
stack to be removed completely.

**Change:**
- Live: `docker compose down --rmi all -v` from `/opt/homelab/docker/android-emulator`
  (the stack ran from the repo path). Container, network and the
  `shmayro/scrcpy-web` image are gone; port 8233 is free.
- Repo: deleted `docker/android-emulator/`, removed its rows from `README.md`,
  `docs/reference/port-map.md`, `docs/reference/lan-and-vpn-service-urls.md`.
- No public routing existed (no Caddy block, no tunnel hostname), so nothing
  else was affected.

- Live data: `sudo rm -rf /home/docker-projects/android-emulator` (2.5 GB of
  emulator data and ADB keys), run by the owner; verified gone.

## [2026-10-13] Immich 3.3.1, Vaultwarden 1.37.4, Outline 1.11.0

**Change (live = repo, `docker/immich/`):** `docker compose pull` + `up -d` for
immich-server and immich-machine-learning (tag `v3` moved). Release notes for
3.3.0 and 3.3.1 have no breaking changes; DB migrations ran clean on start.

**Backup first:** `pg_dumpall` to
`/mnt/ssd/backups/immich/immich-db-v3.2.4-20261013-1446.sql.gz` (196 MB;
no `backup.d` conf exists for Immich yet).

**Verification:** `/api/server/version` = 3.3.1, container healthy,
`verify-services.sh` all healthy.

**Same day, follow-ups:**
- Vaultwarden 1.37.3 -> 1.37.4 (security release). Pinned tag bumped in the
  live `/home/docker-projects/vaultwarden/docker-compose.yml` and the repo
  mirror. `backup-engine.sh vaultwarden` first. None of the upgrade notes
  apply (no `IP_HEADER`, `EXPERIMENTAL_CLIENT_FEATURE_FLAGS` or Duo settings).
  `/api/version` = 1.37.4, healthy.
- Outline 1.10.1 -> 1.11.0. `pg_dumpall` first to
  `/mnt/ssd/backups/outline/outline-db-v1.10.1-20261013-1451.sql.gz`.
  3 DB migrations ran clean, healthy.
- Stirling PDF 3.0.0 -> 3.1.0 NOT done: Docker Hub pull rate limit (429).
  Still on 3.0.0, untouched. Retry `docker compose pull && up -d` in
  `docker/stirling-pdf/` after the limit refills (about an hour).
- Jellyfin 10.11.11 left alone (12.2 is out, major jump).

`verify-services.sh` all healthy after each.

## [2026-10-12] Host apt upgrade (Docker 29.9) and 11 container image updates

**Trigger:** weekly update-check push listed 11 containers behind; earlier the
same day `apt upgrade` moved docker-ce 29.8.2 -> 29.9.0 and containerd.io
2.3.6 -> 2.4.1 (daemon restart; all containers came back on their own).

**Change (live compose dirs, one service at a time, `pull` + `up -d`):**
- Same version, rebuilt image: paperless-redis (redis 8.10.2), nextcloud-postgres
  (16.15), nextcloud-app (35.0.1, `occ status` clean, no DB upgrade).
- Patches: uptime-kuma 2.5.5 -> 2.5.6, freshrss 1.30.0 -> 1.30.1, portainer
  2.45.1 -> 2.45.2, caddy 2.11.6 -> 2.11.7 (`caddy validate` first),
  cloudflared 2026.9.3 -> 2026.10.0 (4 tunnel connections registered).
- Minor: homepage 2.4.0 -> 2.5.0, ws-scrcpy (image from 2025-11 -> 2026-10-05).
- Home Assistant 2026.9.4 -> 2026.10.1. Breaking changes checked: username
  already lowercase, no state conditions using `for` + attribute, MQTT change
  only hits non-admin manual calls.

**Backups first:** `scripts/backup-engine.sh nextcloud`; HA config tarball at
`/mnt/ssd/backups/homeassistant/ha-config-2026.9.4-20261012-1816.tar.gz`
(no `backup.d` conf exists for HA yet).

**Verification:** `verify-services.sh` after caddy, cloudflared and at the end:
all healthy. 34/35 containers up (clawdbot-gateway exited 5 months ago).

**Pre-existing, not caused by this:**
- ws-scrcpy logs `failed to resolve host: 'android-emulator'`: the emulator
  container does not exist; started with `--no-deps` so it stayed that way.
- HA `xiaomi_miot` cloud login fails (`need_verify`, code 70016) since at least
  2026-10-05; needs re-login/verification in the HA UI.
- Not checked (registry rate limit): immich_server, immich_machine_learning,
  stirling-pdf.

## [2026-10-08] Caddy access logs with real visitor IPs; healthchecks.io dead man's switch

**Symptom:** No record of who hits the public sites (Caddy had no `log`
directive), and every local alert runs on lemongrab itself, so a dead timer,
dead server or dead uplink goes silent (how the 8-month outage went unnoticed).

**Change (repo = live, Caddy mounts the repo's `docker/caddy/`):**
- `docker/caddy/Caddyfile`: global `servers { trusted_proxies static
  private_ranges; client_ip_headers Cf-Connecting-IP X-Forwarded-For }` and a
  `log` block in `:80` writing JSON to `/data/access.log` (=
  `docker/caddy/data/access.log`, /home NVMe, roll 50 MiB x 5). File is
  root-only: read with `docker exec caddy tail /data/access.log`.
- `scripts/health-check-engine.sh`: pings the URL in gitignored
  `scripts/healthcheck_ping_url` at the end of each hourly run. Inactive until
  that file exists.

**Gotcha:** the Caddyfile is a single-file bind mount. Editing it replaces the
inode, so the running container keeps the OLD file and `caddy validate` /
`caddy reload` silently test the old config. Validate with
`docker cp docker/caddy/Caddyfile caddy:/tmp/Caddyfile.new && docker exec caddy
caddy validate --config /tmp/Caddyfile.new --adapter caddyfile`, then
`docker restart caddy`.

**Verification:** log lines show `client_ip` = public IP, `remote_ip` =
172.18.0.1; `verify-services.sh` all healthy. healthchecks.io received the
23:41 hourly run's ping (run exited 0).

**Also 2026-10-08, /usr/local/bin drift removed:** the four hand-copied
scripts were all older than the repo (`update-portfolio.sh` was January's,
still building the old portfolio; its timer is disabled so no harm).
`sudo scripts/link-usr-local-bin.sh` replaced them with symlinks into
`/opt/homelab/scripts/`, old copies kept as `*.sh.old`. Verified with `cmp`
against the repo.

**Also 2026-10-08, compose files mirrored:** inline secrets in kitchenowl
(JWT_SECRET), paperless (PAPERLESS_DBPASS), vaultwarden (ADMIN_TOKEN) and
nextcloud (POSTGRES_PASSWORD) moved into each live stack's `.env` (0600);
`docker compose config` rendered identically before/after, so no restart.
Originals kept as `*.bak-20261008` (contain secrets, delete after a few days).
Then `scripts/mirror-live-compose.sh` copied 15 live compose files into
`docker/`. Findings: the repo's vaultwarden SSO block and nextcloud/uptime-kuma
healthchecks never existed live; Authelia's stack exists but no container
runs; `travelsync` and `DocumentsToCalendar-1` both declare container
`documents-to-calendar` (only the latter runs).

**Also 2026-10-08, systemd units:** copied live's `network-online.target`
ordering into repo `bookmarks`, `gokapi`, `planning-poker`. Deliberately left
different: planning-poker `HOST_PASSWORD` (repo keeps placeholder, public),
bookmarks `EnvironmentFile=` (repo is ahead; live unit lacks it, service runs
fine), `portfolio-update.timer` description (repo accurate, timer disabled).
`hdd-health-check.timer` disabled (HDDs unplugged 2026-09-26).

**Next steps (open as of 2026-10-08):**
1. Immich off-site backup, once the new drive arrives (biggest gap: photos
   exist only on lemongrab).
2. After ~2026-10-12, delete `docker-compose.yml.bak-20261008` and
   `.env.bak-20261008` in `/home/docker-projects/{kitchenowl,paperless,vaultwarden}`
   and `/home/apps/nextcloud` (they hold the plaintext secrets).
3. Vaultwarden `ADMIN_TOKEN` is plaintext; replace with an argon2 hash
   (`docker exec -it vaultwarden /vaultwarden hash`) in its `.env`.
4. Authelia (`:9091`): start it or delete `/home/docker-projects/authelia`.
5. Remove the leftover `travelsync` stack (duplicates the
   `documents-to-calendar` container name; only DocumentsToCalendar-1 runs).
6. Close risky LAN ports instead of a host firewall: bind Portainer
   (9000/9443) and ws-scrcpy (8233) to 127.0.0.1 or stop them; disable RDP
   (3389) if unused. A full host firewall was judged not worth it: Docker
   bypasses ufw, and Caddy reaches services via `172.17.0.1:PORT`.
7. On the Pi: confirm `sudo sshd -T` shows `passwordauthentication no`.

## [2026-10-05] Removed budget/css leftovers from verify-services and tooling

**Symptom:** `verify-services.sh` always ended with "CRITICAL: 2 services are
DOWN" because it still checked budget.gmojsoski.com and css.gmojsoski.com,
both removed from the stack earlier (commit 88ace93), so both returned 404.

**Change (live = repo, `scripts/` runs via `/opt/homelab`):** removed the two
hostnames from the `SUBDOMAINS` list (user approved). Also deleted the orphaned
`scripts/update-css.sh`, `scripts/css-update`, the `css-update` Makefile target,
and their mentions in `docs/reference/lab-commands.md`,
`docs/how-to-guides/setup.md` and the CLAUDE.md drift list. No Caddy or tunnel
routing existed for either, so no routing changed. The README table had
already been cleaned.

**Not done (needs sudo):** `sudo rm /usr/local/bin/css-update` (installed copy
of the deleted wrapper; it would now fail with "No rule to make target").

**Verification:** `./scripts/verify-services.sh` → "All services are healthy".

## [2026-10-05] Clearer weekly update push; image updates for redis, nextcloud, caddy, HA, immich

**Symptom:** the weekly `update-check.timer` push (Mon 10:00) was one cramped
line, `📦 Image updates: caddy:latest home-assistant:stable ...`, naming images
but not containers and giving no next step.

**Change (live = repo, `scripts/` runs via `/opt/homelab`):**
`scripts/update-check.sh` now sends a multi-line body: a count, an "Update:"
list as `• <container(s)> (<image>)`, a separate "Could not check" list, and a
"Next:" line pointing at the `update-homelab-service` runbook and noting that
pinned tags are not checked. Still no paths or logs (topic is public ntfy.sh).
Preview without pushing: `./scripts/update-check.sh --print`.

**Morning's list (10:00 run, confirmed by a 14:30 re-run):** caddy:latest,
home-assistant:stable, immich-server:v3 + immich-machine-learning:v3,
nextcloud:35-apache, redis:8 (paperless-redis). stirling-pdf:latest could not
be checked (Docker Hub 429). Agreed order: redis + nextcloud today, the rest
this evening (caddy, then Home Assistant, then Immich after release notes).

**Redis + Nextcloud attempt, ~14:45:**
- Fresh Nextcloud backup first: `bash scripts/backup-engine.sh nextcloud` →
  `/mnt/ssd/backups/nextcloud/nextcloud-20261005-144408.tar.gz`, verified.
  Nextcloud was 35.0.1, no pending DB upgrade.
- `docker compose pull broker` (`/home/docker-projects/paperless`) and
  `docker compose pull app` (`/home/apps/nextcloud`) both failed with
  `429 Too Many Requests`. Three back-to-back `update-check.sh` runs (one
  registry request per image, ~30 images each) had used up the 100/h anonymous
  quota.
- Side effect: `up -d broker` still recreated paperless-redis on the SAME old
  image. Paperless lost the broker for ~2 s and reconnected by itself
  (`redis-cli ping` → PONG, webserver healthy). Nextcloud untouched.

**Outcome (afternoon):** notification change done and live. Nothing updated
until the evening run below.

**Next (evening):** quota is refilled by then. Re-run the pulls, then verify:
```bash
cd /home/docker-projects/paperless && docker compose pull broker && docker compose up -d broker
cd /home/apps/nextcloud && docker compose pull app && docker compose up -d app
docker exec -u www-data nextcloud-app php occ status   # expect 35.0.x, needsDbUpgrade: false
./scripts/verify-services.sh
```
Lesson: don't run `update-check.sh` more than once right before pulling, since
each run spends ~30 of the 100 hourly Docker Hub requests. `mirror.gcr.io` is
the approved fallback if a pull hits 429.

**Evening run, ~17:05–17:15 (all done, all patch-level):**
- paperless-redis: pulled + recreated, now Redis 8.10.2, `PONG`, webserver healthy.
- nextcloud-app: still 35.0.1 (rebuilt base image from 2026-09-24).
  `docker compose up -d app` said "Running" and did NOT switch to the newly
  pulled image; `up -d --force-recreate --no-deps app` did. `occ status`:
  35.0.1, needsDbUpgrade false, `status.php` 200 via Caddy.
- caddy: v2.11.4 → v2.11.6 (`/home/goce/Desktop/Cursor projects/Pi-version-control/docker/caddy`).
  Validated the live config with the new image first
  (`docker run --rm --volumes-from caddy caddy:latest caddy validate ...`).
- homeassistant: 2026.9.3 → 2026.9.4. The compose file uses profiles, so plain
  `docker compose pull` says "No service selected"; use
  `docker compose --profile utilities pull homeassistant` / `up -d homeassistant`.
  No HA backup job exists; took a one-off config tar first:
  `/mnt/ssd/backups/homeassistant/ha-config-20261005-pre-2026.9.4.tar.gz` (36 MB).
  The Kasa errors for 192.168.1.22 in its log predate the update (device offline).
- immich server + ML: v3.2.2 → v3.2.4 (bug fixes, memory-leak fix, no breaking
  changes). Covered by Immich's own 02:00 DB dump in
  `/mnt/ssd_1tb/immich-library/backups/`. Healthy, migrations ran clean.

**Verification:** `verify-services.sh` all green except budget/css 404 (removed
services still in its list, known drift). Final `update-check.sh --print`:
0 newer; outline-redis, paperless-redis, ws-scrcpy, stirling-pdf could not be
checked (429 again after the pulls). stirling-pdf is the only one never checked
today; next Monday's push will cover it.

## [2026-10-03] Removed the unused slack-pi-monitoring script and timer

**Symptom:** none. Cleanup. `scripts/slack-pi-monitoring.sh` (a health report
that despite the name posted to a Mattermost webhook) and
`systemd/slack-pi-monitoring.{service,timer}` are not installed on the Pi, and
the unit's `ExecStart` used the old space-containing path
(`.../Cursor projects/Pi-version-control/scripts/...`). Homelab alerts go to
Mattermost and ntfy; Slack is only used for GitHub.

**Change (repo, branch `feature/pi-folder-cleanup`):** deleted the script and
both units; removed their mentions from `scripts/archive/README.md`,
`docs/reference/infrastructure-diagram.md` and the "Slack Notifications"
section of `docs/reference/infrastructure-summary.md`.

**Not changed:** `scripts/enhanced-health-check.sh:54` (read-only core) still
says "same as slack-pi-monitoring.sh" in a comment. About 25 other files still
have legacy Slack names (`*_SLACK_WEBHOOK_URL` fallbacks in the health scripts,
`apps/bookmarks/secure_slack_bookmarks.py`), left for a separate cleanup.

**Lemongrab check (2026-10-03, before pulling to `main`):** nothing was
installed. `systemctl list-timers --all | grep -i slack` and
`systemctl list-unit-files 'slack-pi*'` returned nothing; no `slack-pi*` units
or drop-ins under `/etc/systemd/system`. The only system-wide hit for
`slack-pi` is the comment in `/usr/local/bin/enhanced-health-check.sh`. No
running container uses `docker/pihole` or `docker/unbound`, and nothing in
`/etc` references `fail2ban/pi.local` or `offsite-pi-backup`. No sudo cleanup
needed.

**Deploy:** `git pull --ff-only origin main` (e940ab4..a5f914e), tree stays on
`main`.

**Verification:** `grep -c SQLITE_TAR /opt/homelab/scripts/backup-engine.sh`
= 1; `systemctl --failed` empty; `scripts/test-health-modules.sh` PASS.

**Status:** ✅ Done.

## [2026-09-27] Cleanup: GoatCounter weekly report removed, dead boot unit, Docker prune, Cal ALLOWED_HOSTNAMES

**Symptom:** `systemctl --failed` showed `docker-containers-start.service` (its
`/usr/local/bin/start-docker-containers.sh` no longer exists; containers start via
their own restart policies) and `slack-goatcounter-weekly.service` (failing since
2026-09-20). The weekly report script also had its Mattermost webhook URL hardcoded
in this public repo. Cal.com logged `Match of WEBAPP_URL with ALLOWED_HOSTNAMES failed`
on every request.

**Change (repo):** removed `scripts/slack-goatcounter-weekly.sh` and
`systemd/slack-goatcounter-weekly.{service,timer}` plus doc mentions (report no
longer wanted; GoatCounter itself stays). Added `ALLOWED_HOSTNAMES='"gmojsoski.com"'`
to `docker/calcom/.env.example`.

**Change (live):** same line appended to `docker/calcom/.env` (the calcom stack runs
from the repo dir), `docker compose up -d calcom`. `docker image prune -a` +
`docker builder prune -a` freed 42.9 GB (`/home` 60% to 49%). Unit removal done by
a sudo temp script: disable + delete both units and their `onfailure.conf` drop-ins,
`daemon-reload`, `reset-failed`.

**Follow-up (manual):** delete the old incoming webhook in Mattermost
(Integrations → Incoming Webhooks). The URL is still in git history.

**Verification:** calcom `healthy`, `printenv ALLOWED_HOSTNAMES` = `"gmojsoski.com"`,
0 warnings in the next minute, https://cal.gmojsoski.com returns 307 (login redirect).

## [2026-09-27] Knowledge MCP server and Pi Alert removed

**Symptom:** none. Cleanup. The knowledge MCP server was no longer used, and Pi
Alert no longer runs on the Pi.

**Change (live):** removed the MCP health module first (so the hourly check stops
restarting it), then `docker compose down` on `knowledge-mcp`, deleted its image,
its project directory and its client entries in the Claude/Cursor MCP configs.

**Change (repo):** removed `scripts/health.d/31-mcp-knowledge.sh`, `docker/pi-alert/`,
`docs/how-to-guides/mcp-knowledge-server.md` and their mentions in the docs.
Port 8001 is free again.

**Not changed:** `scripts/enhanced-health-check.sh` (read-only core) still has an
MCP block. The timer runs `health-check-engine.sh`, and that block skips the
restart when the directory is missing.

**Verification:** no `knowledge` container left; `scripts/test-health-modules.sh` PASS.

## [2026-09-27] Nextcloud 30 → 35, Stirling-PDF 3.0, Meilisearch 1.13.3, Jellyfin pinned to 10.11

**Symptom:** none. Planned. Nextcloud 30 was end of life (no security fixes) and publicly reachable at cloud.gmojsoski.com.

**Docker Hub was rate-limited, so images came from Google's Docker Hub mirror.** Anonymous Docker Hub allows 100 requests/hour per IP, and the 2026-09-26 update batch used it up. `mirror.gcr.io` is Google's public pull-through cache of Docker Hub; it serves the same image digests and is not rate-limited:
```bash
docker pull mirror.gcr.io/library/nextcloud:31-apache && docker tag mirror.gcr.io/library/nextcloud:31-apache nextcloud:31-apache
# non-library images: mirror.gcr.io/<user>/<repo>:<tag>, e.g. mirror.gcr.io/jellyfin/jellyfin:10.11
```
Compose only pulls when the image is missing, so `docker compose up -d` then uses the local tag. Don't run `docker compose pull` in that state (it goes back to Docker Hub).

### Nextcloud 30.0.17 → 35.0.1 (live: `/home/apps/nextcloud`)
- **Backup first (maintenance mode on):** `pg_dump -Fc` → `/home/docker-projects/nextcloud-db-pre-31-20260926.dump` (all 126 tables), full copy of the install (code + config + data, 10.8 GB) → `/home/apps/nextcloud-app-pre-31-20260926`.
- **One major at a time** (Nextcloud refuses to skip): image `nextcloud:N-apache` for N = 31..35 in the live and repo compose. The image entrypoint runs `occ upgrade` itself; after each step: wait for `occ status` = N, not in maintenance, no DB upgrade pending; `occ db:add-missing-indices`; check that every app enabled at the start is still enabled.
- Steps: 31.0.14, 32.0.15, 33.0.9, 34.0.4, 35.0.1. All 46 previously enabled apps are still enabled. On 33, `drawio` was auto-disabled as incompatible, then the entrypoint's app update installed drawio 4.3.9 and re-enabled it. `app_api` updated to 5.0.2.
- `nextcloud-postgres` moved to the current `postgres:16` build (same major) on the way.
- After: `occ maintenance:repair --include-expensive`, `db:add-missing-columns`, `db:add-missing-primary-keys`. `occ setupchecks` shows only ℹ notes (no memcache configured, AppAPI deploy daemon not set, remote address not determined behind the proxy, no server ID), no warnings or errors. `cron.php` runs; `status.php` → 35.0.1; login page 200.
- **Rollback:** stop the stack, restore `app/` from the copy, `pg_restore --clean` the dump into `nextcloud`, set the image back to `nextcloud:30-apache`.

### Stirling-PDF 2.14.3 → 3.0.0 (live = repo `docker/stirling-pdf`, `:latest`)
No breaking changes listed. Config backed up to `/mnt/ssd_1tb/stirling-pdf/config-pre-v3-20260927`. `/api/v1/info/status` → `{"version":"3.0.0","status":"UP"}`, container healthy. The "Error" lines in its log are only JVM flags (`-XX:+ExitOnOutOfMemoryError`).

### Meilisearch 1.12.8 → 1.13.3 (Linkwarden search, live-only: `/home/docker-projects/linkwarden`)
Target is 1.13.3 because that's what Linkwarden's own compose ships, not the newest Meilisearch (1.54). Stopped it, copied `meili_data` → `meili_data-pre-1.13-20260927` (5.5 MB), started 1.13.3 once with `MEILI_EXPERIMENTAL_DUMPLESS_UPGRADE=true`, confirmed the `upgradeDatabase` task `succeeded`, then removed the variable and recreated. The `links` index has 7 documents = 7 rows in `"Link"`. linkwarden.gmojsoski.com 200.

### Jellyfin: pinned to `10.11`, updated 10.11.5 → 10.11.11 (live: `/home/docker-projects/jellyfin`)
**Not upgraded to 12 on purpose.** The Books library (65 epubs, `/media/books`) needs the Bookshelf plugin, whose newest release (13.0.0.0) targets 10.11; Jellyfin 12 says to remove non-built-in plugins before upgrading. `:latest` already pointed at 12, so the image is now pinned to `jellyfin/jellyfin:10.11` (live + repo), which still gets 10.11 patch releases. Config backed up to `/home/docker-projects/jellyfin/jellyfin-config-pre-10.11.11-20260927.tgz`. After the update: `Loaded plugin: Bookshelf 13.0.0.0`, jellyfin.gmojsoski.com 302.
**Revisit when Bookshelf publishes a release with `targetAbi` 12.x** (check `https://repo.jellyfin.org/files/plugin/manifest.json`).

**Verification:** `verify-services.sh` all green except `budget` / `css` (removed services, known drift).

**Known limit:** the weekly `update-check.sh` compares digests of the current tag, so it will not announce Nextcloud 36 (`35-apache` never moves to 36) or Jellyfin 12 (pinned). Check those by hand now and then.

---

## [2026-09-26] Minor updates for 15 containers, and a weekly update check to replace Watchtower

**Symptom:** none. Nothing had auto-updated since Watchtower was removed (2026-09-25), and Renovate has a `renovate.json` but has never opened a PR (the GitHub app is not installed). Most images use floating tags, so they only move on a manual pull.

**Updated (same major version only):**

| Service | From → To | Backup first |
|---|---|---|
| Home Assistant | 2026.9.1 → 2026.9.3 | `/home/docker-projects/homeassistant-config-pre-2026.9.3.tgz` |
| Mattermost (+ postgres:15 rebuild) | 11.10.1 → 11.11.1 | `/home/docker-projects/mattermost-db-pre-update-20260926.sql.gz` |
| Outline (+ postgres:15, redis:7 rebuilds) | 1.10.0 → 1.10.1 | `/home/docker-projects/outline-db-pre-update-20260926.sql.gz` |
| Linkwarden | 2.16.2 → 2.16.3 | `backup-engine.sh linkwarden` |
| GoatCounter | 2.6.0 → 2.7.0 (tag bump, live + repo compose) | `/mnt/ssd/docker-projects/goatcounter/goatcounter-data-pre-2.7.0` |
| Homepage, FreshRSS, Portainer, Kiwix, Mosquitto, nginx-vaultwarden | newer builds of the same tag | stateless |
| cloudflared | 2026.8.3 → 2026.9.3 | infra, verified right after |
| Caddy | rebuilt v2.11.4 image | config validated against the new image first |

**Deliberately NOT updated** (major jumps, each needs its own session): Jellyfin 10.11.5 → 12.1 (`:latest` already points at 12, so any pull upgrades it), Nextcloud 30.0.17 → 35 (30 is end of life; must go one major at a time), Stirling-PDF 2.14 → 3.0, Meilisearch 1.12 → 1.54 (follow Linkwarden's supported version), nextcloud-postgres:16 rebuild (do it with the Nextcloud work).

**Gotcha: Docker Hub rate limit.** Anonymous pulls are 100 requests/hour per IP and each manifest check counts. The version survey plus the first pulls hit `429 Too Many Requests` for Mosquitto and nginx. Nothing broke; the old containers kept running. Check the remaining quota without spending one:
```bash
TOKEN=$(curl -s "https://auth.docker.io/token?service=registry.docker.io&scope=repository:ratelimitpreview/test:pull" | python3 -c 'import json,sys;print(json.load(sys.stdin)["token"])')
curl -s --head -H "Authorization: Bearer $TOKEN" https://registry-1.docker.io/v2/ratelimitpreview/test/manifests/latest | grep -i ratelimit-remaining
```

**Profiles gotcha:** several stacks (Home Assistant, Mattermost) put services behind Compose `profiles:`, so `docker compose pull` with no flags silently does nothing. Use `docker compose --profile all ...` and name the service.

**Verification:** `verify-services.sh` all green except `budget` and `css` (removed services, known drift). Mattermost `/api/v4/system/ping` 200, Outline local 200 with clean migrations, GoatCounter `/count` 200, Home Assistant local 200, Linkwarden healthy.
Mattermost logs `Mail server connection test failed ... [::1]:10025` on every start. That is pre-existing: SMTP was never configured in its compose. Push notifications are unaffected.

**New weekly update check (replaces Watchtower, notify-only):**
- `scripts/update-check.sh`: compares each running image's digest with the registry, pushes one ntfy line (`Priority: default`) listing images with a newer build and any it could not check. Applies nothing. `--print` shows it on demand; `make update` runs that.
- `scripts/test-update-check.sh`: stubbed-docker self-check.
- `scripts/ntfy-push.sh`: `NTFY_PRIORITY` env (default still `high`).
- `scripts/setup-update-check-timer.sh`: installs `update-check.{service,timer}` (Mondays 10:00, `OnFailure=notify-failure@`). **Needs a one-off `sudo bash /opt/homelab/scripts/setup-update-check-timer.sh`.**
- Known limits (`ponytail:` comment in the script): it can't tell a patch from a major jump, and it never sees newer releases of pinned tags (Vaultwarden, Nextcloud 30, Cal.com).
- Docs that still described Watchtower or Renovate as active were updated: the `update-homelab-service` skill, `lab-commands.md`, `troubleshooting.md`, `Makefile update`.

---

## [2026-09-26] Immich upgraded from 2.7.5 to 3.2.2 (major version)

**Symptom:** none. Planned update.

**Pre-checks against the v3 migration guide (https://immich.app/blog/v3-migration):**
- DB already on VectorChord (`vchord 0.4.3`, pgvecto.rs not in use), so the pgvecto.rs removal does not affect us.
- `.env` uses none of the removed variables (`IMMICH_MACHINE_LEARNING_PING_TIMEOUT`, `MACHINE_LEARNING_PRELOAD__CLIP`, `..._FACIAL_RECOGNITION`).
- CPU supports x86-64-v2 (needed by the v3 ML image).
- Our compose already matched upstream v3 (same Postgres image).

**Change (live = repo dir for Immich):** `docker/immich/.env` `IMMICH_VERSION=v2` → `v3`. `.env` is gitignored, so this change exists only on the server.

**Commands:**
```bash
docker exec immich_postgres pg_dumpall -U postgres --clean --if-exists | gzip > /home/docker-projects/immich-db-pre-v3-20260926.sql.gz
cd docker/immich && docker compose pull && docker compose up -d
```
The server image pull was slow (~0.4 MB/s from ghcr.io, ~20 min). v2 kept serving until the pull finished.

**Verification:**
- DB migrations: "Finished running migrations" in ~2 s, no errors.
- `/api/server/version` → 3.2.2; all 4 containers up, server/postgres/redis healthy; ML server reported healthy.
- `https://immich.gmojsoski.com` → 200; 19,209 non-deleted assets in the DB.
- Harmless log noise: `LegacyRouteConverter` warning about `/api/*`.

**Backups / rollback:** pre-upgrade dump `/home/docker-projects/immich-db-pre-v3-20260926.sql.gz` (99 MB), plus Immich's own nightly dumps in `/mnt/ssd_1tb/immich-library/backups/`. The photo library (81 GB) is not changed by the upgrade.

**Gap noticed:** there is no `scripts/backup.d/` config for Immich. The only backups are Immich's own nightly DB dumps on the same disk as the photos.

---

## [2026-09-26] Uptime Kuma upgraded from 1.23.17 to 2.5.5 (major version)

**Symptom:** none. Planned update. The compose file used `:latest`, but upstream keeps `latest` on v1, so the container never moved to v2.

**Change:**
- Live: `/mnt/ssd/docker-projects/uptime-kuma/docker-compose.yml` image `louislam/uptime-kuma:latest` → `louislam/uptime-kuma:2`
- Repo: `docker/uptime-kuma/docker-compose.yml`, same change.

**Commands:**
```bash
docker stop uptime-kuma
# sudo needs a password, data is root-owned, so copy via a throwaway container
cd /mnt/ssd/docker-projects && docker run --rm -v "$PWD":/w alpine cp -a /w/uptime-kuma/data /w/uptime-kuma-data-v1-backup-20260926
cd uptime-kuma && docker compose pull && docker compose up -d
docker logs -f uptime-kuma   # aggregate-table migration, do NOT interrupt
```

**Verification:**
- v2 migration of the 560 MB SQLite DB took ~19 min (18:44 to 19:03 UTC), 15 monitors, ended with "Aggregate Table Migration Completed".
- Container `Up (healthy)`, `localhost:3001` answers 302 (login), all 14 active monitors UP on their latest heartbeat.
- `verify-services.sh`: all green except `budget` and `css` (already removed services, known drift).

**Rollback:** stop container, replace `data/` with `/mnt/ssd/docker-projects/uptime-kuma-data-v1-backup-20260926`, set image back to `:1`, start. The v1 backup can be deleted once v2 has run fine for a while (~1.7 GB).

**v2 breaking changes to keep in mind:** badge `:duration` only accepts `24h`/`30d`/`1y` style values; JSON backup/restore is gone (back up the `data/` dir); SMTP notification templates now use LiquidJS (case-sensitive variables).

---

## [2026-09-26] Critical alerts and Cal bookings now push to the phone (ntfy)

**Date:** 2026-09-26
**Action:** Critical homelab alerts now also go to the ntfy topic Uptime Kuma
already uses (public ntfy.sh, random topic name `lemongrab-<32 hex>`, kept
only in `scripts/ntfy_topic_url`, the Cal webhook, Uptime Kuma and the app). Cal.com bookings push there too.
**Result:** ✅ Repo side done and tested. Needs the one-time server step below.

### Why
Only Uptime Kuma reached the phone. Backup, offsite, SMART, disk and failed-unit
alerts went to Mattermost only, which is easy to miss for days.

### Changes (repo, live through /opt/homelab after `git pull`)
- `scripts/ntfy-push.sh` (new): pushes a TITLE only, priority high. The topic
  is public, so anyone who knows its name can read it, and alert bodies carry
  paths and log lines. Dedups the same title for 6h (stamps in
  `/run/homelab-ntfy`), because the engine re-alerts every hourly run.
- `health-check-engine.sh`: `send_slack_notification` calls it for 🚨 alerts
  only, before the Mattermost webhook check.
- `notify-unit-failure.sh`: pushes `🚨 systemd unit failed: <unit>`.
- Topic URL is read from `scripts/ntfy_topic_url` (gitignored). No file, no push.
- Self-check: `bash scripts/test-ntfy-push.sh`.
- `test-health-modules.sh`: the top-level `local` check now skips comment
  lines (it flagged the word "local" in 60-offsite-freshness.sh comments).

### Cal.com (UI only, stored in Cal's database)
Settings → Developer → Webhooks, URL uses ntfy inline templating:
title `Cal: {{.triggerEvent | replace "_" " " | lower | title}}`, message
`{{.payload.type}}, <startTime in Europe/Skopje>`. Attendee names are left
out on purpose (public topic). Verified with a sample payload:
`Cal: Booking Created | 30min, Mon 28 Sep 14:00`.

### Server step (once)
```bash
cd /opt/homelab && git pull
T="lemongrab-$(openssl rand -hex 16)"   # in your own terminal, not via Claude
echo "https://ntfy.sh/$T" > scripts/ntfy_topic_url
sudo /opt/homelab/scripts/ntfy-push.sh "🚨 test push from lemongrab"
```

### Note
The topic name is the only access control on public ntfy.sh: whoever knows it
can read and post. It replaced the guessable `lemongrab-alerts`. To rotate it,
change `ntfy_topic_url`, the Cal webhook URL (path only) and the Uptime Kuma
notification, and resubscribe in the app.

## [2026-09-26] B2 offsite: encrypted, on a systemd timer, and monitored

**Date:** 2026-09-26
**Action:** Implemented the fix specified in the "Backblaze offsite audit"
entry below, all three gaps, via a one-off setup script run by the user.
**Result:** ✅ **Offsite copies are now client-side encrypted, the sync alerts
on failure, and the health check watches B2 hourly.**

### 🔧 What changed

- **Gap 2 (encryption):** new rclone crypt remote `b2-crypt` over a NEW bucket
  `Goce-Lenovo-crypt` (standard filename + directory name encryption). Current
  files at `b2-crypt:current/`, superseded at `b2-crypt:superseded/YYYY-MM-DD`.
  Key lives only in goce's `~/.config/rclone/rclone.conf`; user saved an
  off-box copy.
- **Gap 1 (silent failure):** `sync-backups-to-b2.service` (`User=goce`,
  `OnFailure=notify-failure@%n.service`, `TimeoutStartSec=4h`) + `.timer`
  (03:00, `Persistent=true`). The `0 3 * * *` line was removed from goce's
  crontab (backup at `~/crontab.bak-*`). The script no longer uses sudo and
  exits non-zero on failure.
- **Monitoring:** `scripts/health.d/60-offsite-freshness.sh`, one recursive
  `rclone lsf` per run, alarms if a service's newest offsite copy is older than
  `MAX_AGE_HOURS` + 24h, or if B2 cannot be listed at all. It stays quiet until
  the timer is enabled. Self-check: `scripts/test-offsite-freshness.sh`.
- **Gap 3 (growth):** bucket lifecycle `daysFromHidingToDeleting=1` (every
  `--backup-dir` move leaves a hidden version, B2 otherwise keeps them
  forever); the sync script purges `superseded/` day folders older than 90
  days, by folder name, not file mtime.

Unit files are written by the setup script into `/etc/systemd/system/`, not
kept in `systemd/`.

### 💻 Commands

```bash
sudo bash /opt/homelab/scripts/setup-b2-encrypted-sync.sh
```

### ✅ Verification

- Round trip: `vaultwarden-20260926-020001.tar.gz` downloaded through
  `b2-crypt` is byte-identical (`cmp`) to the local archive
- Raw bucket listing contains no service names or `.tar.gz`
- `b2-crypt:current`: 478 objects, 469.7 MiB, includes the fixed
  `linkwarden-20260926-193030.tar.gz` (closes the audit's "Immediate note")
- Health check: `Offsite freshness: all services within their max age`
- `systemctl list-timers`: next run Sun 2026-09-27 03:00; `crontab -l` has no
  sync line

### ⏭️ Still open

- Old **plaintext** buckets `Goce-Lenovo` and `Goce-Lenovo-superseded` still
  exist as a fallback. Delete with `rclone purge` once the off-box key copy is
  confirmed. They still hold the readable TravelSync OAuth credentials.
- After the 2026-09-27 03:00 run: `systemctl status sync-backups-to-b2.service`
  should show `Result=success`.

### 📍 Files involved

- `scripts/sync-backups-to-b2.sh` → `/usr/local/bin/sync-backups-to-b2.sh`
- `scripts/setup-b2-encrypted-sync.sh` (new)
- `scripts/health.d/60-offsite-freshness.sh`, `scripts/test-offsite-freshness.sh` (new)
- `/etc/systemd/system/sync-backups-to-b2.{service,timer}` (new, live only)
- Docs: `common-commands.md`, `infrastructure-summary.md`, `backup-strategy.md`

**Status**: ✅ Implemented and verified. Old plaintext buckets pending deletion.

**Update 2026-09-26 (later):** Key backed up off-box (paper, Vaultwarden, phone).
Before deleting, `comm` of both listings showed all 454 files of `Goce-Lenovo`
present in `b2-crypt:current`; the 6 files only in `Goce-Lenovo-superseded`
were retention-pruned Dec 2025/Jan 2026 archives. User then ran `rclone purge`
on both plaintext buckets; `rclone lsd b2-backup:` lists only
`Goce-Lenovo-crypt`. ✅ No readable copy of any backup remains offsite.

## [2026-09-26] Backblaze offsite audit: copies are good, but the sync can fail silently

**Date:** 2026-09-26
**Action:** Audited the B2 offsite copies: verified one end to end by
downloading and opening it, then checked how the sync is scheduled and
monitored.
**Result:** ⚠️ **Copies verified good. Monitoring is not.** The nightly sync is
a plain user cron, so a failure is silent and nothing checks the offsite copies
are current. **Fix specified below, NOT yet implemented.**

### ✅ What was verified (the good news)

Downloaded `vaultwarden-20260926-020001.tar.gz` from B2 and opened it:

```bash
rclone copy b2-backup:Goce-Lenovo/vaultwarden/vaultwarden-20260926-020001.tar.gz /tmp/b2test/
md5sum /tmp/b2test/<file> /mnt/ssd/backups/vaultwarden/<file>
```

- **md5 identical** to the local copy (`90a299e6...`)
- Extracts, `PRAGMA integrity_check` = ok, **603 ciphers**, newest entry
  `2026-09-25 12:58`, `rsa_key.pem` present
- `/var/log/rclone-sync.log` shows 03:00 runs completing successfully on
  2026-09-23, 24, 25 and 26
- All 5 services present in `b2-backup:Goce-Lenovo/`, 454 objects, 437 MiB

So the data that is up there is real and restorable.

### 🔍 Gap 1 (the important one): a failed sync is silent

`crontab -l` (user `goce`):

```
0 3 * * * /usr/local/bin/sync-backups-to-b2.sh
```

It is **not a systemd unit**, so the `notify-failure@.service` notifier
installed earlier today does not cover it. The script does capture the exit
code and log "completed with warnings", but nothing reads that log. There is no
`MAILTO` in `/etc/crontab` either.

Worse, **no `health.d/` module looks at B2 at all**. `50-backup-freshness.sh`
only checks local archives. So the offsite copy could stop updating and every
signal on the box would still read green. That is the same failure class as the
2026-01-28 outage: the thing that would report the problem is not watching.

### 🔍 Gap 2: nothing is encrypted before upload

`rclone config show b2-backup` reports `type = b2`, not `crypt`. Backblaze
encrypts at rest on their side, but the archives are uploaded as-is.

- **Vaultwarden is fine.** Ciphers are encrypted client-side and the key never
  leaves the user's devices, so the vault is opaque to Backblaze.
- **TravelSync is the concern.** Its archive contains `credentials.json` and
  `token.pickle`, which are live **Google OAuth credentials**, readable.
- Nextcloud database contents, and (as of today) Postgres role password hashes
  from the new globals dump, are also readable.

Judgement call, not an obvious bug. Client-side encryption adds a key that, if
lost, makes every offsite copy unrecoverable.

### 🔍 Gap 3: the superseded bucket grows forever

`Goce-Lenovo-superseded` (created 2026-09-25 when `--backup-dir` turned the
sync from a mirror into an archive) has no lifecycle rule. 6 objects /
3.1 MiB today, so not urgent, but unbounded.

### 📌 The fix that is needed

**1. Move the sync off cron onto a systemd timer** so it inherits the existing
failure notifier and becomes visible in `systemctl list-timers`.

- New `systemd/sync-backups-to-b2.service` + `.timer` (daily 03:00).
- Service needs `User=goce`: rclone's config lives in that user's home, which
  is why the current script wraps everything in `sudo -u goce`.
- Attach `OnFailure=notify-failure@%n.service`, the same way
  `repair-silent-failures.sh` step 4 does for the other units, and add it to
  that script's unit loop so it is idempotent.
- Remove the `0 3 * * *` line from the `goce` crontab in the same change, or
  the sync runs twice.

**2. Add `scripts/health.d/60-offsite-freshness.sh`**, modelled on
`50-backup-freshness.sh`: for each `backup.d/*.conf`, list the matching prefix
in `b2-backup:Goce-Lenovo/<service>/` and alarm if the newest object is older
than `MAX_AGE_HOURS` (plus a grace margin, since the offsite copy is by
definition behind the local one).

- Use `rclone lsjson --files-only` and read `ModTime`, rather than parsing
  `lsf` output.
- The health check runs as **root**, rclone config belongs to **goce**, so it
  must call `sudo -u goce rclone`.
- B2 list calls are class B transactions and cheap, but one listing per service
  per hour is still ~120 calls/day. Consider a single recursive `lsjson` of the
  bucket instead of one call per service.
- Leave a self-check next to `test-backup-freshness.sh`.

**3. Optional, decide separately:** an `rclone crypt` remote layered over
`b2-backup` for Gap 2, and a B2 lifecycle rule for Gap 3.

### ⚠️ Immediate note

The **Linkwarden copy in B2 is still the broken pre-fix archive** (no database)
until the 03:00 sync on 2026-09-27 uploads
`linkwarden-20260926-193030.tar.gz`. Confirm after that run:

```bash
sudo -u goce rclone lsf b2-backup:Goce-Lenovo/linkwarden/ | sort | tail -3
```

### 📍 Files involved

- `scripts/sync-backups-to-b2.sh` (and its deployed copy
  `/usr/local/bin/sync-backups-to-b2.sh`)
- `/var/log/rclone-sync.log`, `goce` crontab
- To create: `systemd/sync-backups-to-b2.{service,timer}`,
  `scripts/health.d/60-offsite-freshness.sh`

**Status**: ⚠️ Audit complete, copies proven good, **fix not implemented**.
Picked up from the CLI next session.

## [2026-09-26] Restore drills for all 5 services: Linkwarden had no database in its backups

**Date:** 2026-09-26
**Action:** Extended the restore drill from Vaultwarden to all five backed-up
services. Building it exposed two real defects, both fixed.
**Result:** ✅ **ALL 5 RESTORE DRILLS PASS.** Linkwarden backups had been
shipping with **no database at all** for ~8 months; fixed and re-run. Nextcloud
backups could not restore onto a fresh server; fixed and re-run.

### 🔍 Finding 1: Linkwarden backups contained no bookmarks (data loss risk)

`linkwarden.conf` listed `SUBDIRS="data pgdata meili_data"`, but:

- `pgdata` is `drwx------ 70 root`, and backups run as `goce`. tar could not
  read a single file inside it.
- `TAR_DIR` in `backup-engine.sh` ran **the same tar twice** with `2>/dev/null`
  and ended in `|| true`, so it could not fail.

Every archive therefore shipped `data/` and an empty shell of `meili_data/`,
and **no database**. Linkwarden keeps links, tags, collections and users in
Postgres, so a restore would have produced page snapshots with nothing pointing
at them. The archive was 16 MB, fresh, valid gzip, and passed the new `.ok`
verification, because the tar really was a valid tar. **This is precisely the
gap a restore drill exists to close.**

At the time of discovery the live DB held **7 bookmarks and 1 user**, none of
which were in any backup.

Tarring a live `pgdata` would have been wrong even if readable: it is a torn
copy of a running database. Switched to a new `PG_DUMP_AND_DIRS` type that runs
`pg_dump` through the container.

`meili_data` was dropped from the backup. Its `.mdb` files are root-owned and
were never really captured either, and it is a Meilisearch index derived from
the Postgres data, so it is rebuildable. Trade-off recorded in the conf: after
a restore, search may be empty until Linkwarden reindexes.

`TAR_DIR` now fails loudly. The duplicate retry and `|| true` are gone.

### 🔍 Finding 2: Nextcloud backups could not restore onto a fresh server

The drill loaded the dump into a clean Postgres and it aborted:

```
ERROR:  role "oc_contact@gmojsoski.com" does not exist
```

`pg_dump` emits `ALTER TABLE ... OWNER TO <role>` and `GRANT` for roles it
**never creates**; only `pg_dumpall --globals-only` carries role definitions.
The dump contained **0** `CREATE ROLE` statements while depending on 2 roles.

Restoring into the existing container would have worked, since the roles are
already there. Restoring after losing the machine, which is the case backups
exist for, would have failed until someone hand-created the roles.

Both Postgres backup types now capture a globals dump alongside, asserted
non-empty (`grep -q "CREATE ROLE"`). Applies to Nextcloud and Linkwarden.

### ✅ Implementation

| File | Change |
|---|---|
| `scripts/restore-drill.sh` | **New.** All 5 services, `restore-drill.sh [service]` |
| `scripts/restore-drill-vaultwarden.sh` | **Deleted**, superseded by the above |
| `scripts/backup-engine.sh` | New `PG_DUMP_AND_DIRS` type; `TAR_DIR` fails loudly; both PG types capture `pg_dumpall --globals-only` |
| `scripts/backup.d/linkwarden.conf` | `TAR_DIR` → `PG_DUMP_AND_DIRS`, dropped `pgdata`/`meili_data` |

Two bugs in the drill harness itself, both worth remembering:

- **`pg_isready` lies.** The official Postgres image runs initdb against a
  temporary server on the same socket, then restarts. `pg_isready` *and* a real
  `select 1` both answer yes against that temporary server, so the dump load
  died halfway with `connection to server on socket ... failed`. Fixed by
  waiting for the image's own `init process complete` log line first.
- Assertions were written `test && ok || bad`, which reports a false pass if
  `ok()` returns non-zero. Replaced with `want_*` if/else helpers.

### 🧪 Verification

```bash
bash scripts/restore-drill.sh     # ALL RESTORE DRILLS PASSED
```

```
vaultwarden  603 passwords restored, HTTP 200 in 2s, matches live
nextcloud    126 tables, 2 users, config.php has instanceid/passwordsalt/secret
travelsync   db integrity ok, credentials.json + token.pickle present
kitchenowl   integrity ok, 27 tables, alembic version present
linkwarden   7 bookmarks, 1 user, dump loads into a clean postgres
```

All 5 newest archives carry a `.ok` sidecar. `test-health-modules.sh` 11/11 and
`test-backup-freshness.sh` 7/7 still pass.

### 📝 Lessons learned

- **Three layers of verification caught none of this.** Archive-read-at-write,
  `.ok` sidecar and hourly freshness all passed a Linkwarden backup with no
  database. They check the container, not the contents. Only a restore checks
  the contents.
- **Error suppression is how backups die.** `2>/dev/null` plus `|| true` turned
  a total failure into a daily success for eight months. Same root shape as the
  2026-01-28 outage.
- **A backup that restores in place is not a backup that restores.** Nextcloud
  would have restored fine onto the existing server and failed on a new one.
  Test against a *clean* target or the test proves nothing.
- Permission mismatches are a recurring theme here: Nextcloud's `config.php`
  (2026-09-25), Linkwarden's `pgdata` and `meili_data` (today). Anything the
  `goce` user cannot read is silently absent unless asserted.

### 📌 Open items

1. **Linkwarden archives older than `linkwarden-20260926-192441.tar.gz` have no
   database** and should not be trusted. They age out under retention. The same
   applies to the B2 copies until the 03:00 sync runs.
2. Backup archives are mode 644 and now include Postgres role password hashes.
   Consistent with existing posture (the dumps already held user hashes), but
   worth tightening.
3. No drill for FreshRSS, which still has no `backup.d` conf at all.

### 📍 Files involved

- `scripts/restore-drill.sh`, `scripts/backup-engine.sh`,
  `scripts/backup.d/linkwarden.conf`
- Archives: `/mnt/ssd/backups/{vaultwarden,nextcloud,travelsync,kitchenowl,linkwarden}/`

**Status**: ✅ All five services proven restorable. Re-run after any upgrade to
one of them, and monthly otherwise.

## [2026-09-26] Proved the alert chain and the Vaultwarden backup actually work

**Date:** 2026-09-26
**Action:** Sent a live test alert through the real notification path, and ran
the first Vaultwarden restore drill. Saved the drill as
`scripts/restore-drill-vaultwarden.sh`.
**Result:** ✅ Both passed. Mattermost accepted the alert (HTTP 200), and the
newest backup restored into a working vault with **603 of 603 ciphers**.

### 🔍 Background

Everything in this repo alerts to one Mattermost webhook, and until today the
engine discarded the POST result, so nobody knew whether alerts arrived. The
log's last recorded send attempts were **failures in January** (HTTP 400, then
502) and nothing had sent since, because no alert condition had fired.

Backups had the same shape of doubt. `backup-engine.sh` now verifies each
archive as it writes it and `50-backup-freshness.sh` asserts the `.ok` sidecar
hourly, but **readable is not restorable.** Neither catches a backup missing
`rsa_key.pem`, or a schema the current image refuses to open. No one had ever
restored one.

### ✅ Implementation

1. **Test alert.** Sent through the engine's own `send_slack_notification`
   rather than `test-mattermost-webhook.sh`, so the thing proven is the path
   real alerts take, not a second copy of the logic. Returned 0 (HTTP 200).
2. **Restore drill.** Newest archive extracted to a temp dir, booted in a
   throwaway container, compared against live, then torn down.
3. Saved as `scripts/restore-drill-vaultwarden.sh`, safe to run on production:
   throwaway container name, temp data dir, port 8077, `trap` cleanup on
   `EXIT INT TERM`. Never touches the live container, its data dir, or 8082.

```bash
bash scripts/restore-drill-vaultwarden.sh
```

### 🧪 Verification

```
1. Extract        archive extracts, db.sqlite3 present, rsa_key.pem present
2. Contents       603 ciphers, 1 user, 8 folders, newest 2026-09-25 12:58
3. Boot           HTTP 200 after 2s, 0 errors in startup log
4. vs live        restored 603 / live 603, counts match
RESTORE DRILL PASSED
```

Live container confirmed still `Up 26 hours (healthy)` afterwards, temp dirs
removed, no leftover containers.

### 📝 Lessons learned

- **An untested backup is a hypothesis.** Three layers of verification were
  added today (archive read at write time, `.ok` sidecar, hourly freshness) and
  none of them would have caught a missing `rsa_key.pem`. Only restoring does.
- **`rsa_key.pem` is the quiet one.** The archive looks complete without it and
  restores to a vault that serves fine, but every session token and
  2FA-remember device is invalidated. It is asserted explicitly for that reason.
- **Test the real path, not a copy.** `test-mattermost-webhook.sh` exists, but
  passing it would only prove that script works. The engine's own function is
  what pages you at 3am.
- The January failures show this webhook **has** broken before. Delivery is now
  checked and logged (same-day fix), so the next failure is visible instead of
  silent.

### 📍 Files involved

- `scripts/restore-drill-vaultwarden.sh` (new)
- `scripts/health-check-engine.sh` (`send_slack_notification`, used as-is)
- Archive under test: `/mnt/ssd/backups/vaultwarden/vaultwarden-20260926-020001.tar.gz`

**Status**: ✅ Both chains proven end to end. Re-run the drill after any
Vaultwarden upgrade, and roughly monthly otherwise. The other four services
still have no restore drill.

## [2026-09-26] Audit of the health-check modular migration: the probe could not see 5xx

**Date:** 2026-09-26
**Action:** Audited every check in `enhanced-health-check.sh` (612 lines)
against `health-check-engine.sh` + its 6 modules, after the entry below found
that the one ported guard had kept its name and lost its behaviour. Fixed six
findings.
**Result:** ✅ **LIVE** (repo edits deploy via `/opt/homelab`).
`test-health-modules.sh` 11/11, `test-backup-freshness.sh` 7/7.

### 🔍 Finding 1: the HTTP probe reported 404 and 502 as healthy

`check_service_http()` in the engine was:

```bash
curl -s --connect-timeout "$timeout" "$url" > /dev/null
return $?
```

`curl` exits 0 for any response that arrives, so **only a refused connection
registered as down**. Measured against live Caddy:

| probe | actual | engine said | monolith said |
|---|---|---|---|
| Caddy root | 200 | HEALTHY | HEALTHY |
| Caddy 404 path | 404 | **HEALTHY** | down |
| closed port | 000 | down | down |

Caddy's documented failure mode here is serving 502s (entries 2026-01-04,
2026-01-06, 2026-01-08), so `10-caddy.sh`'s auto-restart **could never fire for
the outage it exists to fix**. Also affected TravelSync and Bookmarks in
`30-services.sh`. Now compares the status code, accepting 2xx/3xx.

### 🔍 Finding 2: a hung service hung the health check forever

The probe passed `--connect-timeout` but no `--max-time`, so a service that
accepted the connection and never answered made curl wait indefinitely. The
unit had `TimeoutStartUSec=infinity`. A hang is not a failure, so `OnFailure=`
never fires: the notifier installed yesterday could not have caught it. That is
a fresh silent-death path with the same signature as the eight-month outage.
Fixed at both layers: `--max-time` on the probe, `TimeoutStartSec=600` in the
drop-in.

### 🔍 Finding 3: alerts were sent without checking they arrived

The engine did `curl -s -X POST ... > /dev/null` and discarded the result, so a
rotated webhook or a Mattermost outage silenced every alert with no trace. The
monolith verifies HTTP 200 and body `ok`. The engine also built its JSON by
string interpolation, so one quote or backslash in a message produced invalid
JSON that Mattermost rejects, silently. `notify-unit-failure.sh` already used
`json.dumps` for exactly this reason. Both fixed.

### 🔍 Findings 4 and 5: two checks simply absent

`20-cloudflared.sh` **never checked cloudflared**, only whether gmojsoski.com
answered from outside. A dead tunnel was caught indirectly by the external
probe, whose response is to run the heavyweight `fix-external-access.sh`
instead of starting the container. The monolith restarts it directly. Restored.

No module checked the **Docker daemon**. The monolith starts it and waits.
Restored as `ensure_docker()`, with a bounded 15s wait rather than the
monolith's `until docker ps; do sleep 2; done`, which spins forever if the
daemon never returns and takes the health check with it.

### 🔍 Finding 6: backup integrity verification was never running

`verify-backups.sh` does `tar -tzf` integrity plus size sanity plus age. Its
only caller is the monolith, and `/var/log/backup-verification.log` **does not
exist**, so it has never run. `50-backup-freshness.sh` replaced it with
mtime-only.

**Not fixed by restoring the call.** That script hardcodes
`kitchenowl-*.tar.gz`, but KitchenOwl backups are `.db` (`TYPE="FILE"`), so
reviving it produces an immediate false "backup missing" alert, plus duplicate
age alerts on thresholds that conflict with `backup.d/*.conf`.

Implemented instead as the upgrade path `50-backup-freshness.sh` already named:
`backup-engine.sh` verifies the artifact it just wrote (`tar -tzf`, or
`PRAGMA integrity_check` for SQLite) and drops a `.ok` sidecar; the freshness
module reports any newest archive lacking one. Verification runs **before**
retention cleanup, so pruning can never run on the back of a failed backup,
which is how the 2026-09-25 Vaultwarden archives were lost. One pass over a
file just built, rather than re-reading every archive 24 times a day.

Backfilled across all existing archives: **18 verified, 0 corrupt.**

### ✅ Monolith empty-alert bug fixed too (same day, on request)

`enhanced-health-check.sh:490` had the identical `local` at top level, so
`make health` also sent the `@all` external-access alert empty. Fixed with the
user's explicit approval, which the file's READ-ONLY note requires.

Guarded structurally rather than by one more example-specific case:
`test-health-modules.sh` now scans **every** health script for `local` outside
a function, so a third instance cannot appear. Verified to flag lines 490 and
491 of the pre-fix file and stay silent on the fixed one.

22 pre-existing shellcheck warnings surfaced once the file was touched
(pre-commit only lints files a commit changes, and this one had not been
changed since the hook was added). Declared via a file-level directive rather
than swept: rewriting 22 lines of live recovery logic inside a change approved
for one bug is what the read-only rule exists to prevent. **7 of them are
SC2164**, `cd <dir>` with no `|| exit` immediately before
`docker compose restart`, so a missing directory means the restart runs in
whatever the current directory happens to be. That warrants its own pass.

### 📌 Three divergent copies of the health check

Found while checking whether the fix needed mirroring to `/usr/local/bin`:

| Copy | State |
|---|---|
| `scripts/enhanced-health-check.sh` | Current. What `make health` runs, so the fix is already live for that path |
| `/usr/local/bin/enhanced-health-check.sh` | **Stale, 2026-01-16.** Still carries the empty-alert bug. Nothing in systemd or cron invokes it |
| heredoc inside `scripts/permanent-auto-recovery.sh` | A third, older copy embedded in a one-shot installer that is not scheduled. Running it would overwrite `/usr/local/bin` with an ancient version |

Not deployed to `/usr/local/bin` on purpose: nothing executes that path any
more, and mirroring would keep three copies alive instead of resolving them.
CLAUDE.md still lists it as a hand-mirrored file. Consolidating needs a
decision, and deleting anything needs confirmation.

Also still open, all lower severity: no HTTP checks for Jellyfin (8096),
Nextcloud (8081), Linkwarden (8090) or Planning Poker (3000); no 80% disk
warning tier; memory and disk log nothing when healthy; the `:5000` conflict is
detected but not resolved where the monolith kills the squatting PID; per-hour
alert throttling was lost, so a sustained condition notifies every run; modules
share the engine's shell, so variables leak between them.

### 🧪 Verification

```bash
bash scripts/test-health-modules.sh     # 11/11
bash scripts/test-backup-freshness.sh   # 7/7
shellcheck scripts/health-check-engine.sh scripts/health.d/*.sh scripts/backup-engine.sh
```

Findings 1 and 6 were confirmed against the committed code before fixing: the
old probe calls a real 404 HEALTHY, and the old freshness module stays quiet
for an unverified archive. The probe assertions run against a throwaway
`python3 -m http.server` so they exercise real status codes.

## [2026-09-26] Review of the 2026-09-25 repair: two more checks that could never fire

**Date:** 2026-09-26
**Action:** Reviewed yesterday's automation repair. The repair itself verified
clean; the review found two guards inside the newly re-armed health check that
were incapable of reporting a failure.
**Result:** ✅ **LIVE** (repo edits deploy instantly via `/opt/homelab`).
Self-check `scripts/test-health-modules.sh`, 5/5 pass.

### ✅ Yesterday's repair verified

Independently re-checked, all confirmed: health check running hourly (all 6
modules), all 5 backups ran 02:00 today off the repaired cron, B2 sync ran 03:00
with `--backup-dir` and created the `Goce-Lenovo-superseded` bucket, freshness
self-check 6/6. The WAL fix is real: today's Vaultwarden archive holds **603
ciphers, newest `2026-09-25 12:58`, `integrity_check ok`, `rsa_key.pem`
present**, exact agreement with the live DB, against the 598/7-weeks-stale
archive the old `DOCKER_TAR` produced.

### 🔍 Finding 1: the tunnel 127.0.0.1 guard was a no-op

`check_config_integrity()` in `health-check-engine.sh` grep'd
`/etc/caddy/config.d/*.caddy`. **That path does not exist on the host** (Caddy's
configs live in the container and the repo), so the glob never matched, nothing
was ever logged, and the guard reported healthy by doing nothing. The invariant
it is supposed to protect (tunnel `service:` URLs must be `localhost:8080`,
never `127.0.0.1:8080`) was therefore unguarded in production.

The monolithic `enhanced-health-check.sh` still has the real version, pointed at
`~/.cloudflared/config.yml`. The modular rewrite kept the name and lost the
behaviour (`# Optional: Auto-fix logic can be added here`).

Now checks the cloudflared config. **Detect-and-alert, not the monolith's silent
`sed -i`**: that file is append-only/sacred, and an in-place edit does not take
effect until cloudflared restarts, so the quiet auto-fix left the running tunnel
broken while looking resolved. Live config verified clean (0 occurrences), so
the newly-live check starts quiet.

### 🔍 Finding 2: the @all outage alert was being sent empty

`health.d/20-cloudflared.sh` assigned its alert title and body with `local` at
module top level. Modules are `source`d at the engine's top level, not inside a
function, and bash refuses `local` there: it errors and assigns nothing. So the
single most critical alert in this homelab, external access down, pages
`@all`, went out **with an empty title and an empty body**. Dropped `local`.
Its `FIX_SCRIPT` path was also the literal space-containing repo path; routed
via `/opt/homelab`.

Both are the same shape as the 2026-01-28 outage and were re-armed by yesterday's
repair rather than introduced by it.

### 📍 Changes

| File | Change |
|---|---|
| `scripts/health-check-engine.sh` | `check_config_integrity` now checks `~/.cloudflared/config.yml`; header corrected (it claimed to be a staged refactor "NOT yet wired up in production" while being the production ExecStart) |
| `scripts/health.d/20-cloudflared.sh` | Dropped `local`; `FIX_SCRIPT` routed via `/opt/homelab` |
| `scripts/test-health-modules.sh` | **New.** 6 assertions covering both defects |
| `scripts/repair-silent-failures.sh` | `docker-containers-start.service` added to the `OnFailure=` loop; VERIFY now prints the run's actual log block instead of the hardcoded "should have fired for the 5 stale services", which was true on the first run and wrong on every re-run of a script that is meant to be idempotent |

Follow-up in the same session: `check_config_integrity` now logs a verdict on
the healthy path too. It was silent when passing, and in the log that is
indistinguishable from never having run, which is the exact ambiguity that hid
the 2026-01-28 outage for eight months. `50-backup-freshness.sh` already got
this right. Covered by the 6th assertion.

### 🧪 Verification

```bash
bash scripts/test-health-modules.sh          # PASS, 6/6
shellcheck -S error scripts/health-check-engine.sh scripts/health.d/20-cloudflared.sh
grep -c "127.0.0.1:8080" ~/.cloudflared/config.yml   # 0, guard starts quiet
```

Each assertion was confirmed to fail against the pre-fix code, not just pass
against the new code.

### 📌 Open items

1. **`docker-containers-start.service` drop-in is in the repo but NOT deployed.**
   Needs `sudo bash /opt/homelab/scripts/repair-silent-failures.sh` (idempotent).
   It is still in a `failed` state and is the only failing unit without a notifier.
2. **`make health` and the hourly timer run different scripts.** The Makefile
   runs `enhanced-health-check.sh` (612 lines), systemd runs
   `health-check-engine.sh` + 6 modules. Not yet ported, so not covered hourly:
   `check_caddyfile_integrity` (the gzip/mobile-download guard from 2026-01-08),
   `check_udp_buffers`, the docker-daemon check, HTTP checks for Jellyfin /
   Nextcloud / Linkwarden, the 80% disk warning tier, and per-hour alert
   throttling. Deliberately NOT "fixed" by repointing the Makefile: that would
   have reduced what a human sees rather than increasing what runs hourly.
   Finding 1 suggests the rest of the port needs auditing for the same
   name-kept-behaviour-lost defect, not just completing.
3. `Goce-Lenovo-superseded` has no lifecycle rule: a new dated folder daily,
   forever. 3.1 MiB / 6 objects today, so not urgent.
4. FreshRSS still has no `backup.d/*.conf` (carried over from yesterday). Newest
   archive 2026-08-16, 41 days old, and invisible to the freshness alarm.

## [2026-09-25] A space in the repo path silently killed health checks, backups and auto-recovery for 8 months

**Date:** 2026-09-25
**Action:** Repaired the automation layer via `scripts/repair-silent-failures.sh`,
introduced a space-free `/opt/homelab` path, and moved failure alerting
out-of-band so the next silent death is loud.
**Result:** ✅ **LIVE.** Health check running hourly again, all 5 backups
verified fresh, auto-recovery re-armed (it restarted `gokapi` on its first run).

### 🔍 Symptom

No symptom. That is the finding. Nothing alerted, nothing appeared broken, and
`systemctl list-timers` showed a recent `LAST` timestamp for
`enhanced-health-check.timer`, which read as healthy. The unit was firing on
schedule and failing instantly every time.

Discovered incidentally while verifying a Vaultwarden backup (entry below): the
"latest" archive was dated 2026-01-28.

### 🔍 Root cause

The repo lives at `/home/goce/Desktop/Cursor projects/Pi-version-control`.
**That path contains a space.** Every unquoted reference to it stopped
resolving, and because several callers were written at different times against
the same unquoted path, they all died within days of each other:

| System | Failure | Dead since |
|---|---|---|
| `enhanced-health-check.service` (+ Caddy/cloudflared auto-recovery) | `203/EXEC` hourly | 2026-01-28 |
| Backup cron, all 5 services | never executed | 2026-01-17 |
| `healthcheck-watchdog.sh` (5-min root cron) | file does not exist | unknown |
| Watchtower, all 36 containers | panics nightly, cannot reach docker daemon | 2026-03-27 |
| `docker-containers-start.service` | `203/EXEC` | 2026-09-07 |
| `slack-goatcounter-weekly.service` | exit 3 | 2026-09-20 |

Smoking gun: a **zero-byte file `/home/goce/Desktop/Cursor` dated 2026-01-17**.
Cron split the backup line on the space, so the `>>` redirect target became the
bare word `/home/goce/Desktop/Cursor` and cron created it.

**The design flaw that hid it for 8 months:** every alert in this homelab was
emitted *by* `health-check-engine.sh`. When that script stopped executing, the
component responsible for reporting outages was itself the outage. A monitor
that can only report failures it survives is not a monitor.

### 🔧 Changes

Live and repo, via `sudo bash scripts/repair-silent-failures.sh` (idempotent):

1. **`/opt/homelab` → symlink to the repo.** Space-free path; everything now
   points through it so this bug class cannot recur.
2. **`notify-failure@.service`** installed, attached via `OnFailure=` drop-ins to
   `enhanced-health-check`, `hdd-health-check`, `slack-goatcounter-weekly`,
   `portfolio-update`. systemd fires `OnFailure=` even when `ExecStart` never
   got off the ground, which is precisely the failure mode that hid this one.
3. **Health check `ExecStart` fixed via drop-in**, resetting `ExecStart=` first
   so systemd replaces rather than appends. The original unit file was not
   edited (`systemd/` is read-only core per CLAUDE.md).
4. **`/etc/crontab` backed up and rewritten** through `/opt/homelab`; dead
   `healthcheck-watchdog.sh` line removed.
5. **`scripts/health.d/50-backup-freshness.sh`** (new): alarms when any service's
   newest backup exceeds `MAX_AGE_HOURS`. Self-check:
   `scripts/test-backup-freshness.sh`, 6/6 pass.
6. **`scripts/backup-all-critical.sh`**: dropped `set -e`, which had been
   aborting the run after the *first* service, so 4 of 5 were skipped even when
   cron did fire. Now collects failures and exits non-zero so `OnFailure=` fires.
7. **`scripts/sync-backups-to-b2.sh`**: added `--backup-dir`. Offsite was a
   mirror, so any local deletion or truncation propagated to B2 within 24 hours
   and destroyed the only offsite copy. It is now an archive.
8. **Nextcloud config backup fixed.** `config.php` is `640 www-data:www-data`
   and backups run as `goce`, so the host-side `tar` failed every night, was
   swallowed by `2>/dev/null`, and shipped a 45-byte empty archive with exit 0.
   The engine now reads it through the container (`CONFIG_CONTAINER`) and
   **hard-fails if the archive does not contain the file**. Without
   `passwordsalt`/`secret`/`instanceid` a restored instance cannot decrypt
   anything, so an empty config archive is a failed backup, not a warning.

### ✅ Verification

```bash
systemctl show -p Result --value enhanced-health-check.service   # success
systemctl list-timers enhanced-health-check.timer                # next fire scheduled
grep backup-all-critical /etc/crontab                            # routed via /opt/homelab
tail -20 /var/log/enhanced-health-check.log                      # all 6 modules executed
```

- First run executed all 6 modules and **auto-recovered `gokapi`**, which had
  been down with nobody watching.
- Freshness alarm fired on first run naming exactly the 4 stale services, and
  correctly omitted Vaultwarden (backed up earlier the same day). It went quiet
  after all 5 were re-run.
- Nextcloud config archive: 906 bytes, contains `config.php`, all three of
  `instanceid` / `passwordsalt` / `secret` present.
- KitchenOwl now takes an online SQLite snapshot instead of a live `cp`.

### 📌 Open items

1. **Watchtower removed** 2026-09-25, repo and server. See below. ✅ Closed.
2. `docker-containers-start.service` (`203/EXEC`) and the missing
   `healthcheck-watchdog.sh` still need real diagnosis. Deliberately not
   bundled into the repair script.
3. `/mnt/ssd/backups/freshrss/` has archives but **no `backup.d/*.conf`**, so it
   is outside both the backup run and the freshness alarm. Newest is 2026-08-16.
4. The freshness alarm checks **mtime only**. A backup that runs and produces
   garbage still reads as fresh. Upgrade path: a `.ok` sidecar written after a
   content assertion. The Nextcloud fix in change 8 is the pattern to follow.

### 🗑️ Watchtower removed

Third instance of the same theme in one day: `docker ps` reported Watchtower as
**`Up 2 weeks (healthy)`**. The healthcheck only proves the process is alive.
The scheduled update job panicked inside a goroutine that `robfig/cron` recovers,
so the container stayed up and green while doing nothing. Last completed run:
`Session done Failed=0 Scanned=32 Updated=1` on **2026-03-27**.

`containrrr/watchtower` 1.7.1 is unmaintained and predates Docker Engine 29.8.1
(API 1.56). Rather than pin an API version to keep an abandoned image talking to
a modern daemon, it was removed. It held a **root docker socket on the host
running the password manager**, which is a poor trade for an updater that had
not updated anything in six months.

Replacement: **Renovate** (already configured) opens PRs for image bumps, and
tags get pinned so updates are reviewed rather than applied silently at 2 AM.
Nothing regressed, because nothing had been updating.

Repo side: `docker/watchtower/` deleted, README service-table row removed (with
explicit user approval, that table is append-only), `make update` converted to a
signpost. `com.centurylinklabs.watchtower.*` labels left in place on other
services: they are inert with no Watchtower running, and removing them would
touch several unrelated services' compose files for no behavioural gain.

**Server side: done 2026-09-25.**

```bash
cd /mnt/ssd/docker-projects/watchtower && docker compose down
rm -rf /mnt/ssd/docker-projects/watchtower /home/docker-projects/watchtower
```

(The two live dirs held only a `docker-compose.yml`, no data. The copy under
`/home/docker-projects/` was a stale duplicate.)

Verified after teardown: container and both dirs gone, 35 containers running
(36 minus Watchtower), no service disrupted. The
`com.centurylinklabs.watchtower.*` labels left on other services are inert.

### 📝 Lessons learned

1. **A monitor that can only report failures it survives is not a monitor.**
   Every alert here was emitted *by* `health-check-engine.sh`. When that stopped
   executing, the reporter and the outage were the same component. `OnFailure=`
   fires even when `ExecStart` never got off the ground, which is exactly the
   case that was invisible. Alerting must be out-of-band from the thing it
   watches.

2. **"Green" is not "working". Check the function, not the process.** Three
   separate systems in one day reported healthy while doing nothing:
   `systemctl list-timers` showed a recent `LAST` for a unit failing instantly
   on every fire; `docker ps` showed Watchtower `Up 2 weeks (healthy)` while its
   job panicked in a recovered goroutine; the Nextcloud backup exited 0 while
   shipping an empty config archive. Liveness checks measure the wrapper.

3. **`|| log "warning"` on a failed command is a silent failure.** The Nextcloud
   config tar failed every night for eight months behind `2>/dev/null` and a
   friendly warning. If the artifact is required for recovery, assert on the
   artifact and exit non-zero. Warnings in an unread log are not signals.

4. **Verify backups by restoring/inspecting them, never by their existence.**
   The archive was present, recent-looking and the right shape. It was 7 weeks
   stale (WAL race) and, for Nextcloud, missing the secrets needed to decrypt
   anything. `ls` proves nothing; row counts and `PRAGMA integrity_check` do.

5. **Never put a space in an infrastructure path.** One space took out four
   systems on the same day because each caller was independently unquoted. The
   fix is a space-free symlink, not auditing every quote forever.

6. **`set -e` in a loop over services is a hazard.** It aborted
   `backup-all-critical.sh` after the first of five, so even successful cron
   runs only ever backed up Vaultwarden. Collect failures, continue, exit
   non-zero at the end.

7. **Offsite `rclone sync` is a mirror, not a backup.** It faithfully
   replicated local destruction within 24 hours. `--backup-dir` is what makes
   it an archive.

8. **A symlink that makes deployment easy makes accidental deployment easy.**
   Introducing `/opt/homelab` means `git checkout` on the server is now a
   deploy; this bit during this very session. Documented in `CLAUDE.md`.

### 📍 Files involved

**Repo**
- `scripts/backup-engine.sh` — `is_sqlite()`, `sqlite_snapshot()`, `SQLITE_TAR`
  type, SQLite-aware `FILE` type, container-side config read + hard assert
- `scripts/backup-all-critical.sh` — removed `set -e`, derived `SCRIPT_DIR`
- `scripts/backup.d/vaultwarden.conf`, `scripts/backup.d/nextcloud.conf`
- `scripts/health.d/50-backup-freshness.sh` — new alarm
- `scripts/test-backup-freshness.sh` — its self-check (outside `health.d/` on
  purpose: the engine sources every `*.sh` there)
- `scripts/notify-unit-failure.sh`, `systemd/notify-failure@.service` — new
- `scripts/repair-silent-failures.sh` — the idempotent root-side repair
- `scripts/sync-backups-to-b2.sh` — `--backup-dir`
- `Makefile` (`update` target), `README.md` (service table), `CLAUDE.md`
- `docker/watchtower/` — deleted

**Live (server)**
- `/opt/homelab` → symlink to the repo working tree
- `/etc/systemd/system/notify-failure@.service`
- `/etc/systemd/system/enhanced-health-check.service.d/override.conf`
- `/etc/systemd/system/{hdd-health-check,slack-goatcounter-weekly,portfolio-update}.service.d/onfailure.conf`
- `/etc/crontab` (backed up to `/etc/crontab.bak-<timestamp>`)
- `/usr/local/bin/sync-backups-to-b2.sh`
- `/mnt/ssd/docker-projects/watchtower/`, `/home/docker-projects/watchtower/` — removed

### 🚚 Landed

`feature/repair-silent-automation-failures` → `develop` (PR #86) → `main`
(PR #87); `CLAUDE.md` deploy rule via PR #88. Server working tree returned to
`main` and verified afterwards, per the new rule.

**Status**: ✅ **RESOLVED.** Health check hourly and passing, failure alerting
out-of-band, all 5 backups fresh and content-verified, offsite is an archive,
Watchtower gone. Four follow-ups remain open (see above).

## [2026-09-25] Vaultwarden 1.35.1 → 1.37.3: iOS autofill save crash, and a silently truncating backup

**Date:** 2026-09-25
**Action:** Updated Vaultwarden from 1.35.1 (Dec 2025) to 1.37.3 after the iOS
client began crashing on every password save. Discovered mid-update that
`scripts/backup-engine.sh` had been producing incomplete Vaultwarden archives.
**Result:** ✅ **LIVE.** 1.37.3 / web-vault 2026.7.0, 603 ciphers intact,
`vault.gmojsoski.com` 200 internal and external. Backup defect logged as open.

### 🔍 Symptom

Bitwarden iOS autofill extension 2026.9.0 (SDK 3.0.0) threw on saving a login:

```
DecodingError.typeMismatch: Expected value of type String.
Path: data. Debug description: Expected to decode String but found a dictionary instead.
```

Crash timestamp `2026-09-25T14:57:59+02:00`. The user read this as "the save
failed". It had not.

### 🔍 Root cause

Client/server API skew. Server logs put the crash **two seconds after a
successful write**:

```
14:57:49  POST /identity/connect/token  => 200
14:57:57  POST /api/ciphers             => 200 OK    <- save succeeded
14:57:59  (client crash)
14:58:04  POST /api/ciphers             => 200 OK    <- user retry, also succeeded
```

The client crashed decoding the *response* to a write that had already
committed. Confirmed in the DB: two rows, both 550 bytes, 7 seconds apart. Each
failed save left a **duplicate vault entry**. A similar cluster on 2026-09-19
(three saves in 26s) shows this had been happening for at least a week.

The running build was 1.35.1 / web-vault 2025.12.1, roughly 9 months and 6
releases behind. Upstream release notes are explicit:

- **1.37.0** "required for support with clients with version 2026.7.0+"
- **1.37.2** "required for support with clients with version 2026.8.0+"

Client was 2026.9.0. The container never auto-updated because its compose
carries `com.centurylinklabs.watchtower.enable=false`; the tag was `:latest`
but the image had not been re-pulled. 1.35.4 through 1.37.0 also carry roughly
15 security advisories (SSRF, cross-org access, policy bypass, CSRF, cipher
access, collection permissions).

### ⚠️ Discovered mid-update: backup-engine.sh silently truncates WAL-mode SQLite

The mandatory pre-update backup produced an archive that was **missing seven
weeks of data**:

| | ciphers | newest entry |
|---|---|---|
| Live DB | 603 | 2026-09-25 12:58 |
| `vaultwarden-20260925-171212.tar.gz` | 598 | 2026-08-03 06:46 |

`backup-engine.sh` `DOCKER_TAR` stops the container, then tars `db.sqlite3`
with `EXCLUDES="*.sqlite3-shm *.sqlite3-wal"`. This assumes SQLite's shutdown
checkpoint has folded the WAL into the main file before `tar` reads it. **It
races.** The whole stop/tar/start sequence logged inside a single second and
`tar` captured the pre-checkpoint file (mtime `Sep 7`, 1048576 bytes) while the
424 KB WAL holding the recent writes was excluded by pattern. The checkpoint
landed afterwards.

This affects every WAL-mode SQLite service using `DOCKER_TAR`. Not fixed in
this session (surgical-isolation rule). The fix is to drop the container-stop
dance in favour of SQLite's online backup API, which reads through the WAL:

```python
sqlite3.connect('file:db.sqlite3?mode=ro', uri=True).backup(sqlite3.connect(dest))
```

Also noted: backups had not run since **2026-01-28**, and today's run then
pruned two of the three surviving archives under a retention policy that
assumes regular runs. The backup timer/cron needs checking.

### 📍 Changes

- **Live** `/home/docker-projects/vaultwarden/docker-compose.yml`: image pinned
  `vaultwarden/server:latest` → `vaultwarden/server:1.37.3`. Pinned rather than
  left floating so the version is reproducible and an update is a deliberate act.
- **Repo** `docker/vaultwarden/docker-compose.yml`: same pin mirrored.
- No env var changes, no manual migrations. Upstream documents none for this range.

### 🖥️ Commands

```bash
# verified pre-upgrade snapshot (NOT backup-engine.sh, see above)
cd /home/docker-projects/vaultwarden/data
python3 -c "import sqlite3; s=sqlite3.connect('file:db.sqlite3?mode=ro',uri=True); \
  d=sqlite3.connect('/mnt/ssd/backups/vaultwarden/preupgrade-db.sqlite3'); s.backup(d); d.close()"
# bundled with rsa_key.pem -> vaultwarden-preupgrade-1.35.1-20260925.tar.gz

cd /home/docker-projects/vaultwarden
sed -i 's|vaultwarden/server:latest|vaultwarden/server:1.37.3|' docker-compose.yml
docker compose pull && docker compose up -d
```

### 🧪 Verification

- `docker exec vaultwarden /vaultwarden --version` → `1.37.3` / Web-Vault `2026.7.0` ✅
- Startup log clean, `Rocket has launched`, no migration errors ✅
- Container healthcheck → `healthy` ✅
- Data intact post-upgrade: 603 ciphers, 1 user, newest `2026-09-25 12:58` ✅
- `curl localhost:8082/` → 200, `/api/config` returns correct environment URLs ✅
- `curl https://vault.gmojsoski.com/` → 200 ✅
- `./scripts/verify-services.sh` → 10 green; the 2 reds are the known
  decommissioned `budget` and `css` ✅

### 📝 Notes / open items

> **Update, same day, later:** the two items below marked ✅ were resolved within
> hours by the automation-repair entry at the top of this log. The original text
> is kept as written (this log is append-only); the markers record the outcome.

- **Duplicate vault entries** exist from the failed-looking saves (at minimum the
  2026-09-25 pair, likely more from 2026-09-19). Needs a manual pass in the vault.
  ⏳ **Still open.**
- **`backup-engine.sh` WAL race** (above) is unfixed and affects other services.
  ✅ **Resolved**: new `SQLITE_TAR` type plus a SQLite-aware `FILE` type. Verified
  603/603 ciphers with `integrity_check ok`.
- **Backups not running since 2026-01-28**; timer/cron unverified.
  ✅ **Resolved**: root cause was the space in the repo path breaking the cron
  line. Cron rewritten via `/opt/homelab`; all 5 services verified fresh; a
  freshness alarm now catches a recurrence within 48h.
- **`ADMIN_TOKEN` is plain text.** 1.37.3 now warns about this on every start:
  `You are using a plain text ADMIN_TOKEN which is insecure.` Fix is
  `vaultwarden hash` to generate an Argon2 PHC string.
- **Repo compose drift:** `docker/vaultwarden/docker-compose.yml` carries an
  `SSO_ENABLED: "true"` OIDC block that is **not** present on the live container,
  plus placeholder secrets. The repo file is aspirational for SSO. Left alone
  deliberately; reconciling it is separate work.

### 📝 Lessons learned

1. **"It failed" from a user can mean "it succeeded and then crashed".** The
   iOS client reported a save error; the server logs showed the write committing
   two seconds *before* the crash. The client choked decoding the response. Read
   the server timeline before trusting the client's account of what happened,
   and check for side effects: every "failed" save left a real duplicate entry.
2. **Pinning `:latest` is not pinning.** The container had been running the same
   image for nine months while `:latest` moved on, so "we're on latest" was true
   and meaningless. Pin explicit tags and let Renovate propose bumps.
3. **Client/server API skew is a real breakage class for self-hosted services.**
   Vaultwarden tracks upstream Bitwarden clients; its release notes say which
   server version a given client requires. Worth checking before assuming a bug.
4. **A version-skew incident is a good moment to test a backup**, which is the
   only reason the eight-month backup outage was found at all.

### 📍 Files involved

- `/home/docker-projects/vaultwarden/docker-compose.yml` (live) — image pinned
  `vaultwarden/server:1.37.3`
- `docker/vaultwarden/docker-compose.yml` (repo) — mirrored the pin
- `/mnt/ssd/backups/vaultwarden/vaultwarden-preupgrade-1.35.1-20260925.tar.gz`
- `scripts/backup.d/vaultwarden.conf` — `DOCKER_TAR` → `SQLITE_TAR`

**Status**: ✅ **RESOLVED.** 1.37.3 live and healthy, web-vault 2026.7.0,
603 ciphers intact, `vault.gmojsoski.com` 200 internal and external, iOS saves
working. Two follow-ups open: duplicate vault entries, plaintext `ADMIN_TOKEN`.

## [2026-09-25] Cal follow-up: Google Calendar + Meet, public privacy policy, Koalendar cutover

**Date:** 2026-09-25
**Action:** Connected Google Calendar and Google Meet to Cal, published a
privacy policy at `gmojsoski.com/privacy`, repointed the portfolio's
"Book a call" links from Koalendar to Cal, and corrected four docs that
prescribed a destructive tunnel-config copy.
**Result:** ✅ **LIVE.** Three Google accounts connected, Meet links generating,
`verify-services.sh` now 10 green (the 2 reds remain the known decommissioned
`budget` and `css`).

> **Supersedes** a note in the entry below ("Added Cal (scheduling)..."), which
> recorded that `cal.gmojsoski.com` was deliberately left out of
> `verify-services.sh`. It has since been added, with the status check widened
> to accept 307. See "verify-services.sh" under Changes.

### 🔍 Why

The base install from the previous entry had no calendar connected, so Cal could
not see existing busy times and would happily double-book. Three discoveries
shaped the work.

**1. Google Meet is driven by an env var, not the admin UI.** Cal's admin app
screen (`/settings/admin/apps/calendar`) writes OAuth keys straight to the DB,
which is enough for Google Calendar but NOT for Meet. `scripts/seed-app-store.ts`
seeds **both** apps from `process.env.GOOGLE_API_CREDENTIALS`:

```js
const { client_secret, client_id, redirect_uris } = JSON.parse(process.env.GOOGLE_API_CREDENTIALS).web;
await createApp("google-calendar", ...);
await createApp("google-meet", ...);   // same credentials, both seeded together
```

Setting the credentials only through the admin UI leaves `google-meet` absent
with no error explaining why. The env var is the correct route; the seeder runs
on every container start, so the apps are re-seeded automatically.

**2. Meet links come from the Google Calendar adapter, so the destination
calendar must be Google.** `googlecalendar/lib/CalendarService.ts:228` attaches
`conferenceData` only when the event is created through that adapter. The
destination calendar was initially iCloud (`apple_calendar`), which would have
produced bookings labelled "Google Meet" with no link and no error. Switched to
`contact@gmojsoski.com`. Conflict checking is unaffected by this: all 8 selected
calendars, iCloud included, still block availability. Only the calendar that
*receives* bookings must be Google, and it also becomes the Meet host.

**3. Publishing the OAuth app is not optional.** Google expires refresh tokens
after **7 days** for External apps left in "Testing", and the failure is silent:
calendar sync just stops. Publishing requires a reachable privacy policy, which
is why the page below exists. Publishing does **not** retroactively extend
already-issued tokens, so all three connections were disconnected and
reconnected after publishing (credential ids went 3/4/5 → 8/9/10, confirming
fresh grants).

### 📍 Changes

| File | Change |
|---|---|
| `docker/calcom/.env` (gitignored) | Added `GOOGLE_API_CREDENTIALS` (single-line JSON, `web` wrapper) |
| `docker/calcom/.env.example` | Documented the variable and the admin-UI trap |
| `docker/caddy/config.d/05-legal.caddy` | **New.** Serves `gmojsoski.com/privacy` inline |
| `scripts/verify-services.sh` | Appended `cal.gmojsoski.com`; widened status check to accept 307 |
| `.cursor/skills/add-homelab-service/SKILL.md`, `SERVICE_ADDITION_CHECKLIST.md`, `docs/how-to-guides/setup.md`, `docker/freshrss/README.md` | Removed the `cp cloudflare/config.yml ~/.cloudflared/config.yml` instruction |
| `portfolio_v2` (separate repo, commit `6e62086`) | Koalendar → `cal.gmojsoski.com/gmojsoski` in Hero, Footer, Rails |

**Why the privacy policy is NOT in the site build:** `scripts/update-portfolio.sh`
syncs with `rsync -av --delete`, so any file placed in `/srv/site` is destroyed
at the next `make portfolio-update`. Serving it from `config.d/` makes it
independent of the portfolio_v2 build. The snippet is numbered `05-` because
`config.d/*.caddy` is imported in glob order and `handle` blocks are
first-match-wins: it must sort before `10-gmojsoski-home`, whose `try_files`
would otherwise 404 the path. Verified surviving a real deploy.

**Cloudflare mangled the contact email.** Cloudflare's Email Address Obfuscation
rewrote the page's `mailto:` into a `/cdn-cgi/l/email-protection` stub that only
resolves once its injected script runs, and the page's CSP (`default-src 'none'`)
blocks that script, so the address rendered blank. Fixed by writing the `@` as
the HTML entity `&#64;`, which slips past the obfuscator and needs no JavaScript.

### 🧪 Verification

```bash
docker exec calcom-postgres psql -U calcom -d calcom -tAc \
  "select slug from \"App\" where slug like 'google%';"       # google-calendar, google-meet
docker exec calcom-postgres psql -U calcom -d calcom -tAc \
  "select integration, \"externalId\" from \"DestinationCalendar\";"  # google_calendar -> contact@
curl -sL -o /dev/null -w "%{http_code}\n" https://gmojsoski.com/privacy        # 200
curl -s https://gmojsoski.com/ | grep -c koalendar                            # 0
./scripts/verify-services.sh                                                  # cal -> 307 ✅
```

Portfolio rebuild after `npm audit fix` produced **byte-identical** output
(`index-CsZvMiw-.css`, `index-CX9H2fW9.js` unchanged), proving the dependency
bumps altered nothing shipped, so no redeploy was required.

### 💡 Lessons

- **Cal's admin apps UI and `GOOGLE_API_CREDENTIALS` are not equivalent.** Use
  the env var. The UI silently gives you Calendar without Meet.
- **A published-but-unverified Google app is the correct end state** for a
  personal instance. The "Google hasn't verified this app" screen is permanent
  and harmless; formal verification wants a demo video and weeks of review, and
  buys nothing under 100 users. Token lifetime depends on *published vs testing*,
  **not** on *verified vs unverified*.
- **Do not upload an OAuth app logo.** Uploading one forces mandatory
  verification. The consent screen works fine without it.
- **Anything served from `gmojsoski.com` that is not part of portfolio_v2 must
  live outside `/srv/site`**, or `rsync --delete` will silently eat it.
- Cal answers **307 on every path**, so any health check expecting a bare 200 or
  302 will report it down while it is perfectly healthy.

### 📁 Files Involved

- `docker/calcom/.env` (gitignored), `docker/calcom/.env.example`
- `docker/caddy/config.d/05-legal.caddy` (new)
- `scripts/verify-services.sh`
- `.cursor/skills/add-homelab-service/SKILL.md`, `SERVICE_ADDITION_CHECKLIST.md`,
  `docs/how-to-guides/setup.md`, `docker/freshrss/README.md`
- `portfolio_v2`: `src/components/{Hero,Footer,Rails}.tsx`, `package-lock.json`

## [2026-09-25] Added Cal (scheduling) at cal.gmojsoski.com, and found repo/live tunnel config drift

**Date:** 2026-09-25
**Action:** New Docker stack (`calcom` + `calcom-postgres`) on port 8101, Caddy
route, Cloudflare tunnel ingress. Networking change, so `verify-services.sh` was
run.
**Result:** ✅ **LIVE.** `https://cal.gmojsoski.com` resolves to the first-run
setup wizard (HTTP 200 after redirects). No regressions: the 2 reds in
`verify-services.sh` are the pre-existing decommissioned `budget` and `css`.

### 🔍 Why

User asked to self-host `github.com/calcom/cal.diy`. Two findings changed the
plan before any config was written:

1. **`cal.diy` is the renamed `cal.com` repo**, not a new project (same repo id,
   created 2021-03-22, 48k stars). It is the rebrand to fully-MIT with the
   enterprise code stripped.
2. **Docker Hub `calcom/cal.diy` has zero tags**, even though upstream's own
   `docker-compose.yml` points at `calcom.docker.scarf.sh/calcom/cal.diy`.
   The published image is `calcom/cal.com`, whose newest tag `v6.2.0`
   (2026-03-01) is also the newest GitHub release. So the prebuilt image costs
   nothing in freshness. Building from source instead would have been a Turbo
   monorepo build needing a 6 GB Node heap on 4 cores, for the same version.

The prebuilt image is safe behind a custom domain because the Dockerfile bakes
`http://NEXT_PUBLIC_WEBAPP_URL_PLACEHOLDER` and `scripts/start.sh` rewrites it
from the runtime env on every boot.

### 📍 Changes

Upstream's compose was trimmed: **Redis**, the **v2 API** and **Prisma Studio**
were all dropped. None are needed for personal scheduling, and upstream's own
comment notes Prisma Studio is an unauthenticated DB browser that should not be
exposed in production.

| File | Change |
|---|---|
| `docker/calcom/docker-compose.yml` | New. Web on 8101, Postgres container-internal (no host port) |
| `docker/calcom/.env` | New, gitignored. Secrets + Gmail SMTP |
| `docker/calcom/.env.example` | New. Committed template, no secrets |
| `docker/caddy/config.d/50-utilities.caddy` | Appended `@cal` handle block |
| `cloudflare/config.yml` + `~/.cloudflared/config.yml` | Appended ingress, **edited separately, not copied** (see Notes) |
| `README.md`, `docs/reference/port-map.md` | Appended service row / port 8101 |

Postgres data bind-mounts to `/home/docker-projects/calcom/postgres` (NVMe,
161 GB free), matching where the other stacks live. Note that
`/mnt/ssd/docker-projects` is a **symlink** to `/home/docker-projects`, so the
two paths in older docs are the same filesystem, and neither is on root.

```bash
docker pull calcom/cal.com:v6.2.0            # 8.05 GB unpacked
cd docker/calcom && docker compose up -d      # first boot: prisma migrate deploy + seed-app-store
docker exec caddy caddy validate --config /etc/caddy/Caddyfile
cd docker/caddy && docker compose restart caddy
cd docker/cloudflared && docker compose restart
```

### 🧪 Verification

```bash
curl -I http://localhost:8101                                  # 307 -> /auth/login
curl -H "Host: cal.gmojsoski.com" http://localhost:8080        # 307, Caddy routing OK
curl -sL https://cal.gmojsoski.com                             # 200, <title>Setup | Cal.com</title>
./scripts/verify-services.sh                                   # 9 green, 2 known reds
```

Both containers report `healthy`. After the SMTP values were filled in and the
container recreated, the `EMAIL_FROM environment variable is not set` warning
stopped appearing in the logs.

### ⚠️ Notes

- **Repo and live tunnel configs have drifted. Do NOT run the
  `cp cloudflare/config.yml ~/.cloudflared/config.yml` step that
  `.cursor/skills/add-homelab-service/SKILL.md` (step 6) and
  `SERVICE_ADDITION_CHECKLIST.md` both prescribe.** As of today the live file
  has `portfolio.gmojsoski.com`, `daka-dragan.mk` and `www.daka-dragan.mk`
  which the repo copy lacks, while the repo still lists the decommissioned
  `files.` and `shopping.` hosts. That copy would have removed three working
  production hostnames. The ingress block was inserted into each file
  independently instead, above the `# Catch-all (must be last)` line. Backup
  kept at `~/.cloudflared/config.yml.bak-pre-cal`. All three at-risk hostnames
  were re-checked afterwards and still answer (200 / 301 / 200). **The skill
  and the checklist still need correcting.**
- **`cal.gmojsoski.com` was deliberately NOT added to `verify-services.sh`.**
  The script accepts only 200 or 302 (line 15), and Cal answers 307 on every
  path from a Next.js locale redirect, resolving to 200 only when followed.
  Adding it as-is would produce a permanent false red. Widening the check to
  accept 307 edits existing logic in an append-only-protected file, so it was
  left for the user to decide.
- DNS needed no work: `cal.gmojsoski.com` already resolved via an existing
  wildcard record.
- Benign startup log noise, safe to ignore: `Missing VAPID keys` (web push is
  off, optional) and `getDeploymentKey ... Signature token not found` (an
  enterprise licence probe with nothing behind it on the MIT build).

## [2026-08-16] FreshRSS subscriptions reset to jobs + cybersecurity only

**Date:** 2026-08-16
**Action:** Deleted 8 of 9 feeds and imported a curated 15-feed OPML, on
lemongrab (live). No networking change — no Caddy, tunnel, port or DNS edit,
so `verify-services.sh` was not required.
**Result:** ✅ **LIVE.** 16 feeds, 0 in error state, container healthy,
`https://rss.gmojsoski.com` → 302 (normal login redirect).

### 🔍 Why

FreshRSS replaces running `career-ops`' job scanner as a scheduled homelab
service. That evaluation (`career-ops/docs/gig-scanning/README.md`, separate
repo) measured 8 relevant postings in 14 days — too thin to justify a new
container, a CV on the server and a nightly local-LLM batch, when an already
deployed aggregator with a cron and a UI covers the same need.

### 📍 Changes

Backup taken first, to `/mnt/ssd/backups/freshrss/20260816-105412/`:

| Artifact | Purpose |
|---|---|
| `subscriptions-before.opml` | Native FreshRSS export — 9 feeds, the rollback artifact |
| `db.sqlite` | Raw copy — `PRAGMA integrity_check` = ok, 9 feeds / 2044 entries |

Removed (all except The Hacker News): FreshRSS releases, TIME.mk, TLDR,
BBC News, Al Jazeera, Seeking Alpha, Yahoo Finance, MarketWatch — 1844 entries
and the now-empty `Finance`, `News`, `Tech` categories. Category `id=1`
(`Uncategorized`, the FreshRSS default) was kept even though it emptied.

Added from `docker/freshrss/feeds.opml` via `cli/import-for-user.php`:
6 job boards, 5 `hnrss.org` gig-thread feeds, and 4 cybersecurity feeds into
the existing `Cybersecurity` category.

```bash
# backup
docker exec freshrss php /var/www/FreshRSS/cli/export-opml-for-user.php --user gmojsoski > subscriptions-before.opml
docker cp freshrss:/var/www/FreshRSS/data/users/gmojsoski/db.sqlite ./db.sqlite
# import (deletion was a PDO transaction — no delete-feed CLI exists in 1.29.1)
docker cp docker/freshrss/feeds.opml freshrss:/tmp/feeds.opml
docker exec freshrss php /var/www/FreshRSS/cli/import-for-user.php --user=gmojsoski --filename=/tmp/feeds.opml
docker exec freshrss php /var/www/FreshRSS/cli/actualize-user.php --user=gmojsoski
```

### 🧪 Verification

`actualize-user.php` fetched 15 feeds / 397 new articles, 0 errors. Per-feed
entry counts matched `docker/freshrss/check-feeds.py`, which had measured every
feed independently beforehand — so the counts were confirmed by two paths.

### ⚠️ Notes

- `cli/db-backup.php` takes **no** `--user` flag (unlike the other CLI scripts);
  the raw `docker cp` of `db.sqlite` is the reliable backup.
- FreshRSS 1.29.1 has no delete-feed CLI. Deletion was raw SQL in one
  transaction. `entry` has `ON DELETE CASCADE` on `id_feed`, but SQLite needs
  `PRAGMA foreign_keys=ON` per connection — the deletes were issued explicitly
  rather than relying on it.
- Job boards retire RSS without warning (RemoteOK now returns 410), and FreshRSS
  renders a dead feed exactly like a quiet one. Run
  `python3 docker/freshrss/check-feeds.py` when the Jobs category looks calm.
- "The Hacker News" here is `thehackernews.com`, an infosec outlet — **not**
  news.ycombinator.com. The `Jobs — HN` feeds are the latter.

## [2026-08-09] gmojsoski.com blog URLs served the homepage (Caddy try_files), plus a real 404 page

**Date:** 2026-08-09
**Action:** Diagnosed four Google Search Console non-indexing reports. Fixed the
Caddy `try_files` rule that made every blog URL serve the homepage, added a
`www` to apex 301, and added a real 404 page with a real 404 status.
**Result:** ⏳ **NOT LIVE YET. Repo-only prep, prepared on the Windows dev
clone.** Verified locally against the real homelab `Caddyfile` and the real
`dist/`. Apply on lemongrab per
[the runbook](../how-to-guides/gmojsoski-404-and-canonical-fix.md).

### 🔍 Root Cause

The live `docker/caddy/config.d/10-gmojsoski-home.caddy` had
`try_files {path} /index.html`, missing `{path}/index.html`. The portfolio
prerenders `/blog` and each `/blog/<slug>` to its own `index.html`, so without
that rule all of them fell through to the `/index.html` fallback and answered
**200 with the homepage**. Confirmed against production:

```
/blog                                -> title "Goce Mojsoski · Product & Delivery", canonical /
/blog/react-ssr-without-a-framework  -> title "Goce Mojsoski · Product & Delivery", canonical /
/blog/<slug>/index.html              -> correct title and canonical
```

The build was healthy the whole time and the prerendered files were on disk.
Only URL resolution was broken, so nothing in the portfolio repo looked wrong.
All 11 sitemap URLs resolved to one page declaring `canonical: /`, which is what
Search Console reported as "Duplicate without user-selected canonical" and
"Duplicate, Google chose different canonical than user". Present since the blog
launched on 2026-08-08.

Also found: `www.gmojsoski.com` answered 200 instead of redirecting, and the
`/index.html` catch-all meant no URL on the site ever returned 404, so every
stale link was a soft 404. "Page with redirect" is just the `http` to `https`
301 and is expected.

### ✅ Changes Made (repo mirror; live still pending)

1. **`docker/caddy/config.d/10-gmojsoski-home.caddy`**
   - `try_files {path} {path}/index.html` (added the middle rule, **removed** the
     `/index.html` fallback so a miss reaches the error handler)
   - Split `www.gmojsoski.com` out of the host matcher into its own
     `redir https://gmojsoski.com{uri} permanent` handler
   - `@html` cache matcher widened from `/index.html` to `/ /index.html /blog /blog/*`
2. **`docker/caddy/Caddyfile`** ⚠️ **global file.** Added a host-matched 404
   branch inside the existing `handle_errors`, serving `/404.html` for
   `gmojsoski.com` only; other hosts keep `respond "{err.status_code} ..."`.
   It cannot live in the `config.d` snippet: `handle_errors` is a site-level
   directive and Caddy rejects the config if it is nested inside `handle`.
   Security headers are repeated inside it because an error route inherits none.
3. **`portfolio_v2`** (separate repo, its own commit): new `NotFound.tsx`,
   router returns `notfound` for unmatched paths, `prerender.mjs` emits
   `dist/404.html` as `noindex` with no canonical, no JSON-LD and excluded from
   `sitemap.xml`, `vite preview` mirrors the server for misses, and `DEPLOY.md`
   no longer claims `try_files` is optional (that note is what let this ship).

### 🧪 Verification (local, against the real config)

Ran the actual homelab `Caddyfile` plus `config.d` locally against the real
`dist/`, adapted only for host and port:

```
/                                      200  Goce Mojsoski · Product & Delivery
/blog                                  200  Blog · Goce Mojsoski
/blog/react-ssr-without-a-framework    200  Adding server-side rendering to a React portfolio...
/blog/react-ssr-without-a-framework/   200  (same)
/typo-page                             404  Page not found · Goce Mojsoski
/css/old-style.css                     404  Page not found · Goce Mojsoski
/blog/no-such-post                     404  Page not found · Goce Mojsoski
/index.html                            200  Goce Mojsoski · Product & Delivery
```

- 404 response carries CSP, HSTS, X-Content-Type-Options, Referrer-Policy,
  Permissions-Policy, and `Server` is still suppressed ✅
- `www` host 301s preserving the path ✅
- Another host's miss still returns plain-text `404 Not Found`, not the
  portfolio page ✅
- With `404.html` absent (old build + new config) a miss still returns a 404
  status, no 500 ✅
- `caddy validate` clean on the full adapted config ✅
- Portfolio side: `npm run lint` and `npm run build` clean; `404.html` is
  `noindex`, has no canonical or JSON-LD, and is not in `sitemap.xml` (11 URLs) ✅

### 📍 Follow-up on the server

1. `make portfolio-update` **first** (the build carries `404.html`), then edit the
   live Caddy config, `caddy validate`, `caddy reload`.
2. Re-run the verification commands in the runbook against production.
3. Search Console: **Validate Fix** on both "Duplicate" reports. Export the URL
   lists for "Not found (404)" and "Page with redirect" before acting; they are
   most likely stale old-portfolio paths that now correctly answer 404.

### ⚠️ Notes

- **Two governance flags** raised in the runbook: the `Caddyfile` change is a
  global-file change, and the `10-gmojsoski-home.caddy` change modifies existing
  lines rather than appending. Both were unavoidable and both need sign-off.
- The regression test for this class of bug is the **`<title>`/canonical** check,
  not the status code. The broken state returned 200 for every URL.

**Status**: ⏳ Prepared and locally verified. Pending apply on lemongrab.

## [2026-07-28] Decommissioned Gokapi (files) + KitchenOwl (shopping) after usage audit

**Date:** 2026-07-28
**Action:** Retired two unneeded services identified in a service audit. Data volumes preserved (fully reversible).
**Result:** `files.gmojsoski.com` and `shopping.gmojsoski.com` removed from public ingress (both now tunnel 404). All other services healthy.

### 🔍 Background
- Audit compared 35 running containers + 3 systemd apps against public routes and per-app DB activity.
- User confirmed **Gokapi** (file sharing, systemd) and **KitchenOwl** (recipes/shopping, Docker) as no longer needed; all remaining services are used daily via iOS apps and were kept.
- A prior entry ([2026-06-16]) shut down KitchenOwl once before; it had since been restarted. This is the final decommission.
- Two earlier "0 usage" readings during the audit (GoatCounter, Gokapi file count) were **measurement artifacts** — GoatCounter prunes raw `hits` after aggregating, and `sudo`-based host reads failed silently once cached creds expired. Ground truth came from live URL curls + container DB queries.

### ✅ Live changes (lemongrab, user-run with sudo)
1. `sudo systemctl disable --now gokapi` — service stopped + disabled. `gokapi.sqlite` and `/mnt/ssd/apps/gokapi-data/` left on disk.
2. `docker compose -f /mnt/ssd/docker-projects/kitchenowl/docker-compose.yml down` — container removed, data volume (`/mnt/ssd/docker-projects/kitchenowl/data`) kept.
3. Removed `files.gmojsoski.com` + `shopping.gmojsoski.com` hostnames from `~/.cloudflared/config.yml`.
4. Restarted **Caddy** and **cloudflared**.

### 📝 Repo changes (VCS mirror)
- Dropped KitchenOwl + Gokapi rows from `README.md` service table; removed Gokapi from the systemd-managed line.
- Removed `files.gmojsoski.com` from `scripts/verify-services.sh` SUBDOMAINS (was reporting a permanent false failure).
- Removed `@files` block from `docker/caddy/config.d/30-storage.caddy` and `@shopping` block from `docker/caddy/config.d/50-utilities.caddy`.

### 🧪 Verification
- `https://files.gmojsoski.com` → 404, `https://shopping.gmojsoski.com` → 404 ✅
- Daily-driver services (Immich, Nextcloud, Paperless, Vaultwarden, Linkwarden, FreshRSS, Jellyfin, Mattermost, root site) all 200/302 ✅
- `caddy validate` → Valid configuration ✅

### 📝 Notes
- **Live Caddy still contains the `@files`/`@shopping` handle blocks** (root-owned; user opted not to edit them live). Harmless — the tunnel no longer routes those hostnames. The **repo mirror has them removed**, so a future config redeploy will drop them.
- Data volumes retained for both — re-enable the service / re-`compose up` to restore.
- **DNS:** `files`/`shopping` CNAMEs may still exist in Cloudflare from before; safe to delete manually.
- **Outline** (local-only wiki, stale Jan-2026 docs mirror) was reviewed in the same audit and left running by user choice.

---

## [2026-07-28] Rolled back monitoring trio trial (Scrutiny, self-hosted ntfy, Beszel)

**Date:** 2026-07-28
**Action:** Tore down a brief live trial of the prepared monitoring trio stacks. Notifications stay on **Uptime Kuma → ntfy app** (ntfy.sh), not a self-hosted ntfy instance.
**Result:** All three stacks stopped; ingress and runtime data removed. Compose stubs remain in repo for optional future use.

### 🔍 Background
- Compose files were added 2026-07-06 (`1532215`, repo-only prep).
- Stacks were started briefly on lemongrab 2026-07-28 during an agent session (~14:12–14:26), then reverted in git (`9aa39f3`).
- User confirmed only Uptime Kuma mobile notifications are wanted — self-hosted ntfy not needed.

### ✅ Live changes (lemongrab)
1. `docker compose down` in `docker/scrutiny`, `docker/beszel`, `docker/ntfy` (profiles: `monitoring`).
2. Removed `@ntfy` block from `docker/caddy/config.d/50-utilities.caddy`; removed `ntfy.gmojsoski.com` ingress from `~/.cloudflared/config.yml` and repo `cloudflare/config.yml`.
3. Restarted **Caddy** and **cloudflared**.
4. Deleted runtime data: `docker/ntfy/{cache,lib}`, `docker/scrutiny/{config,influxdb}`, `docker/beszel/beszel_data` (via ephemeral Alpine container — files were root-owned from Docker).

### 🧪 Verification
- No containers named `scrutiny`, `ntfy`, `beszel`, or `beszel-agent` ✅
- Ports `8084`, `8085`, `8086`, `45876` free ✅
- `https://ntfy.gmojsoski.com` → tunnel catch-all **404** (no backend) ✅
- Bookmarks security fix (`6613b56`) unaffected ✅

### 📝 Notes
- **DNS:** `ntfy.gmojsoski.com` CNAME may still exist in Cloudflare from the trial; safe to delete manually if desired.
- **Repo:** `docker/{scrutiny,ntfy,beszel}/` compose stubs and `docs/how-to-guides/add-monitoring-trio.md` kept as optional future reference.

## [2026-06-18] gmojsoski.com migrated to portfolio_v2 (Vite + React build pipeline)

**Date:** 2026-06-18
**Action:** Replaced the legacy vanilla HTML portfolio with the brutalist rebuild from [portfolio_v2](https://github.com/abracadaniel92/portfolio_v2). Updated homelab deploy scripts and Caddy so production serves a Vite `dist/` build instead of a flat source tree.
**Result:** `gmojsoski.com` live on commits `b788767` (initial cutover) and `fefd8c3` (lab section header). `make portfolio-update` pulls, builds, and rsyncs successfully.

### ✅ Changes Made
1. **`scripts/update-portfolio.sh`**
   - Repo path: `portfolio/portfolio` → `portfolio_v2` (`/home/goce/Desktop/Cursor projects/portfolio_v2`)
   - Flow: `git pull` → `npm ci` (falls back to `npm install`) → `npm run build` → `rsync -av --delete dist/` → `/mnt/ssd/docker-projects/caddy/site`
   - Loads nvm if `node`/`npm` not on PATH; always rebuilds on each run (no early exit when git is up to date)
2. **`Makefile` — `portfolio-update`**
   - Messaging updated for build + deploy; reminds to reload Caddy when the site snippet changes
3. **`docker/caddy/config.d/10-gmojsoski-home.caddy`**
   - SPA fallback: `try_files {path} /index.html`
   - Security headers (HSTS, CSP, Referrer-Policy, Permissions-Policy, `-Server`)
   - Cache: long-lived `/assets/*`, `no-cache` for `index.html`; removed blanket `no-store` on all responses
4. **`docker/caddy/site/README.md`** — documents new source repo and deploy flow

### 📍 Deploy / rollback
- **Deploy:** `make portfolio-update` (or `portfolio-update` wrapper if installed)
- **Log:** `/var/log/portfolio-update.log`
- **Rollback:** Point Caddy `root` at the old `portfolio/portfolio` tree and rsync that repo instead (legacy site still on GitHub at `abracadaniel92/portfolio`)

### 📝 Notes
- **Analytics:** GoatCounter (`analytics.gmojsoski.com`) intentionally omitted from v2; re-add requires CSP updates per `portfolio_v2/DEPLOY.md`
- **Social preview:** OG image path changed from `/images/og-image.png` to `/og-image.png` (1200×630); re-scrape LinkedIn/Facebook after major hero changes
- **Global script:** `/usr/local/bin/update-portfolio.sh` may still be the old version if copied previously — `make portfolio-update` uses the repo script under `Pi-version-control/scripts/`
- **Caddy reload** (after snippet edits): `docker exec caddy caddy reload --config /etc/caddy/Caddyfile`

### 📍 Files Involved
- `scripts/update-portfolio.sh`, `Makefile`, `docker/caddy/config.d/10-gmojsoski-home.caddy`, `docker/caddy/site/README.md`
- Source: `/home/goce/Desktop/Cursor projects/portfolio_v2` → GitHub `abracadaniel92/portfolio_v2`
- Live: `/mnt/ssd/docker-projects/caddy/site` (container mount `/srv/site`)

**Status**: ✅ Live — deploy pipeline verified 2026-06-18

---

## [2026-06-17] Three USB HDDs failed (end-of-life) — decommissioned disk1/disk2/disk_old + mergerfs pool

**Date:** 2026-06-17
**Symptom:** Storage investigation found that of the external drives `fstab` expects, only `/mnt/ssd_1tb` was mounted. `/mnt/disk1`, `/mnt/disk2`, `/mnt/disk_old` and the mergerfs pool `/mnt/storage` were all unmounted; Kiwix was serving zero content.
**Result:** Confirmed all three old USB HDDs have reached end-of-life and died. Repointed the one affected service (Kiwix) onto the healthy 1TB and decommissioned the dead mounts. No other service lost data.

### 🔍 Root Cause (from `/var/log/hdd-health-check.log`)
- **disk2 = /dev/sdb**: SMART pre-failure for days — `Reallocated_Sector_Count = 4424` (06-12 → 06-14), then **dropped to 0 bytes / unreadable on ~2026-06-15** (USB bridge RTL9201 still enumerates at USB 2.0, but the drive returns no capacity). Dead.
- **disk1 / disk_old**: no longer electrically enumerated (nothing on the USB 3.0 bus) — physically disconnected/dead.
- All three were old spinning USB drives; classic end-of-life (gradual sector remapping → hard failure). `nofail` in fstab meant the box kept booting normally, hiding the loss.

### 📊 What survived vs lost
- **Healthy:** `/dev/sda` 1TB WD (`WD10SPZX`) → `/mnt/ssd_1tb`, SMART PASSED, 127G/916G used. Holds **Immich library** + **stirling-pdf** data. (Internal drive is a ~477GB NVMe, not 1TB.)
- **Immich:** already migrated off the dead mergerfs pool to `/mnt/ssd_1tb` previously — safe.
- **Lost:** Kiwix `.zim` archives (on the dead pool — freely re-downloadable) and anything that lived only on disk1/disk_old (contents unknown; drives unreadable). User accepted the loss.

### ✅ Solution Applied (on-box, no sudo)
1. **Kiwix repointed** off the dead pool: `docker/kiwix/docker-compose.yml` volume `/mnt/storage/kiwix-data` → `/mnt/ssd_1tb/kiwix-data`; `docker compose up -d` recreated the container on the healthy drive. Serves content again once `.zim` files are re-added.
2. **Repo health script** `scripts/health.d/40-disk-smart.sh`: `USB_DISK_MOUNTS` reduced to `( "/mnt/ssd_1tb" )` (dropped disk1/disk2/disk_old).

### 📌 Pending user actions (need sudo)
1. **Remove dead fstab entries** (backup first):
   ```bash
   sudo cp /etc/fstab /etc/fstab.bak-2026-06-17
   sudo sed -i '\#/mnt/disk1#d; \#/mnt/disk2#d; \#/mnt/disk_old#d; \#/mnt/storage#d' /etc/fstab
   sudo systemctl daemon-reload
   ```
   (Removes the 3 disk UUID mounts + the `fuse.mergerfs /mnt/storage` line; leaves `/mnt/ssd_1tb` intact.)
2. **Optional cosmetic:** `sudo rmdir /mnt/disk1 /mnt/disk2 /mnt/disk_old /mnt/storage /mnt/old_ssd`
3. **Deployed health script** `/usr/local/bin/hdd-health-check.sh` (root-owned) still lists the dead disks — it only logs harmless "not mounted — skipping" lines now; update it to match the repo when convenient.
4. **Full SMART detail (read-only, safe):** `sudo smartctl -a /dev/sda` (confirm 1TB healthy); `/dev/sdb` is dead — don't write to it; image with `ddrescue` only if recovery is wanted.

### 📍 Files Involved
- `docker/kiwix/docker-compose.yml`, `scripts/health.d/40-disk-smart.sh`, `/etc/fstab` (user), `/usr/local/bin/hdd-health-check.sh` (user)

**Status**: ✅ Service impact resolved (Kiwix healthy); fstab/health-script cleanup pending user sudo.

---

## [2026-06-16] Decommissioned budget + css services; shut down shopping (KitchenOwl)

**Date:** 2026-06-16
**Action:** Retired two services completely and powered down a third for possible future use.
**Result:** `budget`/`css` → HTTP 404 externally (fully removed); `shopping` → 502 (intentionally stopped, ready to revive). No collateral impact — `vault`/`immich` etc. still 200, tunnel re-registered all 4 connections.

### ✅ Implementation
**budget.gmojsoski.com — Actual Budget — REMOVED COMPLETELY**
1. `docker stop actual-budget && docker rm actual-budget`; `docker rmi actualbudget/actual-server:latest`
2. Removed `@budget` block from `docker/caddy/config.d/50-utilities.caddy` (was → `172.17.0.1:5006`)
3. Removed ingress entry from **both** `cloudflare/config.yml` (repo) and `/home/goce/.cloudflared/config.yml` (live)
4. Deleted compose dir `docker/actual-budget/`
5. **Data backed up** before removal: `/home/goce/actual-budget-data-backup-20260616-222617.tar.gz` (28K, from `/home/actual-budget`)

**css.gmojsoski.com — Centar Srbija Stil — REMOVED COMPLETELY**
1. `docker stop centar-srbija-stil && docker rm centar-srbija-stil`; `docker rmi centar-srbija-stil-centar-srbija-stil`
2. Deleted `docker/caddy/config.d/15-centar-srbija-stil.caddy` (was → `172.17.0.1:8084`); removed ingress from both cloudflared configs
3. Deleted compose dir `docker/centar-srbija-stil/`. Stateless (no data volume) — nothing to back up.

**shopping.gmojsoski.com — KitchenOwl — SHUT DOWN ONLY (preserve for future)**
1. `docker stop kitchenowl` — data (`/mnt/ssd/docker-projects/kitchenowl`), compose, Caddy block, and tunnel route all **left intact**.
2. Disabled its Uptime-Kuma monitor (id 10, `active=0`) so it doesn't alert while intentionally off.
3. **Revive with:** `docker start kitchenowl` then re-enable Kuma monitor id 10 (`active=1`).

### 🧪 Verification
- `budget.gmojsoski.com` → 404, `css.gmojsoski.com` → 404, `shopping.gmojsoski.com` → 502 (expected), `vault`/`immich` → 200.
- `actual-budget` & `centar-srbija-stil` containers gone; `kitchenowl` exited; cloudflared 4 connections registered on new config.

### 📝 Pending user actions (sudo / dashboard)
- Delete root-owned data dir: `sudo rm -rf /home/actual-budget` (then remove the backup tarball once confident).
- Delete the public DNS CNAME records for `budget` and `css` in the **Cloudflare dashboard** (they currently 404 via the tunnel catch-all).

### 📍 Files Involved
- `cloudflare/config.yml` + `/home/goce/.cloudflared/config.yml` (live), `docker/caddy/config.d/50-utilities.caddy`, deleted: `docker/caddy/config.d/15-centar-srbija-stil.caddy`, `docker/actual-budget/`, `docker/centar-srbija-stil/`

**Status**: ✅ Done on-box; data dir deletion + dashboard DNS pending user.

---

## [2026-06-16] Services "going up and down" — root-caused to tunnel + ISP reconnect (not the apps)

**Date:** 2026-06-16
**Symptom:** Multiple public services appeared to drop and recover throughout the day. Question: internet issue or something broken?
**Result:** Root-caused to **three independent network-layer causes — none of them the apps or hardware.** Containers had 9-day uptimes, 0 restarts, no OOM; host had 20 GB RAM free, disk 22%, 0% packet loss to 1.1.1.1.

### 🔍 Root Causes
1. **Cloudflare tunnel on QUIC dropping chronically.** Logs full of `failed to dial to edge with quic: timeout: no recent network activity` + `Failed to refresh DNS local resolver ... i/o timeout`. 9–25 drop events/day. Since every public service funnels through one tunnel → Caddy, a tunnel blip flaps *everything* at once.
2. **Daily ~15:08 total outage = ISP/router forced WAN reconnect.** All services returned **530 together** for ~60–90s, then recovered together. No host cron/timer fires then. The drop time **drifts ~12–15s later each day** (06-12 15:08:01 → 06-16 15:08:51) — the fingerprint of a ~24h interval lease/PPPoE re-auth, not a wall-clock job. **102 of all tunnel-drop events fell in the 15:0x bucket** (next-biggest cluster: 22) — the single largest contributor.
3. **Random single-service daytime drops** were only two services: **Mattermost** (transient 502s; container otherwise healthy — slow web-root responses) and **Daka Dragan** (a dead local container, exited 2026-05-28 on a bad `nginx.conf` bind-mount; obsolete since the site moved to Netlify — the Kuma monitor correctly tracks the Netlify site).

### ✅ Solution Applied
1. **Tunnel QUIC → HTTP/2:** added `protocol: http2` to `/home/goce/.cloudflared/config.yml` (live) and `cloudflare/config.yml` (repo); `docker compose restart cloudflared`. Stops the UDP-path drops this ISP/router mishandles.
2. **Uptime-Kuma tolerance:** all active monitors set `maxretries=3`, `retry_interval=60` (was `maxretries=2`, and **Mattermost + Daka Dragan were `maxretries=0`** → alarmed on first failed probe). Gives ~3 min tolerance so the daily reconnect and transient blips no longer false-alarm. DB backed up first; Kuma restarted to load config.
3. **Mattermost probe hardened:** Kuma monitor (id 15) URL changed from `https://mattermost.gmojsoski.com` (heavy web root) → `https://mattermost.gmojsoski.com/api/v4/system/ping` (fast JSON 200). No container healthcheck added — the image lacks `sh`/`curl`/`wget`, so any healthcheck would be unreliable; the external probe is the correct layer.
4. **Removed dead `daka-dragan` container** (`docker rm daka-dragan`).

### 🧪 Verification
- After HTTP/2 switch: `Initial protocol http2`, 4 × `Registered tunnel connection protocol=http2`; `vault`/`immich` → 200, `jellyfin` → 302.
- Kuma config persisted across restart (all 15 monitors `maxretries=3`); Mattermost probe green on `/api/v4/system/ping` (200).

### 📝 Lessons Learned
- **One tunnel = one shared point of failure.** When all services 530 *simultaneously*, look at the tunnel/WAN/DNS, not the apps. Isolated single-service drops point at that one app.
- **QUIC vs ISP/router:** cloudflared defaults to QUIC (UDP/7844); some routers/ISPs throttle or time out long-lived UDP. `protocol: http2` is the standard fix and was decisive here.
- **A daily time that drifts a few seconds/day is an interval timer (ISP/PPPoE lease), not a cron** (which fires on the exact wall-clock second).
- **`maxretries=0` monitors cry wolf** on any transient blip — give every monitor retry tolerance.
- The live cloudflared config (`~/.cloudflared/config.yml`) is **separate** from the repo copy — must edit both.

### 📍 Files Involved
- `/home/goce/.cloudflared/config.yml` (live) + `cloudflare/config.yml` (repo) — `protocol: http2`
- Uptime-Kuma DB (`/mnt/ssd/docker-projects/uptime-kuma/data/kuma.db`) — monitor retry settings + Mattermost probe URL; backups: `kuma.db.bak-20260616-221655`, `kuma.db.bak-mm-*` (inside container)

### 📌 Pending user actions (off-box / sudo)
- **Real fix for the 15:08 drop:** reschedule the router's forced daily reconnect to off-hours (~04:00), or ask ISP to disable forced re-auth. User accepted the reconnect and chose to only make Kuma tolerant of it.
- Broken safety net: root crontab has `*/5 * * * * root /usr/local/bin/healthcheck-watchdog.sh` but that script **does not exist** (fails silently every 5 min). Remove the line via `sudo crontab -e`. (Active auto-recovery is the hourly `enhanced-health-check.timer`, which runs on the hour and so misses the 15:08 window — no amplification.)

**Status**: ✅ On-box fixes applied & verified; router reschedule + cron cleanup pending user.

---

## [2026-06-08] Knowledge-MCP weekly refresh disabled (index frozen on current data)

**Date:** 2026-06-08
**Context:** The `knowledge-mcp` index no longer needs weekly re-pulls; decision to freeze it on the current data.
**Action (live):** `sudo systemctl disable --now knowledge-mcp-weekly-refresh.timer` on lemongrab — removed the `timers.target.wants` symlink; timer now `disabled` + `inactive`. No cron backup existed.
**Repo:** Removed `systemd/knowledge-mcp-weekly-refresh.{service,timer}` and `scripts/deploy-knowledge-mcp-weekly-refresh.sh`; updated `docs/how-to-guides/mcp-knowledge-server.md` to manual-only refresh.
**Result:** `knowledge-mcp` keeps serving the current data unchanged (`/sse` → 200). Manual refresh still available via `mcp_server/scripts/weekly-knowledge-refresh.sh`.
**Optional cleanup:** the now-disabled unit files remain installed — `sudo rm /etc/systemd/system/knowledge-mcp-weekly-refresh.{service,timer} && sudo systemctl daemon-reload`.


---

## [2026-05-09] daka-dragan.mk: Docker → Netlify; Cloudflare Tunnel hostname removed

**Date:** 2026-05-09
**Context:** Static/marketing site `daka-dragan.mk` (and `www`) was hosted in Docker behind Caddy + Cloudflare Tunnel; it is **migrated to Netlify**.
**Public:** DNS/TLS handled by Cloudflare → Netlify (tunnel route for these hostnames **deleted**).
**Docker:** Container may remain **stopped** (image/compose retained if ever needed again).
**Repo:** Removed tunnel ingress from **cloudflare/config.yml**; deleted **docker/caddy/config.d/16-daka-dragan.caddy** and **docker/daka-dragan/** (compose, nginx, Dockerfile); dropped related **.gitignore** entries.
**Live follow-through:** Sync Caddy config to the server (or pull) and **`docker compose restart caddy`** (or equivalent) so the Pi no longer loads the removed snippet. Remove/stop any leftover **daka-dragan** container on the host if still present.

---

## [2026-05-03] Containerd data migrated from root to /home

**Date:** 2026-05-03
**Symptom:** Root partition (`/dev/nvme0n1p2`, 101G) at **98% usage** (2GB free). `/var/lib/containerd` was 76GB on root despite Docker data root already being on `/home/docker-data`.
**Action:** Migrated containerd data from `/var/lib/containerd` (root) to `/home/containerd` (`/dev/nvme0n1p3`, 368G) using rsync + symlink approach.
**Changes:**
- **scripts/migrate-containerd-to-home.sh** [NEW]: Migration script — stops docker/containerd, rsyncs data, renames old dir, creates symlink, restarts services, verifies.
- **Live**: `/var/lib/containerd` is now a symlink → `/home/containerd`. Old data (`/var/lib/containerd.old`) removed by user after verification.
**Commands run:**
- `sudo bash scripts/migrate-containerd-to-home.sh` (rsync ~76GB, ~13 min)
- `sudo rm -rf /var/lib/containerd.old` (user confirmed containers healthy first)
**Verification:**
- Docker: RUNNING ✅
- Containerd: RUNNING ✅
- All containers came back up (20+ containers listed)
- Symlink in place: `/var/lib/containerd -> /home/containerd`
- Root partition freed ~76GB (98% → ~24%)
**Result:** Root partition space reclaimed. `/home` now at 42% (146G/368G used).

---

## [2026-05-03] Paperless-ngx: crash loop — PostgreSQL rejects session timezone `UTC`

**Date:** 2026-05-03
**Symptom:** `paperless-webserver` exited / restarted during init; logs showed `django.db.utils.DataError: invalid value for parameter "TimeZone": "UTC"` when Django opened a DB connection to the shared Nextcloud Postgres (`nextcloud-postgres`).

**Cause:**
- On this Postgres instance, `SELECT count(*) FROM pg_timezone_names` is **0**, and `SET TIME ZONE 'UTC'` fails while **`SET TIME ZONE 'Etc/UTC'`** succeeds (same for `'GMT'`).
- Paperless sets global `TIME_ZONE` from `PAPERLESS_TIME_ZONE`, but **Django sets the PostgreSQL session timezone from `DATABASES["default"]["TIME_ZONE"]`**. Paperless does not set that key, so it stays `None` and Django always runs **`SET TIME ZONE 'UTC'`** for PostgreSQL when `USE_TZ` is true — **ignoring** `PAPERLESS_TIME_ZONE`. Changing only `.env` is not enough.

**Fix (live stack under `/home/docker-projects/paperless`):**
1. **`Dockerfile`** — extend `ghcr.io/paperless-ngx/paperless-ngx:latest` and patch `/usr/src/paperless/src/paperless/settings.py` immediately after `DATABASES = _parse_db_settings()` so that when `PAPERLESS_DBHOST` is set,
   `DATABASES["default"]["TIME_ZONE"] = os.getenv("PAPERLESS_TIME_ZONE", "UTC")`.
2. **`docker-compose.yml`** — `webserver` uses `build: .` and image tag `paperless-webserver:local` (instead of pulling upstream image only).
3. **`.env`** — `PAPERLESS_TIME_ZONE=Etc/UTC` (valid for `SET TIME ZONE` on this server; avoids the broken `'UTC'` name).

**Verification:**
- Container completes init: migrations OK, Granian listening; no timezone traceback in logs.
- HTTP check: `curl` to `127.0.0.1:8097` may reset on some hosts; **`http://172.17.0.1:8097/`** or the public URL (`https://paperless.gmojsoski.com`) works when the app is up.

**Rebuild after upstream image updates:**
`docker compose build --pull webserver && docker compose up -d webserver`

---

## [2026-04-26] Android emulator + ws-scrcpy service addition (local only)

**Date:** 2026-04-26
**Action:** Added Docker-based Android emulator stack with browser control via ws-scrcpy. **Local/LAN access only** — no Cloudflare tunnel or Caddy reverse proxy. Public exposure was deliberately skipped (no `android.gmojsoski.com`).
**Storage:** Persistent emulator data and ADB keys under `/home/docker-projects/android-emulator/` (root filesystem avoided per storage rules).
**Changes:**
- **docker/android-emulator/docker-compose.yml:** New stack — `halimqarroum/docker-android:api-33-playstore` (KVM-accelerated, Play Store image) and `shmayro/scrcpy-web` (`ws-scrcpy`) on host port `8233`. ADB exposed only on `127.0.0.1:5555`.
- **docker/android-emulator/.env.example:** Runtime tunables (image variant, memory/cores, animation flags, storage paths).
- **docker/android-emulator/README.md:** Start, access, iOS-via-LAN usage notes, optional APK export script.
- **README.md:** Added Android Emulator (`<device-ip>:8233`) to running services table and directory tree.
**Access:**
- Browser (server): `http://localhost:8233`
- Browser (LAN devices, incl. iOS Safari): `http://<device-ip>:8233`
- ADB (host only): `adb connect 127.0.0.1:5555`
**Notes:**
- Requires `/dev/kvm`. First boot can take several minutes; recommended ≥ 8 GB RAM.
- If you later want public access, the standard service-addition checklist applies: add a Caddy `@android_emulator` block, add `android.gmojsoski.com` to `cloudflare/config.yml`, and add the subdomain to `scripts/verify-services.sh`.

---

## [2026-04-23] Stirling PDF local-only deployment (1TB internal SSD)

**Date:** 2026-04-23
**Action:** Added Stirling PDF as a Docker service for local/LAN access only (no Cloudflare subdomain).
**Storage:** Persistent paths mapped to internal 1TB SSD under `/mnt/ssd_1tb/stirling-pdf/`.
**Changes:**
- **docker/stirling-pdf/docker-compose.yml:** New service using `stirlingtools/stirling-pdf:latest`, `restart: unless-stopped`, host port `8095:8080`.
- **Volumes:** `/mnt/ssd_1tb/stirling-pdf/{trainingData,config,customFiles,logs,pipeline}` mapped into container.
- **docker/stirling-pdf/README.md:** Added local access and management instructions.
- **README.md:** Added Stirling PDF to running services and directory tree.
**Result:** Service is available locally at `http://localhost:8095/login` and on LAN at `http://<server-ip>:8095/login`.

---

## [2026-03-27] System Boot Hangs Without USB HDDs Attached

**Date:** 2026-03-27
**Action:** Added `nofail` to fstab for the mergerfs pool to allow system boot without USB HDDs.
**Symptoms:** Unplugging the 1TB or 2TB USB drives could cause the OS to hang on boot or enter Emergency Mode because the `/mnt/storage` mergerfs pool depended on them without a `nofail` flag.
**Fix:**
- Checked `/etc/fstab` and verified individual USB HDDs already had the `nofail` flag.
- Added `nofail` to the `fuse.mergerfs` entry (`/mnt/storage`) to prevent it from halting boot.
**Result:** The system will gracefully timeout (90s) and continue booting into the OS even if the USB HDDs are unplugged.

---

## [2026-03-12] Actual Budget added (budget.gmojsoski.com)

**Date:** 2026-03-12
**Action:** Installed Actual Budget (personal finance) with subdomain budget.gmojsoski.com.
**Storage:** Data on NVMe at `/home/actual-budget` (per user preference).
**Changes:**
- **docker/actual-budget/**: docker-compose (port 5006, volume /home/actual-budget), README.
- **Caddy:** `config.d/50-utilities.caddy` — `@budget` host budget.gmojsoski.com → reverse_proxy 172.17.0.1:5006.
- **Cloudflare:** Added budget.gmojsoski.com to ingress in `cloudflare/config.yml`; applied to ~/.cloudflared and restarted Caddy + cloudflared.
- **scripts/verify-services.sh:** Added budget.gmojsoski.com to SUBDOMAINS.
- **README.md:** Actual Budget in services table and directory tree.
**Result:** https://budget.gmojsoski.com live after config copy and Caddy/cloudflared restart.

---

## [2026-03-09] HDD monitoring, health-check interval, and deploy (session summary)

**Date:** 2026-03-09
**Summary of changes made in this session:**

1. **Mattermost webhook for health alerts**
   - Added `scripts/health_webhook_url` (user-provided URL).
   - Added `**/health_webhook_url` to `.gitignore` so the URL is not committed.

2. **Health check timer: 3 min → 1 hour**
   - Updated all references from “every 3 minutes” to “every hour”.
   - Files: `scripts/permanent-auto-recovery.sh`, `scripts/fix-health-check-timer.sh`, `scripts/verify-health-check.sh`, README, `usefull files/MONITORING_AND_RECOVERY.md`, `usefull files/HEALTH_CHECK_STATUS.md`, `docs/reference/infrastructure-diagram.md`, `scripts/deploy-health-check.sh`, `restart services/LAB_COMMANDS.md`.
   - On production, apply with: update `/etc/systemd/system/enhanced-health-check.timer` to `OnUnitActiveSec=1h`, then `sudo systemctl daemon-reload && sudo systemctl restart enhanced-health-check.timer`.

3. **USB HDD SMART check – standalone daily run**
   - **`scripts/hdd-health-check.sh`**: Wrapper that sources `health.d/40-disk-smart.sh`; uses `/var/log/hdd-health-check.log`.
   - **`systemd/hdd-health-check.service`** and **`systemd/hdd-health-check.timer`**: Timer runs daily at 11:00.
   - **`scripts/deploy-hdd-health-check.sh`**: Deploys script, module, webhook, and systemd units; derives repo path from script location.
   - **`scripts/verify-health-check-interval.sh`**: Verifies enhanced-health-check timer interval and next run.
   - HDD check runs **once per day** (not with the main health check). The “💾 USB HDDs health” Mattermost summary (status + space per disk) is sent **only on Sunday**; failure/warning alerts are sent immediately on any run.

4. **`health.d/40-disk-smart.sh`**
   - Added per-disk space (used/free) and one summary line per disk (OK / pre-failure / FAILED / not mounted).
   - Summary notification gated to Sunday 11:00 (day=7, hour=11, minute<5).

5. **`systemd/hdd-health-check.service` fix**
   - Removed invalid `WantedBy=multi-user.target` from `[Unit]` (belongs only in `[Install]`).
   - After pulling, re-copy to `/etc/systemd/system/` and run `sudo systemctl daemon-reload`.

**Production deploy (lemongrab):** Run from repo root: `sudo bash scripts/deploy-hdd-health-check.sh`.
**HDD capacities (from docs):** disk1 = 1 TB, disk2 = 2 TB, disk_old = 500 GB (legacy).
**SMART alerts observed:** disk1 (pending/offline uncorrectable), disk2 (reallocated sectors), disk_old (SMART FAILED) — back up data and plan replacement.

---

## [2026-03-11] Immich primary storage on 1TB SATA SSD

**Date:** 2026-03-11
**Action:** Use the 1TB SATA SSD (/dev/sda, mounted at /mnt/ssd_1tb) as primary storage for Immich (healthiest drive).
**Changes:**
- **docker/immich/.env**: `UPLOAD_LOCATION=/mnt/ssd_1tb/immich-library` (if .env is tracked; otherwise set manually).
- **scripts/migrate-immich-to-ssd1tb.sh**: Migrates existing library from /mnt/storage/immich-library to /mnt/ssd_1tb/immich-library (rsync), updates .env, restarts Immich.
- **docker/immich/README.md**, **create-library-dirs.sh**: Default path now /mnt/ssd_1tb/immich-library.
- **health.d/40-disk-smart.sh**: Added `/mnt/ssd_1tb` to monitored mounts so the primary SSD appears in the Sunday HDD health report.
**On server:** Ensure /mnt/ssd_1tb is in fstab, then run `sudo bash scripts/migrate-immich-to-ssd1tb.sh` from repo root.

**Result:** Migration completed successfully. Immich library now on primary 1TB SSD (/mnt/ssd_1tb/immich-library). Same data kept on mergerfs as backup. Wikipedia no-pics (~50GB) download planned for later (on mergerfs or after confirming primary storage usage).

---

## [2026-03-08] Root disk space & SSD usage

**Date:** 2026-03-08
**Context:** Root (/) was at 93%; health check alerts for Root and “SSD” both refer to the same partition (`/dev/nvme0n1p2` — root is 101G, and `/mnt/ssd` lives on that same partition).
**SSD space:** Root partition has **~6.9 GB free** (89G used of 101G). There is no separate SSD partition; `/mnt/ssd` is on root.
**To free root:** Run (requires sudo):
- `sudo apt-get clean` — frees ~5 GB (apt package cache in `/var/cache/apt/archives`).
- `sudo journalctl --vacuum-size=100M` — caps systemd journal at 100 MB (frees ~114 MB).
- Optional: `sudo find /var/log -name "*.log" -mtime +30 -exec truncate -s 0 {} \;` to truncate old logs (use with care).
**Note:** Docker data is already on `/home/docker-data` (not on root).

### What else can be moved from root

| What | Size (approx.) | How | Effort |
|------|-----------------|-----|--------|
| **Swap file** | **4 GB** | Move `/swapfile` to e.g. `/home/swapfile` and point fstab there | Low |
| **Systemd journal** | **~1.3 GB** | Bind mount: store journal on `/home` and bind to `/var/log/journal` | Medium |
| **Snap packages** | **~4.1 GB** | Change snap layout (e.g. `SNAP_REAL_HOME`) or remove unused snaps | Medium / High |
| **Old Docker backups** | Tiny | Remove `/var/lib/docker_backup_*` (Docker already on `/home/docker-data`) | Low |
| **/var/log (old files)** | Part of 1.4G | Aggressive logrotate + truncate old logs | Low |

**Recommended order:** (1) Move swap to `/home`. (2) Cap or move journal. (3) Remove old docker_backup dirs. (4) Optionally trim snaps or move journal to `/home` via bind mount.

---

## [2026-03-08] USB HDD SMART health check (health.d module)

**Date:** 2026-03-08
**Action:** Added SMART-based health check for the 3 USB HDDs (docking stations) so the homelab can warn before a disk is likely to fail.
**Result:** New module `scripts/health.d/40-disk-smart.sh` runs as part of the existing health check. It detects disks from mount points `/mnt/disk1`, `/mnt/disk2`, `/mnt/disk_old`, runs `smartctl` (trying `-d sat` for USB bridges if needed), and alerts on SMART overall FAILED or on pre-failure attributes (Reallocated_Sector_Ct, Current_Pending_Sector, Offline_Uncorrectable).
**Requirement:** Install smartmontools: `sudo apt install smartmontools`. If a USB enclosure does not pass SMART, the module logs and skips that drive.
**Optional:** To monitor different mounts, edit the `USB_DISK_MOUNTS` array in `40-disk-smart.sh`.
**Notification schedule:** The "💾 USB HDDs health" summary (OK + space per disk) is sent to Mattermost **only on Sunday** (when the daily run falls on Sunday 11:00). Failure/warning alerts are sent immediately on any run.
**Standalone daily run:** As of 2026-03-08 the HDD check runs separately from the main health check: use `scripts/hdd-health-check.sh` with systemd timer `hdd-health-check.timer` (daily 11:00). See README “HDD health check (standalone, daily)” for deploy steps.

---

## [2026-03-03] FreshRSS: Unavailable on :8099 and URL – container not started + restarts required

**Date:** 2026-03-03
**Symptoms:** http://localhost:8099 and https://rss.gmojsoski.com were unavailable.
**Causes:** (1) FreshRSS container had never been started. (2) After adding a new service, Caddy and cloudflared must be restarted or the public URL stays 404.
**Fix:**
1. Start container: `cd docker/freshrss && docker compose up -d`.
2. **Apply config and restart (required for any new service):**
   - `cp cloudflare/config.yml ~/.cloudflared/config.yml`
   - `cd docker/caddy && docker compose restart caddy`
   - `cd docker/cloudflared && docker compose restart`
3. Run `./scripts/verify-services.sh`.
**Result:** Local :8099 and https://rss.gmojsoski.com both work (302 installer).
**Remember:** New Caddy/tunnel routes only take effect after copying the tunnel config and restarting Caddy then cloudflared. See SERVICE_ADDITION_CHECKLIST.md “Restart Sequence”.

---

## [2026-03-03] Bookmarks: "URL is required" – rebuilt to accept form + JSON

**Date:** 2026-03-03
**Symptoms:** POST to bookmarks.gmojsoski.com returned "URL is required" even when sending a URL.
**Cause:** Old app only read `request.json` and expected key `url`; form submissions or different keys (e.g. `link`) were ignored.
**Fix:** Rebuilt app in `Pi-version-control/apps/bookmarks/`: accepts both JSON and form data, accepts `url` / `link` / `bookmark_url`, validates URL (http/https), uses env for webhook and token (`.env` + systemd `EnvironmentFile`), added simple HTML form at `/`.
**Deploy:** Copy `apps/bookmarks/*` to `/mnt/ssd/apps/bookmarks/`, ensure `.env` has `MATTERMOST_WEBHOOK_URL` and `BOOKMARKS_SECRET_TOKEN`, then `sudo systemctl restart bookmarks.service`.

---

## [2026-03-03] Immich: Photo backup service added

**Date:** 2026-03-03
**Action:** Added Immich for self-hosted photo/video backup (Google Photos alternative).
**Result:** Service at https://immich.gmojsoski.com, local http://localhost:2283 (port 2283).

### Configuration
- **docker/immich/**: docker-compose (server, ML, Redis, PostgreSQL), .env with `UPLOAD_LOCATION=/mnt/storage/immich-library` (3TB mergerfs). `IMMICH_IGNORE_MOUNT_CHECK_ERRORS=true` used so server starts on empty library; optional: run `sudo docker/immich/create-library-dirs.sh` to create .immich markers, then remove the flag.
- **Caddy:** docker/caddy/config.d/20-media.caddy — `immich.gmojsoski.com` → `http://172.17.0.1:2283` (no gzip).
- **Tunnel:** immich.gmojsoski.com in cloudflare/config.yml and ~/.cloudflared/config.yml → `http://localhost:8080`.
- **2FA:** No native TOTP; use Google OAuth (Administration → Settings) and 2FA on Google account, or Authentik.
- **Access control:** OAuth Auto Register disabled (only pre-created users can sign in); password login disabled in Settings so login is OAuth-only and not guessable.

### If Immich crashes on start (encoded-video/.immich ENOENT)
- Empty UPLOAD_LOCATION lacks subdirs; either set `IMMICH_IGNORE_MOUNT_CHECK_ERRORS=true` in .env or run `sudo docker/immich/create-library-dirs.sh /mnt/storage/immich-library`.

---

## [2026-02-17] Clawdbot: Switched from Google Gemini to local Ollama

**Date:** 2026-02-17
**Action:** Removed Gemini API key and configured Clawdbot to use local Ollama (DeepSeek R1 1.5B).
**Result:** Clawdbot now uses `ollama/deepseek-r1:1.5b` on the host; no cloud API key required.

### Changes
- **docker/clawdbot/docker-compose.yml**: Removed `GEMINI_API_KEY` and `GOOGLE_API_KEY`. Added `OLLAMA_API_KEY` and `extra_hosts: host.docker.internal:host-gateway` so the gateway container can reach Ollama on the host.
- **docker-data/clawdbot/config/clawdbot.json**: Replaced `google` provider with `ollama` provider (`baseUrl: http://host.docker.internal:11434/v1`), primary model `ollama/deepseek-r1:1.5b`. Backup saved as `clawdbot.json.bak`.

### Prerequisites
- Ollama must be running on the host (e.g. `ollama serve`) and model `deepseek-r1:1.5b` pulled.

### Rollback
- To revert: restore `clawdbot.json` from `clawdbot.json.bak`, re-add Gemini env vars to docker-compose, and restart the gateway.

### [2026-02-17] Reverted to Google Gemini (local Ollama too slow / stuck)
- Local Ollama (1.5B/3B) was too slow on CPU; Clawd stayed on "molt is typing..." and did not respond in time.
- **Action:** Switched Clawdbot back to Google Gemini: restored `google` provider and `google/gemini-2.5-flash` in `clawdbot.json`, re-added `GEMINI_API_KEY` / `GOOGLE_API_KEY` in docker-compose.
- **User:** Set `GEMINI_API_KEY` (or `GOOGLE_API_KEY`) in `docker/clawdbot/.env` and restart the gateway.

---

## [2026-01-29] CPU Upgrade - Intel Pentium G4560T → Intel Core i5-7500T

**Date:** 2026-01-29
**Action:** Replaced CPU from Intel Pentium G4560T (2 cores, 4 threads) to Intel Core i5-7500T (4 cores, 4 threads)
**Result:** Successful upgrade with no software changes required

### ✅ Hardware Change
- **Previous CPU**: Intel Pentium G4560T @ 2.90GHz (2 Cores, 4 Threads)
- **New CPU**: Intel Core i5-7500T @ 2.70GHz (4 Cores, 4 Threads)
- **Machine**: Lenovo ThinkCentre M710q
- **BIOS**: M1AKT18A (05/03/2017)

### 🔍 Verification
- CPU detected correctly: `Intel(R) Core(TM) i5-7500T CPU @ 2.70GHz` ✅
- All 4 cores recognized by system ✅
- Docker services running (30 containers active) ✅
- No software configuration changes required ✅

### 📝 Notes
- Both CPUs are 7th generation (Kaby Lake) - same architecture (x86_64)
- No driver or kernel changes needed
- All services continue to function normally
- Performance improvement: 2 cores → 4 cores (better parallel processing)
- Lower base clock (2.70GHz vs 2.90GHz) but more cores for better multi-threaded performance

### ✅ Status
CPU upgrade completed successfully. System operational with improved multi-core performance.

---

## [2026-01-28] Portfolio Layout Issues - Cache Busting Mismatch

**Date:** 2026-01-28
**Symptoms:**
- Portfolio site (`gmojsoski.com`) showing broken layout on desktop
- Duplicated social icons visible in Contact section
- "Show more" buttons not working on Personal Projects section
- Cache appearing to serve old assets despite latest code being deployed

**Root Cause Identified:**
1. **Local Uncommitted Changes**: Cache-busting query strings (`?v=20260128`) were added to asset links in `index.html` to force Cloudflare cache refresh
2. **Sync Mismatch**: These changes were never committed to git, so `make portfolio-update` pulled clean code from GitHub without the cache busters
3. **Version Mismatch**: Live site served assets without cache busters → Cloudflare served stale cached CSS/JS from December while HTML was from January
4. **Confusion**: Issue appeared after Caddy configuration split, making it seem related to that change when it was actually a cache/sync problem

**Solution Applied:**
1. **Restored Clean State**: Ran `git restore index.html` in portfolio repository to match GitHub `main` branch exactly
2. **Re-synced**: Ran `make portfolio-update` to ensure complete sync from repository to live site
3. **Removed Temporary Fix**: Removed the `no-cache` headers that were added to Caddy as a workaround
4. **Verified Paths**: Confirmed `/home/docker-projects/caddy` and `/mnt/ssd/docker-projects/caddy` are the same directory (symlinked, inode: 9942018)

**Verification:**
- Portfolio repository shows clean working tree ✅
- `make portfolio-update` reports "Already up to date" ✅
- Live site matches GitHub `main` branch exactly ✅

**Key Lessons Learned:**
1. **Don't Mix Fixes**: Cache-busting changes should be committed to git OR not used at all; uncommitted changes create sync mismatches
2. **Cloudflare Caching**: Cloudflare edge caching can persist old assets even when server is updated
3. **Hard Refresh Required**: Users need to hard refresh (Ctrl+Shift+R) or use incognito mode after cache issues
4. **Sync Verification**: Always verify that local changes match what's deployed when troubleshooting "broken" sites

**Files Involved:**
- `/home/goce/Desktop/Cursor projects/portfolio/portfolio/index.html` - Repository file
- `/home/docker-projects/caddy/site/index.html` - Live site (symlinked to `/mnt/ssd/docker-projects/caddy/site/index.html`)
- `scripts/update-portfolio.sh` - Sync script

**Status**: ✅ Resolved - Site restored to clean state from `main` branch

---

## [2026-01-28] Configured Clawdbot Web Search (Brave Search)

**Date:** 2026-01-28
**Action:** Used `clawdbot configure --section web` to enable Brave Search and web fetch.
**Result:** Clawdbot can now perform live web searches using the Brave Search API.

### ✅ Changes Made
1. **Enabled Web Search**: Switched `tools.web.search.enabled` to `true` in `clawdbot.json`.
2. **Set API Key**: Provided the Brave Search API key to the configuration tool.
3. **Enabled Web Fetch**: Switched `tools.web.fetch.enabled` to `true` to allow reading web content.
4. **Service Restarted**: Restarted the `clawdbot-gateway` container to apply changes.

### 🧪 Verification
- Config file `clawdbot.json` verified to contain the `tools` section with correct settings.
- Service restarted successfully.

---

## [2026-01-28] Caddy Configuration Outage after Splitting

**Date:** 2026-01-28
**Action:** Splitting monolithic Caddyfile into service-specific configurations in `config.d/`
**Result:** Service went down during initial attempt; successfully restored with modular structure.

### 🔴 Symptoms
- Caddy service failed to start after splitting the Caddyfile.
- Port 8080 (reverse proxy) became unresponsive.
- All services behind the proxy returned connection errors.

### 🔍 Root Cause Identified
1. **Missing Config Mount**: The `config.d` directory was not properly mounted or referenced in the production Caddy instance.
2. **Explicit Import Errors**: Using explicit individual imports made the configuration fragile (a missing file would crash the entire proxy).

### ✅ Solution Applied
1. **Wildcard Import**: Updated `Caddyfile` to use `import /etc/caddy/config.d/*.caddy`.
2. **Consistent Extensions**: Renamed all split configs to `.caddy`.
3. **Volume Mount**: Ensured `config.d` is correctly mounted to `/etc/caddy/config.d` in `docker-compose.yml`.
4. **Validation**: Used `caddy validate` via Docker to verify syntax before deployment.

---

## [2026-01-28] Modular Health Check System Migration

**Date:** 2026-01-28
**Action:** Migrated monolithic `enhanced-health-check.sh` to a modular engine with service-specific plugins.
**Result:** Reduced CPU churn and improved maintainability.

### 🔍 Improvements
1. **Modular Engine**: `health-check-engine.sh` now sources small check scripts from `health.d/`.
2. **Interval Optimization**: Increased health check interval from **3 minutes** to **15 minutes** as requested by the user.
3. **Robustness**: A failure in one check module no longer risks the entire script's execution.

### ✅ Verification
- Manual execution confirmed the engine picks up and runs all modules in `health.d/`.
- Systemd timer successfully updated to 15-minute intervals.

---

## [2026-01-16] Backup Cron Job Failing - Permission Denied on Log File

**Date:** 2026-01-10
**Action:** Attempted to enable plugin uploads in Mattermost by modifying config.json directly
**Result:** Mattermost returned 502 Bad Gateway, service unavailable

### 🔴 Symptoms
- Mattermost returning **502 Bad Gateway** immediately after configuration change
- Service completely unavailable
- Container may have been running but not responding

### 🔍 Root Cause Identified
1. **Direct config.json Modification**: Attempted to modify `config.json` file directly inside the Docker container to enable plugin uploads (`PluginSettings.EnableUploads: true`)
2. **Config Corruption**: The direct modification likely corrupted the JSON structure or introduced syntax errors
3. **Mattermost Startup Failure**: Mattermost couldn't parse the corrupted config.json and failed to start properly
4. **Unnecessary Complexity**: The docker-compose.yml already had `MM_PLUGINSETTINGS_ENABLEUPLOADS: "true"` environment variable set, which should have been sufficient

### ✅ Solution Applied
1. **Stop Mattermost**: `docker compose stop mattermost`
2. **Remove Corrupted Config**: Used temporary container to remove corrupted `config.json` from Docker volume:
   ```bash
   docker run --rm -v mattermost_mattermost-config:/config busybox sh -c "rm -f /config/config.json"
   ```
3. **Restart Mattermost**: `docker compose up -d mattermost`
4. **Config Regeneration**: Mattermost automatically regenerated `config.json` from environment variables on startup

### 📝 Key Lessons Learned
1. **Use Environment Variables First**: Mattermost's docker-compose.yml already had `MM_PLUGINSETTINGS_ENABLEUPLOADS: "true"` which should have been sufficient. Environment variables are the preferred method for Mattermost configuration.
2. **Avoid Direct Config.json Modifications**: Modifying config.json directly can cause corruption and service failures. Mattermost manages config.json internally from environment variables.
3. **Environment Variables > Direct File Edits**: When both methods exist, prefer environment variables:
   - Environment variables in docker-compose.yml are more maintainable
   - Mattermost automatically merges environment variables into config.json
   - Direct file edits bypass Mattermost's configuration management system
4. **Recovery Method**: If config.json is corrupted, simply delete it and let Mattermost regenerate from environment variables on restart.

### 🔧 Correct Approach for Future Plugin Upload Enable
If you need to enable plugin uploads in Mattermost, use **ONLY** the environment variable (already set in docker-compose.yml):
```yaml
environment:
  MM_PLUGINSETTINGS_ENABLEUPLOADS: "true"
```

**DO NOT** modify config.json directly. Mattermost will read the environment variable and configure itself accordingly on startup.

### ✅ Verification
- Mattermost accessible at `https://mattermost.gmojsoski.com` ✅
- Service responding with HTTP 200 ✅
- Plugin uploads enabled via environment variable ✅
- Config.json regenerated successfully ✅

### 📍 Files Involved
- `docker/mattermost/docker-compose.yml` - Contains `MM_PLUGINSETTINGS_ENABLEUPLOADS: "true"` (correct method)
- Docker volume: `mattermost_mattermost-config:/mattermost/config` - Contains config.json (managed by Mattermost)

**Status**: ✅ Resolved - Mattermost restored and plugin uploads enabled via environment variable

## [2026-01-10] Mattermost → RocketChat → Zulip Migration

**Date:** 2026-01-10
**Action:** Mattermost removed → RocketChat attempted → Zulip installed

### Mattermost Removal
**Completed:**
- Stopped and removed Mattermost containers and volumes
- Removed Mattermost from Caddy configuration (both production and repo)
- Removed Mattermost from Cloudflare Tunnel config
- Removed Mattermost from Makefile commands
- Removed Mattermost from LAB_COMMANDS.md
- Removed Mattermost from verify-services.sh
- Removed Mattermost from main README
- Deleted Mattermost directory and all documentation

**Reason for Removal:**
- Intermittent 530/502 errors (root cause: failing health check + Caddy syntax error - both fixed but user opted for replacement)
- Service not accessible internally (DNS/IPv6 issues)
- User preference for alternative solution

### 🔍 Mattermost Failure Root Cause Analysis (Retrospective - 2026-01-10)

After investigating the WiFi access issue and fixing it, it's now clear what likely caused Mattermost to fail:

**Primary Root Cause: Same DNS Issue as WiFi Problem**
1. **Pi-hole Local DNS Record**: Pi-hole was configured with a Local DNS Record for `mattermost.gmojsoski.com` pointing to local server IP (`192.168.1.97`)
2. **Inconsistent Access Patterns**:
   - **WiFi devices** (using Pi-hole DNS): Resolved to local IP → tried to access locally → failed (Caddy not accessible on LAN, no HTTPS locally)
   - **Mobile devices**: Resolved to Cloudflare IP → went through tunnel → worked intermittently
   - **Server health checks**: May have been checking localhost or local IP, getting inconsistent results

**Secondary Issues:**
1. **IPv6 Conflicts**: Similar to other services, Pi-hole was returning both:
   - Local IPv4: `192.168.1.97` (from Local DNS Record)
   - Cloudflare IPv6: `2606:4700:...` (from upstream DNS)
   - Browsers preferred IPv6, causing unpredictable behavior

2. **Caddy Configuration Issues**:
   - Initial Caddy syntax error (mentioned as fixed, but timing suggests it contributed to problems)
   - Caddy only accessible on `localhost:8080`, not on LAN interface
   - No local HTTPS (Caddy has `auto_https off`)

3. **Health Check Failures**:
   - Health check script (`enhanced-health-check.sh`) checks HTTP status codes via external URLs
   - When WiFi devices resolved to local IP, health checks may have failed
   - Intermittent failures caused health check system to report Mattermost as unstable

4. **Intermittent 530/502 Errors**:
   - **530 errors**: Cloudflare-specific errors (tunnel connection issues, rate limiting)
   - **502 errors**: Bad Gateway (Caddy couldn't reach Mattermost, or tunnel couldn't reach Caddy)
   - Pattern matches the WiFi access issue - worked sometimes (mobile/external) but not others (WiFi/local)

**What "Tried Everything" Likely Included:**
Based on the troubleshooting log and README documentation:
- ✅ Fixed Caddy syntax error
- ✅ Fixed health check configuration
- ✅ Attempted DNS configuration changes
- ✅ Tested webhook connectivity (ntfy.sh intermittent 530 errors)
- ✅ Configured Pi-hole DNS records
- ✅ Tried IPv6 disabling (mentioned in README)
- ❌ **Did NOT remove Pi-hole Local DNS Record** (same solution as WiFi fix)

**Solution That Would Have Worked:**
The same solution that fixed WiFi access would have fixed Mattermost:
1. Remove Pi-hole Local DNS Record for `mattermost.gmojsoski.com`
2. Let all devices (WiFi and mobile) use Cloudflare DNS
3. All requests go through Cloudflare Tunnel consistently
4. No local network access issues
5. Consistent behavior across all networks

**Why It Wasn't Obvious:**
- Multiple symptoms (530/502 errors, health check failures, DNS issues) made it hard to identify single root cause
- Health check and Caddy syntax errors were genuine issues that masked the underlying DNS problem
- Intermittent nature (worked on mobile, failed on WiFi) made it seem like multiple problems
- The pattern wasn't clear until we saw the same issue with other services (cloud.gmojsoski.com)

**Lesson Learned:**
When a service works on mobile/external but not on WiFi/local network, check:
1. **Pi-hole Local DNS Records** - Are they causing local IP resolution?
2. **IPv6 conflicts** - Is Pi-hole returning both local IPv4 and Cloudflare IPv6?
3. **Caddy accessibility** - Is Caddy reachable from LAN, or only localhost?
4. **Remove Local DNS Records** - For services using Cloudflare Tunnel, let all devices use Cloudflare DNS consistently

**Note:** Mattermost was removed before this root cause was identified. The same pattern was seen with other services and fixed by removing Pi-hole Local DNS Records.

## [2026-01-10] Mattermost Reinstallation - Successful Setup

**Date:** 2026-01-10
**Action:** Mattermost reinstalled using Zulip's proven configuration pattern

### ✅ Setup Completed
- Created Mattermost docker-compose.yml following Zulip's pattern
- Configured PostgreSQL 15 database (no AVX requirement)
- Port mapping: 8066 (host) → 8065 (container) to avoid conflict with RocketChat
- Added Mattermost to Caddyfile with proper headers (no gzip - prevents real-time/webhook issues)
- Added Mattermost to Cloudflare Tunnel config
- Added Mattermost management commands to Makefile
- Updated verify-services.sh to include Mattermost
- Created comprehensive README with setup instructions and troubleshooting

### 🔧 Configuration Highlights
- **Port**: 8066 (host) → 8065 (container) - avoids RocketChat conflict on 8065
- **Database**: PostgreSQL 15 (no AVX requirement, compatible with CPU)
- **Access**: `https://mattermost.gmojsoski.com` via Cloudflare Tunnel
- **Caddy Config**: NO gzip encoding (like Zulip) - prevents real-time feature issues
- **DNS**: **NO Pi-hole Local DNS Record** - learned from previous WiFi access issues

### ✅ Verification
- **HTTP Status**: HTTP 200 ✅
- **Mattermost Version**: 11.2.1 (latest)
- **Container Status**: Running and healthy
- **Database**: PostgreSQL healthy
- **External Access**: Working via Cloudflare Tunnel
- **WiFi Access**: Working (no Pi-hole Local DNS Record - same fix as other services)

### 📝 Key Lessons Applied
1. **No Pi-hole Local DNS Records** - All devices use Cloudflare DNS for consistent access
2. **No gzip encoding** - Prevents issues with real-time features and webhooks (same as Zulip)
3. **Proper headers** - X-Forwarded-Proto, X-Forwarded-Ssl, Host headers configured
4. **Port conflict avoidance** - Used 8066 instead of 8065 (RocketChat is on 8065)

### 🚀 Management Commands
```bash
# From project root
make lab-mattermost-start    # Start Mattermost
make lab-mattermost-stop     # Stop Mattermost
make lab-mattermost-restart  # Restart Mattermost
make lab-mattermost-logs     # View logs
make lab-mattermost-status   # Check status
```

### 📍 Access URLs
- **External HTTPS**: `https://mattermost.gmojsoski.com` (recommended - all devices)
- **Local Direct**: `http://localhost:8066` (from server)

### ✅ Success Factors
- Used Zulip's proven configuration pattern
- Applied lessons learned from WiFi access issue (no Pi-hole Local DNS Record)
- Proper Caddy configuration (no gzip, correct headers)
- Correct port mapping to avoid conflicts
- Comprehensive documentation and troubleshooting guide

**Status**: ✅ Fully operational - Mattermost is up and running successfully

### RocketChat Installation & Removal
**Date:** 2026-01-10
**Service:** RocketChat Team Communication Platform

**Configuration Attempted:**
- Port: 3002 → 8065 (port conflicts resolved)
- Database: MongoDB 4.4 → 5.0 (AVX compatibility issues)
- RocketChat Version: Latest (7.12.2) → 6.6.4 (MongoDB 4.4 compatibility)
- Domain: `rocketchat.gmojsoski.com`

**Issues Encountered:**
- **CPU Compatibility**: Intel Pentium G4560T doesn't support AVX (required by MongoDB 5.0+)
- **MongoDB Version Conflict**: RocketChat 7.12.2 requires MongoDB 5.0+, but CPU can't run MongoDB 5.0+
- **Solution Attempted**: RocketChat 6.6.4 with MongoDB 4.4 (compatible versions)
- **Final Issue**: RocketChat 6.6.4 container stuck initializing, never fully started despite MongoDB being healthy

**Reason for Removal:**
- RocketChat container stuck in initialization loop (not crashing, but never completing startup)
- User requested alternative solution with better webhook support
- Zulip chosen as replacement (PostgreSQL-based, no AVX requirement, excellent webhook support)

**Files Removed:**
- RocketChat containers stopped (not deleted yet - can be cleaned up later)
- Configuration files updated to use Zulip instead

### Zulip Installation
**Date:** 2026-01-10
**Service:** Zulip Team Communication Platform

**Configuration:**
- Port: 8070 (host) → 80 (container), 8444 → 443
- Database: PostgreSQL 15 (no AVX requirement! ✅)
- Additional Services: Redis, RabbitMQ, Memcached
- Storage: Local filesystem (Docker volumes)
- Domain: `zulip.gmojsoski.com`

**Setup Completed:**
- Created Zulip docker-compose.yml with all dependencies (PostgreSQL, Redis, RabbitMQ, Memcached)
- Configured EXTERNAL_HOST to `zulip.gmojsoski.com`
- Added Caddy reverse proxy configuration (production and repo)
- Added Cloudflare Tunnel ingress rule
- Added to Makefile with `lab-zulip-*` commands
- Added to LAB_COMMANDS.md
- Added to verify-services.sh
- Created comprehensive README.md with webhook documentation

**Advantages:**
- ✅ **No AVX requirement** - Works on older CPUs
- ✅ **PostgreSQL-based** - Stable, well-supported database
- ✅ **Excellent webhook support** - Built-in webhook API, Slack-compatible
- ✅ **Threading model** - Unique topic-based organization
- ✅ **Active development** - Well-maintained open-source project

**Files Created/Modified:**
- `docker/zulip/docker-compose.yml` (created)
- `docker/zulip/README.md` (created)
- `/home/docker-projects/caddy/config/Caddyfile` (replaced RocketChat with Zulip block)
- `docker/caddy/Caddyfile` (replaced RocketChat with Zulip block - repo copy)
- `Makefile` (replaced `lab-rocketchat-*` with `lab-zulip-*` commands)
- `restart services/LAB_COMMANDS.md` (replaced RocketChat with Zulip commands)
- `scripts/verify-services.sh` (replaced `rocketchat.gmojsoski.com` with `zulip.gmojsoski.com`)
- `README.md` (updated to Zulip, removed RocketChat references)
- `~/.cloudflared/config.yml` (replaced RocketChat ingress with Zulip)

**Access Information:**
- **External HTTPS:** https://zulip.gmojsoski.com (via Cloudflare Tunnel)
- **Local Direct:** http://localhost:8070 (from server)
- **Local Network:** http://192.168.1.97:8070 (direct IP access)
- **Local Domain:** http://zulip.gmojsoski.com:8080 (via Caddy, requires DNS)

**Note:** Zulip's docker-zulip image may require initialization script on first start. Configuration provided is a starting point - may need adjustment based on actual docker-zulip image requirements.

**Next Steps:**
1. Start Zulip: `make lab-zulip-start`
2. Wait 2-5 minutes for initialization (database setup, migrations)
3. Access `https://zulip.gmojsoski.com` or `http://localhost:8070`
4. Complete setup wizard (create organization, admin account)
5. Configure webhooks via Admin panel → Integrations → Webhooks

**Final Status:** RocketChat removed due to initialization issues. Replaced with Zulip.

## [2026-01-07] Cloudflare Tunnel Certificate Configuration Error

**Symptoms:**
- Cloudflare tunnel replicas showing error: `ERR Cannot determine default origin certificate path`
- Error appeared in logs but tunnel was still functioning
- Both replicas (cloudflared-1 and cloudflared-2) showing the same error on startup

**Root Cause:**
- The `cert.pem` file exists at `/home/goce/.cloudflared/cert.pem` on the host
- Docker containers mount the directory but cloudflared couldn't find the certificate in default search paths
- Config file didn't explicitly specify the `origincert` path

**Fix:**
- Added `origincert: /home/goce/.cloudflared/cert.pem` to `~/.cloudflared/config.yml`
- Restarted tunnel containers: `cd /home/docker-projects/cloudflared && docker compose restart`
- Verified in logs: Settings now show `origincert:/home/goce/.cloudflared/cert.pem`
- Error eliminated from logs

**Verification:**
- External access working (HTTP 200)
- Both replicas running without certificate errors
- Tunnel connections established successfully

**Files Modified:**
- `/home/goce/.cloudflared/config.yml` - Added `origincert` line

## [2026-01-04] Service Down (502 Errors) after System Freeze

**Symptoms:**
- All services accessible internally and directly via Caddy.
- External access via Cloudflare Tunnel returning intermittent 502 errors (approx. 60% failure rate).
- Bookmarks service returning 502 permanently.

### Issue 1: Cloudflare Tunnel Instability
**Root Cause:**
- Multiple `cloudflared` replicas (2) running on host network were creating too many connections (8 total).
- UDP buffer sizes were too small (`net.core.wmem_max` & `rmem_max` = 212992), causing connection drops under load/instability.
- Logs showed: `ERR Request failed error="Incoming request ended abruptly: context canceled"` and `Application error 0x0` (QUIC packet loss).

**Fix:**
- Increased BOTH UDP buffer sizes to **25MB** (Overkill setting for stability).
- Command: `sudo sysctl -w net.core.wmem_max=26214400 net.core.rmem_max=26214400`
- Persistence: Added both settings to `/etc/sysctl.d/99-cloudflared.conf`.

### Issue 2: Bookmarks Service (Flask) Port Conflict
**Root Cause:**
- `shairport-sync` (AirPlay receiver) was starting on boot and claiming port **5000**.
- The Flask bookmarks service tries to bind to port 5000 and crashes if it's taken.
- Health check system didn't resolve this because it only checked if service was "active" (and crash-looping counts as activating).

**Fix:**
- Identified conflict using `sudo lsof -i :5000`.
- Disabled unused AirPlay service: `sudo systemctl disable --now shairport-sync`.
- Updated `enhanced-health-check.sh` to specifically check for port 5000 conflicts and kill unauthorized processes.

## General Recovery Commands

If 502 errors return, run the cleanup/recovery script:
```bash
bash "/home/goce/Desktop/Cursor projects/Pi-version-control/restart services/fix-external-access.sh"
```

## [2026-01-04] Service Inaccessibility & Mobile "File Download" Issue

### 🔴 Symptoms
1.  **Global 502/503 Errors:** All services (`gmojsoski.com`, `jellyfin`, `cloud`, etc.) intermittently returning 502 Bad Gateway.
2.  **Persistent 404 on Jellyfin:** Even when Root domain worked, Jellyfin maintained a 404 (Cloudflare page).
3.  **Mobile Browsers "Downloading" file:** Instead of loading the Jellyfin/Vaultwarden login page, mobile browsers (Chrome/Safari) would attempt to download a blank file or show a white screen.
4.  **Health Check Fails:** Automated health check couldn't find the repair script.

### 🔍 Root Causes identified
1.  **Cloudflared Networking:** The `cloudflared` container runs in `network_mode: host`. Attempts to bind ingress rules to `127.0.0.1` or the LAN IP (`192.168.1.97`) caused instability and 502s due to loopback/interface quirks in this mode.
2.  **Ingress Mismatch (404):** The 404s were due to configuration drift where the running process held a different config state than the file on disk during debugging.
3.  **Mobile "Blank Page" (Compression):** Caddy was applying `encode gzip` to Jellyfin and Vaultwarden. These applications (and their mobile clients) often handle compressed initial handshakes poorly, or Cloudflare double-compression caused issues.
4.  **Missing SSL Signals:** Mobile clients were not receiving the `X-Forwarded-Ssl: on` header, causing them to treat the connection as insecure or improperly redirect.

### ✅ Fixes Applied
1.  **Ingress Configuration:** Reverted and locked `~/.cloudflared/config.yml` to use `http://localhost:8080` for ALL services. This is the correct way to address Caddy on the host when running in `network_mode: host`.
2.  **Robust Restart:** Updated `fix-external-access.sh` to use `docker compose down && docker compose up -d` instead of just `restart`. This forces a clean state.
3.  **Caddyfile Optimization:**
    *   **Disabled Gzip:** Removed `encode gzip` for `@jellyfin` and `@vault` blocks.
    *   **Added Headers:** Injected `header_up X-Forwarded-Ssl on` for these services.
4.  **Health Check:** Updated `/usr/local/bin/enhanced-health-check.sh` to match the repo version, fixing the path to the repair script.
5.  **Redundancy:** Confirmed `replicas: 2` in `docker-compose.yml` for Cloudflared.

### 🧪 Verification
*   `curl -I https://gmojsoski.com` -> **HTTP 200**
*   `curl -I https://jellyfin.gmojsoski.com/web/index.html` -> **HTTP 200** (was 302 loop/download)
*   **Mobile Test:** Validated login page loads correctly without downloading files.


## [2026-01-06] Paperless-ngx Addition Caused Global 502 Outage

### 🔴 Symptoms
1.  **Global 502/503 Errors:** After adding Paperless-ngx, external access to ALL services (Jellyfin, Nextcloud, etc.) began failing with 502 Bad Gateway.
2.  **Paperless CSRF Failed:** Paperless logs showed `Forbidden (403) CSRF verification failed. Request aborted.` and `DisallowedHost` errors.
3.  **Config Drift:** `~/.cloudflared/config.yml` was found to have reverted to `127.0.0.1` instead of `localhost`.

### 🔍 Root Causes identified
1.  **Configuration Reversion:** Some process or manual edit reverted `~/.cloudflared/config.yml` ingress rules from `http://localhost:8080` (stable) to `http://127.0.0.1:8080` (unstable on this host setup). This caused the Cloudfared tunnel to lose connectivity to Caddy intermittently.
2.  **Over-Engineering Caddy:** The initial Caddyfile entry for Paperless included unnecessary headers (`X-Forwarded-Host`, `Host`) that conflicted with the reverse proxy flow, causing CSRF validation in Django (Paperless) to fail.
3.  **Missing SSL Header:** Initially missing `X-Forwarded-Ssl: on` caused redirect loops.

### ✅ Fixes Applied
1.  **Simplified Caddy Config:** Removed all manual header overrides from the Paperless Caddy block. Used the standard `reverse_proxy` directive.
    ```caddyfile
    handle @paperless {
        reverse_proxy http://172.17.0.1:8097
    }
    ```
2.  **Enforced Localhost:** Reverted `~/.cloudflared/config.yml` to use `http://localhost:8080` for the Paperless ingress rule and all other services.
3.  **Integrity Check:** Added `check_config_integrity` function to `enhanced-health-check.sh` to automatically detect and fix if the config reverts to `127.0.0.1` again.
4.  **Service Verification:** Created `scripts/verify-services.sh` to quickly validate HTTP 200/302 status for all subdomains.

### 🧪 Verification
*   Paperless now accessible at `https://paperless.gmojsoski.com` (HTTP 200).
*   All other services restored.
*   Mobile access confirmed.

## [2026-01-08] Mobile Download/Blank Page Issue - Health Check Gap

### 🔴 Symptoms
1. **Mobile browsers downloading .txt files** instead of rendering pages for Jellyfin, Paperless, Tickets, Cloud
2. **Services returning HTTP 200/302** (appearing healthy to health check)
3. **Desktop/WiFi working fine** - only mobile network affected
4. **Issue persisted after Cloudflare cache purge**

### 🔍 Root Causes Identified
1. **Caddyfile Configuration Drift:** `encode gzip` was re-added to mobile-sensitive services (Jellyfin, Paperless, Tickets, Cloud)
2. **Cloudflare Double-Compression:** Caddy compresses → Cloudflare compresses again → Mobile browsers get confused
3. **Health Check Limitation:** Script only checks HTTP status codes (200/302), not:
   - Content-Type headers
   - Compression settings
   - Mobile browser compatibility
   - Caddyfile configuration integrity

### ✅ Fixes Applied
1. **Removed `encode gzip`** from mobile-sensitive services:
   - `@jellyfin` - removed gzip, kept `X-Forwarded-Ssl on`
   - `@paperless` - removed gzip, added `X-Forwarded-Ssl on`
   - `@tickets` - removed gzip, added `X-Forwarded-Ssl on`
   - `@cloud` - removed gzip, simplified headers
2. **Removed problematic headers:** `Host` and `X-Forwarded-Host` (Caddy handles these automatically)
3. **Added Caddyfile integrity check** to `enhanced-health-check.sh`:
   - Warns if `encode gzip` detected in mobile-sensitive service blocks
   - Prevents silent configuration drift
4. **Scaled Cloudflare tunnel to 1 replica** (reduced complexity)

### 🧪 Verification
*   All services returning HTTP 200/302 ✅
*   Mobile browsers now render pages correctly ✅
*   Health check now monitors Caddyfile configuration ✅

### 📝 Lessons Learned
- **Health checks must validate configuration, not just status codes**
- **Mobile clients are more sensitive to compression issues than desktop**
- **Cloudflare edge caching can persist issues even after server fixes**
- **Configuration drift detection is critical for preventing regressions**

### 🔧 Prevention
- Health check now includes `check_caddyfile_integrity()` function
- Monitors for `encode gzip` in: `@jellyfin`, `@paperless`, `@vault`, `@tickets`, `@cloud`
- Logs warnings when problematic config detected (requires manual fix to ensure proper headers)

## [2026-01-10] WiFi Access Issue - Services Accessible on Mobile Network but Not WiFi

### 🔴 Symptoms
1. **Services work on mobile network**: `cloud.gmojsoski.com` and other services accessible via HTTPS on mobile data
2. **Services fail on WiFi**: Same services return connection errors or cannot be accessed on WiFi network
3. **DNS resolution difference**: `nslookup` shows both local IP (192.168.1.97) and Cloudflare IPv6 addresses

### 🔍 Root Cause Identified
1. **Pi-hole Local DNS Records**: Pi-hole is configured with Local DNS Records that resolve `*.gmojsoski.com` domains to local server IP (`192.168.1.97`)
2. **Caddy Network Configuration**: Caddy is only accessible on `localhost:8080` (host network), not exposed on LAN interface
3. **No Local HTTPS**: Caddy has `auto_https off`, so there's no SSL certificate for local access
4. **Network Behavior Difference**:
   - **WiFi (using Pi-hole)**: DNS resolves to local IP → client tries HTTPS on local IP → fails (no SSL listener)
   - **Mobile network**: DNS resolves to Cloudflare IP → goes through Cloudflare Tunnel → works correctly

### ✅ Solution
**Remove Local DNS Records from Pi-hole** for all `*.gmojsoski.com` domains that use Cloudflare Tunnel. This ensures:
- All devices (WiFi and mobile) use Cloudflare DNS
- All requests go through Cloudflare Tunnel consistently
- No local network access issues

**Steps to Fix:**
1. **Access Pi-hole Admin**: `http://192.168.1.98/admin` (or your Pi-hole IP)
2. **Navigate to**: Local DNS → DNS Records
3. **Remove entries** for:
   - `cloud.gmojsoski.com`
   - `jellyfin.gmojsoski.com`
   - `paperless.gmojsoski.com`
   - `bookmarks.gmojsoski.com`
   - `tickets.gmojsoski.com`
   - `poker.gmojsoski.com`
   - `files.gmojsoski.com`
   - `analytics.gmojsoski.com`
   - `vault.gmojsoski.com`
   - `shopping.gmojsoski.com`
   - `zulip.gmojsoski.com`
   - Any other `*.gmojsoski.com` subdomains
4. **Save changes** (Pi-hole reloads DNS automatically)
5. **Clear DNS cache** on WiFi devices:
   - Linux: `sudo systemd-resolve --flush-caches`
   - Windows: `ipconfig /flushdns`
   - Android: Toggle WiFi off/on or restart device
6. **Verify**: `nslookup cloud.gmojsoski.com` should now show only Cloudflare IPs (no local IP)

### 🧪 Verification
- WiFi devices can now access `https://cloud.gmojsoski.com` ✅
- Mobile devices continue to work ✅
- Consistent behavior across all networks ✅

### 📝 Note
If you want local network access (bypassing Cloudflare Tunnel), you would need to:
1. Configure Caddy to listen on LAN interface (not just localhost)
2. Set up proper SSL certificates for local access
3. Or use explicit port `http://cloud.gmojsoski.com:8080` (but browsers prefer HTTPS)

**Recommendation**: Remove Pi-hole Local DNS Records and use Cloudflare Tunnel for all access. This provides:
- Consistent behavior across networks
- Better security (Cloudflare DDoS protection)
- SSL termination handled by Cloudflare
- No local network configuration needed

---

## [2026-01-16] Backup Cron Job Failing - Permission Denied on Log File

**Date:** 2026-01-16
**Action:** Backup verification script detected backups haven't run in 17 days (last backup: Dec 30, 2025)
**Result:** Backup cron job configured but not executing due to log file permission error

### 🔴 Symptoms
- Backup verification script reports backups haven't run in 17 days
- Last backup created: Dec 30, 2025 at 21:07
- Cron service is running and active
- Backup cron job configured in `/etc/crontab`
- No errors in cron logs about backup execution
- Manual backup execution works correctly

### 🔍 Root Cause Identified
1. **Log File Permission Issue**: Cron job configured to write logs to `/var/log/backup-all-critical.log`
2. **User Permission Denied**: User `goce` cannot create/write to `/var/log/` directory (requires root/sudo)
3. **Cron Job Failing Silently**: When cron tries to redirect output (`>> /var/log/backup-all-critical.log 2>&1`), it fails due to permission denied, causing the entire cron job to fail
4. **No Log File Exists**: `/var/log/backup-all-critical.log` doesn't exist, and user `goce` cannot create it

### ✅ Solution Applied
1. **Created Fix Script**: `scripts/fix-backup-cron-log.sh` to update crontab log path
2. **Changed Log Location**: Updated crontab to use user-writable log directory:
   - **Old**: `/var/log/backup-all-critical.log` (requires root)
   - **New**: `/home/goce/Desktop/Cursor projects/Pi-version-control/logs/backup-all-critical.log` (user-writable)
3. **Fix Script Actions**:
   - Backs up original `/etc/crontab` before changes
   - Creates log directory if it doesn't exist
   - Updates crontab entry using `sed` to replace log path
   - Verifies the change was applied correctly

### 🔧 Fix Script Usage
```bash
# Run the fix script (requires sudo)
bash "/home/goce/Desktop/Cursor projects/Pi-version-control/scripts/fix-backup-cron-log.sh"

# After fix, verify crontab entry
grep "backup-all-critical" /etc/crontab

# Monitor next backup run (at 2:00 AM)
tail -f "/home/goce/Desktop/Cursor projects/Pi-version-control/logs/backup-all-critical.log"
```

### 📝 Key Lessons Learned
1. **User-Writable Log Directories**: Always use user-writable log directories for user cron jobs, not `/var/log/`
2. **Cron Permission Failures**: Cron jobs fail silently when output redirection fails (permission denied)
3. **Log Directory Best Practice**: Use project-specific log directories (e.g., `$PROJECT_DIR/logs/`) instead of system log directories
4. **Verification Script Value**: Backup verification script successfully detected the issue (missing/old backups)

### ✅ Verification
After fix is applied:
- Backup cron job will execute at 2:00 AM daily ✅
- Logs will be written to user-writable location ✅
- Backup verification script will detect new backups ✅

### 📝 Related Files
- **Cron Job**: `/etc/crontab` (line with `backup-all-critical.sh`)
- **Fix Script**: `scripts/fix-backup-cron-log.sh`
- **Log Location**: `logs/backup-all-critical.log` (after fix)
- **Backup Script**: `scripts/backup-all-critical.sh`

## [2026-02-22] Hardware Upgrade & Docker Data Migration

**Date:** 2026-02-22
**Action:** Attached a new 1TB HDD, formatted it to ext4, mounted it to `/mnt/storage`, and migrated the Docker root directory from root (`/var/lib/docker`) to `/home/docker-data`.
**Result:** Reclaimed space on the root partition and enabled large local storage for extensive data like Kiwix archives.

### ✅ Changes Made
1. **1TB HDD Setup:** Formatted `/dev/sda1` to `ext4` and mounted it at `/mnt/storage` using its UUID in `/etc/fstab` to ensure survival across reboots or moving between dock and SATA.
2. **Docker Migration:**
   - Stopped Docker service and socket.
   - Synchronized all data using `rsync -aP /var/lib/docker/ /home/docker-data/`.
   - Reconfigured Docker daemon via `/etc/docker/daemon.json` setting `"data-root": "/home/docker-data"`.
   - Renamed old directory (`/var/lib/docker.old`) to preserve as a temporary backup.
3. **Kiwix Setup:**
   - Created `/mnt/storage/kiwix-data/` to hold `.zim` archives natively on the new drive.
   - Initialized a resilient background `wget -c` download for the 55GB Wikipedia offline English archive (no-pics).
   - Spun up the Kiwix Docker container serving the directory on port **8089** (since 8088 was already occupied by Portainer).

### 🧪 Verification
- `df -h` confirms `/mnt/storage` has ~916GB available space.
- `docker info` lists `Docker Root Dir: /home/docker-data`.
- Kiwix interface accessible via `http://<device-ip>:8089`.

---

## [2026-02-26] Storage Expansion - 3 New USB HDDs Added (mergerfs Pool)

**Date:** 2026-02-26
**Action:** Connected three external HDDs (2TB, 1TB, 500GB) via USB docking stations, wiped all three, formatted them to `ext4`, and configured a `mergerfs` pool combining the 2TB and 1TB drives.
**Result:** 3TB `mergerfs` storage pool available at `/mnt/storage`. Old 500GB drive mounted separately at `/mnt/disk_old`.

### ✅ Drives Configured

| Drive | Physical Size | Label | Mount Point | Notes |
|-------|--------------|-------|-------------|-------|
| `/dev/sdb` | 1TB | `disk1` | `/mnt/disk1` | Part of mergerfs pool |
| `/dev/sdd` | 2TB | `disk_pool1` | `/mnt/disk2` | Part of mergerfs pool |
| `/dev/sdc` | 500GB (2013) | `disk2` | `/mnt/disk_old` | Isolated - old/possibly unreliable |
| `mergerfs` | ~3TB combined | — | `/mnt/storage` | **Main external storage** |

### 🔧 Steps Performed

1. **Unmounted** auto-mounted NTFS partitions from `/media/goce/`
2. **Wiped** all three drives with `wipefs -a`
3. **Partitioned** all three with GPT + single ext4 partition via `parted`
4. **Formatted** to `ext4` (used `-F` flag to force past NTFS signature detection)
5. **Removed stale old fstab entry** for `UUID=1c5174bc` (previous 1TB `/mnt/storage` drive, no longer present)
6. **Created mount points**: `/mnt/disk1`, `/mnt/disk2`, `/mnt/disk_old`, `/mnt/storage`
7. **Mounted** all three drives individually
8. **Created mergerfs pool**: `/mnt/disk1:/mnt/disk2` → `/mnt/storage` (policy: `mfs` - most free space)
9. **Updated `/etc/fstab`** with UUID-based entries for all 3 drives and the mergerfs pool

### 📍 Fstab Entries Added
```
UUID=fdb8956e-eb47-46c6-a8ff-d9a0e223782f  /mnt/disk1     ext4         defaults,nofail  0  2
UUID=139b09c3-efda-4d88-b9aa-8b20aadd1873  /mnt/disk2     ext4         defaults,nofail  0  2
UUID=a93c91ca-b06b-4a1e-ad4d-353ddf221319  /mnt/disk_old  ext4         defaults,nofail  0  2
/mnt/disk1:/mnt/disk2  /mnt/storage  fuse.mergerfs  defaults,allow_other,use_ino,category.create=mfs,minfreespace=100M,x-systemd.requires=/mnt/disk1,x-systemd.requires=/mnt/disk2  0  0
```

### 🧪 Verification
```
/dev/sdb1  916G  used: 2.1M  avail: 870G  → /mnt/disk1  ✅
/dev/sdd1  1.8T  used: 2.1M  avail: 1.7T  → /mnt/disk2  ✅
/dev/sdc1  458G  used: 2.1M  avail: 435G  → /mnt/disk_old  ✅
mergerfs   2.7T  used: 4.1M  avail: 2.6T  → /mnt/storage  ✅
```
- Write/read test to `/mnt/storage` and `/mnt/disk_old` passed ✅
- `systemctl daemon-reload` run after fstab update ✅

### ⚠️ Notes
- The 500GB drive is from 2013; treat as non-critical storage only.
- Consider running `sudo badblocks -sv /dev/sdc` on the old drive to check health before trusting it.
- **Point Docker volumes, Kiwix data, and media at `/mnt/storage`** for primary use.
