#!/bin/bash
# Enters the Nexora chroot (root). Mounts the host's /dev, /proc, /sys and /run in $LFS (ch. 7.3).
# Usage:
#   sudo ./scripts/chroot.sh           -> interactive shell inside Nexora
#   sudo ./scripts/chroot.sh ch7       -> runs scripts/build/ch7.sh in there
set -euo pipefail
source "$(dirname "$0")/config.sh"
[ "$EUID" -eq 0 ] || { echo "corre com sudo"; exit 1; }
mountpoint -q $LFS || "$(dirname "$0")/mount.sh"

# 7.2: hand ownership to root (only does something while there are files owned by lfs)
chown --from lfs -R root:root $LFS/{usr,var,etc,lib64}
[ -d $LFS/tools ] && chown --from lfs -R root:root $LFS/tools

# 7.3: virtual filesystems (idempotent)
mkdir -p $LFS/{dev,proc,sys,run}
mountpoint -q $LFS/dev     || mount -v --bind /dev $LFS/dev
mountpoint -q $LFS/dev/pts || mount -vt devpts devpts -o gid=5,mode=0620 $LFS/dev/pts
mountpoint -q $LFS/proc    || mount -vt proc proc $LFS/proc
mountpoint -q $LFS/sys     || mount -vt sysfs sysfs $LFS/sys
mountpoint -q $LFS/run     || mount -vt tmpfs tmpfs $LFS/run
if [ -h $LFS/dev/shm ]; then
    install -v -d -m 1777 $LFS$(realpath /dev/shm)
else
    mountpoint -q $LFS/dev/shm || mount -vt tmpfs -o nosuid,nodev tmpfs $LFS/dev/shm
fi

# BLFS sources (kept in the project, outside the image)
mkdir -p $PROJ/sources-blfs $LFS/sources/blfs
mountpoint -q $LFS/sources/blfs || mount --bind $PROJ/sources-blfs $LFS/sources/blfs
# DNS inside the chroot: only in /run (tmpfs), the image is not touched
mkdir -p $LFS/run/systemd/resolve
cat /etc/resolv.conf > $LFS/run/systemd/resolve/stub-resolv.conf

# Build scripts visible inside at /sources/nexora-build
DEST=$LFS/sources/nexora-build
mkdir -p $DEST
cp "$(dirname "$0")"/build/*.sh "$(dirname "$0")"/blfs/*.sh $DEST/
mkdir -p $DEST/installer && cp -a "$(dirname "$0")"/../tools/installer/. $DEST/installer/
mkdir -p $DEST/flow && cp -a "$(dirname "$0")"/../tools/flow/. $DEST/flow/
mkdir -p $DEST/login && cp -a "$(dirname "$0")"/../tools/login/. $DEST/login/
mkdir -p $DEST/aur && cp -a "$(dirname "$0")"/../tools/aur/. $DEST/aur/
mkdir -p $DEST/update && cp -a "$(dirname "$0")"/../tools/update/. $DEST/update/
mkdir -p $DEST/iso && cp -a "$(dirname "$0")"/../tools/iso/. $DEST/iso/

ENV=(HOME=/root TERM="$TERM" PS1='(nexora chroot) \u:\w\$ '
     PATH=/usr/bin:/usr/sbin MAKEFLAGS="-j${NX_JOBS:-$(nproc)}" TESTSUITEFLAGS="-j${NX_JOBS:-$(nproc)}"
     NX_JOBS="${NX_JOBS:-$(nproc)}" LFS=)
if [ $# -gt 0 ]; then
    chroot "$LFS" /usr/bin/env -i "${ENV[@]}" /bin/bash /sources/nexora-build/$1.sh
else
    chroot "$LFS" /usr/bin/env -i "${ENV[@]}" /bin/bash --login
fi
