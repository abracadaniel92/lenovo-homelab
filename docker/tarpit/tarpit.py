#!/usr/bin/env python3
"""Bot tarpit + hall of shame (2026-12-11).

Caddy sends scanner paths (/wp-admin, /.env, ...) here. Every path except "/"
gets an endless fake page full of links deeper into the maze, dripped one
byte every DRIP seconds. "/" is the public hall of shame: the bots that stayed
stuck longest. "/stats.json" feeds the "mission control" panel on
gmojsoski.com (2026-12-15). Stdlib only.

Run:        python3 tarpit.py            (listens on :8080, db in /data)
Self-check: python3 tarpit.py --selftest
"""
import asyncio
import calendar, html, json, os, random, sqlite3, string, sys, time

PORT = int(os.environ.get("PORT", 8080))
DB = os.environ.get("DB", "/data/tarpit.db")
DRIP = float(os.environ.get("DRIP", 2))   # seconds between bytes
MAX_CONN = 300                            # stuck bots at once; extra ones get a plain 404
MAX_SECONDS = 6 * 3600                    # ponytail: hard cap per bot, so nothing lingers forever
KEEP_DAYS = 90
# Host cgroup tree, mounted read-only: one docker-<id>.scope dir per running
# container. Lets the stats count containers without the Docker socket, which
# an attacker-facing container must never get.
CGROUP = os.environ.get("CGROUP", "/host-cgroup")

stuck = 0
db = None


def open_db(path):
    con = sqlite3.connect(path, isolation_level=None)
    con.execute("PRAGMA journal_mode=WAL")
    con.execute("""CREATE TABLE IF NOT EXISTS visits(
        ts REAL, ip TEXT, country TEXT, ua TEXT, path TEXT, seconds REAL, bytes INT)""")
    return con


def mask(ip):
    # Bots are often hacked home routers: never publish a full address.
    if ":" in ip:
        return ":".join(ip.split(":")[:2]) + ":…"
    return ".".join(ip.split(".")[:2]) + ".x.x"


def record(ip, country, ua, path, seconds, nbytes):
    db.execute("INSERT INTO visits VALUES(?,?,?,?,?,?,?)",
               (time.time(), ip, country, ua[:200], path[:200], seconds, nbytes))
    db.execute("DELETE FROM visits WHERE ts < ?", (time.time() - KEEP_DAYS * 86400,))


def shame_page():
    rows = db.execute("""SELECT ip, country, SUM(seconds) s, COUNT(*) n,
                         MAX(ua), MAX(path) FROM visits
                         GROUP BY ip ORDER BY s DESC LIMIT 25""").fetchall()
    total, bots = db.execute("SELECT COALESCE(SUM(seconds),0), COUNT(DISTINCT ip) FROM visits").fetchone()
    e = html.escape  # user agents and paths are attacker-written
    day_n, day_s = db.execute("SELECT COUNT(DISTINCT ip), COALESCE(SUM(seconds),0) FROM visits WHERE ts > ?",
                              (time.time() - 86400,)).fetchone()
    t = time.gmtime()
    month_start = calendar.timegm((t.tm_year, t.tm_mon, 1, 0, 0, 0))
    champ = db.execute("""SELECT ip, country, SUM(seconds) s, MAX(path) FROM visits WHERE ts >= ?
                          GROUP BY ip ORDER BY s DESC LIMIT 1""", (month_start,)).fetchone()
    trophy = (f"&#127942; <strong>Bot of {time.strftime('%B', t)}:</strong> {e(mask(champ[0]))} ({e(champ[1] or '?')}), "
              f"stuck {champ[2]/3600:.1f} h looking for <code>{e(champ[3])}</code>" if champ
              else f"&#127942; <strong>Bot of {time.strftime('%B', t)}:</strong> nobody yet. The trap is open.")
    trs = "".join(
        f"<tr><td>{i}</td><td>{e(mask(ip))}</td><td>{e(c or '?')}</td>"
        f"<td>{s/60:.1f} min</td><td>{n}</td><td><code>{e(p)}</code></td><td>{e(ua)}</td></tr>"
        for i, (ip, c, s, n, ua, p) in enumerate(rows, 1))
    return f"""<!DOCTYPE html><html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>Bot hall of shame</title><style>
body{{font:15px/1.5 system-ui,sans-serif;max-width:70rem;margin:2rem auto;padding:0 1rem}}
table{{border-collapse:collapse;width:100%}}td,th{{border-bottom:1px solid #ccc;padding:.3rem .5rem;text-align:left;vertical-align:top}}
.catch{{font-size:17px;margin:.4rem 0}}
td:last-child{{font-size:12px;word-break:break-all}}
</style></head><body><h1>Bot hall of shame</h1>
<p>Bots that came looking for <code>/wp-admin</code>, <code>/.env</code> and friends on this homelab
got an endless page, one byte every {DRIP:g} seconds. These stayed the longest (last {KEEP_DAYS} days).</p>
<p class="catch">Today's catch: <strong>{day_n} bot{'' if day_n == 1 else 's'}</strong>, {day_s/60:.0f} minutes wasted (last 24 h).</p>
<p class="catch">{trophy}</p>
<p><strong>{total/3600:.1f} bot-hours wasted</strong> by {bots} addresses. Stuck right now: {stuck}.</p>
<table><thead><tr><th>#</th><th>Address</th><th>Country</th><th>Time stuck</th><th>Visits</th><th>Looked for</th><th>Calls itself</th></tr></thead>
<tbody>{trs}</tbody></table></body></html>"""


