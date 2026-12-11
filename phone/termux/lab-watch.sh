#!/data/data/com.termux/files/usr/bin/bash
# lab-watch.sh: the phone's view of the lab, run by Termux crond every 5 min.
# Pushes to ntfy only when a check changes state (down after 2 failed runs in a
# row, up after 1 good run). A push that fails (internet down) is retried on
# every run until it goes through, so an outage is still reported afterwards.
#
# Topic URL: ~/.ntfy_topic_url on the phone (copy of lemongrab's
# scripts/ntfy_topic_url, never in the repo). No file = log only.
#
# Self-test (no push, fake host): see phone/README.md "lab-watch self-test".
#
# ponytail: ping and one NUT query only, no history. Ceiling: a 2-run blip on
# the phone's own Wi-Fi reports everything down at once. Upgrade path: skip the
# round when the gateway itself doesn't answer.
set -u

STATE=${LAB_WATCH_STATE:-$HOME/.lab-watch}
URL=$(cat "${NTFY_TOPIC_FILE:-$HOME/.ntfy_topic_url}" 2>/dev/null || true)
LEMONGRAB=${LEMONGRAB:-192.168.1.97}
PI=${PI:-192.168.1.98}
mkdir -p "$STATE"


# up <host>: 2 pings; average round trip goes to the dashboard
up() {
    local o
    o=$(ping -c2 -W3 "$1" 2>/dev/null) || { : >"$STATE/$CUR.info"; return 1; }
    awk -F/ '/^rtt|^round-trip/{printf "%.0f\n", $5}' <<<"$o" >"$STATE/$CUR.val"
    echo "$(cat "$STATE/$CUR.val") ms" >"$STATE/$CUR.info"
}

# 0 = on mains, 1 = on battery, 2 = unknown (NUT unreachable: the lemongrab check covers that)
ups_on_mains() {
    local r s
    r=$(printf 'LIST VAR greencell\nLOGOUT\n' | nc -w5 "$LEMONGRAB" 3493 2>/dev/null)
    nutvar() { sed -n "s/^VAR greencell $1 \"\(.*\)\"/\1/p" <<<"$r"; }
    s=$(nutvar ups.status)
    [ -n "$s" ] || return 2
    sed -n 's/^VAR greencell \([^ ]*\) "\(.*\)"/\1 \2/p' <<<"$r" >"$STATE/ups.vars"
    nutvar ups.load >"$STATE/$CUR.val"
    echo "$(nutvar input.voltage | cut -d. -f1) V · load $(nutvar ups.load)% · $(nutvar battery.voltage) V" >"$STATE/$CUR.info"
    [[ $s == *OL* ]]
}

send() {
    if [ -n "${LAB_WATCH_DRY:-}" ]; then echo "PUSH: $1"; return 0; fi
    [ -n "$URL" ] || return 1
    curl -fsS --max-time 10 -H "Title: phone" -H "Priority: high" -d "$1" "$URL" >/dev/null
}

# check <name> <down message> <up message> <command...>
check() {
    local name=$1 down=$2 back=$3 rc n cur was
    shift 3
    CUR=$name
    "$@"; rc=$?
    case $rc in 0) echo ok ;; 2) echo unknown ;; *) echo fail ;; esac >"$STATE/$name.now"
    # last 36 runs (3 h) for the dashboard: "<state> <value>"
    { tail -n 35 "$STATE/$name.hist" 2>/dev/null; echo "$(cat "$STATE/$name.now") $(date +%H:%M) $( [ "$rc" -eq 0 ] && cat "$STATE/$name.val" 2>/dev/null)"; } >"$STATE/$name.hist.tmp"
    mv "$STATE/$name.hist.tmp" "$STATE/$name.hist"
    [ "$rc" -eq 2 ] && return
    n=$(cat "$STATE/$name.fails" 2>/dev/null || echo 0)
    if [ "$rc" -eq 0 ]; then n=0; else n=$((n + 1)); fi
    echo "$n" >"$STATE/$name.fails"
    if [ "$n" -eq 0 ]; then cur=up; elif [ "$n" -ge 2 ]; then cur=down; else return; fi
    [ "$cur" = down ] && [ ! -e "$STATE/$name.since" ] && date '+%a %H:%M' >"$STATE/$name.since"
    was=$(cat "$STATE/$name.sent" 2>/dev/null || echo up)
    [ "$cur" = "$was" ] && { [ "$cur" = up ] && rm -f "$STATE/$name.since"; return; }
    if [ "$cur" = down ]; then
        send "🚨 $down (since $(cat "$STATE/$name.since"))" && echo down >"$STATE/$name.sent"
    else
        send "✅ $back (down since $(cat "$STATE/$name.since" 2>/dev/null || echo '?'))" &&
            { echo up >"$STATE/$name.sent"; rm -f "$STATE/$name.since"; }
    fi
}

