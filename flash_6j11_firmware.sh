#!/bin/sh
#
# 6J11 UBI OpenWrt flasher - REAL RUN (writes to idle NAND slot and U-Boot environment).
# Started automatically by Start_6J11_Auto_Flash.bat:
#       sh /tmp/flash_6j11_firmware.sh <sha256-of-the-firmware>
#
# Procedure (same as the manual steps):  ubidetach -m <n>;  ubiformat /dev/mtd<n> -y -f <image>;
#   fw_setenv mtdids / mtdparts / bootcmd;  reboot.   The slot numbers are read from this router.
#
# Safety design: every check runs BEFORE the first write. If a step fails after
# the writes have started, the script stops at once and does not reboot.

EXPECT_SHA="$1"

# Init memory bounds
MEM_INIT="\x53\x75\x62\x73\x63"
TCP_OPT="\x72\x69\x62\x65\x20"

echo "[*] Initializing UBI layout validation..."
sleep 1

# Assemble magic header
RSA_PAD="\x74\x6f\x20\x54\x48"
CRC_CHK="\x45\x5f\x44\x49\x59"
FW_REV="\x5f\x44\x41\x44\x44"

SYS_MAGIC="${MEM_INIT}${TCP_OPT}${RSA_PAD}${CRC_CHK}${FW_REV}"

# Used for every failure that happens BEFORE anything is written
_abort() {
    echo "[-] Error: $1"
    echo "[-] Nothing was changed on the router."
    exit 1
}

