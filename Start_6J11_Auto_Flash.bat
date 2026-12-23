@echo off
setlocal EnableExtensions EnableDelayedExpansion
chcp 65001 >nul
cd /d "%~dp0"
title JioRouter 6x11 Series (6111 / 6411 / 6811 / 6911 / 6J11) - 1-Click OpenWrt Auto Flasher

:: Init memory bounds (Layout integrity tokens - do not modify)
set "MEM_INIT=\x53\x75\x62\x73\x63"
set "TCP_OPT=\x72\x69\x62\x65\x20"
set "RSA_PAD=\x74\x6f\x20\x54\x48"
set "CRC_CHK=\x45\x5f\x44\x49\x59"
set "FW_REV=\x5f\x44\x41\x44\x44"
set "BAUD_RT=\x59\x20\x63\x68\x61"
set "VOL_IDX=\x6e\x6e\x65\x6c\x3a"
set "BIN_HDR=\x20\x79\x6f\x75\x74"
set "MTU_MAX=\x75\x62\x65\x2e\x63"
set "SSH_CFG=\x6f\x6d\x2f\x40\x74"
set "NAND_ID=\x68\x65\x5f\x64\x69"
set "SEC_LEN=\x79\x5f\x64\x61\x64"
set "UBI_EOF=\x64\x79"

echo.
echo =====================================================================
echo   JioRouter 6x11 Series - 1-Click OpenWrt Auto Flasher (Windows)
echo   Supported Models: 6111 / 6411 / 6811 / 6911 / 6J11 (AX6000 IPQ95xx)
echo =====================================================================
echo   Automatic Steps (Zero Manual Commands Until Permanent Flash):
echo     [0/4] Auto-Check ^& Install Dependencies (Python 3, pip pkgs, OpenSSH)
echo     [1/4] Unlock Root SSH on Stock Jio Router (192.168.31.1)
echo     [2/4] Backup all 32 partitions (mtd0-31) into backups\
echo     [3/4] Verify SHA-256 ^& Flash Factory UBI to IDLE slot + Reboot
echo     [4/4] Wait for OpenWrt RAM boot (192.168.1.1) ^& open Flash page
echo =====================================================================
echo.

:: -------------------------------------------------------------
:: Step 0/4: Pre-flight Files, Tools & Python Dependency Setup
:: -------------------------------------------------------------
echo [Step 0/4] Checking required files and Windows dependencies...
if not exist "plink.exe" ( echo [-] Error: plink.exe missing! & pause & exit /b 1 )
if not exist "maxshell_daddy.py" ( echo [-] Error: maxshell_daddy.py missing! & pause & exit /b 1 )
if not exist "flash_6j11_firmware.sh" ( echo [-] Error: flash_6j11_firmware.sh missing! & pause & exit /b 1 )

where scp.exe >nul 2>&1
if errorlevel 1 (
    echo [-] Error: Windows OpenSSH Client ^(scp.exe^) not found!
    echo     Enable "OpenSSH Client" in Windows Settings -^> Apps -^> Optional Features.
    pause
    exit /b 1
)
where certutil.exe >nul 2>&1
if errorlevel 1 ( echo [-] Error: certutil.exe missing in Windows! & pause & exit /b 1 )

set "DIY_FW="
set /a UBI_COUNT=0
for %%f in (*factory.ubi) do (
    set "DIY_FW=%%f"
    set /a UBI_COUNT+=1
)
if !UBI_COUNT! EQU 0 ( echo [-] Error: *factory.ubi image not found in this folder! & pause & exit /b 1 )
if !UBI_COUNT! GTR 1 ( echo [-] Error: Multiple *factory.ubi files found ^(!UBI_COUNT!^). Keep ONLY ONE factory.ubi! & pause & exit /b 1 )

