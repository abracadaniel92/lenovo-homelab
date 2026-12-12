#!/usr/bin/env python3
"""Lab screen extras for the Galaxy A10 (2026-12-11). LAN only, stdlib only.

/dots  "The house's heartbeat": every Pi-hole DNS query becomes a dot.
       The Pi-hole password stays here; the phone only ever sees
       (time, category), never a domain or a device.
/pet   "Toshe", a lab Tamagotchi whose mood follows CPU temp, free disk,
       the UPS and backup freshness. Stale backups make it sick; after
       DEAD_AFTER_DAYS sick it dies and ntfy sends a funeral notice.

Run:        python3 labscreen.py           (needs the mounts in docker-compose.yml)
Self-check: python3 labscreen.py --selftest
"""
import glob, json, os, re, socket, sys, threading, time, urllib.request
from http.server import ThreadingHTTPServer, BaseHTTPRequestHandler

PIHOLE = os.environ.get("PIHOLE_URL", "http://192.168.1.98")
PIHOLE_PASSWORD = os.environ.get("PIHOLE_PASSWORD", "")
NUT = (os.environ.get("NUT_HOST", "172.17.0.1"), 3493, os.environ.get("NUT_UPS", "greencell"))
STATE = os.environ.get("STATE", "/data/pet.json")
NTFY_FILE = os.environ.get("NTFY_FILE", "/run/ntfy_topic_url")
BACKUP_CONFS = os.environ.get("BACKUP_CONFS", "/backup.d")
# City-level only (Skopje centre, from the server's timezone): no home address leaves the box.
WEATHER_URL = ("https://api.open-meteo.com/v1/forecast?latitude=%s&longitude=%s&current=temperature_2m,weather_code,is_day"
               % (os.environ.get("WEATHER_LAT", "42.00"), os.environ.get("WEATHER_LON", "21.43")))
DISKS = {"root": "/mnt/ssd/backups", "home": "/data", "1tb": "/mnt/ssd_1tb/backups"}
HOT_C, FULL_PCT, FULL_RAM_PCT, DEAD_AFTER_DAYS = 75, 85, 90, 3

CATEGORIES = {  # ponytail: suffix lists, good enough for a light show; add domains as you spot them
    "netflix": ("netflix.com", "netflix.net", "nflxvideo.net", "nflximg.net", "nflximg.com", "nflxext.com", "nflxso.net"),
    "tiktok": ("tiktok.com", "tiktokv.com", "tiktokcdn.com", "tiktokcdn-us.com", "tiktokv.us", "tiktokw.us",
               "byteoversea.com", "ibytedtos.com", "ibyteimg.com", "ttwstatic.com", "musical.ly"),
    "windows": ("windowsupdate.com", "update.microsoft.com", "delivery.mp.microsoft.com", "wustat.windows.com"),
    "youtube": ("youtube.com", "googlevideo.com", "ytimg.com", "youtubei.googleapis.com"),
}
BLOCKED = ("GRAVITY", "REGEX", "DENYLIST", "EXTERNAL_BLOCKED", "SPECIAL_DOMAIN")


def category(domain, status):
    if status.startswith(BLOCKED):
        return "blocked"
    d = "." + domain.lower().rstrip(".")
    for cat, suffixes in CATEGORIES.items():
        if any(d.endswith("." + s) for s in suffixes):
            return cat
    return "other"


# ---- heartbeat: poll Pi-hole, keep the last 2 minutes as (time, category) ----
dots, dots_lock, dns_error = [], threading.Lock(), "starting"


def pihole_loop():
    global dns_error
    sid, last = None, time.time()
    while True:
        try:
            if not PIHOLE_PASSWORD:
                raise RuntimeError("password not set yet")
            if not sid:
                req = urllib.request.Request(PIHOLE + "/api/auth", json.dumps({"password": PIHOLE_PASSWORD}).encode(),
                                             {"Content-Type": "application/json"})
                sid = json.load(urllib.request.urlopen(req, timeout=5))["session"]["sid"]
            req = urllib.request.Request(f"{PIHOLE}/api/queries?from={int(last)}&length=500", headers={"X-FTL-SID": sid})
            qs = json.load(urllib.request.urlopen(req, timeout=5))["queries"]
            new = sorted((q["time"], category(q.get("domain") or "", q.get("status") or "")) for q in qs if q["time"] > last)
            if new:
                last = new[-1][0]
            with dots_lock:
                dots.extend(new)
                del dots[:max(0, len(dots) - 5000)]
                cutoff = time.time() - 120
                while dots and dots[0][0] < cutoff:
                    dots.pop(0)
            dns_error = ""
        except urllib.error.HTTPError as e:
            sid, dns_error = None, f"Pi-hole said {e.code}"
            time.sleep(10)
        except Exception as e:  # Pi down, network blip: show it on the page, keep trying
            dns_error = str(e)[:120]
            time.sleep(10)
        time.sleep(2)


# ---- pet ----
def cpu_temp():
    temps = [int(open(f).read()) / 1000 for f in glob.glob("/sys/class/thermal/thermal_zone*/temp")]
    return max(temps) if temps else None


