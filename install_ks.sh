#!/bin/bash

if [ "$EUID" -ne 0 ]; then
  echo "ERROR: This script must be run as root."
  echo "Please run using: sudo ./install_ks.sh"
  exit 1
fi


# === PLUS ACE PRE-FLIGHT (abort before changing anything) ===
echo "Running pre-flight checks..."
FB=$(cat /sys/class/graphics/fb0/virtual_size 2>/dev/null)
BPP=$(cat /sys/class/graphics/fb0/bits_per_pixel 2>/dev/null)
if [ "$FB" != "480,272" ] || [ "$BPP" != "32" ]; then
  echo "ERROR: framebuffer is '$FB' @ ${BPP}bpp, expected 480,272 @ 32bpp."
  echo "This adaptation targets the SV06 Plus Ace stock panel. Aborting."
  exit 1
fi
if ! grep -q "Goodix" /proc/bus/input/devices; then
  echo "ERROR: Goodix touch controller not found. Aborting."
  exit 1
fi
FREE_MB=$(df -m / | awk 'NR==2 {print $4}')
if [ "$FREE_MB" -lt 800 ]; then
  echo "ERROR: only ${FREE_MB}MB free on /, need >= 800MB. Aborting."
  exit 1
fi
PRINT_STATE=$(curl -s -m 5 "http://localhost:7125/printer/objects/query?print_stats" | grep -o '"state": *"[a-z]*"' | head -1)
case "$PRINT_STATE" in
  *printing*|*paused*)
    echo "ERROR: a print is active ($PRINT_STATE). This installer reboots the system. Aborting."
    exit 1;;
esac
if ! apt-get update -y; then
  echo "ERROR: apt-get update failed. If it mentions bullseye-backports, comment out"
  echo "the backports lines in /etc/apt/sources.list (dead suite on vendor mirrors)."
  exit 1
fi
echo "Pre-flight OK: panel 480x272@32, Goodix touch, ${FREE_MB}MB free, apt healthy."
# ============================================================

# === CONFIGURATION ===
USER_HOME="/home/sovol"
USER_NAME="sovol"
KS_DIR="${USER_HOME}/KlipperScreen"
MKS_CLIENT_PATH="${USER_HOME}/printer_data/build/mksclient"

echo "============================================="
echo "   KLIPPERSCREEN INSTALLER (SOVOL SV06 PLUS ACE)"
echo "   Plus-Ace adaptation: no network changes, service-level UI switch"
echo "                  by Rybak27"
echo "============================================="

# 1. Update and Unhold Packages
echo "[1/10] Unholding vendor-pinned X packages..."
apt-mark unhold xserver-common xserver-xorg-core xserver-xorg-legacy 2>/dev/null

# 2. Install Dependencies
echo "[2/10] Installing system dependencies..."
apt-get install -y \
  xinit xinput x11-xserver-utils \
  xserver-xorg-input-evdev xserver-xorg-input-libinput \
  xserver-xorg-legacy xserver-xorg-video-fbdev \
  build-essential libx11-dev \
  python3-evdev xdotool xvfb \
  git

# 3. Install KlipperScreen
echo "[3/10] Cloning and installing KlipperScreen..."
if [ ! -d "$KS_DIR" ]; then
    sudo -u $USER_NAME git clone https://github.com/KlipperScreen/KlipperScreen.git $KS_DIR
fi
# Run the official installer as the user to generate the initial service file
sudo -u $USER_NAME $KS_DIR/scripts/KlipperScreen-install.sh

# 4. Compile fbcopy (CPU-efficient screen copier)
echo "[4/10] Compiling fbcopy..."
cd $USER_HOME
cat << 'EOF' > fbcopy.c
#include <X11/Xlib.h>
#include <X11/Xutil.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <fcntl.h>
#include <sys/mman.h>
#include <linux/fb.h>
#include <sys/ioctl.h>
#include <stdint.h>