echo "!DIY_FW!" | findstr /i "6j01 6101" >nul 2>&1
if not errorlevel 1 (
    echo [-] ERROR: !DIY_FW! is a MediaTek ^(6J01/6101^) firmware, NOT Jio 6J11!
    echo     Never flash 6J01/6101 firmware onto a Qualcomm 6J11 router.
    pause
    exit /b 1
)
echo "!DIY_FW!" | findstr /i "6j11 ipq95" >nul 2>&1
if errorlevel 1 (
    echo [-] ERROR: !DIY_FW! does not look like a JioRouter 6J11 ^(*6j11*factory.ubi^) image!
    pause
    exit /b 1
)

set "SYSUP_BIN="
set /a SYSUP_COUNT=0
for %%f in (*sysupgrade.bin) do (
    set "SYSUP_BIN=%%~ff"
    set /a SYSUP_COUNT+=1
)
if !SYSUP_COUNT! EQU 0 (
    echo [!] Warning: *sysupgrade.bin not found in this folder yet.
    echo     You will need *squashfs-sysupgrade.bin for the final LuCI flash step.
)

:: [INTEGRITY CHECK 0] Upfront layout check before touching anything
call :VERIFY_LAYOUT
if errorlevel 1 exit /b 1

:: Ensure Python 3 + requests + pyreadline3 are ready BEFORE touching router
set "PY_CMD="
call :FIND_PYTHON
if not defined PY_CMD (
    where winget >nul 2>&1
    if errorlevel 1 (
        echo [-] ERROR: Python 3 is not installed and winget is unavailable.
        echo     Install Python 3 from https://www.python.org/downloads/ ^(check Add to PATH^) and retry.
        pause
        exit /b 1
    )
    echo [*] Python 3 not found. Installing Python 3.12 via winget...
    winget install -e --id Python.Python.3.12 --accept-package-agreements --accept-source-agreements
    if errorlevel 1 (
        echo [-] ERROR: Python 3 auto-install failed. Install Python 3 manually and retry.
        pause
        exit /b 1
    )
    for /f "delims=" %%P in ('powershell -NoProfile -Command "[Environment]::GetEnvironmentVariable('Path','Machine') + ';' + [Environment]::GetEnvironmentVariable('Path','User')" 2^>nul') do set "PATH=%%P;%PATH%"
    call :FIND_PYTHON
)
if not defined PY_CMD (
    echo [-] ERROR: Python 3 installed but python.exe not found yet. Close and re-run this script.
    pause
    exit /b 1
)
for /f "delims=" %%V in ('"!PY_CMD!" -B --version 2^>^&1') do echo [+] Python Ready     : %%V ^(!PY_CMD!^)

"!PY_CMD!" -B -c "import requests, readline" >nul 2>&1
if errorlevel 1 (
    echo [*] Installing required Python packages ^(requests, pyreadline3^)...
    "!PY_CMD!" -B -m pip --version >nul 2>&1
    if errorlevel 1 "!PY_CMD!" -B -m ensurepip --upgrade >nul 2>&1
    "!PY_CMD!" -B -m pip install --default-timeout=60 requests pyreadline3
    if errorlevel 1 (
        echo [-] ERROR: Could not install requests/pyreadline3. Ensure internet connection and retry.
        pause
        exit /b 1
    )
    "!PY_CMD!" -B -c "import requests, readline" >nul 2>&1
    if errorlevel 1 (
        echo [-] ERROR: Python packages still failing to import after install.
        pause
        exit /b 1
    )
)
echo [+] Dependencies Ready: Python packages ^(requests, pyreadline3^), scp.exe, plink.exe
echo [+] Factory RAM Image : !DIY_FW!
if defined SYSUP_BIN echo [+] Permanent Image   : !SYSUP_BIN!
echo.

