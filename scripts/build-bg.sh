#!/bin/bash
# Runs build chapters as a systemd service (root), outside the terminal and with a memory cap:
# if RAM gets tight, the compiler dies, not the Fedora desktop.
# Usage: sudo ./scripts/build-bg.sh blfs-b ch10 blfs-c     (follow with: journalctl -fu nexora-build)
#      sudo NX_JOBS=6 ./scripts/build-bg.sh ...          (fewer jobs when the PC is busy)
#      sudo NX_GAMING=1 ./scripts/build-bg.sh ...        (while gaming: 3 jobs, 4 GB, only spare CPU)
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
[ "$EUID" -eq 0 ] || { echo "corre com sudo"; exit 1; }
[ $# -gt 0 ] || { echo "uso: $0 <cap>..."; exit 1; }
systemctl reset-failed nexora-build 2>/dev/null || true
CHAIN=""
for c in "$@"; do CHAIN+="$HERE/chroot.sh $c && "; done
CHAIN+="echo '🏁 cadeia completa: $*'"
# while gaming: the build only gets idle CPU (CPUWeight=idle) and stays away from the game's RAM
if [ -n "${NX_GAMING:-}" ]; then
    LIM=(-p MemoryHigh=3500M -p MemoryMax=4500M -p MemorySwapMax=1G -p CPUWeight=idle -p Nice=19)
    NX_JOBS=${NX_JOBS:-3}
else
    LIM=(-p MemoryHigh=10500M -p MemoryMax=11500M -p MemorySwapMax=2G -p Nice=5)
fi
systemd-run --unit=nexora-build --collect \
    "${LIM[@]}" -p OOMScoreAdjust=900 -p IOSchedulingClass=idle \
    -E TERM=xterm-256color -E NX_JOBS="${NX_JOBS:-$(nproc)}" \
    /bin/bash -c "$CHAIN"
echo "▶ a correr em fundo. Ver: journalctl -fu nexora-build   |   parar: sudo systemctl stop nexora-build"
