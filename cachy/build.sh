#!/bin/bash
# Nexora (CachyOS base): builds the live/installer ISO in a CachyOS container.
#   1. builds the Nexora packages (cachy/pkgs) into a local "nexora" repository
#   2. gathers the packages the installer uses offline (Limine, snapper)
#   3. mkarchiso with the cachy/iso profile
# Usage: ./cachy/build.sh [--dev-key]      (on Fedora, as a user in the docker group)
#   --dev-key  TEST ISO: the project SSH key goes into the live root account (never publish)
# Output: cachy-out/nexora-<date>-x86_64.iso
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
PROJ=$(cd "$HERE/.." && pwd)
DEVKEY=
[ "${1:-}" = --dev-key ] && DEVKEY=1
IMAGE=docker.io/cachyos/cachyos:latest
mkdir -p "$PROJ/cachy-cache/pkg" "$PROJ/cachy-out"

docker pull -q $IMAGE >/dev/null
# privileged: mkarchiso mounts filesystems and chroots
docker run --rm --privileged \
    -v "$PROJ":/proj:ro \
    -v "$PROJ/cachy-cache/pkg":/var/cache/pacman/pkg \
    -v "$PROJ/cachy-out":/out \
    -e DEVKEY="$DEVKEY" -e HOST_UID="$(id -u)" -e HOST_GID="$(id -g)" \
    $IMAGE /bin/bash /proj/cachy/container-build.sh
ls -la "$PROJ"/cachy-out/*.iso
