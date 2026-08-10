# SV06 Plus Ace adaptation notes

This branch adapts the SV06 Ace installer for the **SV06 Plus Ace**. Verified on a
Plus Ace reference machine (2026-08): panel and touch are identical to the Ace
(480×272 @ 32bpp framebuffer, Goodix touch on event0, Python 3.9 / Debian 11), so the
rendering pipeline (Xvfb + fbcopy + touch bridge) is unchanged. What changed and why:

## Changes vs. upstream (R8CEH)

1. **No network changes at all.** The upstream installer/switch scripts migrate Wi-Fi to
   NetworkManager (masking wpa_supplicant, truncating configs). On the Plus Ace, Wi-Fi
   is run by the vendor's `makerbase-wlan0.service` and the machine is typically
   administered over that Wi-Fi — replacing the stack mid-install can cut your
   connection. All network steps are removed; Wi-Fi management stays with the vendor
   stack (configure via Mainsail/SSH).

2. **Service-level UI switch instead of chmod.** The Plus Ace runs the stock UI through
   `makerbase-client.service` with `Restart=always` — de-executabling the binary just
   creates a 1-second respawn loop. The scripts now `systemctl disable --now
   makerbase-client` / `enable` it, leaving the vendor binary untouched.

3. **Pre-flight gate.** The installer aborts (before changing anything) unless: panel is
   480×272 @ 32bpp, Goodix touch present, ≥ 800 MB free disk, no active print, and
   `apt-get update` succeeds (hint included for the dead `bullseye-backports` suite on
   the vendor's mirrors).

4. **Print-safety guard** in both switch scripts (they reboot the SoC; refuse while
   printing/paused).

5. Removed the `/dev/fb` zero/random writes (wrong device node; cosmetic anyway) and
   `reboot -f` softened to `reboot`.

## Worth knowing (vendor behavior)

The vendor's `start.sh` (run by `makerbase-client.service`) **uninstalls ARM cross
compilers on every boot** (`apt-get remove --purge gcc-arm-none-eabi
libnewlib-arm-none-eabi`). In KlipperScreen mode that service is disabled, so the purge
stops; switching back to vendor mode resumes it.

## Requirements

- SV06 Plus Ace, SSH access as `sovol`, printer idle, ~30 min, stable connection.
- Working `apt` (see backports hint above).