int main(int argc, char* argv[]) {
    int rotation = 0;
    if (argc > 1 && strcmp(argv[1], "180") == 0) rotation = 180;
    
    Display* dpy = XOpenDisplay(":1");
    if (!dpy) return 1;
    
    Window root = RootWindow(dpy, DefaultScreen(dpy));
    int fbfd = open("/dev/fb0", O_RDWR);
    if (fbfd == -1) return 1;
    
    struct fb_var_screeninfo vinfo;
    ioctl(fbfd, FBIOGET_VSCREENINFO, &vinfo);
    long screensize = vinfo.xres * vinfo.yres * vinfo.bits_per_pixel / 8;
    
    char* fbp = (char*)mmap(0, screensize, PROT_READ | PROT_WRITE, MAP_SHARED, fbfd, 0);
    if ((long)fbp == -1) return 1;
    
    XImage* image;
    int pixel_count = vinfo.xres * vinfo.yres;
    
    while (1) {
        image = XGetImage(dpy, root, 0, 0, vinfo.xres, vinfo.yres, AllPlanes, ZPixmap);
        if (image) {
            if (rotation == 180) {
                uint32_t *src = (uint32_t *)image->data;
                uint32_t *dst = (uint32_t *)fbp;
                for (int i = 0; i < pixel_count; i++) {
                    dst[i] = src[pixel_count - 1 - i];
                }
            } else {
                memcpy(fbp, image->data, screensize);
            }
            XDestroyImage(image);
        }
        usleep(40000); // ~25 FPS
    }
    return 0;
}
EOF

# Compile
gcc fbcopy.c -o fbcopy -lX11 -O3
chmod +x fbcopy
chown $USER_NAME:$USER_NAME fbcopy
rm fbcopy.c
echo "fbcopy compiled successfully."

# 5. Create Helper Scripts
echo "[5/10] Creating Touch Bridge and Launch scripts..."

# 5.1 Touch Bridge (Python script to map touch events to X11 with Kinetic Scrolling)
cat << 'EOF' > $KS_DIR/scripts/touch_bridge.py
#!/usr/bin/env python3
import evdev
from evdev import ecodes
import subprocess
import sys
import time
import os

# === SETTINGS ===
DEVICE_PATH = '/dev/input/event0' # Standard Goodix path
WIDTH = 480; HEIGHT = 272; ROTATION_180 = True
SCROLL_DIVIDER = 40; DEAD_ZONE = 10
# ================

dev = None
while dev is None:
    try:
        dev = evdev.InputDevice(DEVICE_PATH)
    except:
        time.sleep(1)

# Open pipe to xdotool
os.environ["DISPLAY"] = ":1"
xdo_proc = subprocess.Popen(['xdotool', '-'], stdin=subprocess.PIPE, encoding='utf-8', bufsize=0)

def send_xdo(cmd):
    try:
        xdo_proc.stdin.write(cmd + "\n"); xdo_proc.stdin.flush()
    except: pass

x = 0; y = 0; start_x = 0; start_y = 0
is_touching = False; has_scrolled = False; scroll_accumulator = 0
abs_x_max = WIDTH; abs_y_max = HEIGHT

try:
    abs_info = dev.capabilities()[ecodes.EV_ABS]
    if ecodes.ABS_MT_POSITION_X in abs_info:
        abs_x_max = abs_info[ecodes.ABS_MT_POSITION_X].max
        abs_y_max = abs_info[ecodes.ABS_MT_POSITION_Y].max
    elif ecodes.ABS_X in abs_info:
        abs_x_max = abs_info[ecodes.ABS_X].max
        abs_y_max = abs_info[ecodes.ABS_Y].max
except: pass

def get_coords(raw_x, raw_y):
    if abs_x_max > 0: cx = int((raw_x / abs_x_max) * WIDTH)
    else: cx = raw_x
    if abs_y_max > 0: cy = int((raw_y / abs_y_max) * HEIGHT)
    else: cy = raw_y
    if ROTATION_180: cx = WIDTH - cx; cy = HEIGHT - cy
    return max(0, min(cx, WIDTH)), max(0, min(cy, HEIGHT))

