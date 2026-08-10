#!/bin/bash
# Switch KlipperScreen -> stock UI (SV06 Plus Ace adaptation:
# service-level toggle, no network changes, print-safety guard)

if [ "$EUID" -ne 0 ]; then
  echo "ERROR: run as root: sudo ./switch_ns.sh"
  exit 1
fi

echo "============================================="
echo "   RESTORE VENDOR UI (SV06 PLUS ACE)"
echo "============================================="

# 0. Refuse while printing (this script reboots the SoC)
PRINT_STATE=$(curl -s -m 5 "http://localhost:7125/printer/objects/query?print_stats" | grep -o '"state": *"[a-z]*"' | head -1)
case "$PRINT_STATE" in
  *printing*|*paused*)
    echo "ERROR: a print is active ($PRINT_STATE). Refusing to switch/reboot."
    exit 1;;
esac

# 1. Disable KlipperScreen
echo "[1/3] Disabling KlipperScreen..."
systemctl stop KlipperScreen 2>/dev/null
systemctl disable KlipperScreen 2>/dev/null
killall Xvfb fbcopy 2>/dev/null
pkill -f touch_bridge.py 2>/dev/null

# 2. Re-enable vendor UI service
echo "[2/3] Re-enabling makerbase-client..."
systemctl enable makerbase-client

# 3. Reboot
echo "[3/3] Rebooting in 3 seconds; the vendor screen should appear."
echo "NOTE: vendor mode re-activates start.sh, which purges ARM cross"
echo "compilers (gcc-arm-none-eabi) at every boot - vendor behavior."
sleep 3
reboot
