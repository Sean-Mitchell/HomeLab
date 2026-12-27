#!/bin/bash
set -euo pipefail

# Don't let timers fire while the image is being sealed.
systemctl stop apt-daily.timer apt-daily-upgrade.timer apt-pending-updates.timer 2>/dev/null || true

apt-get -y autoremove --purge
apt-get -y clean
rm -rf /var/lib/apt/lists/*

# Regenerated on first boot of every clone.
truncate -s 0 /etc/machine-id
rm -f /etc/ssh/ssh_host_*

rm -rf /tmp/* /var/tmp/*
find /var/log -type f \( -name '*.log' -o -name '*.log.*' \) -exec truncate -s 0 {} +

sync
