#!/bin/bash
# Runs a chapter as the lfs user, with the clean environment from ch. 4.4.
# Usage: ./scripts/run-as-lfs.sh ch5
set -euo pipefail
source "$(dirname "$0")/config.sh"
CH=${1:?uso: $0 ch5}
mountpoint -q $LFS || { echo "$LFS não está montado: sudo ./scripts/mount.sh"; exit 1; }

# lfs cannot read my home: copy the scripts into the disk
DEST=$LFS/sources/nexora-build
mkdir -p $DEST
cp "$(dirname "$0")"/build/*.sh $DEST/
chmod a+rx $DEST $DEST/*.sh

exec sudo -u lfs env -i HOME=/home/lfs TERM="$TERM" \
    bash -c "source ~/.bashrc && exec bash $DEST/$CH.sh"
