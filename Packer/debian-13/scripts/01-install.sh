#!/bin/bash
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive

apt-get update
apt-get -y dist-upgrade

pkgs=(
  ca-certificates
  curl
  git
  openssh-server
  qemu-guest-agent
  sudo
  unattended-upgrades
  needrestart
)

if [ -n "${EXTRA_PACKAGES:-}" ]; then
  IFS=',' read -ra extra <<< "${EXTRA_PACKAGES}"
  pkgs+=("${extra[@]}")
fi

apt-get -y install --no-install-recommends "${pkgs[@]}"

systemctl enable qemu-guest-agent.service || true

apt-get -y autoremove
