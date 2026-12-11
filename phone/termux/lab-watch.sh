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

up() { ping -c2 -W3 "$1" >/dev/null 2>&1; }

# 0 = on mains, 1 = on battery, 2 = unknown (NUT unreachable: the lemongrab check covers that)
ups_on_mains() {
    local s
    s=$(printf 'GET VAR greencell ups.status\nLOGOUT\n' | nc -w5 "$LEMONGRAB" 3493 2>/dev/null |
        sed -n 's/^VAR greencell ups.status "\(.*\)"/\1/p')
    [ -n "$s" ] || return 2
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
    "$@"; rc=$?
    case $rc in 0) echo ok ;; 2) echo unknown ;; *) echo fail ;; esac >"$STATE/$name.now"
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

# Status page for the phone's own screen (served by busybox httpd on
# 127.0.0.1:8080, see phone/README.md). Plain HTML, reloads every 60 s.
page() {
    local out=${LAB_WATCH_WWW:-$HOME/www}/index.html row name label now n cls txt
    mkdir -p "${out%/*}"
    {
        cat <<'EOF'
<!doctype html><html><head><meta charset="utf-8"><meta http-equiv="refresh" content="60">
<meta name="viewport" content="width=device-width,initial-scale=1"><title>Lab</title>
<style>body{margin:0;background:#111;color:#eee;font:7vw/1.3 sans-serif;padding:4vw}
div{padding:3vw 4vw;margin:3vw 0;border-radius:2vw}.ok{background:#1b5e20}.down{background:#b71c1c}
.wait{background:#8d6e00}.unk{background:#424242}small{display:block;font-size:4vw;opacity:.85}
p{font-size:4vw;opacity:.7}</style></head><body>
EOF
        for row in "internet:Internet" "lemongrab:lemongrab" "pi:Pi" "ups:UPS on mains"; do
            name=${row%%:*} label=${row#*:}
            now=$(cat "$STATE/$name.now" 2>/dev/null || echo unknown)
            n=$(cat "$STATE/$name.fails" 2>/dev/null || echo 0)
            case $now in
            ok) cls=ok txt=OK ;;
            unknown) cls=unk txt="unknown" ;;
            *) if [ "$n" -ge 2 ]; then cls=down txt="DOWN since $(cat "$STATE/$name.since" 2>/dev/null)"
               else cls=wait txt="no answer, rechecking"; fi ;;
            esac
            echo "<div class=$cls>$label<small>$txt</small></div>"
        done
        echo "<p>Checked $(date '+%a %H:%M') by the phone, every 5 min.</p></body></html>"
    } >"$out.tmp" && mv "$out.tmp" "$out"
}

check internet  "Internet down (seen from phone)" "Internet back"        up 1.1.1.1
check lemongrab "lemongrab unreachable from phone" "lemongrab reachable" up "$LEMONGRAB"
check pi        "Pi unreachable from phone"        "Pi reachable"        up "$PI"
check ups       "UPS on battery"                   "UPS back on mains"   ups_on_mains
page
