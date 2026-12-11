# Every site was up, and 29 containers couldn't reach the internet

**Angle:** Plugging in a UPS meant one reboot. Docker started the containers a moment before the host had its DHCP nameservers, so 29 of 33 containers came up with no working DNS, and stayed that way. Every public site still loaded and the health check was green; only Uptime Kuma, all red with ENOTFOUND, gave it away.

**Story beats:**
- Symptom: every Kuma monitor red, but the sites open fine from the phone. Inbound traffic through the tunnel needs no DNS, so "is it up?" checks all pass
- Host resolves fine, a fresh busybox container on the same network resolves fine, Kuma gets SERVFAIL from 127.0.0.11
- The tell, in the container's own resolv.conf: `Used default nameservers`, `ExtServers: [host(127.0.0.1) host(::1)]`. Docker snapshotted an empty host resolv.conf at boot and never refreshes it until the container restarts
- docker.service already waited for network-online.target; "network online" is not "DNS configured"
- What was quietly broken: calendar sync, RSS feeds, link archiving, outgoing mail, update checks
- Fix: pin `"dns"` in daemon.json (Pi-hole + 1.1.1.1 fallback), validate with `dockerd --validate`, restart dockerd with live-restore so nothing drops, restart data stores then apps
- Lessons: an outside-in health check can't see outbound failures; a monitor that resolves names from inside a container caught it; the first reboot after a hardware change is when boot races show up

**Evidence:** lemongrab log 2026-12-10 ("Containers had no DNS after reboot; Docker daemon DNS pinned"); commit 7e8bb1f.

**Public check:** Fine to share; LAN IPs (192.168.1.x) can be generalized.

**Outline:**
1. Green health checks, red Kuma
2. Host resolves, fresh container resolves, Kuma doesn't
3. The tell: `Used default nameservers` in the container's resolv.conf
4. Why network-online wasn't enough, and what was quietly broken
5. The fix: pinned daemon DNS, validate, live-restore, restart order
6. Outside-in checks can't see outbound failures

**Effort:** post (1000+ words)

**Priority:** next

**Publish with:** the other one of `2026-12-10-ups-vendor-app-vs-nut` / `2026-12-10-reboot-left-29-containers-without-dns`, in the same push, December 2026. The UPS draft links to the DNS post. Drafts: portfolio_v2 `blog/drafts/ups-app-not-allowed-to-shut-down-server.md` and `blog/drafts/docker-containers-no-dns-after-reboot.md`.

**Published:**
