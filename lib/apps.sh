# Desktop apps from the APPS list in config.sh. Sourced by setup.sh.

NOSUP=""
nosup() { skip "$1: not supported on Ubuntu $UVER (nothing downloaded)"; NOSUP="$NOSUP $1,"; }

# install_app "line from APPS" "[3/10]"
install_app() {
  local name pkg flat how a b c x label rc
  IFS='|' read -r name pkg flat how a b c <<<"$1"
  name=$(trim "$name"); pkg=$(trim "$pkg"); flat=$(trim "$flat"); how=$(trim "$how"); a=$(trim "$a"); b=$(trim "$b"); c=$(trim "$c")
  label="$2 $name"
  # An older OS can have its own .deb link:  ... | focal=https://...
  case "$c" in "$CODENAME="*) how=deb; a=${c#*=};; esac

  if app_ok "$pkg" "$flat"; then ok "$label ${CD}already installed${C0}"; return; fi

  case "$how" in
    apt)
      x=$(pick_version "$pkg") || { nosup "$name"; return; } ;;
    deb)
      deb_check "$a" "$pkg"; rc=$?
      [ $rc = 1 ] && { nosup "$name"; return; }
      x=$WORK/$pkg.deb
      download "$a" "$x" "$label" || { bad "$label: download failed"; rm -f "$x"; return; }
      [ "$(dpkg-deb -f "$x" Package 2>/dev/null)" = "$pkg" ] || { bad "$label: the downloaded file is not $pkg"; rm -f "$x"; return; }
      can "$x" || { rm -f "$x"; nosup "$name"; return; } ;;
    repo)
      b=${b//CODENAME/$CODENAME}
      repo_ok "$b" || { nosup "$name"; return; }
      add_repo "$pkg" "$b" "$a" || { bad "$label: could not add its repository"; return; }
      x=$(pick_version "$pkg") || { remove_repo "$pkg"; nosup "$name"; return; } ;;
    *) bad "$name: this line in APPS is not valid"; return ;;
  esac

  [ "$pkg" = code ] && echo "code code/add-microsoft-repo boolean true" | sudo debconf-set-selections
  if apt_install "$label" "$x" && pkg_ok "$pkg"; then ok "$label ${CD}installed${C0}"
  else bad "$label: install failed"; log_tail; fi
  [ "$how" = deb ] && rm -f "$x"   # downloaded file is not needed any more
  apt_clean
}

apps() {
  section "Apps"
  local l pkg flat need="" i=0 n=${#APPS[@]}
  for l in "${APPS[@]}"; do
    IFS='|' read -r _ pkg flat _ <<<"$l"; app_ok "$(trim "$pkg")" "$(trim "$flat")" || need=1
  done
  if [ -n "$need" ]; then
    work_dir
    apt_update
    # Avro and Flameshot are in "universe"
    if ! has_pkg ibus-avro; then
      pkg_ok software-properties-common || apt_install "Repository tools" software-properties-common
      spin "Enabling universe" sudo add-apt-repository -y universe
      apt_update
    fi
    pkg_ok curl && pkg_ok ca-certificates || apt_install "curl" curl ca-certificates
  fi
  for l in "${APPS[@]}"; do install_app "$l" "[$((++i))/$n]"; done
}
