#!/bin/bash
# New PC setup for Ubuntu 20.04 / 22.04 / 24.04 and systems based on them (Zorin 16/17/18 etc.)
#
#   bash setup.sh              everything: apps, optimization, web server, sound, theme
#   bash setup.sh --apps       only apps, Print Screen -> Flameshot, Avro
#   bash setup.sh --optimize   only optimization
#   bash setup.sh --terminal   only terminal look and prompt
#   bash setup.sh --web        only web server (OLS or Apache), PHP, MySQL, phpMyAdmin
#   bash setup.sh --php        only choose which PHP the global "php" command uses
#   bash setup.sh --theme      only the desktop theme menu
#   bash setup.sh --sound      only Cinema Sound (Dolby-style equalizer, bass, echo, surround)
#   bash setup.sh --ai         test the AI helper and let it look at the last run's errors
#   bash setup.sh --check      show what is set up, change nothing
#   bash setup.sh --undo       undo the settings (apps and web server stay)
#
# Settings and the app list are in config.sh.
# Anything already installed is skipped, so it is safe to run again.

ROOT=$(dirname "$(readlink -f "$0")")
. "$ROOT/config.sh"
for f in ui system apps shortcuts terminal optimize webstack sound themes ai; do . "$ROOT/lib/$f.sh"; done

check() {
  section "Current state"
  local l n p f g
  for l in "${APPS[@]}"; do
    IFS='|' read -r n p f _ <<<"$l"; n=$(trim "$n")
    p=$(trim "$p")
    if ! app_ok "$p" "$(trim "$f")"; then skip "$n not installed"
    elif pkg_ok "$p" && g=$(glibc_bad "$p"); then bad "$n needs GLIBC $g, this OS has $GLIBC (run: bash setup.sh --apps)"
    else ok "$n"; fi
  done
  flame_bound && ok "Print Screen -> Flameshot" || skip "Print Screen is not Flameshot"
  avro_pkg && avro_src && ok "Avro keyboard ready" || skip "Avro keyboard not added"
  cooling_ok && ok "CPU cooling mode" || skip "CPU cooling mode off"
  [ -z "$(effects_on)" ] && ok "Window effects off" || skip "Window effects on"
  grep -qs '^Hidden=true' "$SW" && ok "Software app auto-start off" || skip "Software app auto-start on"
  gradle_ok && ok "Gradle limit" || skip "No Gradle limit"
  zram_ok && ok "zram on" || skip "zram off"
  chrome_pol_ok && ok "Chrome Memory Saver Maximum" || skip "Chrome Memory Saver not set by setup.sh"
  term_ok && ok "Terminal look and prompt" || skip "Terminal look not set"
  [ "$(session)" = zorin-xorg ] || [ "$XDG_SESSION_TYPE" = x11 ] && ok "Login: Xorg" || skip "Login: $(session)"
  web_check
  sound_check
  themes_check
  info "Mouse speed: $(gsettings get $MOUSE speed 2>/dev/null)"
}

finish() {
  [ $FAILED = 0 ] || ai_report
  section "Done"
  [ -n "$NOSUP" ] && info "Not supported on this OS, so not installed:${NOSUP%,}"
  info "Full log: $LOG"
  if [ $FAILED = 0 ]; then echo "  ${CG}${CB}All done.${C0} Log out and log back in so everything takes effect."
  else echo "  ${CR}Some steps failed (marked ✘ above).${C0} Fix them and run setup.sh again."; exit 1; fi
}

[ "$(id -u)" != 0 ] || { echo "Run without sudo: bash setup.sh"; exit 1; }
case "$1" in
  ""|--apps|--optimize|--terminal|--web|--php|--theme|--sound|--ai|--check|--undo) ;;
  *) sed -n '2,18p' "$0"; exit 1 ;;
esac
mkdir -p "$STATE"; SETUP_ARGS=$*; RUN_START=$(log_lines); echo "=== $(date '+%F %T') setup.sh $*" >>"$LOG"
detect_os

case "$1" in
  "")         get_sudo; apps; shortcuts; try_step Optimization "" optimize; web_ask auto
              try_step "Web server" "" web_install; sound_ask; theme_menu; finish ;;
  --apps)     get_sudo; apps; shortcuts; finish ;;
  --optimize) get_sudo; try_step Optimization "" optimize; finish ;;
  --terminal) section "Terminal"; command -v gnome-terminal >/dev/null && ! font_ok && ! term_ok && get_sudo
              terminal; exit $FAILED ;;
  --web)      web_ask; try_step "Web server" "" web_install; finish ;;
  --php)      php_cli; exit $FAILED ;;
  --theme)    theme_menu; exit $FAILED ;;
  --sound)    try_step "Cinema Sound" "" sound; finish ;;
  --ai)       ai_cmd; exit $FAILED ;;
  --check)    check ;;
  --undo)     section "Undo"; optimize_undo; sound_undo; themes_undo; info "Installed apps and the web server were kept."; exit $FAILED ;;
esac
