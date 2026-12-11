# Fun build ideas (2026-12-11)

Brainstorm: the craziest legal thing to build with the current setup. Not meant to be useful.

1. **Bot tarpit + hall of shame.** Caddy sends scanners hitting `/wp-admin`, `/.env` etc. into an endless fake-page maze, served a byte at a time. A public page ranks the most stubborn bots (country, time stuck). Real visitors never see it. Needs a new public route: impact summary + owner OK before touching Caddy or the tunnel.
2. **The house's heartbeat.** Every Pi-hole DNS query plays a note or flashes on the old Galaxy A10. Netflix, TikTok and Windows Update each sound different.
3. **Lab Tamagotchi.** A creature on the A10 whose mood follows CPU temp, free disk, UPS battery and last good backup. Failed backups make it sick; after a few days it dies and ntfy sends a funeral notice.
4. **Ten-year photo clock.** The A10 shows an Immich photo from this same day and hour, 1 to 10 years ago. LAN only.

Status 2026-12-11: 1 live (`docker/tarpit/`, shame.gmojsoski.com); 2 and 3 live on the A10 as one main screen (`docker/labscreen/`), dots instead of sound.

Recommendation: the tarpit (cheap to run, actually slows attackers, good blog post).

## More ideas (2026-12-11, evening)

- Shame page: today's catch and bot of the month. **Done 2026-12-11.**
- Weather in a pixel window behind Toshe. **Done 2026-12-11.**
- Toshe reacts to the house (Netflix binge, Windows Update, quiet night) from the heartbeat data.
- Feed Toshe with real work: backups are meals, cleared proposals are treats.
- Toshe's diary: one ntfy line a day summing up lemongrab's day.
