# OS detection, sudo, apt and repository helpers. Sourced by setup.sh.

STATE=$HOME/.local/state/pc-setup
LOG=$STATE/setup.log
WORK=""; SUDO_LOOP=""

# ---------- OS ----------
detect_os() {
  local f=${OS_RELEASE_FILE:-/etc/os-release}
  . "$f"
  CODENAME=${UBUNTU_CODENAME:-}
  [ -z "$CODENAME" ] && [ "$ID" = ubuntu ] && CODENAME=$VERSION_CODENAME
  case "$CODENAME" in
    focal) UVER=20.04;; jammy) UVER=22.04;; noble) UVER=24.04;;
    *) echo "This script supports Ubuntu 20.04, 22.04, 24.04 and systems based on them."
       echo "Your OS: $PRETTY_NAME ${CODENAME:+($CODENAME)}"; exit 1;;
  esac
  [ "$(dpkg --print-architecture)" = amd64 ] || { echo "Only 64-bit Intel/AMD (amd64) PCs are supported."; exit 1; }
  OS_ID=$ID OS_VER=$VERSION_ID
  echo "${CB}OS:${C0} $PRETTY_NAME  ${CD}(Ubuntu $UVER base, $CODENAME)${C0}"
}

# ---------- sudo and temp folder ----------
get_sudo() {
  [ -n "$SUDO_LOOP" ] && return
  echo "${CD}Administrator password is needed to install software.${C0}"
  sudo -v || { echo "Could not get sudo access."; exit 1; }
  ( while sleep 50; do sudo -n true 2>/dev/null || exit; done ) & SUDO_LOOP=$!
}
work_dir() { [ -n "$WORK" ] || { WORK=$(mktemp -d); chmod 755 "$WORK"; }; }
cleanup() {
  [ -n "$SUDO_LOOP" ] && kill "$SUDO_LOOP" 2>/dev/null
  [ -n "$WORK" ] && rm -rf "$WORK"   # every downloaded file lives here
  [ -n "$TTY" ] && printf '\e[?25h'  # show the cursor again
}
trap cleanup EXIT
trap 'echo; echo "Stopped."; exit 130' INT TERM

