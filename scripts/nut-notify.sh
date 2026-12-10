#!/bin/bash
# upsmon NOTIFYCMD: push a UPS event to the phone. upsmon passes the message
# (NOTIFYMSG in /etc/nut/upsmon.conf) as $1 and runs this as user "nut",
# which reaches the topic file through an ACL (u:nut:x on /home/goce).
# Dedup off: two outages in an hour must give two pushes.
NTFY_DEDUP_MINUTES=0 NTFY_STATE_DIR=/tmp/nut-ntfy exec "$(dirname "$0")/ntfy-push.sh" "${1:?usage: nut-notify.sh <message>}"
