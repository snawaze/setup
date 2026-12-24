#!/bin/bash
# Puts Zorin's own login screen back.   sudo bash uninstall.sh
[ "$(id -u)" = 0 ] || { echo "Run with sudo: sudo bash $0"; exit 1; }
DEST=/usr/share/gnome-shell/theme/CodeNight
update-alternatives --quiet --remove gdm3-theme.gresource "$DEST/gnome-shell-theme.gresource" 2>/dev/null
update-alternatives --quiet --auto gdm3-theme.gresource 2>/dev/null
rm -rf "$DEST" /usr/share/icons/CodeNight-Cursors
rm -f /usr/share/gdm/dconf/95-codenight-login
/usr/share/gdm/generate-config >/dev/null 2>&1
# The desktop theme may use these fonts too; it keeps its own copy only when none
# is installed system-wide, so leave them while the desktop theme is installed.
U=${SUDO_USER:-}; H=$( [ -n "$U" ] && getent passwd "$U" | cut -d: -f6 )
if [ -z "$H" ] || [ ! -e "$H/.local/share/codenight-zorin16/backup.json" ]; then
  rm -rf /usr/local/share/fonts/codenight; fc-cache -f >/dev/null 2>&1
fi
echo "Zorin's login screen is back (you will see it after logging out)."
