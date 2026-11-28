#!/bin/bash
# Prepares the Nexora live session. Runs at live boot (the initramfs chroots into here),
# inside the RAM layer: the image is the same one the installer puts on disk and does not change.
# Installed in the image as /usr/lib/nexora/live-setup.
set -u
LIVEUSER=nexora

mkdir -p /var/home
# live user: no password, passwordless sudo and autologin
getent passwd $LIVEUSER >/dev/null ||
    useradd -m -c "Nexora Live" -G wheel,video,audio,input,users,lpadmin -s /bin/bash $LIVEUSER
passwd -d $LIVEUSER >/dev/null
echo "$LIVEUSER ALL=(ALL) NOPASSWD: ALL" > /etc/sudoers.d/90-nexora-live
chmod 440 /etc/sudoers.d/90-nexora-live
mkdir -p /etc/lightdm/lightdm.conf.d
cat > /etc/lightdm/lightdm.conf.d/60-nexora-live.conf << EOF
[Seat:*]
autologin-user=$LIVEUSER
autologin-user-timeout=0
autologin-session=xfce
EOF

# installer: in the menu, on the desktop and opening by itself at boot
H=/home/$LIVEUSER
install -m644 /usr/lib/nexora/nexora-installer.desktop /usr/share/applications/nexora-installer.desktop
install -dm755 $H/Desktop $H/.config/autostart
install -m755 /usr/lib/nexora/nexora-installer.desktop $H/Desktop/nexora-installer.desktop
install -m644 /usr/lib/nexora/nexora-installer.desktop $H/.config/autostart/nexora-installer.desktop
chown -R $LIVEUSER:$LIVEUSER $H

# development key (test ISOs only: build-iso.sh --dev-key)
if [ -f /tmp/dev-key.pub ]; then
    install -dm700 /root/.ssh
    install -m600 /tmp/dev-key.pub /root/.ssh/authorized_keys
    rm -f /tmp/dev-key.pub
fi
exit 0