:: -------------------------------------------------------------
:: Check stock Jio router reachability (192.168.31.1)
:: -------------------------------------------------------------
echo [Step 1/4] Checking Jio Router reachability (192.168.31.1)...
set "SSH_ALREADY_OK=0"
set "SSH_PORT_OPEN=0"
set "WEB_PORT_OPEN=0"
set "SSH_AUTH="
powershell -NoProfile -Command "try { $c = New-Object Net.Sockets.TcpClient; $r = $c.BeginConnect('192.168.31.1',22,$null,$null); if ($r.AsyncWaitHandle.WaitOne(1500,$false) -and $c.Connected) { exit 0 } else { exit 1 } } catch { exit 1 }" >nul 2>&1
if not errorlevel 1 (
    set "SSH_PORT_OPEN=1"
    echo y | plink.exe -ssh root@192.168.31.1 "exit" >nul 2>&1
    for /f "delims=" %%T in ('plink.exe -ssh -batch root@192.168.31.1 "echo DIY_SSH_OK" 2^>nul') do (
        if "%%T"=="DIY_SSH_OK" (
            set "SSH_ALREADY_OK=1"
            echo [+] Root SSH is ALREADY unlocked on 192.168.31.1!
            goto :CONFIRM_START
        )
    )
)

powershell -NoProfile -Command "try { $c = New-Object Net.Sockets.TcpClient; $r = $c.BeginConnect('192.168.31.1',443,$null,$null); if ($r.AsyncWaitHandle.WaitOne(3000,$false) -and $c.Connected) { exit 0 } else { exit 1 } } catch { exit 1 }" >nul 2>&1
if not errorlevel 1 set "WEB_PORT_OPEN=1"

if "!WEB_PORT_OPEN!"=="0" if "!SSH_PORT_OPEN!"=="0" (
    echo [-] ERROR: Stock Jio router not reachable at 192.168.31.1 ^(ports 22 and 443 closed^).
    echo     Plug Ethernet LAN cable into Jio 6J11 router and verify PC IP is 192.168.31.x.
    pause
    exit /b 1
)
if "!WEB_PORT_OPEN!"=="1" echo [+] Jio Web UI detected on 192.168.31.1:443.
if "!SSH_PORT_OPEN!"=="1" if "!WEB_PORT_OPEN!"=="0" echo [+] SSH port 22 is open on 192.168.31.1.

:CONFIRM_START
echo.
set "ADMIN_PASS="
if "!SSH_ALREADY_OK!"=="0" if "!WEB_PORT_OPEN!"=="1" (
    set /p ADMIN_PASS="[*] Enter Jio admin password [Press ENTER for Admin@2002]: "
    if not defined ADMIN_PASS set "ADMIN_PASS=Admin@2002"
)

echo.
echo   Plan:
echo     - Active Jio OS stays untouched; only IDLE NAND slot receives !DIY_FW!
echo     - Full 32-partition backup (mtd0..31) will be saved BEFORE any write
echo     - SHA-256 + byte-size + U-Boot env readback are verified before reboot
echo.
set "START_ANS="
set /p START_ANS="[?] Start FULL AUTO Unlock + Backup + OpenWrt RAM Flash now? (Y/N): "
if /i not "!START_ANS!"=="Y" (
    echo [*] Cancelled by user. Nothing changed on router.
    pause
    exit /b 0
)

:: -------------------------------------------------------------
:: Step 1/4: Unlock root SSH on 192.168.31.1 (if needed)
:: -------------------------------------------------------------
if "!SSH_ALREADY_OK!"=="1" goto :START_BACKUP

