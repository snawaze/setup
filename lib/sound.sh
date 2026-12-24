# Cinema Sound: Dolby-style equalizer, deep bass, room echo and surround for every app. Sourced by setup.sh.
#
# PulseAudio PCs (Ubuntu 20.04 / 22.04) use PulseEffects, PipeWire PCs (24.04) use EasyEffects.
# Both run in the background, start at login, and can be fine-tuned in their window.

SND_PRESET=CinemaSound
SND_MARK="X-PC-Setup=sound"
EE_FLAT=com.github.wwmm.easyeffects
AUTOSTART=$HOME/.config/autostart

# pe | ee-apt | ee-flat
snd_engine() {
  local v
  if ! pactl info 2>/dev/null | grep -q '^Server Name: .*PipeWire'; then echo pe; return; fi
  if pkg_ok easyeffects; then echo ee-apt; return; fi
  flat_ok $EE_FLAT && { echo ee-flat; return; }
  # Presets are written for EasyEffects 7+, older apt versions use another format
  v=$(apt-cache policy easyeffects 2>/dev/null | awk '/Candidate:/{print $2}')
  if [ -n "$v" ] && [ "$v" != "(none)" ] && dpkg --compare-versions "$v" ge 7; then echo ee-apt; else echo ee-flat; fi
}
snd_name() { case $1 in pe) echo PulseEffects ;; *) echo EasyEffects ;; esac; }
snd_app() { case $1 in pe) echo pulseeffects ;; ee-apt) echo easyeffects ;; ee-flat) echo "flatpak run $EE_FLAT" ;; esac; }
snd_dbus() { case $1 in pe) echo com.github.wwmm.pulseeffects ;; *) echo $EE_FLAT ;; esac; }
snd_autostart() { case $1 in pe) echo "$AUTOSTART/pulseeffects-service.desktop" ;; *) echo "$AUTOSTART/easyeffects-service.desktop" ;; esac; }
# Preset folders (EasyEffects 7.2+ reads ~/.local/share, older 7.x reads ~/.config)
snd_dirs() {
  case $1 in
    pe)      echo "$HOME/.config/PulseEffects/output" ;;
    ee-apt)  echo "$HOME/.config/easyeffects/output $HOME/.local/share/easyeffects/output" ;;
    ee-flat) echo "$HOME/.var/app/$EE_FLAT/config/easyeffects/output $HOME/.var/app/$EE_FLAT/data/easyeffects/output" ;;
  esac
}
snd_installed() {
  case $1 in
    pe)      pkg_ok pulseeffects ;;
    ee-apt)  pkg_ok easyeffects ;;
    ee-flat) flat_ok $EE_FLAT ;;
  esac
}
snd_ok() {
  local e; e=$(snd_engine)
  snd_installed "$e" && [ -e "$(snd_autostart "$e")" ] && [ -e "$(snd_dirs "$e" | cut -d' ' -f1)/$SND_PRESET.json" ]
}
snd_running() { gdbus call --session --dest org.freedesktop.DBus --object-path /org/freedesktop/DBus \
                  --method org.freedesktop.DBus.NameHasOwner "$(snd_dbus "$1")" 2>/dev/null | grep -q true; }
snd_level() { [[ $1 =~ ^([0-9]|10)$ ]] && echo "$1" || echo 5; }

snd_install() {
  local e=$1 x p extra=()
  case $e in
    pe)
      if ! has_pkg pulseeffects; then
        apt_update
        if ! has_pkg pulseeffects; then
          pkg_ok software-properties-common || apt_install "Repository tools" software-properties-common
          spin "Enabling universe" sudo add-apt-repository -y universe
          apt_update
        fi
      fi
      x=$(pick_version pulseeffects) || return 2
      # Calf: bass enhancer, exciter, reverb, stereo, limiter. LSP: the equalizer.
      for p in calf-plugins lsp-plugins-lv2 gstreamer1.0-crystalizer-pulseeffects; do has_pkg "$p" && extra+=("$p"); done
      apt_install "PulseEffects" "$x" "${extra[@]}" ;;
    ee-apt)
      has_pkg easyeffects || apt_update
      x=$(pick_version easyeffects) || return 2
      for p in calf-plugins lsp-plugins-lv2; do has_pkg "$p" && extra+=("$p"); done
      apt_install "EasyEffects" "$x" "${extra[@]}" ;;
    ee-flat)
      command -v flatpak >/dev/null || apt_install "Flatpak" flatpak || return 1
      spin "Adding Flathub" flatpak remote-add --user --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo || return 1
      spin "Installing EasyEffects (Flatpak)" flatpak install --user -y --noninteractive flathub $EE_FLAT ;;
  esac
  apt_clean
  snd_installed "$e"
}

