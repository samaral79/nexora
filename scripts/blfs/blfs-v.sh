#!/bin/bash
# Phase V (inside the chroot, as root): general performance.
#   Kernel: the root is a squashfs image, so decompression now uses every core
#   and writes straight into the page cache (before, there was a single decompressor for the whole system);
#   MGLRU (Chrome OS/Android memory management, fewer stalls with little RAM); schedutil by
#   default (acpi-cpufreq got stuck on "userspace"); /proc/config.gz. The NVIDIA open
#   modules are rebuilt against the same tree.
#   System: zram off the critical boot path, weekly SSD TRIM, systemd-oomd
#   protecting the session when memory runs out (as on Fedora), hwdb generated in the image, no
#   hardware watchdogs (as on CachyOS) and no tmpfiles errors on the read-only root.
source "$(dirname "$0")/lib.sh"
B=blfs
N=$(dirname "$0")
CACHY=cachyos-7.3.4-1
NV=620.70.06

p_kernel() {
    local kver w=/sources/nx-nvidia
    patch -Np1 -i $SRC/$B/bore-cachy-7.3.patch
    make mrproper
    kver=$(cd /boot && ls vmlinuz-*-nexora | sort -V | tail -1); kver=${kver#vmlinuz-}
    cp -v /boot/config-${kver%-nexora} .config
    source $N/kernel-extra.sh
    kcfg_perf
    make olddefconfig
    kcfg_check
    kcfg_gaming_check
    kcfg_perf_check
    [ "$(make -s kernelrelease)" = "$kver" ] || { echo "kernelrelease não bate com $kver"; exit 1; }
    make
    [ -s Module.symvers ]
    # NVIDIA modules against this tree (modpost needs its Module.symvers)
    rm -rf $w && mkdir -p $w
    tar -xf $SRC/$B/open-gpu-kernel-modules-$NV.tar.gz -C $w
    make -C $w/open-gpu-kernel-modules-$NV modules SYSSRC=$PWD SYSOUT=$PWD
    # only now is the installed kernel swapped
    rm -rf /usr/lib/modules/$kver
    make modules_install
    make -C $w/open-gpu-kernel-modules-$NV modules_install SYSSRC=$PWD SYSOUT=$PWD \
        INSTALL_MOD_DIR=kernel/drivers/video/nvidia
    depmod $kver
    modinfo -k $kver -F vermagic nvidia | grep -q "^$kver "
    cp -v arch/x86/boot/bzImage /boot/vmlinuz-$kver
    cp -v System.map /boot/System.map-${kver%-nexora}
    cp -v .config /boot/config-${kver%-nexora}
    rm -rf $w
}

s_perf() {
    # zram: starts in parallel with the rest of boot (it was on the critical path, ~1.2 s)
    cat > /usr/lib/systemd/system/nexora-zram.service << "EOF"
[Unit]
Description=Swap comprimida em RAM (zram)
DefaultDependencies=no
After=systemd-modules-load.service
Conflicts=shutdown.target
Before=shutdown.target
ConditionPathExists=!/run/nexora-no-zram

[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/usr/sbin/nexora-zram start
ExecStop=/usr/sbin/nexora-zram stop

[Install]
WantedBy=sysinit.target
EOF
    rm -f /etc/systemd/system/swap.target.wants/nexora-zram.service
    systemctl enable nexora-zram

    # weekly TRIM (SSD/NVMe keep their write speed)
    systemctl enable fstrim.timer

    # systemd-oomd: when memory runs out it kills the app eating it instead of freezing the PC
    # (Fedora's values: memory pressure above 50% for 20 s, or swap above 90%)
    install -dm755 /usr/lib/systemd/system/-.slice.d /usr/lib/systemd/system/user@.service.d \
        /usr/lib/systemd/oomd.conf.d
    cat > /usr/lib/systemd/system/-.slice.d/10-oomd-root-slice-defaults.conf << "EOF"
[Slice]
ManagedOOMSwap=kill
EOF
    cat > /usr/lib/systemd/system/user@.service.d/10-oomd-user-service-defaults.conf << "EOF"
[Service]
ManagedOOMMemoryPressure=kill
ManagedOOMMemoryPressureLimit=50%
EOF
    cat > /usr/lib/systemd/oomd.conf.d/10-oomd-defaults.conf << "EOF"
[OOM]
DefaultMemoryPressureDurationSec=20s
EOF
    systemctl enable systemd-oomd.service

    # no hardware watchdogs: nobody uses them on a PC and they wake the CPU (CachyOS)
    cat > /usr/lib/modprobe.d/nexora-watchdog.conf << "EOF"
blacklist iTCO_wdt
blacklist iTCO_vendor_support
blacklist sp5100_tco
EOF

    # hardware database inside the image (/usr): not rebuilt at boot
    systemd-hwdb update --usr
    rm -f /etc/udev/hwdb.bin
    [ -s /usr/lib/udev/hwdb.bin ]

    # tmpfiles: the root is read-only and /home, /srv and /root are links to /var
    install -dm755 /etc/tmpfiles.d
    : > /etc/tmpfiles.d/root.conf
    : > /etc/tmpfiles.d/home.conf
    grep -vE '^d-\s+/root\s' /usr/lib/tmpfiles.d/provision.conf > /etc/tmpfiles.d/provision.conf
}

T0=$SECONDS
pkg  V.01-kernel         $B/$CACHY.tar.gz                       p_kernel
step V.02-perf           s_perf
echo "⚡ Fase V (desempenho) completa em $(( (SECONDS - T0) / 60 )) min"