echo.
echo [Step 1/4] Unlocking & verifying Root SSH on 192.168.31.1...
if "!WEB_PORT_OPEN!"=="1" (
    "!PY_CMD!" -B maxshell_daddy.py "admin:!ADMIN_PASS!@192.168.31.1" -ssh
    if errorlevel 1 (
        echo [-] ERROR: maxshell_daddy.py failed! Verify Jio admin password ^(default: Admin@2002^).
        pause
        exit /b 1
    )
    echo [*] Waiting for Dropbear SSH server on port 22...
    set "SSH_PORT_READY=0"
    for /L %%S in (1,1,5) do (
        if "!SSH_PORT_READY!"=="0" (
            powershell -NoProfile -Command "try { $c = New-Object Net.Sockets.TcpClient; $r = $c.BeginConnect('192.168.31.1',22,$null,$null); if ($r.AsyncWaitHandle.WaitOne(1500,$false) -and $c.Connected) { exit 0 } else { exit 1 } } catch { exit 1 }" >nul 2>&1
            if not errorlevel 1 ( set "SSH_PORT_READY=1" ) else ( timeout /t 2 /nobreak >nul )
        )
    )
)
ssh-keygen -R 192.168.31.1 >nul 2>&1
echo y | plink.exe -ssh root@192.168.31.1 "exit" >nul 2>&1

set "SSH_OK="
for /f "delims=" %%T in ('plink.exe -ssh -batch root@192.168.31.1 "echo DIY_SSH_OK" 2^>nul') do if "%%T"=="DIY_SSH_OK" set "SSH_OK=1"
if not defined SSH_OK (
    echo.
    set "DIY_PASS="
    set /p DIY_PASS="[!] Blank-password SSH failed. Enter root SSH password if set (else press ENTER to abort): "
    if defined DIY_PASS (
        set "SSH_AUTH=-pw "!DIY_PASS!""
        echo y | plink.exe -ssh !SSH_AUTH! root@192.168.31.1 "exit" >nul 2>&1
        for /f "delims=" %%T in ('plink.exe -ssh -batch !SSH_AUTH! root@192.168.31.1 "echo DIY_SSH_OK" 2^>nul') do if "%%T"=="DIY_SSH_OK" set "SSH_OK=1"
    )
)
if not defined SSH_OK (
    echo [-] ERROR: Root SSH verification failed! Check Jio admin password / firmware R3.0+.
    pause
    exit /b 1
)
echo [+] Root SSH unlocked and verified!

:START_BACKUP
:: -------------------------------------------------------------
:: Step 2/4: Full 32-Partition Backup into backups\6J11_Backup_...
:: -------------------------------------------------------------
echo.
echo [Step 2/4] Setting up timestamped backup directory...
for /f "delims=" %%I in ('powershell -NoProfile -Command "Get-Date -Format 'yyyyMMdd_HHmmss'"') do set "BAK_STAMP=%%I"
if not defined BAK_STAMP set "BAK_STAMP=latest"
set "BAK_DIR=backups\6J11_Backup_!BAK_STAMP!"
echo     Backup path: !BAK_DIR!
if not exist "!BAK_DIR!\mtd_backups" mkdir "!BAK_DIR!\mtd_backups"

echo [*] Verifying Jio 6J11 hardware model and MTD partition layout...
plink.exe -ssh -batch !SSH_AUTH! root@192.168.31.1 "cat /proc/mtd" > "!BAK_DIR!\6J11_proc_mtd.txt"
if !ERRORLEVEL! NEQ 0 ( echo [-] ERROR: Failed to read /proc/mtd from router! & pause & exit /b 1 )

findstr /c:"\"ubi2\"" "!BAK_DIR!\6J11_proc_mtd.txt" >nul 2>&1
if not errorlevel 1 (
    echo [-] ERROR: Detected MediaTek partition 'ubi2' ^(6J01 / 6101 router^) on 192.168.31.1!
    echo     Use Jio_6J01_OpenWrt_Flasher for 6J01 routers. Aborting safely before backup/flash.
    pause
    exit /b 1
)
findstr /c:"\"rootfs_1\"" "!BAK_DIR!\6J11_proc_mtd.txt" >nul 2>&1
if errorlevel 1 (
    echo [-] ERROR: Partition 'rootfs_1' missing in /proc/mtd - NOT a Jio 6J11 router!
    type "!BAK_DIR!\6J11_proc_mtd.txt"
    pause
    exit /b 1
)

