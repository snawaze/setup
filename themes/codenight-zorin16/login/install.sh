#!/bin/bash
# CodeNight login screen (GDM) for Zorin OS 16.   sudo bash install.sh
# Builds a copy of Zorin's login screen theme with the CodeNight background,
# colors, fonts and cursor, and selects it with update-alternatives.
# bash uninstall.sh puts Zorin's login screen back.
set -e
[ "$(id -u)" = 0 ] || { echo "Run with sudo: sudo bash $0"; exit 1; }
HERE=$(dirname "$(readlink -f "$0")"); FILES=$HERE/../files
ALT=gdm3-theme.gresource
LINK=/usr/share/gnome-shell/gdm3-theme.gresource
DEST=/usr/share/gnome-shell/theme/CodeNight
FONTS=/usr/local/share/fonts/codenight
CURSOR=/usr/share/icons/CodeNight-Cursors
DCONF=/usr/share/gdm/dconf/95-codenight-login
P=/org/gnome/shell/theme

[ -e "$LINK" ] && command -v update-alternatives >/dev/null || { echo "This login screen (GDM) is not supported."; exit 1; }
# Start from Zorin's own login theme (never from our own copy)
BASE=""
for f in /usr/share/gnome-shell/theme/ZorinBlue-Light/gnome-shell-theme.gresource \
         /usr/share/gnome-shell/theme/ZorinBlue-Dark/gnome-shell-theme.gresource \
         /usr/share/gnome-shell/gnome-shell-theme.gresource; do
  [ -e "$f" ] && { BASE=$f; break; }
done
[ -n "$BASE" ] || { echo "Zorin login theme not found."; exit 1; }

echo "1/5 Tools..."
if ! command -v glib-compile-resources >/dev/null; then
  DEBIAN_FRONTEND=noninteractive apt-get install -y -q libglib2.0-dev-bin >/dev/null
fi

echo "2/5 Building login theme..."
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
gresource list "$BASE" > "$T/list"
while read -r r; do
  mkdir -p "$T/src/$(dirname "${r#$P/}")"
  gresource extract "$BASE" "$r" > "$T/src/${r#$P/}"
done < "$T/list"
cp "$FILES/login-background.png" "$T/src/assets/login-background.png"
grep -qx "$P/assets/login-background.png" "$T/list" || echo "$P/assets/login-background.png" >> "$T/list"
for css in gdm3.css gnome-shell.css; do
  [ -e "$T/src/$css" ] && cat "$FILES/login.css" >> "$T/src/$css"
done
{ echo '<?xml version="1.0" encoding="UTF-8"?>'
  echo "<gresources><gresource prefix=\"$P\">"
  sed "s|^$P/|    <file>|; s|\$|</file>|" "$T/list"
  echo '</gresource></gresources>'; } > "$T/theme.xml"
glib-compile-resources --sourcedir="$T/src" --target="$T/gnome-shell-theme.gresource" "$T/theme.xml"
install -D -m 644 "$T/gnome-shell-theme.gresource" "$DEST/gnome-shell-theme.gresource"

echo "3/5 Fonts and cursor..."
mkdir -p "$FONTS"; install -m 644 "$FILES"/fonts/*.ttf "$FONTS/"; fc-cache -f "$FONTS" >/dev/null
rm -rf "$CURSOR"; tar -xJf "$FILES/icons.tar.xz" -C /usr/share/icons CodeNight-Cursors
chmod -R a+rX "$CURSOR"

echo "4/5 Login screen settings..."
cat > "$DCONF" <<CONF
# CodeNight login screen. Remove with: sudo bash $HERE/uninstall.sh
[org/gnome/desktop/interface]
cursor-theme='CodeNight-Cursors'
font-name='Inter 10'
CONF
/usr/share/gdm/generate-config >/dev/null 2>&1 || dconf compile /var/lib/gdm3/greeter-dconf-defaults /usr/share/gdm/dconf

echo "5/5 Selecting it..."
update-alternatives --quiet --install "$LINK" "$ALT" "$DEST/gnome-shell-theme.gresource" 100
update-alternatives --quiet --set "$ALT" "$DEST/gnome-shell-theme.gresource"
echo
echo "Done! Log out (or restart) to see the new login screen."
echo "To go back: sudo bash $HERE/uninstall.sh"
