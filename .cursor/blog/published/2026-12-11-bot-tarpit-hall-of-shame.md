# I built a tarpit for scanner bots, and my own tunnel almost freed them

**Angle:** A 150-line stdlib tarpit wastes bots' time behind a Cloudflare Tunnel, but only if you know that cloudflared buffers slow responses unless they look like a live stream.

**Story beats:**
- Bots probe every public subdomain for `/wp-admin`, `/.env`, `/.git` all day (certificate transparency logs hand them the list).
- Built a maze: an endless fake directory listing, one byte every 2 s, plus a public hall of shame ranking the most stubborn bots.
- Worked on the LAN. Through the tunnel the bot got nothing at all: cloudflared held the tiny chunks waiting for a full buffer, so the bot would have gotten a 524 after 100 s.
- Fix: send `Content-Type: text/event-stream`, which cloudflared flushes per chunk. 9 bytes in 20 s came through.
- Bonus gotcha: the local resolver had cached NXDOMAIN for the new subdomain for 30 min.
- Wait for real data before publishing: the leaderboard and total bot-hours wasted are the hook.

**Evidence:** lemongrab log 2026-12-11 (both tarpit entries); commits 3d44b3e, 23cdc75.

**Public check:** the shame page already masks IPs to /16. Leave out LAN IPs and the tunnel name.

**Outline:** (filled in at approval)

**Effort:** (filled in at approval: `TIL` or `post`)

**Priority:** (filled in at approval: `next`, `soon`, `someday`)

**Published:** https://gmojsoski.com/blog/bot-tarpit-hall-of-shame (2026-12-14). Image: `assets/2026-12-14-tarpit-hall-of-shame.png` (portfolio_v2 `public/blog/tarpit-hall-of-shame.png`), the last two rows (owner test visits, MK) cropped out. Monthly recap posts follow, reminder on the 1st via ntfy.
