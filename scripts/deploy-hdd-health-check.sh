#!/bin/bash
###############################################################################
# Link HDD health check into /usr/local/bin and enable systemd timer
# Run from anywhere: bash /path/to/Pi-version-control/scripts/deploy-hdd-health-check.sh
#
# Status: ACTIVE — manual setup script. Edits to scripts/hdd-health-check.sh
# are live through the /usr/local/bin symlink; run this only to (re)create the
# link and (re)install/enable systemd/hdd-health-check.{service,timer}.
###############################################################################

set -e

# Repo root = parent of the directory containing this script
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

echo "Repo root: $REPO_DIR"
echo ""

# Symlink, never a copy: the copy drifted (log 2026-12-21). The script reads
# its module and ntfy-push.sh from /opt/homelab/scripts itself.
echo "Linking /usr/local/bin/hdd-health-check.sh -> /opt/homelab/scripts..."
sudo ln -sfn /opt/homelab/scripts/hdd-health-check.sh /usr/local/bin/hdd-health-check.sh

# Systemd units
echo "Installing systemd units..."
sudo cp "$REPO_DIR/systemd/hdd-health-check.service" "$REPO_DIR/systemd/hdd-health-check.timer" /etc/systemd/system/

# Reload and enable timer
echo "Enabling and starting timer..."
sudo systemctl daemon-reload
sudo systemctl enable --now hdd-health-check.timer

echo ""
echo "Done. Next run:"
systemctl list-timers hdd-health-check.timer --no-pager