# ---------- packages ----------
trim()     { local s=$1; s=${s#"${s%%[![:space:]]*}"}; printf %s "${s%"${s##*[![:space:]]}"}"; }
# "hold ok installed" too: setup.sh holds some packages at a fixed version
pkg_ok()   { dpkg-query -W -f='${Status}' "$1" 2>/dev/null | grep -qE '^(install|hold) ok installed$'; }
flat_ok()  { [ "$1" != - ] && command -v flatpak >/dev/null && flatpak info "$1" >/dev/null 2>&1; }
snap_ok()  { command -v snap >/dev/null && snap list "$1" >/dev/null 2>&1; }
app_ok()   { pkg_ok "$1" || flat_ok "$2" || snap_ok "$1"; }
apt_q()    { sudo env DEBIAN_FRONTEND=noninteractive apt-get -o DPkg::Lock::Timeout=300 "$@"; }
can()      { apt-get install -s "$@" >/dev/null 2>&1; }
has_pkg()  { [ -n "$(apt-cache show --no-all-versions "$1" 2>/dev/null)" ]; }

# Newest version of a package that can be installed on this OS
pick_version() {
  local v
  can "$1" && { echo "$1"; return; }
  for v in $(apt-cache madison "$1" 2>/dev/null | awk -F'|' '{gsub(/ /,"",$2); print $2}' | head -25); do
    can "$1=$v" && { echo "$1=$v"; return; }
  done
  return 1
}

# ---------- GLIBC: apps built for a newer Ubuntu fail on an older one ----------
GLIBC=$(getconf GNU_LIBC_VERSION 2>/dev/null | awk '{print $2}')
# glibc_bad PACKAGE   prints the GLIBC version its programs need, if this OS is too old for it
glibc_bad() {
  local out
  out=$(dpkg -L "$1" 2>/dev/null | python3 -I "$ROOT/files/glibc-check.py" "${GLIBC:-99}")
  [ $? = 1 ] && awk '{print $1}' <<<"$out" | sort -V | tail -1 | grep .
}

# Keep a package at its version (setup.sh remembers which ones it held)
hold_pkg()   { sudo apt-mark hold "$1" >/dev/null && { grep -qsx "$1" "$STATE/held" || echo "$1" >> "$STATE/held"; }; }
unhold_pkg() { grep -qsx "$1" "$STATE/held" || return 0; sudo apt-mark unhold "$1" >/dev/null; sed -i "/^$1\$/d" "$STATE/held"; }
pkg_ver()    { dpkg-query -W -f='${Version}' "$1" 2>/dev/null; }

apt_update() { spin "Updating package lists" apt_q update || info "Some repositories could not be updated, continuing"; }

# apt_install "label" package...   shows download and install percent
apt_install() {
  local label=$1 kind pct desc rc; shift
  echo "### $(date '+%F %T') apt-get install $*" >>"$LOG"
  [ -n "$TTY" ] && printf '\e[?25l'
  # Progress lines go to their own fd 3. apt makes the status fd non-blocking, so
  # it must not be shared with package scripts: they write to the log file instead
  # (sharing it made chatty scripts like mecab-ipadic fail with "I/O error").
  sudo env DEBIAN_FRONTEND=noninteractive sh -c 'log=$1; shift
    exec apt-get -y --allow-downgrades -o DPkg::Lock::Timeout=300 -o APT::Status-Fd=3 \
      -o Dpkg::Use-Pty=0 install "$@" 3>&1 >>"$log" 2>&1 </dev/null' sh "$LOG" "$@" |
    while IFS=: read -r kind _ pct desc; do
      case $kind in
        dlstatus) bar "$label" "$pct" "downloading packages" ;;
        pmstatus) bar "$label" "$pct" "${desc:0:34}" ;;
      esac
    done
  rc=${PIPESTATUS[0]}
  clear_line; [ -n "$TTY" ] && printf '\e[?25h'
  # A package left half set up: finish it and try once more
  if [ $rc != 0 ] && [ -z "$APT_RETRY" ] && [ -n "$(dpkg --audit 2>/dev/null)" ]; then
    spin "Finishing interrupted package setup" sudo env DEBIAN_FRONTEND=noninteractive dpkg --configure -a
    APT_RETRY=1 apt_install "$label" "$@"; rc=$?
  fi
  return $rc
}

# Delete the .deb files apt downloaded (they are not needed after install)
apt_clean() { sudo apt-get clean >/dev/null 2>&1; }

# repo_ok "https://host/path suite"   is there a Release file for this suite?
repo_ok() {
  set -- $1
  local u=${1%/}/dists/$2
  curl -fsSL -o /dev/null "$u/InRelease" 2>/dev/null || curl -fsSL -o /dev/null "$u/Release" 2>/dev/null
}

# add_repo NAME "deb line (without [options])" KEY_URL...
# Writes the key(s) and the list, then updates only that list. Removes both if it fails.
add_repo() {
  local name=$1 line=$2 key list=/etc/apt/sources.list.d/$1.list k ext=gpg; shift 2
  work_dir; : > "$WORK/key"
  for k in "$@"; do
    if [ "$k" = CHATGPT_KEY ]; then cat "$ROOT/files/chatgpt-key.asc" >> "$WORK/key"
    else curl -fsSL --proto '=https' "$k" >> "$WORK/key" 2>>"$LOG" || return 1; fi
  done
  head -c 40 "$WORK/key" | grep -q 'BEGIN PGP' && ext=asc
  key=/usr/share/keyrings/$name-archive-keyring.$ext
  sudo install -m 644 "$WORK/key" "$key" && rm -f "$WORK/key"
  echo "deb [arch=amd64 signed-by=$key] $line" | sudo tee "$list" >/dev/null
  if ! spin "Reading $name repository" apt_q update -o Dir::Etc::sourcelist="$list" -o Dir::Etc::sourceparts=- -o APT::Get::List-Cleanup=0; then
    sudo rm -f "$list" "$key"; return 1
  fi
}
remove_repo() { sudo rm -f "/etc/apt/sources.list.d/$1.list" /usr/share/keyrings/"$1"-archive-keyring.*; }