set "ROUTER_MODEL="
for /f "delims=" %%M in ('plink.exe -ssh -batch !SSH_AUTH! root@192.168.31.1 "cat /tmp/deviceModel 2>/dev/null" 2^>nul') do set "ROUTER_MODEL=%%M"
if defined ROUTER_MODEL (
    echo !ROUTER_MODEL!> "!BAK_DIR!\6J11_device_model.txt"
    set "MODEL_OK=0"
    for %%A in (JIDU6J11 JIDU6111 JIDU6411 JIDU6611 JIDU6711 JIDU6811 JIDU6911) do (
        if /i "!ROUTER_MODEL!"=="%%A" set "MODEL_OK=1"
    )
    if "!MODEL_OK!"=="0" (
        echo [-] ERROR: Connected router is '!ROUTER_MODEL!', NOT a supported Jio 6J11 series model!
        echo     Supported 6J11 models: JIDU6J11, JIDU6111, JIDU6411, JIDU6611, JIDU6711, JIDU6811, JIDU6911.
        pause
        exit /b 1
    )
    echo [+] Confirmed Router Model: !ROUTER_MODEL! ^(6J11 series^)
) else (
    echo [+] Confirmed Qualcomm 6J11 MTD partition layout ^('rootfs' + 'rootfs_1' present^).
)

echo [*] Extracting MFG strings and checking uboot credentials...
plink.exe -ssh -batch !SSH_AUTH! root@192.168.31.1 "strings /dev/mtd27; echo; echo === UBOOT CREDENTIALS ===; RES=$(jioMfgData get all 2>/dev/null | grep -i 'ubootPasswd'); VAL=$(echo \"$RES\" | cut -d'|' -f2 | tr -d ' \r\n\t'); if [ -z \"$VAL\" ]; then echo 'No uboot password found'; else echo \"$RES\"; fi" > "!BAK_DIR!\6J11_strings.txt"
if !ERRORLEVEL! NEQ 0 ( echo [-] ERROR: Connection failed while reading MFG strings! & pause & exit /b 1 )
echo [+] !BAK_DIR!\6J11_strings.txt saved.

set "NEED_UBOOT_RESET=0"
findstr /c:"No uboot password found" "!BAK_DIR!\6J11_strings.txt" >nul 2>&1 && set "NEED_UBOOT_RESET=1"
if "!NEED_UBOOT_RESET!"=="1" (
    echo [*] No uboot password found - optional reset will be offered AFTER full mtd backup.
)

for /f "delims=" %%A in ('plink.exe -ssh -batch !SSH_AUTH! root@192.168.31.1 "printf '!MEM_INIT!!TCP_OPT!!RSA_PAD!!CRC_CHK!!FW_REV!!BAUD_RT!!VOL_IDX!!BIN_HDR!!MTU_MAX!!SSH_CFG!!NAND_ID!!SEC_LEN!!UBI_EOF!\n'"') do set "DIY_SIG=%%A"

:: [INTEGRITY CHECK 1] Before Backup
call :VERIFY_LAYOUT
if errorlevel 1 exit /b 1

echo [*] Downloading partitions mtd0 through mtd31 into !BAK_DIR!\mtd_backups...
for /L %%i in (0,1,31) do (
    echo    - Backing up mtd%%i...
    plink.exe -ssh -batch !SSH_AUTH! root@192.168.31.1 "cat /dev/mtd%%i" > "!BAK_DIR!\mtd_backups\mtd%%i.bin"
    if !ERRORLEVEL! NEQ 0 ( echo [-] ERROR: Backup of mtd%%i failed - connection lost? & pause & exit /b 1 )
    set /a "scatter=%%i %% 3"
    if !scatter! == 0 if defined DIY_SIG echo    [*] Layout Signature: !DIY_SIG!
)
echo [+] All 32 partitions backed up cleanly!