_prev_cpu = None


def cpu_pct():
    """Busy % since the last call (/proc is the host's: containers share it)."""
    global _prev_cpu
    v = [int(x) for x in open("/proc/stat").readline().split()[1:]]
    idle, total = v[3] + v[4], sum(v)
    prev, _prev_cpu = _prev_cpu, (idle, total)
    if not prev or total == prev[1]:
        return None
    return round(100 * (1 - (idle - prev[0]) / (total - prev[1])))


def ram_pct():
    m = {l.split(":")[0]: int(l.split()[1]) for l in open("/proc/meminfo")}
    return round(100 * (1 - m["MemAvailable"] / m["MemTotal"]))


def disk_pct():
    out = {}
    for name, path in DISKS.items():
        try:
            s = os.statvfs(path)
            out[name] = round(100 * (1 - s.f_bavail / s.f_blocks))
        except OSError:
            pass
    return out


def ups_status():
    try:
        with socket.create_connection(NUT[:2], timeout=3) as s:
            s.sendall(f"GET VAR {NUT[2]} ups.status\n".encode())
            m = re.search(r'"(.*)"', s.recv(256).decode())
            return m.group(1) if m else "unknown"
    except OSError:
        return "unknown"


def stale_backups(now):
    """Names whose newest backup is older than that conf's MAX_AGE_HOURS (same rule as health.d/50)."""
    stale = []
    for conf in sorted(glob.glob(BACKUP_CONFS + "/*.conf")):
        text = open(conf).read()
        get = lambda k: (re.search(rf'^{k}="?([^"\n]+)"?', text, re.M) or [None, None])[1]
        name, dst, max_h = get("SERVICE_NAME"), get("DST_DIR"), float(get("MAX_AGE_HOURS") or 48)
        if not dst:
            continue
        files = glob.glob(dst + "/*")
        newest = max((os.path.getmtime(f) for f in files), default=0)
        if now - newest > max_h * 3600:
            stale.append(name or os.path.basename(conf))
    return stale


def judge(state, facts, now):
    """Pure pet logic: returns (new_state, notification_or_None)."""
    s, note = dict(state), None
    s.setdefault("born", now)
    s.setdefault("generation", 1)
    sick = bool(facts["stale"])
    if s.get("dead"):
        if not sick:  # backups healthy again: a new egg hatches
            s = {"born": now, "generation": s["generation"] + 1}
            note = f"🥚 Toshe #{s['generation']} hatched. Backups are fresh again."
        return s, note
    if sick:
        s.setdefault("sick_since", now)
        if now - s["sick_since"] > DEAD_AFTER_DAYS * 86400:
            s["dead"] = now
            days = (now - s["born"]) / 86400
            note = (f"⚰️ Toshe #{s['generation']} has died, aged {days:.0f} days. "
                    f"Cause: stale backups ({', '.join(facts['stale'])}) for {DEAD_AFTER_DAYS} days.")
    else:
        s.pop("sick_since", None)
    return s, note


def mood(state, facts):
    if state.get("dead"):
        return "dead"
    if facts["stale"]:
        return "sick"
    if "OB" in facts["ups"].split() or "LB" in facts["ups"].split():
        return "scared"
    if (facts["temp"] or 0) >= HOT_C:
        return "hot"
    if any(p >= FULL_PCT for p in facts["disks"].values()) or facts.get("ram", 0) >= FULL_RAM_PCT:
        return "stuffed"
    return "happy"


pet = {}


def weather_kind(code):
    # WMO weather codes -> what the pixel window draws
    for kind, codes in (("clear", (0, 1)), ("cloudy", (2, 3)), ("fog", (45, 48)), ("snow", (71, 73, 75, 77, 85, 86)),
                        ("storm", (95, 96, 99))):
        if code in codes:
            return kind
    return "rain"  # 51-67 drizzle/rain, 80-82 showers


weather, weather_at = None, 0


def get_weather(now):
    global weather, weather_at
    if now - weather_at > 900:  # Open-Meteo updates every 15 min; free, no key
        weather_at = now
        try:
            c = json.load(urllib.request.urlopen(WEATHER_URL, timeout=10))["current"]
            weather = {"kind": weather_kind(c["weather_code"]), "temp": round(c["temperature_2m"]), "day": c["is_day"]}
        except Exception as e:
            print("weather failed:", e, flush=True)  # keep the last good reading
    return weather


def phone_battery(path="/data/phone-battery"):
    # "<percent> <store_mode>", written hourly by scripts/health.d/75-phone.sh (adb over USB):
    # the page can't read it itself (http origin, and the kiosk hides the status bar).
    try:
        pct, cap = open(path).read().split()[:2]
        return {"pct": int(pct), "cap": cap == "1", "age": int(time.time() - os.stat(path).st_mtime)}
    except (OSError, ValueError):
        return None


