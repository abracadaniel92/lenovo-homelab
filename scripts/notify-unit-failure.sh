#!/bin/bash
# Pushes an ntfy alert when a systemd unit fails (Mattermost dropped
# 2026-12-21; details: journalctl -u <unit>). Invoked by
# notify-failure@.service, which units reference via OnFailure=.
#
# Why this exists: every alert in this homelab used to be emitted BY the health
# check script, so when that script stopped executing (203/EXEC, unquoted path
# with a space), the thing responsible for reporting the outage was the thing
# that was down. It failed hourly and silently from 2026-01-28 to 2026-09-25.
# systemd fires OnFailure= even when ExecStart never got off the ground, so this
# notifier survives the failure mode that hid the original one.
set -uo pipefail

UNIT="${1:-unknown}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

"$SCRIPT_DIR/ntfy-push.sh" "🚨 systemd unit failed: $UNIT"
