#!/bin/bash

if [ "$EUID" -ne 0 ]; then
  echo "ERROR: This script must be run as root."
  echo "Please run using: sudo ./switch_sd.sh"
  exit 1
fi

# === CONFIGURATION ===
USER_HOME="/home/sovol"
MKS_CLIENT_PATH="${USER_HOME}/printer_data/build/mksclient"

echo "============================================="
echo "   RESTORE NATIVE UI (SOVOL/MKS)"
echo "   Reverting KlipperScreen & Network changes"
echo "============================================="

# 1. Disable KlipperScreen
echo "[1/4] Stopping and disabling KlipperScreen..."
systemctl stop KlipperScreen
systemctl disable KlipperScreen

# Kill any leftover background processes
killall Xvfb fbcopy touch_bridge.py 2>/dev/null

# 2. Restore Native UI (MKS Client)
echo "[2/4] Restoring mksclient permissions..."
if [ -f "$MKS_CLIENT_PATH" ]; then
    chmod +x "$MKS_CLIENT_PATH"
    echo "mksclient is now executable."
else
    echo "WARNING: mksclient not found at $MKS_CLIENT_PATH"
fi

# 3. Revert Network Configuration
# We need to disable NetworkManager and restore legacy configs
# so the native UI menus can control Wi-Fi again.
echo "[3/4] Reverting network configuration..."

# Disable Network Manager
systemctl stop NetworkManager
systemctl disable NetworkManager

# Restore /etc/network/interfaces
if [ -f /etc/network/interfaces.bak ]; then
    mv /etc/network/interfaces.bak /etc/network/interfaces
    echo "Restored interfaces config."
fi

# Restore wpa_supplicant-wlan0.conf
if [ -f /etc/wpa_supplicant/wpa_supplicant-wlan0.conf.bak ]; then
    mv /etc/wpa_supplicant/wpa_supplicant-wlan0.conf.bak /etc/wpa_supplicant/wpa_supplicant-wlan0.conf
    echo "Restored wpa_supplicant config."
fi

# Unmask and re-enable legacy services
systemctl unmask wpa_supplicant@wlan0
systemctl enable wpa_supplicant@wlan0
systemctl enable dhcpcd

# 4. Reboot
echo "[4/4] Rebooting..."
echo "System will reboot in 3 seconds. The native screen should appear."
sleep 3
dd if=/dev/zero of=/dev/fb0
reboot -f