for event in dev.read_loop():
    if event.type == ecodes.EV_ABS:
        if event.code in [ecodes.ABS_X, ecodes.ABS_MT_POSITION_X]: x = event.value
        elif event.code in [ecodes.ABS_Y, ecodes.ABS_MT_POSITION_Y]: y = event.value
        if is_touching:
            curr_x, curr_y = get_coords(x, y)
            dy = curr_y - start_y
            if abs(dy) > DEAD_ZONE:
                if not has_scrolled:
                    send_xdo(f"mousemove {curr_x} {curr_y}")
                    has_scrolled = True
                scroll_accumulator += dy
                while abs(scroll_accumulator) >= SCROLL_DIVIDER:
                    if scroll_accumulator > 0:
                        send_xdo("click 4"); scroll_accumulator -= SCROLL_DIVIDER
                    else:
                        send_xdo("click 5"); scroll_accumulator += SCROLL_DIVIDER
                start_y = curr_y
    elif event.type == ecodes.EV_KEY and event.code == ecodes.BTN_TOUCH:
        if event.value == 1: 
            is_touching = True; has_scrolled = False; scroll_accumulator = 0
            start_x, start_y = get_coords(x, y)
        else:
            is_touching = False
            if not has_scrolled:
                cx, cy = get_coords(x, y)
                send_xdo(f"mousemove {cx} {cy} click 1")
EOF

# 5.2 Launch Script (Orchestrator)
cat << 'EOF' > $KS_DIR/scripts/launch_KlipperScreen.sh
#!/bin/bash

# 1. Cleanup
killall Xvfb Xorg mksclient fbcopy 2>/dev/null
pkill -f "screen.py"
pkill -f "touch_bridge.py"

# 2. Init Screen
echo 0 > /sys/class/graphics/fb0/blank 2>/dev/null

# 3. Lightweight X-Server (Xvfb)
Xvfb :1 -screen 0 480x272x24 &

export DISPLAY=:1
export LIBGL_ALWAYS_SOFTWARE=1
# Enable touch emulation mode for GTK (Kinetic Scrolling)
export GTK_TEST_TOUCHSCREEN_MODE=1

sleep 3

# 4. Start KlipperScreen
export PYTHONPATH=/home/sovol/.KlipperScreen-env/lib/python3.9/site-packages:$PYTHONPATH
/home/sovol/.KlipperScreen-env/bin/python /home/sovol/KlipperScreen/screen.py &

sleep 5

# 5. Kill Stock UI
killall -9 mksclient 2>/dev/null

# 6. Start Framebuffer Copy
if [ -f /home/sovol/fbcopy ]; then
    /home/sovol/fbcopy 180 &
fi

# 7. Start Touch Driver
/usr/bin/python3 /home/sovol/KlipperScreen/scripts/touch_bridge.py &
wait
EOF

# Set permissions
chmod +x $KS_DIR/scripts/launch_KlipperScreen.sh
chown $USER_NAME:$USER_NAME $KS_DIR/scripts/launch_KlipperScreen.sh
chown $USER_NAME:$USER_NAME $KS_DIR/scripts/touch_bridge.py

# 6. Disable Stock MKS Client
echo "[6/10] Disabling stock UI service (makerbase-client)..."
# The vendor unit has Restart=always, so chmod-ing the binary would just
# create a respawn loop. Its start.sh also purges ARM toolchains at every
# boot; disabling the service stops that too. Binary stays untouched for
# easy revert.
systemctl disable --now makerbase-client 2>/dev/null || true

echo "[7/10] Patching KlipperScreen service..."
SERVICE_FILE="/etc/systemd/system/KlipperScreen.service"
if [ -f "$SERVICE_FILE" ]; then
    # Change User/Group to root
    sed -i 's/^User=.*$/User=root/' "$SERVICE_FILE"
    sed -i 's/^Group=.*$/Group=root/' "$SERVICE_FILE"
    
    # Comment out the TTY check which fails on Rockchip
    sed -i 's/^ConditionPathExists/#ConditionPathExists/' "$SERVICE_FILE"
    
    systemctl daemon-reload
    echo "Service patched successfully."
else
    echo "Warning: Service file not found!"
fi

# 8. Enable Service
echo "[8/10] Enabling KlipperScreen service..."
sudo systemctl enable KlipperScreen

# 9. Network: deliberately untouched
echo "[9/10] Network configuration left untouched (vendor makerbase-wlan0 manages Wi-Fi)."
# The upstream installer migrates to NetworkManager here. On the Plus Ace the
# vendor Wi-Fi stack (makerbase-wlan0.service) works and the machine is often
# administered over that Wi-Fi - replacing it mid-install risks cutting the
# connection. Wi-Fi setup stays available via Mainsail/SSH.

# 10. Finalize
echo "[10/10] Rebooting..."
echo "Installation complete. System will reboot in 2 seconds."
sleep 2
sudo reboot now