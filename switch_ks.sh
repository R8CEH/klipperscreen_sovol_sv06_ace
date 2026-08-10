#!/bin/bash
# Switch stock UI -> KlipperScreen (SV06 Plus Ace adaptation:
# service-level toggle, no network changes, print-safety guard)

if [ "$EUID" -ne 0 ]; then
  echo "ERROR: run as root: sudo ./switch_ks.sh"
  exit 1
fi

echo "============================================="
echo "   SWITCH TO KLIPPERSCREEN (SV06 PLUS ACE)"
echo "============================================="

# 0. Refuse while printing (this script reboots the SoC)
PRINT_STATE=$(curl -s -m 5 "http://localhost:7125/printer/objects/query?print_stats" | grep -o '"state": *"[a-z]*"' | head -1)
case "$PRINT_STATE" in
  *printing*|*paused*)
    echo "ERROR: a print is active ($PRINT_STATE). Refusing to switch/reboot."
    exit 1;;
esac

# 1. Disable stock UI service (Restart=always would respawn mksclient)
echo "[1/3] Disabling makerbase-client..."
systemctl disable --now makerbase-client 2>/dev/null || true

# 2. Enable KlipperScreen
echo "[2/3] Enabling KlipperScreen..."
systemctl unmask KlipperScreen 2>/dev/null
systemctl enable KlipperScreen

# 3. Reboot
echo "[3/3] Rebooting in 3 seconds; KlipperScreen should appear."
sleep 3
reboot