# repo_check "https://host/path suite component" PACKAGE
# Reads the repository's package list (a few KB) and asks apt whether its newest
# version can be installed here, without adding the repository or running apt update.  0 = supported, 1 = not supported, 2 = could not tell
repo_check() {
  local base suite comp d u f v
  read -r base suite comp _ <<<"$1"
  work_dir; d=$WORK/rc; rm -rf "$d"; mkdir -p "$d"
  u=${base%/}/dists/$suite/$comp/binary-amd64/Packages
  curl -fsSL --proto '=https' "$u.gz" 2>/dev/null | gzip -dc > "$d/P" 2>/dev/null
  [ -s "$d/P" ] || curl -fsSL --proto '=https' "$u.xz" 2>/dev/null | xz -dc > "$d/P" 2>/dev/null
  [ -s "$d/P" ] || curl -fsSL --proto '=https' "$u" > "$d/P" 2>/dev/null
  [ -s "$d/P" ] || { rm -rf "$d"; return 2; }
  # one file per version of the package
  awk -v p="Package: $2" -v d="$d" 'BEGIN{RS=""; FS="\n"} {for (i=1;i<=NF;i++) if ($i==p) {n++; f=d "/s" n; print > f; close(f); break}}' "$d/P"
  ls "$d"/s* >/dev/null 2>&1 || { rm -rf "$d"; return 1; }   # not in this repository
  for f in $(for f in "$d"/s*; do echo "$(sed -n 's/^Version: //p' "$f") $f"; done | sort -rV | head -1 | cut -d' ' -f2); do
    rm -rf "$d/fake"; mkdir -p "$d/fake/DEBIAN"
    { grep -E '^(Package|Version|Architecture|Depends|Pre-Depends):' "$f"
      echo "Maintainer: setup.sh"; echo "Description: dependency check"; } > "$d/fake/DEBIAN/control"
    dpkg-deb --build "$d/fake" "$d/fake.deb" >/dev/null 2>&1 &&
      apt-get install -s "$d/fake.deb" >/dev/null 2>&1 && { rm -rf "$d"; return 0; }
  done
  rm -rf "$d"; return 1
}

# deb_check URL PACKAGE
# Reads only the first 256 KB of a .deb (its control part) and asks apt whether
# its dependencies can be met here, so nothing big is downloaded for an app
# this OS cannot run.  0 = supported, 1 = not supported, 2 = could not tell
deb_check() {
  local d; work_dir; d=$WORK/probe; rm -rf "$d"; mkdir -p "$d/fake/DEBIAN"
  curl -sL --proto '=https' --proto-redir '=https' -r 0-262143 "$1" 2>/dev/null | head -c 262144 > "$d/part.deb"
  dpkg-deb -e "$d/part.deb" "$d/ctl" 2>/dev/null || { rm -rf "$d"; return 2; }
  [ "$(sed -n 's/^Package: //p' "$d/ctl/control")" = "$2" ] || { rm -rf "$d"; return 2; }
  grep -v '^Conffiles' "$d/ctl/control" > "$d/fake/DEBIAN/control"
  dpkg-deb --build "$d/fake" "$d/fake.deb" >/dev/null 2>&1 || { rm -rf "$d"; return 2; }
  if apt-get install -s "$d/fake.deb" >/dev/null 2>&1; then rm -rf "$d"; return 0; fi
  rm -rf "$d"; return 1
}
