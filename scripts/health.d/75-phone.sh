#!/bin/bash
# 75-phone.sh: the Galaxy A10 lab phone (phone/README.md) is reachable and its
# charge cap holds. The phone watches lemongrab back (phone/termux/lab-watch.sh).
#
# Sourced by health-check-engine.sh, so log() and send_slack_notification() come
# from there; 🚨 titles also go to ntfy.
#
# Battery comes over the USB cable (adb; this GSI has ro.adb.secure=0) because
# Android hides it from Termux. Never `adb root` here: it drops the phone's USB
# until a restart (phone log 2026-12-11).
#
# ponytail: SSH port check + two sysfs reads. Ceiling: no check that crond and
# lab-watch.sh actually run on the phone. Upgrade path: lab-watch.sh touches a
# file lemongrab reads over SSH.

PHONE_IP=192.168.1.62
PHONE_MIN_BATTERY=40

phone_ssh_up() { timeout 6 bash -c "exec 3<>/dev/tcp/$PHONE_IP/8022" 2>/dev/null; }

# Self-heal: after DNS failures Android blocklists the only access point for
# hours; Wi-Fi off/on over USB clears it (phone log 2026-12-21).
if ! phone_ssh_up && command -v adb >/dev/null 2>&1 \
    && timeout 10 adb get-state 2>/dev/null | grep -q device; then
    log "Phone: SSH unreachable but on USB, toggling Wi-Fi"
    timeout 20 adb shell 'cmd wifi set-wifi-enabled disabled; sleep 3; cmd wifi set-wifi-enabled enabled' >/dev/null 2>&1
    for _ in 1 2 3 4 5 6; do sleep 10; phone_ssh_up && break; done
    phone_ssh_up && send_slack_notification "⚠️ Lab phone was off Wi-Fi" "SSH unreachable; Wi-Fi off/on over USB brought it back." "⚠️"
fi

if ! phone_ssh_up; then
    log "CRITICAL: phone SSH ($PHONE_IP:8022) unreachable"
    send_slack_notification "🚨 Lab phone unreachable" "No answer on $PHONE_IP:8022 (Termux sshd). Off, off Wi-Fi, or Termux killed." "🚨"
elif ! command -v adb >/dev/null 2>&1; then
    log "Phone: SSH up; adb not installed, battery not checked"
else
    phone_batt=$(timeout 15 adb shell 'cat /sys/class/power_supply/battery/capacity /sys/class/power_supply/battery/store_mode' 2>/dev/null | tr -d '\r' | paste -sd' ')
    read -r phone_cap phone_store <<<"$phone_batt"
    # for the lab screen's battery chip (docker/labscreen, reads data/phone-battery)
    [[ ${phone_cap:-} =~ ^[0-9]+$ ]] && echo "$phone_cap ${phone_store:-?}" >/opt/homelab/docker/labscreen/data/phone-battery 2>/dev/null
    if ! [[ ${phone_cap:-} =~ ^[0-9]+$ ]]; then
        log "WARNING: phone SSH up but battery unreadable over USB adb (cable?)"
        send_slack_notification "⚠️ Lab phone: battery unreadable" "SSH is up, but adb over USB returned '${phone_batt}'. Cable unplugged or adb off?" "⚠️"
    elif [ "$phone_cap" -lt "$PHONE_MIN_BATTERY" ]; then
        log "CRITICAL: phone battery ${phone_cap}% (store_mode=${phone_store})"
        send_slack_notification "🚨 Lab phone battery low" "Battery ${phone_cap}% (limit ${PHONE_MIN_BATTERY}%), store_mode=${phone_store}. Charger unplugged?" "🚨"
    elif [ "${phone_store:-}" != 1 ]; then
        log "WARNING: phone charge cap off (store_mode=${phone_store}), battery ${phone_cap}%"
        send_slack_notification "⚠️ Lab phone charge cap off" "store_mode=${phone_store}, battery ${phone_cap}%. The boot rule phone/system/store-mode.rc did not apply." "⚠️"
    else
        log "Phone: SSH up, battery ${phone_cap}%, charge cap on"
    fi
fi
