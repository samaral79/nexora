#!/bin/bash
# Prepares the image of a Nexora version (runs INSIDE an overlay copy of lfs.img, via chroot,
# called by scripts/release/make-release.sh). The image is the same for everyone: no users,
# keys, history or identity of the development machine.
#   usage: image-setup.sh <version> [update url]
set -euo pipefail
VER=${1:?versão}
URL=${2:-}

# ---------------------------------------------------------------- remove development leftovers
for u in $(awk -F: '$3 >= 1000 && $3 < 60000 {print $1}' /etc/passwd); do
    userdel -r "$u" 2>/dev/null || userdel "$u" || true
done
rm -f /etc/lightdm/lightdm.conf.d/99-claude-test.conf /etc/lightdm/lightdm.conf.d/99-teste-autologin.conf
rm -rf /root/.ssh /root/.bash_history /root/.cache /root/.cargo /root/.config /root/.local
rm -f /etc/ssh/ssh_host_*
# the development system's root password does not ship: root has no password and is locked (sudo)
usermod -p '*' root
rm -rf /var/lib/lightdm/.cache/lightdm-gtk-greeter /var/cache/lightdm/dmrc/*
: > /etc/machine-id
rm -f /var/lib/systemd/random-seed
rm -rf /var/log/journal/* /tmp/* /var/tmp/* /var/spool/cups/c0* /var/spool/cups/d0*
find /var/log -type f \( -name '*.log' -o -name '*_log' \) -delete 2>/dev/null || true
rm -f /etc/cups/printers.conf* /etc/cups/subscriptions.conf* /etc/cups/ppd/* 2>/dev/null || true
# this machine's state that must not reach others: network identity (NM secret_key),
# DHCP leases, Bluetooth adapters, battery history, seeds, login screen accounts
rm -rf /var/lib/NetworkManager/* /var/lib/bluetooth/* /var/lib/upower/* /var/lib/dbus/machine-id \
       /var/lib/systemd/timesync /var/lib/systemd/coredump /var/lib/systemd/backlight /var/lib/systemd/rfkill \
       /var/lib/systemd/linger /var/lib/lightdm/* /var/lib/AccountsService/users/* /var/lib/AccountsService/icons/* \
       /var/cache/lightdm 2>/dev/null || true

# ---------------------------------------------------------------- version
OSR=/usr/lib/os-release
[ -L /etc/os-release ] || { cp /etc/os-release $OSR; ln -sf ../usr/lib/os-release /etc/os-release; }
sed -i -e '/^IMAGE_ID=/d' -e '/^IMAGE_VERSION=/d' $OSR
printf 'IMAGE_ID=nexora\nIMAGE_VERSION=%s\n' "$VER" >> $OSR
if [ -n "$URL" ]; then
    sed -i "s|^Path=http.*|Path=$URL|" /usr/lib/sysupdate.d/*.transfer
fi

# ---------------------------------------------------------------- read-only layout
# what changes lives in /var (nexora-data partition): home folders, root, /usr/local, /srv
mkdir -p /var/home /var/roothome /var/usrlocal /var/srv
chmod 700 /var/roothome
if [ ! -L /root ]; then cp -a /root/. /var/roothome/ 2>/dev/null || true; rm -rf /root; ln -s var/roothome /root; fi
if [ ! -L /home ]; then rm -rf /home; ln -s var/home /home; fi
if [ ! -L /srv ]; then rm -rf /srv; ln -s var/srv /srv; fi
if [ ! -L /usr/local ]; then cp -a /usr/local/. /var/usrlocal/; rm -rf /usr/local; ln -s ../var/usrlocal /usr/local; fi
# the EFI partition is mounted at /boot (the kernels live inside the UKIs)
find /boot -mindepth 1 -delete

cat > /etc/fstab << "EOF"
# Nexora /etc/fstab (A/B image). The root (read-only), /var and /etc are mounted by the
# initramfs; the EFI partition (/boot) is added by the installer.
tmpfs  /tmp  tmpfs  mode=1777,nosuid,nodev  0 0
EOF

# system users: /etc/passwd ends up in the upper layer after installing, so each version's
# new users arrive through systemd-sysusers
SU=/usr/lib/sysusers.d/nexora-image.conf
{
    echo "# gerado pelo image-setup.sh (versão $VER)"
    awk -F: '$3 < 1000 && $1 != "root" {printf "g %s %s\n", $1, $3}' /etc/group
    awk -F: '($3 < 1000 || $3 == 65534) && $1 != "root" {
        printf "u %s %s:%s \"%s\" %s %s\n", $1, $3, $4, ($5 == "" ? "-" : $5), ($6 == "" ? "-" : $6), ($7 == "" ? "-" : $7)
    }' /etc/passwd
} > $SU
echo "✔ imagem preparada: versão $VER"
