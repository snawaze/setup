# GNOME Terminal colors, font and a light prompt. Sourced by setup.sh.

TUI=$HOME/.config/bash/ui.sh
TB="# >>> setup_pc terminal >>>"
TE="# <<< setup_pc terminal <<<"
TL=org.gnome.Terminal.ProfilesList

term_ok()  { [ -e "$TUI" ] && grep -qsF "$TB" "$HOME/.bashrc"; }
font_ok()  { fc-list : family 2>/dev/null | grep -q 'JetBrains Mono'; }
# Save the old value (for --undo), then set the new one
term_set() {
  local v; v=$(gsettings get "$1" "$2" 2>/dev/null) || return 0
  grep -qsF "$1 $2 " "$STATE/terminal" || echo "$1 $2 $v" >> "$STATE/terminal"
  gsettings set "$1" "$2" "$3"
}
# Append stdin to a file between the markers (once)
term_block()   { grep -qsF "$TB" "$1" || { echo; echo "$TB"; cat; echo "$TE"; } >> "$1"; }
term_unblock() { [ -e "$1" ] && sed -i "/^$TB\$/,/^$TE\$/d" "$1"; }

term_setup() {
  local id x s k v
  mkdir -p "$STATE" "$(dirname "$TUI")"
  if command -v gnome-terminal >/dev/null && id=$(gsettings get $TL default 2>/dev/null | tr -d "'") && [ -n "$id" ]; then
    font_ok || { x=$(pick_version fonts-jetbrains-mono) && apt_install "JetBrains Mono font" "$x"; }
    while read -r s k v; do
      case $s in
        P) s="org.gnome.Terminal.Legacy.Profile:/org/gnome/terminal/legacy/profiles:/:$id/" ;;
        S) s=org.gnome.Terminal.Legacy.Settings ;;
        *) continue ;;
      esac
      term_set "$s" "$k" "$v" || return 1
    done < <(cat "$ROOT/files/terminal-theme.txt"; font_ok && printf '%s\n' "P use-system-font false" "P font 'JetBrains Mono 11'")
  else skip "GNOME Terminal not found, only the prompt is set"; fi
  # Keep your own ui.sh if you already have one
  [ -e "$TUI" ] || cp "$ROOT/files/terminal-ui.sh" "$TUI" || return 1
  [ -e "$HOME/.inputrc" ] || echo '$include /etc/inputrc' > "$HOME/.inputrc"
  term_block "$HOME/.inputrc" < "$ROOT/files/inputrc"
  sed -i 's/^HISTSIZE=1000$/HISTSIZE=10000/; s/^HISTFILESIZE=2000$/HISTFILESIZE=20000/' "$HOME/.bashrc" 2>/dev/null
  echo '[ -r ~/.config/bash/ui.sh ] && . ~/.config/bash/ui.sh' | term_block "$HOME/.bashrc"
}

terminal() {
  if ! want "$DO_TERMINAL"; then skip "Terminal look: turned off in config.sh"
  elif term_ok; then ok "Terminal look ${CD}already set${C0}"
  elif term_setup && term_ok; then ok "Terminal look set ${CD}(open a new terminal window to see it)${C0}"
  else bad "Terminal setup failed"; fi
}

term_undo() {
  local s k v
  if [ -s "$STATE/terminal" ]; then
    while read -r s k v; do gsettings set "$s" "$k" "$v"; done < "$STATE/terminal"
  fi
  rm -f "$TUI"; term_unblock "$HOME/.inputrc"; term_unblock "$HOME/.bashrc"
  sed -i 's/^HISTSIZE=10000$/HISTSIZE=1000/; s/^HISTFILESIZE=20000$/HISTFILESIZE=2000/' "$HOME/.bashrc"
}
