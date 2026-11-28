#!/bin/bash
# Mounts lfs.img at $LFS (root). Idempotent.
set -euo pipefail
source "$(dirname "$0")/config.sh"
mountpoint -q $LFS && { echo "$LFS já montado"; exit 0; }
# never mount while the VM is using the disk (it would corrupt the ext4)
if pgrep -f "qemu-system.*file=$IMG" >/dev/null; then
    echo "A VM da Nexora está a correr. Desliga-a primeiro (poweroff ou ./scripts/vm-poweroff.sh)"; exit 1
fi
LOOP=$(losetup -j "$IMG" | cut -d: -f1 | head -1)
[ -n "$LOOP" ] || LOOP=$(losetup -fP --show "$IMG")
mkdir -p $LFS
mount -v "${LOOP}p2" $LFS
mkdir -p $LFS/boot/efi
mount -v "${LOOP}p1" $LFS/boot/efi
