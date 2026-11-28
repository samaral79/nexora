#!/bin/bash
# Phase W (inside the chroot, as root): more gaming.
#   CPU microcode: the kernel only loads it at boot, from the initramfs, and until now none
#   was there (the Intel one was not even installed). It fixes processor bugs, including the
#   13th/14th gen Intel crashes. The initramfs and the UKI include it (mkinitramfs.sh).
#   Limits in the graphical session: lightdm and the user services did not go through
#   pam_limits, so GameMode could not raise the game's priority and PipeWire got no
#   realtime (sound crackles when the game pushes the CPU).
#   GameMode prioritising the game and less background memory work mid-game.
source "$(dirname "$0")/lib.sh"
B=blfs
UCODE=20261110

p_ucode() {
    # only useful for the initramfs (no late loading in the kernel); kept out of the squashfs image
    install -dm755 /usr/lib/firmware/intel-ucode
    install -m644 intel-ucode/* intel-ucode-with-caveats/* /usr/lib/firmware/intel-ucode/
    install -vDm644 license /usr/share/licenses/intel-ucode/LICENSE
    ls /usr/lib/firmware/intel-ucode/06-b7-01 /usr/lib/firmware/amd-ucode/microcode_amd_fam19h.bin
}

s_gaming() {
    # pam_limits in graphical sessions and user services (PipeWire runs under user@)
    local f
    for f in lightdm lightdm-autologin systemd-user; do
        [ -f /etc/pam.d/$f ] || continue
        grep -q pam_limits.so /etc/pam.d/$f && continue
        sed -i '0,/^session/s//session   required pam_limits.so\nsession/' /etc/pam.d/$f
        grep -q '^session   required pam_limits.so' /etc/pam.d/$f
    done

    # GameMode: the game gets nice -10 (the wheel group is allowed in limits.d/10-gamemode.conf);
    # the rest stays at GameMode's defaults ("performance" governor, I/O first, no screensaver)
    install -dm755 /usr/share/gamemode
    cat > /usr/share/gamemode/gamemode.ini << "EOF"
; Nexora: valores do sistema. Para mudar, copia para ~/.config/gamemode.ini
[general]
renice=10
ioprio=0
inhibit_screensaver=1
desiredgov=performance
EOF

    # memory: no proactive compaction and no kswapd "boost", which throws away the file
    # cache after a large allocation (the game then reads its textures from disk again)
    cat > /usr/lib/sysctl.d/81-nexora-gaming-mem.conf << "EOF"
vm.compaction_proactiveness = 0
vm.watermark_boost_factor = 0
EOF
}

T0=$SECONDS
pkg  W.01-ucode          $B/Intel-Linux-Processor-Microcode-Data-Files-microcode-$UCODE.tar.gz p_ucode
step W.02-gaming         s_gaming
echo "🎮 Fase W (mais jogo) completa em $(( (SECONDS - T0) / 60 )) min"
