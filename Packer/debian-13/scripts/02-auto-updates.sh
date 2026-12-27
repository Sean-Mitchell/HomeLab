#!/bin/bash
set -euo pipefail

# Daily apt metadata refresh + security-only unattended upgrades.
cat > /etc/apt/apt.conf.d/20auto-upgrades <<'EOF'
APT::Periodic::Update-Package-Lists "1";
APT::Periodic::Unattended-Upgrade "1";
APT::Periodic::Download-Upgradeable-Packages "1";
APT::Periodic::AutocleanInterval "7";
EOF

cat > /etc/apt/apt.conf.d/52unattended-upgrades-local <<'EOF'
Unattended-Upgrade::Origins-Pattern {
        "origin=Debian,codename=${distro_codename},label=Debian";
        "origin=Debian,codename=${distro_codename},label=Debian-Security";
        "origin=Debian,codename=${distro_codename}-security,label=Debian-Security";
};
Unattended-Upgrade::AutoFixInterruptedDpkg "true";
Unattended-Upgrade::MinimalSteps "true";
Unattended-Upgrade::Remove-Unused-Dependencies "true";
Unattended-Upgrade::SyslogEnable "true";
# Reboot policy: never reboot unattended. Flip to "true" if you want the
# box to restart itself after a kernel/glibc security update.
Unattended-Upgrade::Automatic-Reboot "false";
Unattended-Upgrade::Automatic-Reboot-WithUsers "false";
EOF

systemctl enable apt-daily.timer apt-daily-upgrade.timer

# Pending-update counter, so "critical updates are waiting" is visible without
# an MTA. Writes one line/day to /var/log/apt-pending-updates.log.
cat > /usr/local/sbin/apt-pending-updates <<'EOF'
#!/bin/bash
LOG=/var/log/apt-pending-updates.log
apt-get -qq update >/dev/null 2>&1 || true
out=$(apt-get -s -o Debug::NoLocking=1 upgrade 2>/dev/null || true)
total=$(printf '%s\n' "$out" | grep -c '^Inst ' || true)
security=$(printf '%s\n' "$out" | grep '^Inst ' | grep -c 'security' || true)
printf '%s pending=%s security=%s\n' "$(date -Is)" "$total" "$security" >> "$LOG"
EOF
chmod 0755 /usr/local/sbin/apt-pending-updates

cat > /etc/systemd/system/apt-pending-updates.service <<'EOF'
[Unit]
Description=Record pending apt updates
After=network-online.target
Wants=network-online.target

[Service]
Type=oneshot
ExecStart=/usr/local/sbin/apt-pending-updates
EOF

cat > /etc/systemd/system/apt-pending-updates.timer <<'EOF'
[Unit]
Description=Daily pending apt update report

[Timer]
OnCalendar=daily
Persistent=true

[Install]
WantedBy=timers.target
EOF

systemctl daemon-reload
systemctl enable apt-pending-updates.timer
