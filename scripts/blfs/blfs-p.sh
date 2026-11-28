#!/bin/bash
# Phase P (inside the chroot, as root): the AUR on Nexora, isolated.
#   nexora-aur: an Arch container in /var/lib/nexora-aur (created only when the user wants it,
#   with "nexora-aur setup"); AUR apps run in a sandbox and show up in the menu.
#   None of this touches Nexora's /usr.
source "$(dirname "$0")/lib.sh"
A=$(dirname "$0")/aur

s_aur() {
    install -vm755 $A/nexora-aur /usr/bin/nexora-aur
    bash -n /usr/bin/nexora-aur

    # apps and commands exported from the container (last: the system always wins)
    cat > /etc/profile.d/nexora-aur.sh << "EOF"
# AUR apps (nexora-aur): menu and terminal; the system takes priority
export XDG_DATA_DIRS="${XDG_DATA_DIRS:-/usr/local/share:/usr/share}:/var/lib/nexora-aur/exports/share"
case ":$PATH:" in *:/var/lib/nexora-aur/exports/bin:*) ;; *) export PATH="$PATH:/var/lib/nexora-aur/exports/bin" ;; esac
EOF

    # pkexec remembers the password for a few minutes (install several things in a row without asking every time)
    cat > /usr/share/polkit-1/actions/org.nexora.aur.policy << "EOF"
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE policyconfig PUBLIC "-//freedesktop//DTD PolicyKit Policy Configuration 1.0//EN"
 "http://www.freedesktop.org/standards/PolicyKit/1/policyconfig.dtd">
<policyconfig>
  <vendor>Nexora Linux</vendor>
  <action id="org.nexora.aur">
    <description>Manage AUR apps</description>
    <description xml:lang="pt">Gerir apps do AUR</description>
    <message>Authentication is required to install or remove AUR apps</message>
    <message xml:lang="pt">É preciso autenticação para instalar ou remover apps do AUR</message>
    <defaults>
      <allow_any>auth_admin</allow_any>
      <allow_inactive>auth_admin</allow_inactive>
      <allow_active>auth_admin_keep</allow_active>
    </defaults>
    <annotate key="org.freedesktop.policykit.exec.path">/usr/bin/nexora-aur</annotate>
  </action>
</policyconfig>
EOF

    # empty to start with: the container is only created with "nexora-aur setup" (in the live session it lives in RAM;
    # if you set it up there, the installer carries it to disk with the rest of the system)
    install -dm755 /var/lib/nexora-aur
}

T0=$SECONDS
step P.01-aur s_aur
echo "🎉 Fase P (AUR isolado) completa em $(( (SECONDS - T0) / 60 )) min"
