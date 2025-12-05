# KlipperScreen Installer for Sovol SV06 Ace

![](images/1.jpg)

This repository contains an automated installation script for **KlipperScreen** on the **Sovol SV06 Ace** 3D printer.

**Key Feature:**
**No hardware modification is required** for this installation. KlipperScreen will work on the **stock touchscreen**. You do not need an HDMI screen, an Android tablet, or a board replacement.

The script has been tested on a clean system with firmware version **19.0**.

---

> [!CAUTION]
> **WARNING: USE AT YOUR OWN RISK.**
>
> The script author is not responsible for damage to your equipment, loss of configuration settings, or interrupted prints.
> By downloading and running this script, you acknowledge that you understand the risks, possess basic Linux/SSH skills, and know what you are doing.

---

## 🛠 How it Works (Technical Details)

The stock Linux kernel on the Sovol SV06 Ace is stripped down and lacks Virtual Terminal (VT) support, making a standard Xorg startup impossible.
This installer bypasses these limitations using the following method:

1.  **Xvfb:** Runs a virtual graphics server in RAM.
2.  **fbcopy:** Uses a specially compiled C utility to directly copy the image from memory to the screen framebuffer (`/dev/fb0`) with minimal CPU load.
3.  **Touch Bridge:** A Python script intercepts touch events from the screen (`/dev/input/event0`) and emulates mouse/finger behavior inside the virtual server, including support for **kinetic scrolling** (smartphone-style).
4.  **Network Manager:** The script correctly replaces the legacy network management system with NetworkManager, enabling the Wi-Fi configuration interface within KlipperScreen.

---

## 📋 Preparation

Before starting the installation, perform the following steps:

1.  **Backup:** Create backups of your printer configuration files (`printer.cfg`, etc.) if you have modified them.
2.  **Firmware:** Ensure you have a fresh firmware version installed (tested on v19.0).
3.  **Network:** Ensure the printer has a stable Wi-Fi connection.
4.  **Plan B:** Download the recovery package from SOVOL in advance, just in case something goes wrong.
    *   [Link to firmware and instructions (Google Drive)](https://drive.google.com/drive/folders/1bf8k1qVO31uq0BIBq4jQVR3mAjd2UuXu)
5.  **Time:** Be patient. The installation involves compiling and downloading packages, which may take **up to 30 minutes**.

---

## 🚀 Installation

### 1. Connection
Connect to the printer via SSH.
*   **User:** `sovol`
*   **Password:** `sovol`

### 2. Download
Clone the repository (or create the script file manually) and make it executable:

```bash
git clone https://github.com/r8ceh/klipperscreen_sovol_sv06_ace.git
cd klipperscreen_sovol_sv06_ace
chmod +x install_ks.sh switch_ns.sh switch_ks.sh
```

### 3. Run
Run the main installation script:

```bash
sudo ./install_ks.sh
```

### 4. Interactive KlipperScreen Installation
During the process, the script will launch the official KlipperScreen installer. You will need to answer the questions in the terminal as follows:

1.  **Install standalone?**
    > `Y` (and press Enter)
    *Note: We are installing it as a service.*

2.  **Backend Xserver or Wayland (cage)?**
    > `X` (and press Enter)
    *Note: We are using Xserver (via Xvfb).*

3.  **Install NetworkManager for the network panel?**
    > `N` (and press Enter)
    *Note: **Important!** Answer "No". Our script will install and configure NetworkManager independently later to avoid conflicts.*

### 5. Completion
After installing the packages, network configuration will begin.
*   **Attention:** The SSH connection **will drop** because `wpa_supplicant` is being replaced by `Network Manager`. This is normal.
*   The printer display may turn off or show "garbage/static" at this moment.
*   Wait about 2-3 minutes. The printer should reboot automatically.

**Signs of Success:**
If you see the KlipperScreen interface after the reboot — congratulations! 🎉

![](images/2.jpg)

---

## 🔄 Switching Interfaces

You can switch between KlipperScreen and the stock Sovol (MKS) interface at any time.

### Revert to Stock Interface (Native Screen)
If you want to temporarily disable KlipperScreen and return to the factory menu:

```bash
sudo ./switch_ns.sh
```
*   The printer will reboot.
*   Network settings will revert to the legacy format (so the stock Wi-Fi menu works).

### Return to KlipperScreen
To activate KlipperScreen again:

```bash
sudo ./switch_ks.sh
```
*   The printer will reboot.
*   Network management will switch back to Network Manager.

---

## 📂 Files in the Repository

*   `install_ks.sh` — Main installation script.
*   `switch_ns.sh` — Script to rollback to the stock interface.
*   `switch_ks.sh` — Script to return to KlipperScreen.

---

## 🪲 Bugs
*   Tell me

---

## ☕ Support

If you want to thank me, here is my USDT (TON) wallet:
`UQCthyNmQDuGPR4z8oTHhsLV_xzoxAg9s4hwb-waYLOcoqzK`