# Dashboard for the phone's own screen, landscape (served by busybox httpd on
# 127.0.0.1:8080, see phone/README.md). Plain HTML/CSS, reloads every 60 s; a
# few lines of JS only for the clock and the "data is stale" warning.
# shellcheck disable=SC2034 # read via ${!icon} in page()
ICON_internet='<circle cx="12" cy="12" r="9"/><path d="M3 12h18M12 3c3 3.2 3 14.8 0 18M12 3c-3 3.2-3 14.8 0 18"/>'
# shellcheck disable=SC2034
ICON_lemongrab='<rect x="4" y="4" width="16" height="7" rx="1.5"/><rect x="4" y="13" width="16" height="7" rx="1.5"/><path d="M8 7.5h.01M8 16.5h.01"/>'
# shellcheck disable=SC2034
ICON_pi='<rect x="6" y="6" width="12" height="12" rx="2"/><path d="M9 2v4M15 2v4M9 18v4M15 18v4M2 9h4M2 15h4M18 9h4M18 15h4"/>'
# shellcheck disable=SC2034
ICON_ups='<path d="M13 2 4 14h7l-1 8 9-12h-7z"/>'

# spark <name> <scale>: SVG polyline of the history values on a fixed scale
# (0..scale; grows only if a value is bigger): 100 = 100 ms for pings, 100% load
# for the UPS, so normal ping jitter looks flat.
spark() {
    awk -v m="$2" 'NF==3{v[++n]=$3; if($3>m)m=$3} END{if(n<2)exit
        printf "<svg class=\"spark\" viewBox=\"0 0 100 40\" preserveAspectRatio=\"none\"><polyline points=\""
        for(i=1;i<=n;i++) printf "%.1f,%.1f ", (i-1)*100/(n-1), 38-v[i]*34/m
        printf "\"/></svg>"}' "$STATE/$1.hist" 2>/dev/null
}

# strip <name>: one tick per run, coloured by state
strip() {
    printf '<div class="strip">'
    awk '{printf "<b class=\"%s\"></b>", ($1=="ok"?"s-ok":($1=="fail"?"s-bad":"s-unk"))}' "$STATE/$1.hist" 2>/dev/null
    printf '</div>'
}

# detail_page <name> <label> <class> <word> <detail>: d-<name>.html, opened by
# tapping a tile. Goes back to the dashboard by itself after 2 minutes.
detail_page() {
    local name=$1 label=$2 cls=$3 word=$4 detail=$5 www=${LAB_WATCH_WWW:-$HOME/www} extra='' rows unit=' ms'
    case $name in
    lemongrab) extra="<a class=\"btn\" href=\"http://$LEMONGRAB:3001/\">Open Uptime Kuma on lemongrab</a>" ;;
    pi) extra="<a class=\"btn\" href=\"http://$PI:3001/\">Open Uptime Kuma on the Pi</a>" ;;
    ups)
        unit='% load'
        extra="<h2>Everything NUT reports</h2><table>$(awk '$1 !~ /^driver\./{k=$1; $1=""; printf "<tr><td>%s</td><td>%s</td></tr>", k, $0}' "$STATE/ups.vars" 2>/dev/null)</table>"
        ;;
    esac
    rows=$(tac "$STATE/$name.hist" 2>/dev/null | awk -v u="$unit" '{c=($1=="ok"?"s-ok":($1=="fail"?"s-bad":"s-unk"))
        printf "<tr><td>%s</td><td><b class=\"%s\"></b>%s</td><td>%s</td></tr>", $2, c, $1, ($3==""?"":$3 u)}')
    cat >"$www/d-$name.html.tmp" <<DETAIL
