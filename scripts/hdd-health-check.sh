#!/bin/bash
###############################################################################
# Standalone HDD SMART health check (USB docking stations)
# Run daily via systemd; 🚨/⚠️ go to ntfy, the Sunday report to the log.
# Requires: smartmontools, health.d/40-disk-smart.sh, ntfy_topic_url
#
# Status: ACTIVE — production HDD SMART check. Wired up via
# systemd/hdd-health-check.timer. Deployed via scripts/deploy-hdd-health-check.sh.
###############################################################################

LOG_FILE="/var/log/hdd-health-check.log"
# Fixed path: the unit runs /usr/local/bin/hdd-health-check.sh, a symlink, and
# dirname of the link found stale copies in /usr/local/bin (old disk list, no
# ntfy-push.sh). readlink -f would hit the repo path with a space (log 2026-09-25).
SCRIPT_DIR=/opt/homelab/scripts

log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $1" | tee -a "$LOG_FILE" 2>/dev/null || echo "[$(date '+%Y-%m-%d %H:%M:%S')] $1"
}

# ntfy, title only (same as health-check-engine.sh; Mattermost dropped
# 2026-12-21). The weekly 💾 summary has no news in its title, so it stays in the log.
send_slack_notification() {
    log "$1: $2"
    case "${3:-🚨}" in
        🚨) NTFY_PRIORITY=high "$SCRIPT_DIR/ntfy-push.sh" "$1" ;;
        ⚠️) NTFY_PRIORITY=default "$SCRIPT_DIR/ntfy-push.sh" "$1" ;;
    esac
}

MODULE="$SCRIPT_DIR/health.d/40-disk-smart.sh"
if [ ! -f "$MODULE" ]; then
    log "ERROR: Disk module not found: $MODULE"
    exit 1
fi

# shellcheck source=/dev/null
source "$MODULE"