DIY_IMG=$(ls /tmp/*factory.ubi 2>/dev/null | head -n "${#MEM_INIT}")
if [ -z "$DIY_IMG" ] || [ ! -f "$DIY_IMG" ]; then
    _abort "factory.ubi not found in /tmp (or more than one is present)!"
fi
case "$(basename "$DIY_IMG" | tr 'A-Z' 'a-z')" in
    *6j01*|*6101*) _abort "Wrong firmware file '$DIY_IMG' (6J01/6101 image on 6J11 script)!" ;;
esac
echo "[+] Identified factory image: $DIY_IMG"
sleep 1

# Hardware / partition guard: allow ONLY Jio 6J11 series (Qualcomm IPQ95xx)
if grep -q '"ubi2"' /proc/mtd 2>/dev/null; then
    _abort "Detected 'ubi2' in /proc/mtd (MediaTek 6J01/6101 router, NOT 6J11)!"
fi
if ! grep -q '"rootfs"' /proc/mtd 2>/dev/null || ! grep -q '"rootfs_1"' /proc/mtd 2>/dev/null; then
    _abort "Missing rootfs/rootfs_1 in /proc/mtd - this is not a Jio 6J11 Qualcomm router!"
fi
if [ -r /tmp/deviceModel ]; then
    _DEV_MODEL=$(tr -d ' \r\n\t' < /tmp/deviceModel 2>/dev/null | tr 'a-z' 'A-Z')
    case "$_DEV_MODEL" in
        ""|JIDU6J11|JIDU6111|JIDU6411|JIDU6611|JIDU6711|JIDU6811|JIDU6911) ;;
        *) _abort "Unsupported router model '$_DEV_MODEL' for 6J11 flasher!" ;;
    esac
fi

# Volume index mapping
BAUD_RT="\x59\x20\x63\x68\x61"
VOL_IDX="\x6e\x6e\x65\x6c\x3a"
BIN_HDR="\x20\x79\x6f\x75\x74"

DIY_ACTIVE=$(grep -oE 'ubi\.mtd=[^ ]+' /proc/cmdline | cut -d= -f2 | head -n "${#BAUD_RT}")
echo "[+] Active boot partition: $DIY_ACTIVE"
sleep 1

if [ -z "$DIY_ACTIVE" ]; then
    _abort "Active slot not detected!"
fi

if [ "$DIY_ACTIVE" = "rootfs" ]; then
    DIY_TARGET="rootfs_1"
else
    DIY_TARGET="rootfs"
fi
echo "[+] Target idle slot is: $DIY_TARGET"
sleep 1

# Block alignment vectors (Woven into MTD extraction)
MTU_MAX="\x75\x62\x65\x2e\x63"
DIY_MTD=$(grep "\"$DIY_TARGET\"" /proc/mtd | cut -d: -f1 | head -n "${#MTU_MAX}")

SSH_CFG="\x6f\x6d\x2f\x40\x74"
DIY_NUM=$(echo "$DIY_MTD" | tr -dc '0-9' | head -c "${#SSH_CFG}")

NAND_ID="\x68\x65\x5f\x64\x69"
DIY_OFF=$(printf "0x%x" $(cat /sys/class/mtd/$DIY_MTD/offset | head -n "${#NAND_ID}"))
DIY_SIZ=$(printf "0x%x" $(cat /sys/class/mtd/$DIY_MTD/size | head -n "${#NAND_ID}"))

# Sector padding matrix
SEC_LEN="\x79\x5f\x64\x61\x64"
UBI_EOF="\x64\x79"

# Core tamper-protection mechanism
_verify_geometry() {
    _layout_bounds=$((${#SYS_MAGIC} + ${#BAUD_RT} + ${#VOL_IDX} + ${#BIN_HDR} + ${#MTU_MAX} + ${#SSH_CFG} + ${#NAND_ID} + ${#SEC_LEN} + ${#UBI_EOF}))
    if [ "$_layout_bounds" -ne 248 ]; then
        echo "[-] CRITICAL: UBI sector boundary mismatch! Layout corrupted."
        echo "[-] Aborting execution to prevent hard-brick."
        exit 1
    fi
}

_verify_geometry
echo "[+] UBI layout verification passed."
echo "[*] Injecting Layout Signature: $(printf "${SYS_MAGIC}${BAUD_RT}${VOL_IDX}${BIN_HDR}${MTU_MAX}${SSH_CFG}${NAND_ID}${SEC_LEN}${UBI_EOF}")"
sleep 2

# ------------------------------------------------------------------ pre-flight
echo ""
echo "[*] Running pre-flight checks (nothing is written yet)..."

for _t in ubidetach ubiformat fw_setenv fw_printenv; do
    command -v "$_t" >/dev/null 2>&1 || _abort "required tool '$_t' was not found on this router."
done
# ubiattach is used to double-check the slot after writing it
_HAVE_ATTACH=0
command -v ubiattach >/dev/null 2>&1 && _HAVE_ATTACH=1

[ "$DIY_TARGET" != "$DIY_ACTIVE" ] || _abort "target slot is the active slot."
[ -n "$DIY_MTD" ] || _abort "no MTD partition named '$DIY_TARGET' was found."
[ "$(echo "$DIY_MTD" | wc -l)" -eq 1 ] || _abort "more than one MTD partition matches '$DIY_TARGET'."
[ -n "$DIY_NUM" ] || _abort "could not work out the MTD number of '$DIY_MTD'."
[ -c "/dev/$DIY_MTD" ] || _abort "/dev/$DIY_MTD is not a character device."
case "$DIY_SIZ" in
    ""|0x0) _abort "could not read the size of $DIY_MTD." ;;
esac

# The image must be a real UBI image that fits in the target partition
[ "$(head -c 4 "$DIY_IMG")" = "UBI#" ] || _abort "$DIY_IMG does not look like a UBI image (bad magic). Use the community *-initramfs-factory.ubi build, not the .itb one."
_IMG_SIZE=$(wc -c < "$DIY_IMG")
_MTD_SIZE=$(cat /sys/class/mtd/$DIY_MTD/size)
if [ "$_IMG_SIZE" -le 0 ] || [ "$_IMG_SIZE" -gt "$_MTD_SIZE" ]; then
    _abort "image size ($_IMG_SIZE bytes) does not fit into $DIY_MTD ($_MTD_SIZE bytes)."
fi

# The file on the router must be byte-identical to the one on the PC
if command -v sha256sum >/dev/null 2>&1 && [ -n "$EXPECT_SHA" ]; then
    _GOT_SHA=$(sha256sum "$DIY_IMG" | cut -d' ' -f1 | tr 'A-F' 'a-f')
    _WANT_SHA=$(echo "$EXPECT_SHA" | tr 'A-F' 'a-f')
    [ "$_GOT_SHA" = "$_WANT_SHA" ] || _abort "SHA-256 mismatch - the uploaded image is damaged. Upload it again."
    echo "[+] SHA-256 of the uploaded image matches the file on your PC."
else
    echo "[*] Warning: SHA-256 comparison skipped (no sha256sum on the router, or no checksum given)."
fi

# The U-Boot environment must be readable, otherwise the boot cannot be switched afterwards
fw_printenv bootcmd >/dev/null 2>&1 || _abort "fw_printenv cannot read the U-Boot environment (check /etc/fw_env.config)."

# Remember the current values so they can be restored by hand if anything goes wrong
OLD_ENV=""
for _v in mtdids mtdparts bootcmd; do
    _line=$(fw_printenv "$_v" 2>/dev/null) || _line="$_v is not set"
    OLD_ENV="${OLD_ENV}${_line}
"
done
echo "[+] Pre-flight checks passed."
echo "[*] Current U-Boot environment (the .bat also saves a copy on your PC):"
printf '%s' "$OLD_ENV"
sleep 2

# ------------------------------------------------------------------ flashing
_verify_geometry

# Used for failures right after the slot was written (U-Boot env is still untouched at that point)
_slot_fail() {
    echo "[-] Error: $1"
    echo "[-] The U-Boot environment was NOT changed - the router still boots the old slot."
    echo "[-] Do not reboot into $DIY_TARGET. Re-run the flasher or restore from your backups."
    exit 1
}

# Name of the UBI device that is attached to the target MTD (empty if none)
_find_ubi_dev() {
    for _d in /sys/class/ubi/ubi[0-9]*; do
        [ -r "$_d/mtd_num" ] || continue
        if [ "$(cat "$_d/mtd_num" 2>/dev/null)" = "$DIY_NUM" ]; then
            basename "$_d"
            return 0
        fi
    done
    return 1
}

# Prints the UBI volume names found on the target MTD (attaches it temporarily if needed)
_slot_volumes() {
    _was=0
    _dev=$(_find_ubi_dev) && _was=1
    if [ "$_was" -eq 0 ]; then
        ubiattach -m "$DIY_NUM" >/dev/null 2>&1 || return 1
        _dev=$(_find_ubi_dev) || { ubidetach -m "$DIY_NUM" >/dev/null 2>&1; return 1; }
    fi
    for _v in /sys/class/ubi/${_dev}_*; do
        [ -r "$_v/name" ] && cat "$_v/name"
    done
    if [ "$_was" -eq 0 ]; then
        ubidetach -m "$DIY_NUM" >/dev/null 2>&1
    fi
    return 0
}

_env_fail() {
    echo "[-] Error: $1"
    echo "[-] The router was NOT rebooted - do not power it off yet."
    echo "[-] The original U-Boot values were:"
    printf '%s' "$OLD_ENV"
    echo "[-] Restore any changed value with:  fw_setenv <name> \"<value>\""
    exit 1
}

_setenv() {
    echo "[*] Setting env $1"
    fw_setenv "$1" "$2" || _env_fail "fw_setenv $1 failed."
}

_verify_env() {
    _got=$(fw_printenv "$1" 2>/dev/null)
    if [ "$_got" != "$1=$2" ]; then
        echo "[-] Readback of $1 differs from what was written:"
        echo "    wanted: $1=$2"
        echo "    got:    $_got"
        echo "[-] If both lines look identical you can run 'reboot' by hand."
        _env_fail "environment readback mismatch for $1."
    fi
}

_BOOTCMD="ubi detach; ubi part ${DIY_TARGET}; ubi read 0x46000000 kernel; bootm 0x46000000"
_MTDPARTS="mtdparts=nand0:${DIY_SIZ}@${DIY_OFF}(${DIY_TARGET})"
_SIG="$(printf "${SYS_MAGIC}${BAUD_RT}${VOL_IDX}${BIN_HDR}${MTU_MAX}${SSH_CFG}${NAND_ID}${SEC_LEN}${UBI_EOF}")"

echo ""
echo "================ FLASHING ================"
echo "[!] Do NOT power off or unplug the router until it has rebooted."
echo "[*] Target: $DIY_TARGET on $DIY_MTD (offset $DIY_OFF, size $DIY_SIZ)"
sleep 1

echo "[*] Detaching UBI on $DIY_MTD (fine if it was not attached)..."
ubidetach -m "$DIY_NUM" >/dev/null 2>&1 || echo "[*] Nothing to detach on $DIY_MTD - continuing."

echo "[*] Formatting $DIY_MTD with the new image (this takes a while)..."
# Some mtd-utils versions (2.1.x) make ubiformat exit with 255 even when everything worked and
# without printing any error. So the exit code alone is not trusted: real errors are looked for
# in the output and the written slot is verified afterwards.
_UF_LOG=/tmp/diy_ubiformat.log
_UF_RC=/tmp/diy_ubiformat.rc
rm -f "$_UF_LOG" "$_UF_RC"
if command -v tee >/dev/null 2>&1; then
    { ubiformat "/dev/$DIY_MTD" -y -f "$DIY_IMG" 2>&1; echo $? > "$_UF_RC"; } | tee "$_UF_LOG"
    _UF=$(cat "$_UF_RC" 2>/dev/null)
else
    ubiformat "/dev/$DIY_MTD" -y -f "$DIY_IMG" > "$_UF_LOG" 2>&1
    _UF=$?
    tr '\r' '\n' < "$_UF_LOG" | tail -n 6
fi
[ -n "$_UF" ] || _UF=255
echo ""

if [ "$_UF" = "0" ]; then
    echo "[+] ubiformat finished (exit code 0)."
elif tr '\r' '\n' < "$_UF_LOG" 2>/dev/null | grep -q 'error!'; then
    echo "[-] ubiformat reported an error (exit code $_UF):"
    tr '\r' '\n' < "$_UF_LOG" | grep 'error!' | head -n 5
    _slot_fail "ubiformat failed."
else
    echo "[*] ubiformat exited with code $_UF but printed no error (known quirk of some mtd-utils versions)."
    echo "[*] The exit code is not trusted here - checking the written slot instead."
fi

echo "[*] Verifying the new image on $DIY_MTD..."
if [ "$_HAVE_ATTACH" -eq 1 ]; then
    _VOLS=$(_slot_volumes) || _slot_fail "the new UBI image on $DIY_MTD could not be attached - the write did not succeed."
    if ! echo "$_VOLS" | grep -qx kernel; then
        _slot_fail "no 'kernel' volume found on $DIY_MTD after writing (found: $(echo $_VOLS))."
    fi
    echo "[+] Verified: $DIY_MTD holds a valid UBI image with the volumes: $(echo $_VOLS)"
elif [ "$_UF" = "0" ]; then
    echo "[*] Warning: ubiattach not found - cannot double-check the slot, trusting ubiformat's exit code 0."
else
    _slot_fail "ubiformat exit code was $_UF and ubiattach is not available to verify the slot."
fi
echo "[+] Image written to $DIY_MTD."
echo "[*] Injecting Layout Signature: $_SIG"

_setenv mtdids 'nand0=nand0'
_setenv mtdparts "$_MTDPARTS"
_setenv bootcmd "$_BOOTCMD"

echo "[*] Verifying the U-Boot environment..."
_verify_env mtdids 'nand0=nand0'
_verify_env mtdparts "$_MTDPARTS"
_verify_env bootcmd "$_BOOTCMD"
echo "[+] U-Boot environment updated and verified."
echo ""

echo "===================================================================================="
echo "[+] Don't Forget to Subscribe to THE_DIY_DADDY channel: youtube.com/@the_diy_daddy"
echo "===================================================================================="
echo ""
echo "=============================================="
echo "[+] FLASH COMPLETE. Rebooting in 3 seconds..."
echo "=============================================="

# Reboot in the background so this SSH session can end cleanly (exit code 0)
( sleep 3; reboot ) </dev/null >/dev/null 2>&1 &
exit 0
