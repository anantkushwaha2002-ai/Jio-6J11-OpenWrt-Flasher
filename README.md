<div align="center">

# JioRouter 6x11 Series — 1-Click OpenWrt Auto Flasher

**Automated Windows SSH Unlock, Full 32-Partition NAND Backup & Safe Idle-Slot OpenWrt Flasher for Jio AX6000 (`6x11` Series)**

![Platform](https://img.shields.io/badge/Platform-Windows%2010%20%2F%2011-0078D6?style=for-the-badge&logo=windows)
![Target](https://img.shields.io/badge/Target-Qualcomm%20IPQ95xx%20(6x11)-orange?style=for-the-badge)
![OpenWrt](https://img.shields.io/badge/Firmware-OpenWrt%20SNAPSHOT-00B5E2?style=for-the-badge&logo=openwrt)
![Python](https://img.shields.io/badge/Python-3.8%2B%20Auto--Setup-3776AB?style=for-the-badge&logo=python&logoColor=white)

</div>

---

> [!IMPORTANT]
> **Standalone OpenWrt Flasher Only:** This repository **only** unlocks stock SSH, backs up your router, and flashes OpenWrt firmware. It does **not** install RadMonv2 or Captive Portal. After OpenWrt permanent flash completes, run `RadMon_Setup.bat` from your RadMon setup repository separately if needed.

---

## Supported Router Models (`6x11` AX6000 Series)

Designed for **JioRouter AX6000 (`JIDU6x11` / `6x11` series)** running Qualcomm `ipq95xx` hardware and stock Jio firmware (`R3.0+`):

| Model / Variant | Target SoC | Stock Web IP | Default Credentials | OpenWrt RAM IP |
| :--- | :--- | :--- | :--- | :--- |
| **JIDU6111** (`6111`) | Qualcomm `ipq95xx` | `https://192.168.31.1` | `admin` / `Jiocentrum` | `http://192.168.1.1` |
| **JIDU6411** (`6411`) | Qualcomm `ipq95xx` | `https://192.168.31.1` | `admin` / `Jiocentrum` | `http://192.168.1.1` |
| **JIDU6811** (`6811`) | Qualcomm `ipq95xx` | `https://192.168.31.1` | `admin` / `Jiocentrum` | `http://192.168.1.1` |
| **JIDU6911** (`6911`) | Qualcomm `ipq95xx` | `https://192.168.31.1` | `admin` / `Jiocentrum` | `http://192.168.1.1` |
| **JIDU6J11** (`6J11`) | Qualcomm `ipq95xx` | `https://192.168.31.1` | `admin` / `Jiocentrum` | `http://192.168.1.1` |

> [!NOTE]
> The bundled image (`openwrt-qualcommbe-ipq95xx-jiorouter6j11_ax6000-jidu6j11-*`) is built for `qualcommbe/ipq95xx` `6x11` AX6000 boards. Before flashing any new board variant, the script runs full UBI, MTD size, U-Boot environment, and SHA-256 pre-flight checks automatically and saves all 32 partitions first.

---

## Key Features & Safety Protections

- **True 1-Click Automation (`Start_6J11_Auto_Flash.bat`):** Run one batch file — everything up to OpenWrt RAM boot runs automatically after a single confirmation.
- **Auto Dependency Setup (`Step [0/4]`):** Automatically detects Python 3 (or installs Python 3.12 via `winget`), installs `requests` + `pyreadline3`, and checks Windows `scp.exe` & `certutil.exe` **before** touching the router.
- **Zero-Overwrite Timestamped Backups:** Saves `mtd0`–`mtd31`, `mtd27` MFG strings, and `fw_printenv` into `backups\6J11_Backup_YYYYMMDD_HHMMSS\` before writing a single byte to flash.
- **Idle-Slot Safe Flashing (`rootfs` <-> `rootfs_1`):** Detects the currently booted slot from `/proc/cmdline` and formats **only the idle slot** so the active stock Jio partition remains untouched.
- **Multi-Layer Verification:**
  1. Verifies `UBI#` header magic and confirms image fits inside target MTD partition.
  2. Verifies local `certutil` SHA-256 matches router `sha256sum` AND exact byte count (`wc -c`).
  3. Re-attaches written slot with `ubiattach` to confirm the `kernel` volume exists **before** modifying `fw_setenv`.
  4. Reads back `mtdids`, `mtdparts`, and `bootcmd` via `fw_printenv` before rebooting.

---

## Automated Workflow

```mermaid
flowchart LR
    A["Step 0/4: PC Dependencies\n(Python 3, requests, scp)"] --> B["Step 1/4: Unlock Root SSH\n(WCGI -> dropbear -B)"]
    B --> C["Step 2/4: Full Backup\n(mtd0-mtd31 + U-Boot env)"]
    C --> D["Step 3/4: Verify & Flash\n(SHA-256 + Idle Slot UBI)"]
    D --> E["Step 4/4: Boot OpenWrt RAM\n(192.168.1.1 -> LuCI Flash)"]
```

---

## Repository Contents

| File | Purpose |
| :--- | :--- |
| `Start_6J11_Auto_Flash.bat` | Master 1-click Windows launcher (orchestrates Steps 0–4) |
| `maxshell_daddy.py` | Unlocks blank-password root SSH (`dropbear -B`) via stock Jio Web UI |
| `flash_6j11_firmware.sh` | Router-side pre-flight validation, `ubiformat`, `ubiattach` & `fw_setenv` |
| `plink.exe` | Bundled PuTTY CLI SSH tool for unattended `mtd` backups & commands |
| `openwrt-...-initramfs-factory.ubi` | OpenWrt RAM-boot factory UBI image |
| `openwrt-...-squashfs-sysupgrade.bin` | OpenWrt permanent sysupgrade image (for final LuCI step) |
| `.gitignore` | Excludes private per-router `backups/`, logs, and Python cache |

---

## Quick Start Guide (Windows)

### 1. Prepare Stock Jio Router
1. Factory-reset your Jio `6x11` router and connect an Ethernet cable from a router **LAN port** to your Windows PC.
2. Open `https://192.168.31.1` in a browser and finish the initial setup wizard if not already done (default admin password after reset: **`Jiocentrum`**).

### 2. Run 1-Click Auto Flasher
1. Double-click **`Start_6J11_Auto_Flash.bat`**.
2. Press **`ENTER`** to accept the default Jio admin password (`Jiocentrum`), or enter your custom password.
3. Type **`Y`** when prompted to start the automatic sequence.
4. Wait until Step `[4/4]` finishes — the router will reboot into OpenWrt RAM at **`http://192.168.1.1/`** and your browser will automatically open the **Flash Firmware** page:
   `http://192.168.1.1/cgi-bin/luci/admin/system/flash`

### 3. Final Manual Step (Permanent OpenWrt Flash)
1. In OpenWrt LuCI, log in with username **`root`** and **blank password** (leave password empty and click **Log in**).
2. Click **Flash image...** -> **Browse**.
3. Select the exact file printed on screen by the script:
   `openwrt-qualcommbe-ipq95xx-jiorouter6j11_ax6000-jidu6j11-squashfs-sysupgrade.bin`
4. Confirm and flash. Wait ~2 minutes for OpenWrt to finish rebooting into permanent storage.

> [!WARNING]
> **Do not power off or unplug the router** during `ubiformat` (Step 3/4) or during the final `sysupgrade.bin` flash in LuCI. Always keep the generated `backups\6J11_Backup_...` folder safe on your PC.

---

## Troubleshooting

- **Router not reachable at `192.168.31.1`:** Ensure Ethernet is plugged into a LAN port (not WAN) and Wi-Fi isn't routing `192.168.31.x` elsewhere.
- **OpenWrt page didn't open automatically after Step 4/4:** Wait ~30 seconds, check that your PC Ethernet adapter has received a `192.168.1.x` IP, and open `http://192.168.1.1/cgi-bin/luci/admin/system/flash` manually.
- **Fresh Windows PC without Python:** Make sure the PC temporarily has internet (e.g., via Wi-Fi) during Step `[0/4]` so `winget` and `pip` can auto-install Python 3 + dependencies before flashing.