def pet_loop():
    global pet
    try:
        state = json.load(open(STATE))
    except (OSError, ValueError):
        state = {}
    while True:
        now = time.time()
        facts = {"temp": cpu_temp(), "disks": disk_pct(), "ups": ups_status(), "stale": stale_backups(now),
                 "cpu": cpu_pct(), "ram": ram_pct(), "load": open("/proc/loadavg").read().split()[0],
                 "uptime": float(open("/proc/uptime").read().split()[0]), "weather": get_weather(now), "phone": phone_battery()}
        state, note = judge(state, facts, now)
        json.dump(state, open(STATE + ".tmp", "w"))
        os.replace(STATE + ".tmp", STATE)
        if note:
            try:
                url = open(NTFY_FILE).read().strip()
                urllib.request.urlopen(urllib.request.Request(url, note.encode(), {"Title": "Lab pet"}), timeout=10)
            except Exception as e:
                print("ntfy failed:", e, flush=True)
        pet = {**facts, **state, "mood": mood(state, facts), "now": now}
        time.sleep(30)


# ---- web ----
class H(BaseHTTPRequestHandler):
    def send(self, body, ctype):
        body = body if isinstance(body, bytes) else body.encode()
        self.send_response(200)
        self.send_header("Content-Type", ctype)
        self.send_header("Cache-Control", "no-store")
        self.send_header("Access-Control-Allow-Origin", "*")  # the phone's home page (127.0.0.1) asks if we're up
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        path, _, qs = self.path.partition("?")
        if path == "/dns.json":
            since = float(re.sub(r"[^0-9.]", "", qs.partition("since=")[2]) or 0)
            with dots_lock:
                q = [d for d in dots if d[0] > since]
            self.send(json.dumps({"now": time.time(), "error": dns_error, "q": q}), "application/json")
        elif path == "/pet.json":
            self.send(json.dumps(pet), "application/json")
        elif path in ("/dots", "/pet"):
            self.send(open(os.path.join(os.path.dirname(__file__), path[1:] + ".html")).read(), "text/html; charset=utf-8")
        elif re.fullmatch(r"/sprites/Siamese-[A-Za-z]+\.png", path):  # whitelist: no path tricks
            try:
                self.send(open(os.path.join(os.path.dirname(__file__), path[1:]), "rb").read(), "image/png")
            except OSError:
                self.send_error(404)
        else:
            self.send_error(404)

    def log_message(self, *a):
        pass


def selftest():
    assert [weather_kind(c) for c in (0, 3, 45, 61, 81, 75, 95)] == ["clear", "cloudy", "fog", "rain", "rain", "snow", "storm"]
    assert category("rr3.sn-abc.googlevideo.com", "FORWARDED") == "youtube"
    assert category("ipv4-c001.1.nflxvideo.net.", "CACHE") == "netflix"
    assert category("fakenetflix.com", "FORWARDED") == "other", "suffix must match on a dot boundary"
    assert category("tiktok.com", "GRAVITY") == "blocked"
    assert category("7.tlu.dl.delivery.mp.microsoft.com", "FORWARDED") == "windows"
    ok = {"temp": 50, "disks": {"home": 65}, "ups": "OL", "stale": []}
    sick = dict(ok, stale=["Nextcloud"])
    day = 86400
    s, n = judge({}, ok, 0)
    assert n is None and mood(s, ok) == "happy" and s["generation"] == 1
    s, n = judge(s, sick, 1 * day)
    assert mood(s, sick) == "sick" and n is None
    s, n = judge(s, sick, 3.5 * day)
    assert n is None, "not dead yet: sick for 2.5 days"
    s, n = judge(s, sick, 4.1 * day)
    assert s.get("dead") and n.startswith("⚰️") and "Nextcloud" in n and mood(s, sick) == "dead"
    s, n = judge(s, sick, 5 * day)
    assert n is None and s.get("dead"), "one funeral only"
    s, n = judge(s, ok, 6 * day)
    assert s["generation"] == 2 and not s.get("dead") and n.startswith("🥚")
    s, _ = judge(s, sick, 7 * day)
    s, _ = judge(s, ok, 7.5 * day)
    assert "sick_since" not in s, "recovery resets the sick clock"
    assert mood(s, dict(ok, ups="OB DISCHRG")) == "scared"
    assert mood(s, dict(ok, temp=80)) == "hot"
    assert mood(s, dict(ok, disks={"root": 90})) == "stuffed"
    assert mood(s, dict(ok, ram=95)) == "stuffed"
    assert 0 <= ram_pct() <= 100 and cpu_pct() is None
    time.sleep(0.3)
    assert cpu_pct() is not None
    import tempfile
    with tempfile.NamedTemporaryFile("w", suffix=".bat") as f:
        f.write("68 1\n"); f.flush()
        assert phone_battery(f.name) == {"pct": 68, "cap": True, "age": 0}
    assert phone_battery("/nonexistent") is None
    print("selftest ok")


if __name__ == "__main__":
    if "--selftest" in sys.argv:
        selftest()
    else:
        threading.Thread(target=pihole_loop, daemon=True).start()
        threading.Thread(target=pet_loop, daemon=True).start()
        print("labscreen on :8080", flush=True)
        ThreadingHTTPServer(("0.0.0.0", 8080), H).serve_forever()
