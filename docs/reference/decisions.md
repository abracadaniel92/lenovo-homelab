# Decisions (lemongrab)

Settled choices that shape this homelab, so old ideas don't come back up
without a reason. Each row points to the log entry with the full story
(`troubleshooting-log.md`, search the date). Idea from khuedoan/homelab's
decision records and Stiki's ADR format.

**Reverse if** is what would reopen the decision, stated so it can be checked.
The weekly review (step 4) checks this column. *(proposed)* means the log never
stated one and the owner hasn't confirmed it yet.

**Adding one:** add a row here in the same commit as its log entry. Replacing a
decision: keep the row, set Status to `replaced (date)` and add the new row.

| Decision | Status / log | Why | Not doing | Reverse if |
|---|---|---|---|---|
| Docker Compose on one box, no Kubernetes | decided (long-standing) | One person runs ~30 containers; k8s adds nodes, storage and GitOps to maintain | ArgoCD, Ceph, multi-node | A second always-on node is bought and a service needs to survive lemongrab being down *(proposed)* |
| No SSO | decided, 2026-10-18 | Authelia stack never ran; each app keeps its own login | Authelia, Kanidm, Authentik | Someone outside the family needs accounts on 3+ services *(proposed)* |
| No auto-updater; images pinned, Renovate proposes bumps | decided, 2026-09-25, 2026-12-05 | Watchtower was dead for 6 months and held a root docker socket; `:latest` hid major jumps | Watchtower or any unattended pull | Renovate PRs pile up unreviewed for 30+ days *(proposed)* |
| Postgres majors by hand only; Renovate blocks them | decided, 2026-12-09 | A major jump needs a dump/restore per DB; a merged tag bump would break the DB on its next `up -d` | Renovate PRs for `postgres` / `ghcr.io/immich-app/postgres` majors | A version we run nears end of support (PG 15: Nov 2027), then plan a dump/restore session *(proposed)* |
| Jellyfin held at 10.11 | decided, 2026-09-27 | Bookshelf plugin (65 epubs) targets 10.11; Jellyfin 12 drops non-built-in plugins | Jellyfin 12 | Bookshelf publishes a release with `targetAbi` 12.x (`repo.jellyfin.org/files/plugin/manifest.json`) |
| Old USB HDDs and the mergerfs pool stay unplugged | decided, 2026-06-17 (re-confirmed 2026-09-26) | All three reached end of life; `nofail` hid the loss | `/mnt/storage`, `/mnt/disk*` | Never: replacement storage is new drives, not these *(proposed)* |
| Repo reached through `/opt/homelab` symlink; server tree stays on `main` | decided, 2026-09-25 | A space in the repo path broke every unquoted caller for 8 months | Space-containing paths in units, cron or scripts | The repo moves to a path without a space *(proposed)* |
| Tunnel uses `protocol: http2` | decided, 2026-06-16 | This ISP/router drops long-lived UDP; QUIC caused 9 to 25 tunnel drops a day | QUIC | ISP or router changes, and a QUIC test week shows no drops *(proposed)* |
| Tunnel config: live is the only writer, repo copy mirrored | decided, 2026-12-05 | Two hand-edited copies drifted by 5 hostnames | Editing the repo copy by hand | Never needed: revisit only if tunnel config moves to the Cloudflare dashboard *(proposed)* |
| gmojsoski.com served by Cloudflare Workers; homelab copy is fallback only | decided, 2026-11-06 | Site stays up when the homelab or its uplink is down | Serving the live site from Caddy | Cloudflare Workers free tier limits or pricing change *(proposed)* |
| Docker Hub pulls go through `mirror.gcr.io` | decided, 2026-11-18 | Anonymous Docker Hub limit (100/hour) blocked updates | Docker Hub login on the server | The mirror serves stale or missing tags for an image we use *(proposed)* |
| Portainer and xrdp stay reachable on the LAN | decided, 2026-10-18 | Owner uses both; LAN is family only | Binding to 127.0.0.1 now | Someone outside the family gets LAN or VPN access (bind Portainer to 127.0.0.1, xrdp behind VPN) |
| WireGuard pre-shared keys deferred | pending, 2026-12-03 | Quantum risk is future; owner said "not right now" | Adding PSKs now | A peer is added, or the next yearly crypto review *(proposed)* |