# Flag that runs the app in the background (GTK versions: --gapplication-service, EasyEffects 8: --service-mode)
snd_flag() { $(snd_app "$1") --help-all 2>/dev/null | grep -q -- '--service-mode' && echo --service-mode || echo --gapplication-service; }

# Starts the background service and switches it to the preset. 1 = no desktop session right now.
snd_apply() {
  local e=$1 app i
  app=$(snd_app "$e")
  [ -n "$DBUS_SESSION_BUS_ADDRESS" ] || return 1
  if ! snd_running "$e"; then
    setsid -f $app "$(snd_flag "$e")" >/dev/null 2>&1 </dev/null
    for i in $(seq 50); do snd_running "$e" && break; sleep 0.2; done
    sleep 1   # let it finish loading its plugins
  fi
  timeout 20 $app -l $SND_PRESET >>"$LOG" 2>&1
}

# sound [quiet]   quiet = the section title was already printed
sound() {
  [ -n "$1" ] || section "Cinema Sound"
  local e name d f bass echo surround rc
  e=$(snd_engine); name=$(snd_name "$e")
  bass=$(snd_level "$SOUND_BASS"); echo=$(snd_level "$SOUND_ECHO"); surround=$(snd_level "$SOUND_SURROUND")

  if snd_installed "$e"; then ok "$name ${CD}already installed${C0}"
  else
    get_sudo; work_dir
    snd_install "$e"; rc=$?
    if [ $rc = 0 ]; then ok "$name installed"
    elif [ $rc = 2 ]; then skip "$name: not available for Ubuntu $UVER"; return
    else bad "$name install failed"; log_tail; return; fi
  fi

  # Preset (written again on every run, so new levels from config.sh are used)
  for d in $(snd_dirs "$e"); do
    mkdir -p "$d" && python3 -I "$ROOT/files/sound-preset.py" "${e%%-*}" "$d/$SND_PRESET.json" "$bass" "$echo" "$surround" ||
      { bad "Could not write the sound preset"; return; }
  done
  ok "Preset $SND_PRESET ${CD}(bass $bass, echo $echo, surround $surround — change them in config.sh)${C0}"

  # Start at login (keep the app's own file if you made one)
  f=$(snd_autostart "$e")
  if [ -e "$f" ]; then ok "Starts at login ${CD}already set${C0}"
  else
    mkdir -p "$AUTOSTART"
    printf '[Desktop Entry]\nName=%s\nComment=Cinema Sound effects\nExec=%s %s\nIcon=%s\nTerminal=false\nType=Application\nX-GNOME-Autostart-enabled=true\n%s\n' \
      "$name" "$(snd_app "$e")" "$(snd_flag "$e")" "$(snd_dbus "$e")" "$SND_MARK" > "$f"
    ok "$name will start at login"
  fi

  if snd_apply "$e"; then ok "Cinema Sound is on now ${CD}(open $name to fine-tune or switch it off)${C0}"
  else info "Cinema Sound will start at the next login"; fi
}

sound_ask() {
  section "Cinema Sound"
  if snd_ok; then sound quiet; return; fi
  echo "  Dolby-style sound for the whole PC: deep bass, clear voices, wide surround and a soft room echo."
  ask_yes "Install it?" y || { skip "Cinema Sound not installed"; return; }
  try_step "Cinema Sound" "" sound quiet
}

sound_check() {
  local e; e=$(snd_engine)
  if snd_ok; then
    snd_running "$e" && ok "Cinema Sound ($(snd_name "$e"), running)" || ok "Cinema Sound ($(snd_name "$e"), starts at login)"
  else skip "Cinema Sound not set up"; fi
}

sound_undo() {
  local e d f
  for e in pe ee-apt ee-flat; do
    f=$(snd_autostart "$e")
    grep -qsx "$SND_MARK" "$f" || [ -e "$(snd_dirs "$e" | cut -d' ' -f1)/$SND_PRESET.json" ] || continue
    snd_installed "$e" && snd_running "$e" && $(snd_app "$e") -q >>"$LOG" 2>&1
    grep -qsx "$SND_MARK" "$f" && rm -f "$f"
    for d in $(snd_dirs "$e"); do rm -f "$d/$SND_PRESET.json"; done
    ok "Cinema Sound turned off ($(snd_name "$e") app kept)"
  done
}
