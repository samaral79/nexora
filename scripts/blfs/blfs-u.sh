#!/bin/bash
# Phase U (inside the chroot, as root): A/B image system updates.
#   systemd is rebuilt with systemd-boot (boot manager with boot counting),
#   systemd-sysupdate/updatectl (downloads the new version to the free partition) and ukify
#   (combines kernel + initramfs + command line into a UKI). Each version's image and UKI
#   come from scripts/release/make-release.sh; the installer sets the disk up as A/B.
source "$(dirname "$0")/lib.sh"
B=blfs
N=$(dirname "$0")
F=$N/flow
U=$N/update
LIVE=$N/iso
# where updates come from (make-release.sh can change this in test builds)
URL=https://github.com/samaral79/nexora/releases/latest/download

s_pywheels() {
    # pyelftools: to build systemd-boot; pefile: for ukify
    pip3 install --no-index --no-deps --no-build-isolation \
        $SRC/$B/pyelftools-0.33-py3-none-any.whl $SRC/$B/pefile-2024.8.26-py3-none-any.whl
    python3 -c "import elftools, pefile"
}

p_systemd() {
    # the same options as phase A, plus booting and updates
    sed -i -e 's/GROUP="render"/GROUP="video"/' -e 's/GROUP="sgx", //' rules.d/50-udev-default.rules.in
    mkdir build && cd build
    meson setup .. --prefix=/usr --buildtype=release \
          -D default-dnssec=no -D firstboot=false -D install-tests=false \
          -D ldconfig=false -D man=disabled -D sysusers=true -D rpmmacrosdir=no \
          -D homed=disabled -D mode=release -D pam=enabled -D pamconfdir=/etc/pam.d \
          -D dev-kvm-mode=0660 -D nobody-group=nogroup \
          -D bootloader=enabled -D efi=true -D sbat-distro=nexora -D sbat-distro-summary="Nexora Linux" \
          -D sbat-distro-url=https://github.com/samaral79 \
          -D sysupdate=enabled -D sysupdated=enabled -D importd=enabled -D libcurl=enabled \
          -D ukify=enabled -D docdir=/usr/share/doc/systemd-261.2
    ninja
    ninja install
    rm -fv /usr/lib/systemd/system/systemd-update-utmp-runlevel.service
    ls /usr/lib/systemd/boot/efi/systemd-bootx64.efi /usr/lib/systemd/boot/efi/linuxx64.efi.stub \
       /usr/lib/systemd/systemd-sysupdate /usr/bin/updatectl /usr/bin/ukify /usr/lib/systemd/systemd-pull
}

s_update() {
    install -vdm755 /usr/lib/sysupdate.d /usr/lib/systemd/system/systemd-sysupdate.service.d
    for t in 10-nexora-root 20-nexora-uki; do
        sed "s|@URL@|$URL|" $U/$t.transfer > /usr/lib/sysupdate.d/$t.transfer
    done
    install -vm644 $U/sysupdate-nexora.conf /usr/lib/systemd/system/systemd-sysupdate.service.d/nexora.conf
    install -vDm644 $U/sshd-hostkeys.conf /usr/lib/systemd/system/sshd.service.d/nexora-hostkeys.conf
    # Xfce: the terminal is Ptyxis (without this Ctrl+Alt+T and the dock asked which one to use)
    install -vDm644 $U/ptyxis-helper.desktop /usr/share/xfce4/helpers/ptyxis.desktop
    install -vdm755 /etc/xdg/xfce4
    grep -q '^TerminalEmulator=' /etc/xdg/xfce4/helpers.rc 2>/dev/null &&
        sed -i 's/^TerminalEmulator=.*/TerminalEmulator=ptyxis/' /etc/xdg/xfce4/helpers.rc ||
        echo "TerminalEmulator=ptyxis" >> /etc/xdg/xfce4/helpers.rc
    install -vm644 $U/50-nexora-sysupdate.rules /usr/share/polkit-1/rules.d/50-nexora-sysupdate.rules
    # public key for Nexora releases (sysupdate checks SHA256SUMS.gpg with it)
    install -vm644 $U/nexora-release.pgp /usr/lib/systemd/import-pubring.pgp
    # checks and downloads by itself; the new version takes over on the next boot
    systemctl enable systemd-sysupdate.timer
    # the live session sets itself up at boot (the image is the same one that gets installed)
    install -vdm755 /usr/lib/nexora
    install -vm755 $LIVE/live-setup.sh /usr/lib/nexora/live-setup
    # the installer shortcut only shows up in the live session (live-setup adds it to the menu)
    if [ -f /usr/share/applications/nexora-installer.desktop ]; then
        mv -v /usr/share/applications/nexora-installer.desktop /usr/lib/nexora/nexora-installer.desktop
    fi
}

s_flow() {
    install -vm755 $F/settings/nexora-settings /usr/bin/nexora-settings
    install -vm755 $N/installer/nexora-install-engine /usr/sbin/nexora-install-engine
    install -vm755 $N/installer/nexora-installer /usr/bin/nexora-installer
    install -vm644 $N/installer/nexora-installer.desktop /usr/lib/nexora/nexora-installer.desktop
    rm -f /usr/share/applications/nexora-installer.desktop
    install -vm755 $LIVE/live-setup.sh /usr/lib/nexora/live-setup
    python3 -c "import ast; ast.parse(open('/usr/bin/nexora-settings').read())"
}

T0=$SECONDS
step U.01-pywheels       s_pywheels
pkg  U.02-systemd        $B/systemd-261.2.tar.gz                p_systemd
step U.03-update         s_update
step U.04-flow           s_flow
echo "🔄 Fase U (atualizações A/B) completa em $(( (SECONDS - T0) / 60 )) min"
