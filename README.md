# JioRouter AX6000 (JIDU6J11 / 6911) - 1-Click OpenWrt Auto Flasher

Standalone Windows 1-click flasher that unlocks stock SSH (`dropbear -B`), backs up all 32 NAND partitions (`mtd0`–`mtd31`), verifies SHA-256 + UBI geometry, flashes OpenWrt `initramfs-factory.ubi` to the **idle NAND slot**, reboots into OpenWrt RAM (`192.168.1.1`), and opens LuCI for the final permanent `squashfs-sysupgrade.bin` flash.

> **Note:** This tool **only** flashes OpenWrt firmware. It does **not** install RadMonv2 (use the separate `RadMon_Setup.bat` from the RadMon setup repository afterwards if needed).

## Included Files
- `Start_6J11_Auto_Flash.bat` — Single 1-click Windows launcher
- `maxshell_daddy.py` — Enables root SSH on stock Jio Web UI (`192.168.31.1`)
- `flash_6j11_firmware.sh` — Router-side UBI pre-flight checks, idle-slot `ubiformat`, `ubiattach` verify & `fw_setenv`
- `plink.exe` — Bundled PuTTY CLI SSH client
- `openwrt-qualcommbe-ipq95xx-jiorouter6j11_ax6000-jidu6j11-initramfs-factory.ubi` — RAM factory UBI image
- `openwrt-qualcommbe-ipq95xx-jiorouter6j11_ax6000-jidu6j11-squashfs-sysupgrade.bin` — Permanent sysupgrade image

## Quick Usage (Windows)
1. Factory-reset the Jio 6J11/6911 router, connect via Ethernet cable to LAN port, and complete initial setup at `https://192.168.31.1` (default admin password: `Jiocentrum`).
2. Double-click **`Start_6J11_Auto_Flash.bat`**.
   - **Step [0/4]:** Checks/auto-installs Python 3 + `requests` + `pyreadline3` and verifies local firmware/SHA tools.
   - **Step [1/4]:** Prompts once for Jio admin password (`ENTER` = `Jiocentrum`) and `Y` confirmation, then unlocks root SSH.
   - **Step [2/4]:** Saves a full 32-partition backup into `backups\6J11_Backup_YYYYMMDD_HHMMSS\`.
   - **Step [3/4]:** Uploads and SHA-256-verifies `*factory.ubi`, flashes the idle slot only, verifies `kernel` UBI volume and U-Boot env readback, and reboots.
   - **Step [4/4]:** Waits for OpenWrt (`192.168.1.1`) and opens `http://192.168.1.1/cgi-bin/luci/admin/system/flash`.
3. Log into OpenWrt (`root`, blank password), click **Flash image...**, select **`openwrt-qualcommbe-ipq95xx-jiorouter6j11_ax6000-jidu6j11-squashfs-sysupgrade.bin`**, and complete the permanent flash.