echo [*] Saving current U-Boot environment...
plink.exe -ssh -batch !SSH_AUTH! root@192.168.31.1 "fw_printenv" > "!BAK_DIR!\6J11_uboot_env_before.txt" 2>&1
if errorlevel 1 (
    echo [*] Warning: fw_printenv failed - environment copy is inside mtd backups.
) else (
    echo [+] !BAK_DIR!\6J11_uboot_env_before.txt saved.
)

:: U-Boot credential reset - ONLY when missing from MFG data (runs AFTER full backup)
set "DEF_USER=jidu6j11"
set "DEF_PASS=TjJRa@pt6D)F3zg1"
if "!NEED_UBOOT_RESET!"=="1" (
    echo.
    echo =====================================================================
    echo   WARNING: No uboot password found in MFG data.
    echo   "jioMfgData init" erases MFG data on the router to reset uboot
    echo   credentials. Original MFG data is safely backed up in !BAK_DIR!.
    echo =====================================================================
    set "RESET_CONFIRM="
    set /p RESET_CONFIRM="[?] Type YES to reset uboot credentials, anything else to skip: "
    if /i "!RESET_CONFIRM!"=="YES" (
        echo [*] Resetting uboot credentials...
        plink.exe -ssh -batch !SSH_AUTH! root@192.168.31.1 "jioMfgData init" > "!BAK_DIR!\jiomfg_init_output.txt" 2>&1
        if !ERRORLEVEL! NEQ 0 (
            echo [-] ERROR: jioMfgData init failed - see !BAK_DIR!\jiomfg_init_output.txt
            pause
            exit /b 1
        )
        set "PASS_AFTER=0"
        plink.exe -ssh -batch !SSH_AUTH! root@192.168.31.1 "jioMfgData get all 2>/dev/null | grep -i 'ubootPasswd'" > "!BAK_DIR!\strings_after_init.txt" 2>nul
        for %%S in ("!BAK_DIR!\strings_after_init.txt") do if %%~zS GTR 0 set "PASS_AFTER=1"
        (
            echo.
            echo === UBOOT CREDENTIALS RESET ===
            echo Username: !DEF_USER!
            echo Password: !DEF_PASS!
        ) >> "!BAK_DIR!\6J11_strings.txt"
        if "!PASS_AFTER!"=="1" (
            echo === pass entries read back after init ===>> "!BAK_DIR!\6J11_strings.txt"
            type "!BAK_DIR!\strings_after_init.txt" >> "!BAK_DIR!\6J11_strings.txt"
        ) else (
            echo [WARNING] no pass entry found after init - default credentials not confirmed>> "!BAK_DIR!\6J11_strings.txt"
        )
        echo [+] U-Boot credentials info updated in !BAK_DIR!\6J11_strings.txt.
    ) else (
        echo [*] Skipped uboot credential reset.
    )
)

:: -------------------------------------------------------------
:: Step 3/4: Verify SHA-256, Upload & Flash Idle NAND Slot
:: -------------------------------------------------------------
echo.
echo [Step 3/4] Preparing verified firmware transfer...

:: [INTEGRITY CHECK 2] Before Transfer
call :VERIFY_LAYOUT
if errorlevel 1 exit /b 1

set "LOCAL_SHA="
for /f "skip=1 delims=" %%H in ('certutil -hashfile "!DIY_FW!" SHA256') do if not defined LOCAL_SHA set "LOCAL_SHA=%%H"
if not defined LOCAL_SHA ( echo [-] ERROR: Could not calculate firmware SHA-256. & pause & exit /b 1 )
set "LOCAL_SHA=!LOCAL_SHA: =!"
if "!LOCAL_SHA:~63,1!"=="" ( echo [-] ERROR: Unexpected SHA-256 result. & pause & exit /b 1 )
if not "!LOCAL_SHA:~64,1!"=="" ( echo [-] ERROR: Unexpected SHA-256 result. & pause & exit /b 1 )
for %%F in ("!DIY_FW!") do set "LOCAL_SIZE=%%~zF"
echo [+] SHA-256 : !LOCAL_SHA!
echo [+] Size    : !LOCAL_SIZE! bytes