<!doctype html><html><head><meta charset="utf-8"><meta http-equiv="refresh" content="120;url=/">
<meta name="viewport" content="width=device-width,initial-scale=1"><title>$label</title>
<style>*{box-sizing:border-box;margin:0}body{background:#0b0f15;color:#e6edf3;font-family:Roboto,system-ui,sans-serif;padding:4vh 3vw}
a{color:inherit;text-decoration:none}.top{display:flex;align-items:center;gap:3vw;margin-bottom:3vh}
.back{font-size:4.5vh;padding:1.5vh 3vh;border:1px solid #243041;border-radius:2vh;background:#131a23}
h1{font-size:6vh;font-weight:400}.st{font-size:4.5vh;color:var(--c);margin-left:auto;text-align:right}
.st small{display:block;font-size:3vh;color:#8b98a8}
.cols{display:flex;gap:3vw}.cols>div{flex:1;background:#131a23;border:1px solid #243041;border-radius:2vh;padding:2.5vh 2vw;max-height:72vh;overflow:auto}
h2{font-size:3.4vh;font-weight:500;color:#9fb0c3;margin:0 0 1.5vh}table{width:100%;border-collapse:collapse;font-size:3.2vh}
td{padding:.8vh 1vw;border-bottom:1px solid #1c2531}td:last-child{text-align:right;color:#9fb0c3}
td b{display:inline-block;width:1.6vh;height:1.6vh;border-radius:50%;margin-right:1vw}
.s-ok{background:#3fb950}.s-bad{background:#ff6b61}.s-unk{background:#6e7b8b}
.btn{display:block;margin-bottom:2.5vh;padding:2.5vh;text-align:center;font-size:4vh;border-radius:2vh;background:#1f6feb33;border:1px solid #1f6feb;color:#79b8ff}
.ok{--c:#3fb950}.bad{--c:#ff6b61}.wait{--c:#d29922}.unk{--c:#6e7b8b}</style></head><body class="$cls">
<div class="top"><a class="back" href="status.html">&larr; Back</a><h1>$label</h1><div class="st">$word<small>$detail</small></div></div>
<div class="cols"><div><h2>Last 3 hours, newest first</h2><table>$rows</table></div>${extra:+<div>$extra</div>}</div>
</body></html>
DETAIL
    mv "$www/d-$name.html.tmp" "$www/d-$name.html"
}

page() {
    local out=${LAB_WATCH_WWW:-$HOME/www}/status.html row name label okword badword now n cls word detail icon tiles='' bad=0
    mkdir -p "${out%/*}"
    for row in "internet|Internet|Online|Offline" "lemongrab|lemongrab|Reachable|Down" \
               "pi|Raspberry Pi|Reachable|Down" "ups|UPS|On mains|On battery"; do
        IFS='|' read -r name label okword badword <<<"$row"
        now=$(cat "$STATE/$name.now" 2>/dev/null || echo unknown)
        n=$(cat "$STATE/$name.fails" 2>/dev/null || echo 0)
        detail=$(cat "$STATE/$name.info" 2>/dev/null)
        case $now in
        ok) cls=ok word=$okword ;;
        unknown) cls=unk word=Unknown detail="no data" ;;
        *) if [ "$n" -ge 2 ]; then
               cls=bad word=$badword bad=$((bad + 1))
               detail="since $(cat "$STATE/$name.since" 2>/dev/null)${detail:+ · $detail}"
           else cls=wait word=Rechecking detail="no answer, trying again"; fi ;;
        esac
        icon=ICON_$name
        detail_page "$name" "$label" "$cls" "$word" "$detail"
        tiles+="<a href=\"d-$name.html\" class=\"tile $cls\"><div class=\"head\"><svg viewBox=\"0 0 24 24\">${!icon}</svg>$label<i></i></div>$(spark "$name" 100)<div class=\"word\">$word</div><div class=\"detail\">${detail:-&nbsp;}</div>$(strip "$name")</a>"
    done
    local chip="All systems normal" mood=ok
    [ "$bad" -gt 0 ] && { mood=bad; chip="$bad problem$([ "$bad" -gt 1 ] && echo s)"; }
    cat >"$out.tmp" <<EOF
<!doctype html><html><head><meta charset="utf-8"><meta http-equiv="refresh" content="300;url=/">
<meta name="viewport" content="width=device-width,initial-scale=1"><title>Homelab</title>
<style>
*{box-sizing:border-box;margin:0}
html,body{height:100%}
body{background:radial-gradient(120% 140% at 0% 0%,#18212d 0%,#0b0f15 60%);color:#e6edf3;
 font-family:Roboto,system-ui,sans-serif;display:flex;flex-direction:column;padding:4vh 3vw;gap:4vh;overflow:hidden}
header{display:flex;justify-content:space-between;align-items:flex-end}
h1{font-size:5.5vh;font-weight:300;letter-spacing:.08em;text-transform:uppercase;color:#9fb0c3}
.chip{display:inline-flex;align-items:center;gap:1.2vh;margin-top:1.5vh;padding:1vh 2.2vh;border-radius:99px;font-size:3.6vh;font-weight:500}
.chip:before{content:"";width:1.8vh;height:1.8vh;border-radius:50%;background:currentColor;box-shadow:0 0 2vh currentColor}
.mood-ok .chip{color:#3fb950;background:#3fb95018}.mood-bad .chip{color:#ff6b61;background:#f8514922}
.clock{text-align:right}.clock b{display:block;font-size:15vh;font-weight:200;line-height:1;font-variant-numeric:tabular-nums}
.clock span{font-size:3.6vh;color:#8b98a8}
main{flex:1;display:grid;grid-template-columns:repeat(4,1fr);gap:2.2vw}
a{color:inherit;text-decoration:none}
.tile{position:relative;background:#131a23;border:1px solid #243041;border-radius:2.4vh;padding:3.5vh 2.2vw;
 display:flex;flex-direction:column;overflow:hidden}
.tile:before{content:"";position:absolute;inset:0 0 auto 0;height:.9vh;background:var(--c)}
.head{display:flex;align-items:center;gap:1.4vh;font-size:3.8vh;color:#9fb0c3}
.head svg{width:4.6vh;height:4.6vh;fill:none;stroke:var(--c);stroke-width:1.8;stroke-linecap:round;stroke-linejoin:round}
.head i{margin-left:auto;width:2vh;height:2vh;border-radius:50%;background:var(--c);box-shadow:0 0 2.4vh var(--c)}
.word{margin-top:auto;font-size:7.2vh;font-weight:500;color:var(--c);line-height:1.1}
.spark{flex:1;width:100%;min-height:0;margin:2vh 0}
.spark polyline{fill:none;stroke:var(--c);stroke-width:2;vector-effect:non-scaling-stroke;stroke-linejoin:round;opacity:.85}
.strip{display:flex;gap:.35vw;margin-top:2.2vh;height:2.4vh}.strip b{flex:1;border-radius:.4vh}
.s-ok{background:#3fb95066}.s-bad{background:#ff6b61}.s-unk{background:#6e7b8b55}
.detail{margin-top:1.4vh;font-size:3.2vh;color:#8b98a8;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.ok{--c:#3fb950}.wait{--c:#d29922}.unk{--c:#6e7b8b}
.bad{--c:#ff6b61;background:#2a1517;border-color:#5c2326;animation:pulse 2s ease-in-out infinite}
@keyframes pulse{50%{box-shadow:0 0 4vh #f8514955}}
footer{font-size:3vh;color:#6e7b8b;display:flex;justify-content:space-between;align-items:center}
.fun{display:flex;gap:1.5vw}.fun a{font-size:3.4vh;color:#9fb0c3;padding:.8vh 2.2vh;border:1px solid #243041;border-radius:99px;background:#131a23}
footer.stale{color:#d29922}
</style></head><body class="mood-$mood">
<header><div><h1>Homelab</h1><div class="chip">$chip</div></div>
<div class="clock"><b id="t">$(date +%H:%M)</b><span id="d">$(date '+%A %-d %B')</span></div></header>
<main>$tiles</main>
<footer id="f" data-ts="$(date +%s)"><span id="s">Checked $(date +%H:%M) by the phone · every 5 min</span><span class="fun"><a href="http://$LEMONGRAB:8103/dots">Heartbeat</a><a href="http://$LEMONGRAB:8103/pet">Toshe</a></span><span>bars: last 3 h, one per check</span></footer>
<script>
function tick(){var n=new Date(),p=function(x){return(x<10?"0":"")+x};
document.getElementById("t").textContent=p(n.getHours())+":"+p(n.getMinutes());
var f=document.getElementById("f"),age=n/1000-f.dataset.ts;
if(age>720){f.className="stale";document.getElementById("s").textContent="No new data for "+Math.round(age/60)+" min: phone checks may be stuck"}}
tick();setInterval(tick,10000);
</script></body></html>
EOF
    mv "$out.tmp" "$out"
    # Home page (the kiosk's home URL): Toshe on lemongrab is the main screen, but
    # only when lemongrab answers and the phone's own checks are all fine.
    # Otherwise the status page, so an outage is never hidden behind the pet.
    cat >"${out%/*}/index.html.tmp" <<HOME
<!doctype html><html><head><meta charset="utf-8"><title>Homelab</title></head><body style="background:#0b0f15">
<script>
function go(u){location.replace(u)}
if($bad)go("status.html");else{var x=new XMLHttpRequest();x.open("GET","http://$LEMONGRAB:8103/pet.json");x.timeout=4000;
x.onload=function(){go("http://$LEMONGRAB:8103/pet")};x.onerror=x.ontimeout=function(){go("status.html")};x.send()}
</script></body></html>
HOME
    mv "${out%/*}/index.html.tmp" "${out%/*}/index.html"
}

check internet  "Internet down (seen from phone)" "Internet back"        up 1.1.1.1
check lemongrab "lemongrab unreachable from phone" "lemongrab reachable" up "$LEMONGRAB"
check pi        "Pi unreachable from phone"        "Pi reachable"        up "$PI"
check ups       "UPS on battery"                   "UPS back on mains"   ups_on_mains
page
