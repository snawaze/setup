# Print Screen -> Flameshot, and the Avro Bangla keyboard. Sourced by setup.sh.

MK=org.gnome.settings-daemon.plugins.media-keys
CK=$MK.custom-keybinding
FP=/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/flameshot/
SRC=org.gnome.desktop.input-sources

avro_pkg() { pkg_ok ibus-avro; }
avro_src() { gsettings get $SRC sources 2>/dev/null | grep -q "'ibus-avro'"; }

# The OS's own screenshot shortcuts (names differ between GNOME versions)
shot_keys() {
  local s k
  for s in org.gnome.shell.keybindings $MK; do
    for k in $(gsettings list-keys $s 2>/dev/null | grep -E 'screenshot'); do echo "$s $k"; done
  done
}
flame_bound() {
  local p
  for p in $(gsettings get $MK custom-keybindings 2>/dev/null | grep -oE "/[^']+"); do
    gsettings get "$CK:$p" command | grep -q flameshot && [ "$(gsettings get "$CK:$p" binding)" = "'Print'" ] && return 0
  done
  return 1
}

flameshot_setup() {
  local cmd s k v cur
  if pkg_ok flameshot || snap_ok flameshot; then cmd="flameshot gui"
  elif flat_ok org.flameshot.Flameshot; then cmd="flatpak run org.flameshot.Flameshot gui"
  else skip "Flameshot is not installed, Print Screen not changed"; return; fi
  if ! gsettings list-keys $MK 2>/dev/null | grep -qx custom-keybindings; then
    skip "Not GNOME: set Print Screen yourself. Command: $cmd"; return; fi
  mkdir -p "$STATE"
  # Save the default shortcuts first (for --undo), then turn them off
  shot_keys | while read -r s k; do
    v=$(gsettings get "$s" "$k")
    case "$v" in "@as []"|"[]"|"''") continue;; esac
    grep -qs "^$s $k " "$STATE/shotkeys" || echo "$s $k $v" >> "$STATE/shotkeys"
    case "$v" in "["*) gsettings set "$s" "$k" "[]";; *) gsettings set "$s" "$k" "";; esac
  done
  if ! flame_bound; then
    cur=$(gsettings get $MK custom-keybindings)
    case "$cur" in
      *"'$FP'"*) ;;
      *"[]"*) gsettings set $MK custom-keybindings "['$FP']" ;;
      *) gsettings set $MK custom-keybindings "${cur%]}, '$FP']" ;;
    esac
    gsettings set "$CK:$FP" name "Flameshot"
    gsettings set "$CK:$FP" command "$cmd"
    gsettings set "$CK:$FP" binding "Print"
  fi
  # Remove the separate gnome-screenshot app, but only if nothing else goes with it
  if pkg_ok gnome-screenshot; then
    if [ "$(apt-get -s remove gnome-screenshot 2>/dev/null | grep -c '^Remv')" = 1 ]; then
      apt_q remove -y gnome-screenshot >>"$LOG" 2>&1 && touch "$STATE/gnome-screenshot" && ok "Old Screenshot app removed"
    else skip "Removing the Screenshot app would remove other packages, kept it (shortcut is off)"; fi
  fi
  flame_bound && ok "Print Screen opens Flameshot" || bad "Print Screen shortcut was not set"
}

avro_setup() {
  local cur
  avro_pkg || { skip "Avro is not installed"; return; }
  [ -n "$(gsettings list-keys $SRC 2>/dev/null)" ] || { skip "Not GNOME: add Avro to your keyboard yourself"; return; }
  if avro_src; then ok "Avro ready (Super + Space)"; return; fi
  command -v ibus >/dev/null && ibus restart >/dev/null 2>&1
  cur=$(gsettings get $SRC sources)
  case "$cur" in *"[]"*) cur="[('xkb', 'us')]";; esac
  gsettings set $SRC sources "${cur%]}, ('ibus', 'ibus-avro')]" && ok "Avro added (Super + Space)" || bad "Could not add Avro to the keyboard"
}

shortcuts() { section "Shortcuts and keyboard"; flameshot_setup; avro_setup; }
