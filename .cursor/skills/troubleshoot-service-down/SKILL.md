---
name: troubleshoot-service-down
description: Diagnose and recover from homelab service outages — 502/404 errors, unreachable subdomains, Cloudflare tunnel issues, Caddy or Docker failures. Use when the user says "X is down", "subdomain returns 502", "tunnel not routing", "service unreachable", "site not loading externally", or otherwise reports a homelab service failure.
---

# Troubleshoot Service Down

Systematic diagnostic flow for homelab outages. Stay surgical: only touch the broken service. Do NOT modify unrelated services, the Caddy globals, or read-only infrastructure scripts (see governance rule).

## Surgical rule (MANDATORY)

- When troubleshooting "Service A", you are FORBIDDEN from editing the configuration of "Service B".
- Read-only: `scripts/enhanced-health-check.sh`, `"restart services/fix-external-access.sh"`, `scripts/backup-retention-helper.sh`, `systemd/*.service`, `systemd/*.timer`.
- If a global change seems necessary (Caddy globals, tunnel ID), STOP and ASK the user.

## Diagnostic flow

Copy this checklist:

```
- [ ] 1. Run safety-net: ./scripts/verify-services.sh
- [ ] 2. Check prior incidents: search docs/reference/troubleshooting-log.md
- [ ] 3. Check Docker daemon + container state
- [ ] 4. Check Caddy specifically (most outages are here or tunnel)
- [ ] 5. Check Cloudflare Tunnel
- [ ] 6. If service-specific: check that one container's logs
- [ ] 7. Apply minimum-scope fix
- [ ] 8. Re-run verify-services.sh
- [ ] 9. Log to docs/reference/troubleshooting-log.md if non-standard
```

## 1. Safety net first

```bash
./scripts/verify-services.sh
```

This reveals which subdomains are down and which are healthy. Use this to scope the problem.

## 2. Check prior incidents

Before suggesting a fix, search [the troubleshooting log](../../../docs/reference/troubleshooting-log.md) for the symptom. Many outages have known fixes — do not reinvent them.

```bash
rg -i "<symptom keyword>" docs/reference/troubleshooting-log.md
```

## 3. Docker state

```bash
docker ps                                    # are containers up?
docker ps -a | grep <service>                # has it crashed?
docker logs --tail 100 <container>           # what does it say?
```

If Docker daemon itself is down:
```bash
sudo systemctl status docker
sudo systemctl start docker
```

## 4. Caddy (the choke point)

Caddy is critical — if it's down, ALL subdomains fail.

```bash
docker ps | grep caddy
docker logs --tail 100 caddy
curl -I http://localhost:8080
curl -H "Host: <subdomain>.gmojsoski.com" http://localhost:8080
docker exec caddy caddy validate --config /etc/caddy/Caddyfile
```

Restart only Caddy (NOT a global "restart everything"):
```bash
cd docker/caddy && docker compose restart caddy
```

## 5. Cloudflare Tunnel

If services work locally but external curls fail, the tunnel is the suspect.

cloudflared runs in Docker (`docker/cloudflared`, container `cloudflared-cloudflared-1`, 2 replicas):

```bash
docker ps | grep cloudflared
docker logs --tail 50 cloudflared-cloudflared-1
```

CRITICAL config check: `~/.cloudflared/config.yml` `service:` URL MUST be `http://localhost:8080`. If it has been changed to `127.0.0.1:8080` — that's the bug. Fix it back to `localhost`.

Restart the tunnel:
```bash
cd docker/cloudflared && docker compose restart
```

Wait 1–2 minutes for reconnection.

## 6. Service-specific check

For container-restart-only fixes:
```bash
docker restart <container-name>
```

For systemd services:
```bash
sudo systemctl restart <service-name>
```

Check the service's own logs in `docker/<service>/` for app-level errors before restarting blindly.

## 7. Last-resort recovery scripts

ONLY when multiple services are down (broad outage), and after the above didn't help:

```bash
bash "restart services/fix-all-services.sh"     # comprehensive
bash "restart services/fix-external-access.sh"  # 502/404 broadly
```

These are READ-ONLY in this skill — do not edit them.

## 8. Verification

After any fix:
```bash
./scripts/verify-services.sh
curl -I https://<subdomain>.gmojsoski.com
```

After changing a service's config, verify the URL people actually use (a public booking page, a share link, a file), not just the subdomain root. A login redirect at `/` (Cal, Immich, Paperless...) proves only that the app is up.

## 9. Log it (if non-standard)

If the fix involved anything beyond a clean container restart, log it via the `log-troubleshooting-entry` skill or directly to [the troubleshooting log](../../../docs/reference/troubleshooting-log.md).

## Common fixes (high-confidence)

| Symptom | Likely cause | Fix |
|---|---|---|
| All subdomains 502/404 | Caddy or tunnel down | `docker restart caddy` then check cloudflared |
| Works locally, not externally | Tunnel disconnected | Restart cloudflared, wait 1-2 min |
| Intermittent connection drops | `127.0.0.1:8080` in tunnel config | Change back to `localhost:8080` |
| Mobile streaming broken on Jellyfin | `encode gzip` in Caddy | Remove gzip from that block |
| Service down after reboot | Startup race | `sudo bash scripts/permanent-auto-recovery.sh` |
| Health check / backups silently stopped | `/opt/homelab` on the wrong branch, or a path with a space | `git -C /opt/homelab branch --show-current` (expect `main`); log 2026-09-25 |
| `*.gmojsoski.com` fails on home Wi-Fi only | Pi-hole local DNS (hairpin) | Check the Pi; see `pihole/README.md` |

## Reference

- Full recovery system overview: [MONITORING_AND_RECOVERY.md](../../../docs/concepts/monitoring-and-recovery.md)
- Historical incidents: [troubleshooting-log.md](../../../docs/reference/troubleshooting-log.md)
- Cloudflare-specific: [CLOUDFLARE_MONITORING.md](../../../docs/how-to-guides/cloudflare-monitoring.md)
- Health check status: [HEALTH_CHECK_STATUS.md](../../../docs/reference/health-check-status.md)