def month_start():
    t = time.gmtime()
    return calendar.timegm((t.tm_year, t.tm_mon, 1, 0, 0, 0)), time.strftime("%B", t)


def stats():
    """Small public JSON for gmojsoski.com. Counts only, no addresses."""
    start, month = month_start()
    bots, secs = db.execute("SELECT COUNT(DISTINCT ip), COALESCE(SUM(seconds),0) FROM visits WHERE ts >= ?",
                            (start,)).fetchone()
    try:
        containers = sum(1 for d in os.listdir(CGROUP) if d.startswith("docker-") and d.endswith(".scope"))
    except OSError:
        containers = None
    with open("/proc/uptime") as f:  # /proc/uptime is the host's, even in a container
        uptime_days = float(f.read().split()[0]) / 86400
    return {"as_of": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()), "month": month,
            "containers": containers, "uptime_days": round(uptime_days, 1),
            "bots_month": bots, "bot_hours_month": round(secs / 3600, 1), "stuck": stuck}


def maze_bytes(path):
    yield from (b"<!DOCTYPE html><html><head><title>Index of " + html.escape(path).encode() +
                b"</title></head><body><h1>Index of " + html.escape(path).encode() + b"</h1><pre>\n")
    base = path.rstrip("/")
    while True:
        name = "".join(random.choices(string.ascii_lowercase + string.digits, k=random.randint(4, 10)))
        name += random.choice(["/", ".php", ".bak", ".sql", ".zip", "/"])
        yield from f'<a href="{html.escape(base)}/{name}">{name}</a>\n'.encode()


