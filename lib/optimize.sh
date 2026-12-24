# Speed and cooling tweaks. Each one can be turned off in config.sh. Sourced by setup.sh.

EFFECTS="zorin-magic-lamp-effect@zorinos.com zorin-window-move-effect@zorinos.com"
SW=$HOME/.config/autostart/org.gnome.Software.desktop
GR=$HOME/.gradle/gradle.properties
GR_MARK="# setup.sh: keeps the PC smooth"
GR_MARK_OLD="# PC smooth rakhar jonno limit"   # written by older versions
RAPL=/sys/class/powercap/intel-rapl:0
MOUSE=org.gnome.desktop.peripherals.mouse
ACC="org.freedesktop.Accounts /org/freedesktop/Accounts/User$(id -u) org.freedesktop.Accounts.User"
ZBIN=/usr/local/sbin/pc-zram
ZUNIT=/etc/systemd/system/pc-zram.service
ZCTL=/etc/sysctl.d/90-pc-zram.conf
CPOL=${CHROME_POLICY_DIR:-/etc/opt/chrome/policies}

want()         { [ "$1" = yes ]; }
cooling_ok()   { systemctl is-enabled -q cool-mode.service 2>/dev/null && [ "$(cat $RAPL/constraint_1_power_limit_uw 2>/dev/null)" = 28000000 ]; }
cooling_fits() { [ "$(cat $RAPL/constraint_0_max_power_uw 2>/dev/null)" = 15000000 ]; }
effects_on()   { gnome-extensions list --enabled 2>/dev/null | grep -Fx "$(tr ' ' '\n' <<<"$EFFECTS")"; }
session()      { busctl get-property $ACC Session 2>/dev/null | cut -d'"' -f2; }
gradle_ok()    { grep -qs -e "^$GR_MARK" -e "^$GR_MARK_OLD" "$GR"; }
zram_ok()      { grep -q '^/dev/zram' "${SWAPS_FILE:-/proc/swaps}"; }
chrome_pol_ok() { [ -e "$CPOL/managed/pc-setup.json" ]; }

# Kernels before 5.8 do not accept swappiness above 100
swappiness() {
  [ "$(printf '%s\n5.8\n' "$(uname -r | grep -oE '^[0-9]+\.[0-9]+')" | sort -V | head -1)" = 5.8 ] && echo 150 || echo 100
}
zram_setup() {
  local t
  sudo install -m 755 "$ROOT/files/pc-zram.sh" $ZBIN && sudo install -m 644 "$ROOT/files/pc-zram.service" $ZUNIT || return 1
  # Your own swappiness setting wins if you have one
  if ! grep -rqs '^ *vm.swappiness' /etc/sysctl.conf /etc/sysctl.d; then
    t=$(mktemp); echo "vm.swappiness = $(swappiness)" > "$t"
    sudo install -m 644 "$t" $ZCTL; rm -f "$t"; sudo sysctl -q -p $ZCTL
  fi
  sudo systemctl daemon-reload && sudo systemctl enable -q pc-zram.service && sudo systemctl start pc-zram.service
}

chrome_setup() {
  local t; t=$(mktemp -d)
  # Memory Saver cannot be "recommended", so it is managed. Use --undo to change it back.
  printf '{\n  "HighEfficiencyModeEnabled": true,\n  "MemorySaverModeSavings": 2\n}\n' > "$t/m"
  printf '{\n  "BackgroundModeEnabled": false\n}\n' > "$t/r"
  sudo install -D -m 644 "$t/m" "$CPOL/managed/pc-setup.json" && sudo install -D -m 644 "$t/r" "$CPOL/recommended/pc-setup.json"
  local e=$?; rm -rf "$t"; return $e
}

