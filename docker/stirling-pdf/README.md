# Stirling PDF

Stirling PDF is public at `https://stirling.gmojsoski.com` (Cloudflare tunnel + Caddy, since 2026-11-29) and on the LAN at `:8095`. Login is on; uploads over 100 MB only work on the LAN (Cloudflare limit).

## Access

- Login page (on server): `http://localhost:8095/login`
- Login page (LAN devices): `http://<server-ip>:8095/login`

## Storage

Persistent data is stored on the internal 1TB SSD at:

- `/mnt/ssd_1tb/stirling-pdf/config`
- `/mnt/ssd_1tb/stirling-pdf/trainingData`
- `/mnt/ssd_1tb/stirling-pdf/customFiles`
- `/mnt/ssd_1tb/stirling-pdf/logs`
- `/mnt/ssd_1tb/stirling-pdf/pipeline`

## Manage

```bash
cd /home/goce/Desktop/Cursor\ projects/Pi-version-control/docker/stirling-pdf
docker compose up -d
docker compose logs -f
docker compose down
```

## iOS app

Planned wrapper app (home/away switch, Face ID, via LiveContainer): see [ios-app-plan.md](ios-app-plan.md).