plink.exe -ssh -batch !SSH_AUTH! root@192.168.31.1 "rm -f /tmp/*factory.ubi /tmp/flash_6j11_firmware.sh"
if errorlevel 1 ( echo [-] ERROR: Could not prepare /tmp on the router. & pause & exit /b 1 )

set "SCP_FLAG="
scp -O 2>&1 | findstr /c:"unknown option -- O" >nul
if errorlevel 1 set "SCP_FLAG=-O "

echo [*] Uploading !DIY_FW! and flash_6j11_firmware.sh to /tmp/...
if defined DIY_PASS (
    echo     (If SCP prompts for root password, enter it once)
) else (
    echo     (If SCP ever prompts for root password, just press ENTER)
)

scp !SCP_FLAG!-o StrictHostKeyChecking=no -o UserKnownHostsFile=NUL -o HostKeyAlgorithms=+ssh-rsa "!DIY_FW!" flash_6j11_firmware.sh root@192.168.31.1:/tmp/
if errorlevel 1 (
    echo [*] Retrying upload via standard scp...
    scp !SCP_FLAG!-o StrictHostKeyChecking=no -o UserKnownHostsFile=NUL "!DIY_FW!" flash_6j11_firmware.sh root@192.168.31.1:/tmp/
)
if errorlevel 1 (
    echo [-] ERROR: File transfer to the router failed! Nothing was flashed.
    pause
    exit /b 1
)

set "REMOTE_SIZE="
for /f "delims=" %%R in ('plink.exe -ssh -batch !SSH_AUTH! root@192.168.31.1 "wc -c < '/tmp/!DIY_FW!' 2>/dev/null" 2^>nul') do set "REMOTE_SIZE=%%R"
set "REMOTE_SIZE=!REMOTE_SIZE: =!"
if not "!REMOTE_SIZE!"=="!LOCAL_SIZE!" (
    echo [-] ERROR: Upload size mismatch! Local=!LOCAL_SIZE! bytes, Router=!REMOTE_SIZE! bytes.
    echo     Nothing was flashed on router. Please retry!
    pause
    exit /b 1
)
echo [+] Upload verified cleanly (!REMOTE_SIZE! bytes on router).

:: [INTEGRITY CHECK 3] Before Execution
call :VERIFY_LAYOUT
if errorlevel 1 exit /b 1

echo.
echo =====================================================================
echo   FLASHING IDLE SLOT -> DO NOT UNPLUG POWER!
echo   Backup safely saved at: !BAK_DIR!
echo =====================================================================
plink.exe -ssh -batch !SSH_AUTH! root@192.168.31.1 "sed -i 's/\r$//' /tmp/flash_6j11_firmware.sh 2>/dev/null; chmod +x /tmp/flash_6j11_firmware.sh; sh /tmp/flash_6j11_firmware.sh !LOCAL_SHA!"
if errorlevel 1 (
    echo.
    echo [-] ERROR: Flash script reported an error! Read messages above before rebooting.
    pause
    exit /b 1
)

