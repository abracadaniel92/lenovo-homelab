#!/bin/bash
# Cron, every minute: report the UPS to an Uptime Kuma push monitor.
# Up only on mains (status OL...); on battery, low battery or upsd down = down.
# Push URL lives in scripts/ups_kuma_push_url (gitignored). No file = no push.
URL=$(cat "$(dirname "$0")/ups_kuma_push_url" 2>/dev/null) || exit 0
[[ "$URL" == */api/push/* ]] || exit 0
URL=${URL%%\?*}   # Kuma shows the URL with ?status=up&msg=OK&ping= on the end
s=$(upsc greencell@localhost ups.status 2>/dev/null)
load=$(upsc greencell@localhost ups.load 2>/dev/null)
case "$s" in OL*) st=up ;; *) st=down ;; esac
curl -fsS --max-time 10 -G "$URL" --data-urlencode "status=$st" \
    --data-urlencode "msg=${s:-upsd unreachable}${load:+, load $load%}" >/dev/null