async def handle(reader, writer):
    global stuck
    peer = (writer.get_extra_info("peername") or ("?",))[0]
    try:
        head = await asyncio.wait_for(reader.readuntil(b"\r\n\r\n"), 10)
    except (asyncio.TimeoutError, asyncio.IncompleteReadError, asyncio.LimitOverrunError, ConnectionError):
        writer.close()
        return
    lines = head.decode("latin-1").split("\r\n")
    parts = lines[0].split(" ")
    path = parts[1] if len(parts) > 1 else "/"
    h = {k.strip().lower(): v.strip() for k, _, v in (l.partition(":") for l in lines[1:] if l)}

    if path in ("/", "/index.html"):
        body = shame_page().encode()
        writer.write(b"HTTP/1.1 200 OK\r\nContent-Type: text/html; charset=utf-8\r\n"
                     b"Content-Security-Policy: default-src 'none'; style-src 'unsafe-inline'\r\n"
                     b"Cache-Control: no-store\r\nConnection: close\r\n"
                     b"Content-Length: " + str(len(body)).encode() + b"\r\n\r\n" + body)
        await writer.drain()
        writer.close()
        return
    if path == "/stats.json":
        body = json.dumps(stats()).encode()
        writer.write(b"HTTP/1.1 200 OK\r\nContent-Type: application/json\r\n"
                     b"Access-Control-Allow-Origin: *\r\nCache-Control: max-age=60\r\nConnection: close\r\n"
                     b"Content-Length: " + str(len(body)).encode() + b"\r\n\r\n" + body)
        await writer.drain()
        writer.close()
        return
    if stuck >= MAX_CONN:
        writer.write(b"HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\nConnection: close\r\n\r\n")
        writer.close()
        return

    ip = h.get("cf-connecting-ip") or h.get("x-forwarded-for", peer).split(",")[0].strip()
    stuck += 1
    start, sent = time.monotonic(), 0
    try:
        # No Content-Length: the body ends when the connection does, i.e. never.
        # event-stream, not text/html: cloudflared buffers small chunks of any
        # other type, so the bot would get nothing and a 524 after 100 s.
        writer.write(b"HTTP/1.1 200 OK\r\nContent-Type: text/event-stream\r\nX-Robots-Tag: noindex\r\n"
                     b"Cache-Control: no-store\r\nConnection: close\r\n\r\n")
        await writer.drain()
        for b in maze_bytes(path):
            if time.monotonic() - start > MAX_SECONDS:
                break
            await asyncio.sleep(DRIP)
            writer.write(bytes([b]))
            await writer.drain()
            sent += 1
    except (ConnectionError, OSError):
        pass
    finally:
        stuck -= 1
        record(ip, h.get("cf-ipcountry", ""), h.get("user-agent", ""), path, time.monotonic() - start, sent)
        writer.close()


async def main():
    global db
    db = open_db(DB)
    server = await asyncio.start_server(handle, "0.0.0.0", PORT, limit=8192)
    print(f"tarpit on :{PORT}, drip {DRIP}s, db {DB}", flush=True)
    async with server:
        await server.serve_forever()


async def selftest():
    global db, DRIP
    db, DRIP = open_db(":memory:"), 0.01
    server = await asyncio.start_server(handle, "127.0.0.1", 0)
    port = server.sockets[0].getsockname()[1]

    r, w = await asyncio.open_connection("127.0.0.1", port)
    w.write(b"GET /.env HTTP/1.1\r\nHost: x\r\nCf-Connecting-IP: 203.0.113.7\r\n"
            b"CF-IPCountry: NL\r\nUser-Agent: <script>alert(1)</script>\r\n\r\n")
    await w.drain()
    assert (await r.readuntil(b"\r\n\r\n")).startswith(b"HTTP/1.1 200")
    assert len(await r.readexactly(20)) == 20, "maze should keep dripping"
    assert stuck == 1
    w.close()
    for _ in range(100):           # server notices the hang-up on its next write
        if stuck == 0:
            break
        await asyncio.sleep(0.01)
    assert stuck == 0

    r, w = await asyncio.open_connection("127.0.0.1", port)
    w.write(b"GET / HTTP/1.1\r\nHost: x\r\n\r\n")
    page = (await r.read()).decode()
    assert "203.0.x.x" in page and "203.0.113.7" not in page, "ip must be masked"
    assert "<script>alert" not in page and "&lt;script&gt;" in page, "ua must be escaped"
    assert ">NL<" in page and "/.env" in page
    assert "Today's catch: <strong>1 bot</strong>" in page and "Bot of " in page and "(NL), stuck" in page
    assert mask("2001:db8:1:2::5") == "2001:db8:…"

    r, w = await asyncio.open_connection("127.0.0.1", port)
    w.write(b"GET /stats.json HTTP/1.1\r\nHost: x\r\n\r\n")
    resp = (await r.read()).decode()
    assert "Access-Control-Allow-Origin: *" in resp
    s = json.loads(resp.split("\r\n\r\n", 1)[1])
    assert s["bots_month"] == 1 and s["stuck"] == 0 and s["uptime_days"] > 0, s
    assert "203.0" not in resp, "stats must not leak addresses"
    server.close()
    print("selftest ok")


if __name__ == "__main__":
    asyncio.run(selftest() if "--selftest" in sys.argv else main())
