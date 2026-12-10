#!/bin/bash
# One-time, on the Pi: NUT secondary of lemongrab's Green Cell UPS.
# When the UPS battery runs low, lemongrab (primary) tells this Pi to shut
# down first, then shuts itself down. Alerts are sent by lemongrab, not here.
# Usage: bash setup-nut-client.sh   (asks for the password lemongrab printed)
set -euo pipefail
PRIMARY=192.168.1.97
read -rsp "NUT password for user pimon (printed by the lemongrab script): " PW </dev/tty; echo
[ -n "$PW" ] || { echo "empty password"; exit 1; }

sudo apt-get install -y nut-client
w() { sudo install -m 640 -o root -g nut /dev/stdin "/etc/nut/$1"; }
w nut.conf <<C
MODE=netclient
C
w upsmon.conf <<C
RUN_AS_USER nut
MONITOR greencell@$PRIMARY 1 pimon $PW secondary
MINSUPPLIES 1
SHUTDOWNCMD "/sbin/shutdown -h +0"
POLLFREQ 5
POLLFREQALERT 5
DEADTIME 15
C
sudo systemctl enable nut-monitor.service
sudo systemctl restart nut-monitor.service
sleep 5
echo "UPS status seen from the Pi: $(upsc greencell@$PRIMARY ups.status 2>&1)"
systemctl is-active nut-monitor.service
sudo journalctl -u nut-monitor -n 5 --no-pager