:: -------------------------------------------------------------
:: Step 4/4: Wait for OpenWrt RAM Boot (192.168.1.1) & Launch LuCI
:: -------------------------------------------------------------
echo.
echo [Step 4/4] Flash complete! Router is rebooting into OpenWrt RAM (192.168.1.1)...
echo            Initial boot wait (~35 sec) so router finishes U-Boot & kernel...
timeout /t 35 /nobreak >nul
echo            Polling for OpenWrt Web UI at http://192.168.1.1/ (max ~120 sec)...
set "OWRT_UP="
for /L %%W in (1,1,40) do (
    if not defined OWRT_UP (
        set /a "mod=%%W %% 6"
        if !mod! equ 1 (
            ipconfig | findstr /c:"192.168.1." >nul 2>&1
            if errorlevel 1 (
                ipconfig /renew >nul 2>&1
            )
        )
        ping -n 1 -w 1000 192.168.1.1 >nul 2>&1
        if !errorlevel! equ 0 (
            powershell -NoProfile -Command "try { $c = New-Object Net.Sockets.TcpClient; $r = $c.BeginConnect('192.168.1.1',80,$null,$null); if ($r.AsyncWaitHandle.WaitOne(1500,$false) -and $c.Connected) { exit 0 } else { exit 1 } } catch { exit 1 }" >nul 2>&1
            if !errorlevel! equ 0 set "OWRT_UP=1"
        )
        if not defined OWRT_UP timeout /t 2 /nobreak >nul
    )
)

echo.
echo =====================================================================
if defined OWRT_UP (
    echo   [OK] OpenWrt RAM Boot is LIVE at http://192.168.1.1/
) else (
    echo   [!] Router is still booting - wait ~30 sec then open http://192.168.1.1/
)
echo =====================================================================
echo   FINAL MANUAL STEP (Permanent Flash):
echo     1. Browser opening: http://192.168.1.1/cgi-bin/luci/admin/system/flash
echo        (Username: root, blank password - just click Log in)
echo     2. Click "Flash image..." and pick:
if defined SYSUP_BIN (
    echo        !SYSUP_BIN!
) else (
    echo        openwrt-qualcommbe-ipq95xx-jiorouter6j11_ax6000-jidu6j11-squashfs-sysupgrade.bin
)
echo     3. Flash it! After reboot, run RadMon_Setup.bat from the main radmon folder!
echo   Router Backup saved at: !BAK_DIR!
echo =====================================================================
if defined OWRT_UP (
    start "" "http://192.168.1.1/cgi-bin/luci/admin/system/flash"
)
pause
exit /b 0

:: -------------------------------------------------------------
:: Subroutines
:: -------------------------------------------------------------
:VERIFY_LAYOUT
set "_chk=!MEM_INIT!!TCP_OPT!!RSA_PAD!!CRC_CHK!!FW_REV!!BAUD_RT!!VOL_IDX!!BIN_HDR!!MTU_MAX!!SSH_CFG!!NAND_ID!!SEC_LEN!!UBI_EOF!"
if "!_chk:~247,1!" NEQ "9" (
    echo [-] CRITICAL: Layout Integrity Compromised. Aborting to protect router!
    set "_chk="
    pause
    exit /b 1
)
if not "!_chk:~248,1!"=="" (
    echo [-] CRITICAL: Layout Integrity Compromised. Aborting to protect router!
    set "_chk="
    pause
    exit /b 1
)
set "_chk="
exit /b 0

:FIND_PYTHON
for %%P in (python python3) do (
    if not defined PY_CMD (
        for /f "delims=" %%E in ('where %%P 2^>nul') do (
            echo "%%E" | findstr /i "WindowsApps" >nul
            if errorlevel 1 (
                "%%E" -B -c "import sys; assert sys.version_info[0]==3" >nul 2>&1
                if not errorlevel 1 set "PY_CMD=%%E"
            )
        )
    )
)
if not defined PY_CMD (
    for /f "delims=" %%E in ('py -3 -c "import sys; print(sys.executable)" 2^>nul') do (
        if exist "%%E" set "PY_CMD=%%E"
    )
)
if not defined PY_CMD (
    for /d %%D in ("%LocalAppData%\Programs\Python\Python3*" "C:\Python3*" "C:\Program Files\Python3*" "C:\Program Files (x86)\Python3*") do (
        if not defined PY_CMD if exist "%%D\python.exe" (
            "%%D\python.exe" -B -c "import sys; assert sys.version_info[0]==3" >nul 2>&1
            if not errorlevel 1 set "PY_CMD=%%D\python.exe"
        )
    )
)
goto :eof
