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
echo "   SWITCH TO KLIPPERSCREEN (TOGGLE MODE)"
echo "   Disabling Stock UI -> Enabling KS"
echo "============================================="

# 1. Disable Stock UI (MKS Client)
echo "[1/4] Disabling stock MKS Client..."
if [ -f "$MKS_CLIENT_PATH" ]; then
    chmod -x "$MKS_CLIENT_PATH"
    killall mksclient 2>/dev/null
    echo "mksclient disabled."
else
    echo "Warning: mksclient binary not found."
fi

# 2. Switch Network to NetworkManager
# We need to hide legacy configs again so NM can manage the device
echo "[2/4] Switching networking to NetworkManager..."

# Stop legacy services
systemctl stop dhcpcd 2>/dev/null
systemctl disable dhcpcd 2>/dev/null
systemctl mask wpa_supplicant@wlan0 2>/dev/null

# Backup legacy interfaces (if they exist)
if [ -f /etc/network/interfaces ]; then
    mv /etc/network/interfaces /etc/network/interfaces.bak
    echo "Hidden legacy interfaces config."
fi

# Backup legacy wpa config
if [ -f /etc/wpa_supplicant/wpa_supplicant-wlan0.conf ]; then
    mv /etc/wpa_supplicant/wpa_supplicant-wlan0.conf /etc/wpa_supplicant/wpa_supplicant-wlan0.conf.bak
    echo "Hidden legacy wpa_supplicant config."
fi

# Enable NetworkManager
systemctl unmask NetworkManager 2>/dev/null
systemctl enable NetworkManager
systemctl restart NetworkManager

# 3. Enable KlipperScreen
echo "[3/4] Enabling KlipperScreen service..."
systemctl unmask KlipperScreen 2>/dev/null
systemctl enable KlipperScreen

# 4. Reboot
echo "[4/4] Rebooting..."
echo "System will reboot in 3 seconds. KlipperScreen should appear."
sleep 3
dd if=/dev/zero of=/dev/fb0
reboot -f