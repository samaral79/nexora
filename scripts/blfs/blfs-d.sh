#!/bin/bash
# Phase D (inside the chroot, as root): Nexora touches on top of Xfce.
#   gdk-pixbuf SVG loader, Nexora wallpaper (desktop + login), screenshooter.
source "$(dirname "$0")/lib.sh"
B=blfs
P=/sources/blfs
WP=/usr/share/backgrounds/nexora/nexora-wallpaper.png
export PATH=/opt/rustc/bin:$PATH

mbuild() {
    # own build dir (some tarballs already ship a build/ dir) and no && (set -e does not catch it)
    mkdir nx-build
    cd nx-build
    meson setup .. --prefix=/usr --buildtype=release "$@"
    ninja
    ninja install
}

p_rsvgloader() {
    # librsvg 2.62 ships the gdk-pixbuf SVG loader disabled by default;
    # without it the Xfce wallpaper (SVG) is black and some icons do not show up
    sed -e "/OUTDIR/s|,| / 'librsvg-2.62.3', '--no-namespace-dir',|" \
        -e '/output/s|Rsvg-2.0|librsvg-2.62.3|' -i doc/meson.build
    mbuild -D docs=disabled -D vala=disabled -D tests=false -D pixbuf-loader=enabled
    gdk-pixbuf-query-loaders --update-cache
    grep -q svg /usr/lib/gdk-pixbuf-2.0/2.10.0/loaders.cache
}

s_wallpaper() {
    install -vDm644 $P/nexora-wallpaper.png $WP
}

p_xfdesktop() {
    ./configure --prefix=/usr --with-default-backdrop-filename=$WP
    make
    make install
}

p_screenshooter() { mbuild -D wayland=disabled; }

s_greeter() {
    grep -q '^background' /etc/lightdm/lightdm-gtk-greeter.conf ||
        sed -i "/^\[greeter\]/a background = $WP" /etc/lightdm/lightdm-gtk-greeter.conf
    grep -q '^user-background' /etc/lightdm/lightdm-gtk-greeter.conf ||
        sed -i "/^\[greeter\]/a user-background = false" /etc/lightdm/lightdm-gtk-greeter.conf
    gtk-update-icon-cache -qtf /usr/share/icons/elementary-xfce || true
}

s_display() {
    # QEMU (GTK window) announces 640x480 at first; Nexora picks 1920x1080 in the VM.
    # On real hardware there is no Virtual-1 output and the script does nothing.
    cat > /usr/bin/nexora-display-setup << "EOF"
#!/bin/sh
if xrandr | grep -q "^Virtual-1 connected"; then
    xrandr --output Virtual-1 --mode 1920x1080 2>/dev/null || xrandr --output Virtual-1 --auto
fi
exit 0
EOF
    chmod 755 /usr/bin/nexora-display-setup
    mkdir -p /etc/lightdm/lightdm.conf.d
    printf "[Seat:*]\ndisplay-setup-script=/usr/bin/nexora-display-setup\n" > /etc/lightdm/lightdm.conf.d/50-nexora.conf
}

T0=$SECONDS
pkg  D.01-librsvg-loader  $B/librsvg-2.62.3.tar.xz              p_rsvgloader
step D.02-wallpaper       s_wallpaper
pkg  D.03-xfdesktop       $B/xfdesktop-4.20.2.tar.bz2           p_xfdesktop
pkg  D.04-screenshooter   $B/xfce4-screenshooter-1.11.3.tar.xz  p_screenshooter
step D.05-greeter         s_greeter
step D.06-display         s_display
echo "🎉 Fase D (toques Nexora) completa em $(( SECONDS - T0 ))s"
