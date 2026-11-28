#!/usr/bin/env bash
# shellcheck disable=SC2034
# Nexora Linux (base CachyOS): live and installer ISO
iso_name="nexora"
iso_label="NEXORA_$(date --date="@${SOURCE_DATE_EPOCH:-$(date +%s)}" +%Y%m)"
iso_publisher="Nexora Linux <https://github.com/samaral79>"
iso_application="Nexora Linux Live/Install"
iso_version="$(date --date="@${SOURCE_DATE_EPOCH:-$(date +%s)}" +%Y.%m.%d)"
install_dir="nexora"
buildmodes=('iso')
# UEFI through GRUB: reads the kernel from the ISO itself (no second copy in the EFI image)
bootmodes=('bios.syslinux'
           'uefi.grub')
arch="x86_64"
pacman_conf="pacman.conf"
airootfs_image_type="squashfs"
# xz with the x86 (BCJ) filter: smaller than zstd; the live session and the install decompress more slowly
airootfs_image_tool_options=('-comp' 'xz' '-Xbcj' 'x86' '-b' '1M' '-Xdict-size' '100%' '-xattrs-exclude' '^security.selinux')
file_permissions=(
  ["/etc/shadow"]="0:0:400"
  ["/root"]="0:0:750"
  ["/root/.gnupg"]="0:0:700"
  ["/usr/local/bin/nexora-live-setup"]="0:0:755"
)