optimize() {
  section "Optimization"
  local e
  mkdir -p "$STATE"
  # Remember the first state for --undo
  [ -e "$STATE/mouse" ]   || gsettings get $MOUSE speed > "$STATE/mouse" 2>/dev/null
  [ -e "$STATE/session" ] || session > "$STATE/session"

  if ! want "$DO_COOLING"; then skip "CPU cooling mode: turned off in config.sh"
  elif cooling_ok; then ok "CPU cooling mode ${CD}already on${C0}"
  elif ! cooling_fits; then skip "CPU cooling mode: this is not a 15W Intel CPU, limit not needed"
  elif sudo bash "$ROOT/files/cool_mode.sh" install >>"$LOG" 2>&1; then ok "CPU cooling mode on (20W / 28W, permanent)"
  else bad "CPU cooling mode failed"; fi

  if ! want "$DO_EFFECTS"; then skip "Window effects: turned off in config.sh"
  elif [ -z "$(effects_on)" ]; then ok "Window effects ${CD}already off${C0}"
  else
    for e in $(effects_on); do gnome-extensions disable "$e"; echo "$e" >> "$STATE/effects"; done
    ok "Window effects turned off"
  fi

  if ! want "$DO_SOFTWARE"; then skip "Software app auto-start: turned off in config.sh"
  elif [ -e "$SW" ]; then ok "Software app auto-start ${CD}already has your own setting${C0}"
  elif [ ! -e /etc/xdg/autostart/org.gnome.Software.desktop ]; then skip "Software app auto-start: not on this PC"
  else
    mkdir -p "$(dirname "$SW")"
    printf '[Desktop Entry]\nType=Application\nName=GNOME Software\nExec=true\nHidden=true\n' > "$SW"
    ok "Software app will not start at login"
  fi

  if ! want "$DO_GRADLE"; then skip "Gradle limit: turned off in config.sh"
  elif gradle_ok; then ok "Gradle limit ${CD}already set${C0}"
  elif [ "$(awk '/^MemTotal/{print int($2/1048576)}' /proc/meminfo)" -ge 24 ]; then skip "Gradle limit: plenty of RAM, not needed"
  elif [ -e "$GR" ]; then skip "Gradle limit: you have your own gradle.properties, not touched"
  else mkdir -p "$(dirname "$GR")"; cp "$ROOT/files/gradle.properties" "$GR"; ok "Gradle limit set (3 GB, 4 workers)"; fi

  if ! want "$DO_XORG"; then skip "Xorg login: turned off in config.sh"
  elif [ "$(session)" = zorin-xorg ]; then ok "Xorg login ${CD}already set${C0}"
  elif [ "$XDG_SESSION_TYPE" = x11 ]; then ok "Xorg login ${CD}already using Xorg${C0}"
  elif [ ! -e /usr/share/xsessions/zorin-xorg.desktop ]; then skip "Xorg login: no Zorin Xorg session on this PC"
  elif busctl call $ACC SetSession s zorin-xorg 2>/dev/null || busctl call $ACC SetXSession s zorin-xorg 2>/dev/null; then ok "Next login will use Xorg"
  else bad "Xorg login: pick Xorg from the gear icon on the login screen"; fi

  if ! want "$DO_ZRAM"; then skip "zram: turned off in config.sh"
  elif zram_ok; then ok "zram ${CD}already on${C0}"
  elif zram_setup >>"$LOG" 2>&1 && zram_ok; then ok "zram on (compressed swap in RAM, permanent)"
  else bad "zram could not start"; fi

  if ! want "$DO_CHROME"; then skip "Chrome Memory Saver: turned off in config.sh"
  elif ! pkg_ok google-chrome-stable; then skip "Chrome Memory Saver: Chrome (deb) is not installed"
  elif chrome_pol_ok; then ok "Chrome Memory Saver ${CD}already Maximum${C0}"
  elif chrome_setup; then ok "Chrome Memory Saver set to Maximum (restart Chrome)"
  else bad "Chrome setting failed"; fi

  if [ -z "$MOUSE_SPEED" ]; then skip "Mouse speed: unchanged ($(gsettings get $MOUSE speed 2>/dev/null))"
  elif gsettings set $MOUSE speed "$MOUSE_SPEED"; then ok "Mouse speed $MOUSE_SPEED"
  else bad "Mouse speed was not set"; fi

  terminal
}

optimize_undo() {
  local e s k v
  if [ -e /etc/systemd/system/cool-mode.service ]; then
    sudo bash /usr/local/sbin/cool_mode.sh uninstall >>"$LOG" 2>&1 && ok "Cooling mode removed" || bad "Cooling mode"
  fi
  for e in $(cat "$STATE/effects" 2>/dev/null || echo $EFFECTS); do gnome-extensions enable "$e" 2>/dev/null; done; ok "Window effects on"
  grep -qs '^Hidden=true' "$SW" && rm -f "$SW" && ok "Software app auto-start on"
  gradle_ok && rm -f "$GR" && ok "Gradle limit removed"
  if [ -n "$MOUSE_SPEED" ] && [ -s "$STATE/mouse" ]; then gsettings set $MOUSE speed "$(cat "$STATE/mouse")" && ok "Mouse speed restored"; fi
  if [ -s "$STATE/session" ] && [ "$(cat "$STATE/session")" != "$(session)" ]; then
    busctl call $ACC SetSession s "$(cat "$STATE/session")" && ok "Login session restored"
  fi
  if [ -e $ZUNIT ]; then
    sudo systemctl disable -q --now pc-zram.service; sudo rm -f $ZUNIT $ZBIN $ZCTL; sudo systemctl daemon-reload; ok "zram removed"
  fi
  if chrome_pol_ok; then sudo rm -f "$CPOL/managed/pc-setup.json" "$CPOL/recommended/pc-setup.json"; ok "Chrome setting removed"; fi
  if term_ok; then term_undo; ok "Terminal restored"; fi
  if [ -s "$STATE/shotkeys" ]; then
    while read -r s k v; do gsettings set "$s" "$k" "$v"; done < "$STATE/shotkeys"
    [ "$(gsettings get "$CK:$FP" binding)" = "'Print'" ] && gsettings set "$CK:$FP" binding ""
    ok "OS screenshot shortcuts restored"
  fi
  [ -e "$STATE/gnome-screenshot" ] && apt_q install -y gnome-screenshot >>"$LOG" 2>&1 && ok "Screenshot app restored"
  rm -f "$STATE"/{mouse,session,effects,shotkeys,gnome-screenshot,terminal}
}
