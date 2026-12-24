# Desktop themes from the themes/ folder. Sourced by setup.sh. See themes/README.md.

# theme_field DIR FIELD
theme_field() { ( NAME="" DESCRIPTION="" SUPPORTS="" INSTALLED=""; . "$1/theme.conf"; eval "printf %s \"\$$2\"" ); }
theme_supported() {
  local s
  for s in $(theme_field "$1" SUPPORTS); do
    [ "$s" = any ] && return 0
    [ "${s%%:*}" = "$OS_ID" ] && [[ $OS_VER == "${s#*:}"* ]] && return 0
  done
  return 1
}
theme_installed() { local f; f=$(theme_field "$1" INSTALLED); [ -n "$f" ] && [ -e "$f" ]; }
theme_dirs() { local d; for d in "$ROOT"/themes/*/; do [ -e "$d/theme.conf" ] && echo "${d%/}"; done; }

theme_menu() {
  local d dirs=() opts=() pick tag
  section "Desktop theme"
  for d in $(theme_dirs); do
    theme_supported "$d" || continue
    tag=""; theme_installed "$d" && tag=" ${CG}installed${C0}"
    dirs+=("$d"); opts+=("$(theme_field "$d" NAME)  ${CD}$(theme_field "$d" DESCRIPTION)${C0}$tag")
  done
  if [ ${#dirs[@]} = 0 ]; then skip "No desktop theme available for $PRETTY_NAME"; return; fi
  ask_choice pick "Do you want to install a desktop theme?" $((${#dirs[@]} + 1)) "${opts[@]}" "No, keep my current look"
  [ "$pick" -le ${#dirs[@]} ] || { skip "No theme installed"; return; }
  theme_install "${dirs[pick-1]}"
}

theme_install() {
  local d=$1 name; name=$(theme_field "$d" NAME)
  if theme_installed "$d"; then ok "$name theme ${CD}already installed${C0}"; return; fi
  if bash "$d/install.sh" 2>&1 | tee -a "$LOG" | sed "s/^/    ${CD}/;s/\$/${C0}/"; [ "${PIPESTATUS[0]}" = 0 ]; then
    ok "$name theme installed ${CD}(log out and back in to see everything)${C0}"
  else bad "$name theme failed"; fi
}

themes_check() {
  local d any=""
  for d in $(theme_dirs); do theme_installed "$d" && { ok "$(theme_field "$d" NAME) theme"; any=1; }; done
  [ -n "$any" ] || skip "No desktop theme from setup.sh"
}
themes_undo() {
  local d
  for d in $(theme_dirs); do
    theme_installed "$d" || continue
    bash "$d/uninstall.sh" >>"$LOG" 2>&1 && ok "$(theme_field "$d" NAME) theme removed" || bad "$(theme_field "$d" NAME) theme"
  done
}
