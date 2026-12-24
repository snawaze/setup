# Desktop apps from the APPS list in config.sh. Sourced by setup.sh.

NOSUP=""
nosup() { skip "$1: not supported on Ubuntu $UVER (nothing downloaded)"; NOSUP="$NOSUP $1,"; }

# install_app "line from APPS" "[3/10]"
install_app() {
  local name pkg flat how a b c x label rc need override=""
  IFS='|' read -r name pkg flat how a b c <<<"$1"
  name=$(trim "$name"); pkg=$(trim "$pkg"); flat=$(trim "$flat"); how=$(trim "$how"); a=$(trim "$a"); b=$(trim "$b"); c=$(trim "$c")
  label="$2 $name"
  # An older Ubuntu can have its own fixed .deb:  ... | focal=https://...
  case "$c" in "$CODENAME="*) how=deb; a=${c#*=}; override=1;; esac
  # Held for an older Ubuntu earlier, but this OS does not need that any more
  [ -z "$override" ] && unhold_pkg "$pkg"

  if app_ok "$pkg" "$flat"; then
    if ! pkg_ok "$pkg" || ! need=$(glibc_bad "$pkg"); then
      [ -n "$override" ] && pkg_ok "$pkg" && hold_pkg "$pkg"
      ok "$label ${CD}already installed${C0}"; return
    fi
    # Installed, but its programs need a newer GLIBC than this OS has
    if [ -z "$override" ]; then
      bad "$label: installed, but it needs GLIBC $need and this OS has $GLIBC."
      info "Add '| $CODENAME=<link to an older .deb>' to its line in config.sh"; return
    fi
    info "$name $(pkg_ver "$pkg") needs GLIBC $need (this OS has $GLIBC), replacing it with the version made for Ubuntu $UVER"
    sudo apt-mark unhold "$pkg" >/dev/null 2>&1
  fi

  case "$how" in
    apt)
      x=$(pick_version "$pkg") || { nosup "$name"; return; } ;;
    deb)
      spin "$label: checking" deb_check "$a" "$pkg"; rc=$?
      [ $rc = 1 ] && { nosup "$name"; return; }
      x=$WORK/$pkg.deb
      download "$a" "$x" "$label" || { bad "$label: download failed"; rm -f "$x"; return; }
      [ "$(dpkg-deb -f "$x" Package 2>/dev/null)" = "$pkg" ] || { bad "$label: the downloaded file is not $pkg"; rm -f "$x"; return; }
      can "$x" || { rm -f "$x"; nosup "$name"; return; } ;;
    repo)
      b=${b//CODENAME/$CODENAME}
      # quick check first, so an unsupported app does not touch apt at all
      spin "$label: checking" repo_check "$b" "$pkg"; rc=$?
      [ $rc = 1 ] && { nosup "$name"; return; }
      [ $rc = 2 ] && ! repo_ok "$b" && { nosup "$name"; return; }
      add_repo "$pkg" "$b" "$a" || { bad "$label: could not add its repository"; return; }
      x=$(pick_version "$pkg") || { remove_repo "$pkg"; nosup "$name"; return; } ;;
    *) bad "$name: this line in APPS is not valid"; return ;;
  esac

  [ "$pkg" = code ] && echo "code code/add-microsoft-repo boolean true" | sudo debconf-set-selections
  if apt_install "$label" "$x" && pkg_ok "$pkg"; then
    if need=$(glibc_bad "$pkg"); then
      bad "$label: installed, but parts of it need GLIBC $need (this OS has $GLIBC)"
    elif [ -n "$override" ]; then
      # newer versions do not run here, so updates must not replace this one
      hold_pkg "$pkg"
      ok "$label ${CD}installed $(pkg_ver "$pkg") (kept at this version for Ubuntu $UVER)${C0}"
    else ok "$label ${CD}installed${C0}"; fi
  else bad "$label: install failed"; log_tail; fi
  [ "$how" = deb ] && rm -f "$x"   # downloaded file is not needed any more
  apt_clean
}

apps() {
  section "Apps"
  local l pkg flat need="" i=0 n=${#APPS[@]}
  for l in "${APPS[@]}"; do
    IFS='|' read -r _ pkg flat _ <<<"$l"; pkg=$(trim "$pkg")
    app_ok "$pkg" "$(trim "$flat")" && ! glibc_bad "$pkg" >/dev/null || need=1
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
