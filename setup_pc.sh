#!/bin/bash
# Notun PC setup: Ubuntu 20.04 / 22.04 / 24.04 ba ogulor upor toiri OS (Zorin 16/17/18 etc.)
#
#   bash setup_pc.sh             apps + optimization sob
#   bash setup_pc.sh --apps      sudhu apps, Flameshot PrtSc, Avro
#   bash setup_pc.sh --optimize  sudhu optimization
#   bash setup_pc.sh --terminal  sudhu terminal-er look o prompt
#   bash setup_pc.sh --theme     CodeNight dark theme, cursor, icon (sudhu Zorin 16)
#   bash setup_pc.sh --check     kichu na bodle obostha dekhabe
#   bash setup_pc.sh --undo      setting ferot nebe (apps thakbe)
#
# Ja age theke ache ta skip kore, tai bar bar chalano jay.

# ================= APPS =================
# Notun app jog korte niche ekta line likhun:
#   "Naam | package | flatpak id (na thakle -) | apt"
#   "Naam | package | flatpak id | deb  | .deb file-er link"
#   "Naam | package | flatpak id | repo | key-er link | repo line"
# CODENAME-er jaygay nije theke focal / jammy / noble boshe.
# Kono purono OS-e alada .deb lagle repo line-er sheshe din:  | focal=link
APPS=(
  "Google Chrome   | google-chrome-stable | com.google.Chrome        | deb  | https://dl.google.com/linux/direct/google-chrome-stable_current_amd64.deb"
  "VS Code         | code                 | com.visualstudio.code    | deb  | https://update.code.visualstudio.com/latest/linux-deb-x64/stable"
  "Termius         | termius-app          | com.termius.Termius      | deb  | https://autoupdate.termius.com/linux/Termius.deb"
  "AnyDesk         | anydesk              | com.anydesk.Anydesk      | repo | https://keys.anydesk.com/repos/DEB-GPG-KEY | https://deb.anydesk.com all main"
  "Cloudflare WARP | cloudflare-warp      | -                        | repo | https://pkg.cloudflareclient.com/pubkey.gpg | https://pkg.cloudflareclient.com CODENAME main | focal=https://downloads.cloudflareclient.com/v1/download/focal-intel/version/2026.3.846.0"
  "ChatGPT Desktop | chatgpt              | -                        | repo | CHATGPT_KEY | https://persistent.oaistatic.com/codex-app-prod/linux/deb stable main"
  "Claude Desktop  | claude-desktop       | -                        | repo | https://downloads.claude.ai/claude-desktop/key.asc | https://downloads.claude.ai/claude-desktop/apt/stable stable main"
  "GitHub Desktop  | github-desktop       | io.github.shiftey.Desktop | repo | https://mirror.mwt.me/shiftkey-desktop/gpgkey | https://mirror.mwt.me/shiftkey-desktop/deb any main"
  "Flameshot       | flameshot            | org.flameshot.Flameshot  | apt"
  "Avro Bangla     | ibus-avro            | -                        | apt"
)

# ============= OPTIMIZATION =============
# Ja chan na, "no" kore din
DO_COOLING=yes      # CPU 20W/28W limit (sudhu 15W Intel laptop CPU)
DO_EFFECTS=yes      # Zorin-er Magic Lamp o Window Move effect bondho
DO_SOFTWARE=yes     # Software app-er auto-start bondho
DO_GRADLE=yes       # Android build: 3 GB RAM, 4 worker, kom priority
DO_XORG=yes         # Porer login Xorg-e (sudhu Zorin)
DO_ZRAM=yes         # RAM-er bhitore compressed swap (RAM-er ordhek, max 8 GB)
DO_CHROME=yes       # Chrome Memory Saver = Maximum, bondho korar por background-e na chola
DO_TERMINAL=yes     # Default terminal: dark theme, chhoto info line, clean prompt (background process nei)
MOUSE_SPEED=""      # jemon "0.5" (-1 theke 1). Khali = haat debe na

EFFECTS="zorin-magic-lamp-effect@zorinos.com zorin-window-move-effect@zorinos.com"
SW=$HOME/.config/autostart/org.gnome.Software.desktop
GR=$HOME/.gradle/gradle.properties
MARK="# PC smooth rakhar jonno limit"
STATE=$HOME/.local/state/pc-setup
RAPL=/sys/class/powercap/intel-rapl:0
SRC=org.gnome.desktop.input-sources
MOUSE=org.gnome.desktop.peripherals.mouse
ACC="org.freedesktop.Accounts /org/freedesktop/Accounts/User$(id -u) org.freedesktop.Accounts.User"
FAILED=0

ok()   { echo "  [OK]    $*"; }
skip() { echo "  [SKIP]  $*"; }
bad()  { echo "  [ERROR] $*"; FAILED=1; }
want() { [ "$1" = yes ]; }

write_cool() { cat <<'COOL'
#!/bin/bash
# CPU-r power limit komay jate hothat 95C+ na hoy. Restart korle nije theke age-r moto hoy.
# sudo bash cool_mode.sh on | off | status
# sudo bash cool_mode.sh install    -> proti boot o sleep-er por nije chalu hobe
# sudo bash cool_mode.sh uninstall  -> permanent setup muche age-r limit ferot
BIN=/usr/local/sbin/cool_mode.sh
UNIT=/etc/systemd/system/cool-mode.service
R=/sys/class/powercap/intel-rapl:0
S=/run/cool_mode.saved
[ "$(cat $R/constraint_0_name)" = long_term ] && [ "$(cat $R/constraint_1_name)" = short_term ] || { echo "Ei PC-te support nei"; exit 1; }
show() { echo "long: $(($(cat $R/constraint_0_power_limit_uw)/1000000))W  short: $(($(cat $R/constraint_1_power_limit_uw)/1000000))W"; }
[ "$1" = status ] && { show; exit; }
[ "$(id -u)" = 0 ] || { echo "sudo diye chalan"; exit 1; }
put() { echo "$1" > $R/constraint_0_power_limit_uw && echo "$2" > $R/constraint_1_power_limit_uw; }
case "$1" in
  on)  [ -e $S ] || cat $R/constraint_{0,1}_power_limit_uw > $S
       put 20000000 28000000; show ;;
  off) [ -e $S ] || { echo "Age 'on' kora hoyni"; exit 1; }
       put $(cat $S) && rm $S; show ;;
  install)
       set -e
       install -o root -g root -m 755 "$0" $BIN
       cat > $UNIT <<EOF
[Unit]
Description=CPU power limit (cooling mode)
After=thermald.service suspend.target hibernate.target hybrid-sleep.target

[Service]
Type=oneshot
ExecStart=/bin/bash $BIN on

[Install]
WantedBy=multi-user.target suspend.target hibernate.target hybrid-sleep.target
EOF
       systemctl daemon-reload
       systemctl enable cool-mode.service
       systemctl start cool-mode.service
       show; echo "PERMANENT: $(systemctl is-enabled cool-mode.service)" ;;
  uninstall)
       systemctl disable cool-mode.service; rm -f $UNIT $BIN; systemctl daemon-reload
       [ -e $S ] && put $(cat $S) && rm $S; show; echo "Permanent setup mucha hoyeche" ;;
  *)   echo "on | off | status | install | uninstall"; exit 1 ;;
esac
COOL
}

cooling_ok()   { systemctl is-enabled -q cool-mode.service 2>/dev/null && [ "$(cat $RAPL/constraint_1_power_limit_uw 2>/dev/null)" = 28000000 ]; }
cooling_fits() { [ "$(cat $RAPL/constraint_0_max_power_uw 2>/dev/null)" = 15000000 ]; }
effects_on()   { gnome-extensions list --enabled 2>/dev/null | grep -Fx "$(tr ' ' '\n' <<<"$EFFECTS")"; }
avro_pkg()     { dpkg-query -W -f='${Status}' ibus-avro 2>/dev/null | grep -q 'install ok installed'; }
avro_src()     { gsettings get $SRC sources | grep -q "'ibus-avro'"; }
session()      { busctl get-property $ACC Session 2>/dev/null | cut -d'"' -f2; }

# ---- OS detect ----
detect_os() {
  local f=${OS_RELEASE_FILE:-/etc/os-release}
  . "$f"
  CODENAME=${UBUNTU_CODENAME:-}
  [ -z "$CODENAME" ] && [ "$ID" = ubuntu ] && CODENAME=$VERSION_CODENAME
  case "$CODENAME" in
    focal) UVER=20.04;; jammy) UVER=22.04;; noble) UVER=24.04;;
    *) echo "Ei script Ubuntu 20.04, 22.04, 24.04 (ba ogulor upor toiri OS)-er jonno."
       echo "Apnar OS: $PRETTY_NAME ${CODENAME:+($CODENAME)}"; exit 1;;
  esac
  [ "$(dpkg --print-architecture)" = amd64 ] || { echo "Sudhu 64-bit Intel/AMD (amd64) PC support kore."; exit 1; }
  echo "OS: $PRETTY_NAME  ->  Ubuntu $UVER ($CODENAME)"
}

# ---- zram ----
ZBIN=/usr/local/sbin/pc-zram
ZUNIT=/etc/systemd/system/pc-zram.service
ZCTL=/etc/sysctl.d/90-pc-zram.conf
zram_ok() { grep -q '^/dev/zram' "${SWAPS_FILE:-/proc/swaps}"; }
zram_script() { cat <<'ZR'
#!/bin/bash
# setup_pc.sh banano: compressed swap in RAM
case "$1" in
  start)
    grep -q '^/dev/zram' /proc/swaps && exit 0
    modprobe zram num_devices=1 || exit 1
    [ -e /sys/block/zram0/disksize ] || exit 1
    echo 1 > /sys/block/zram0/reset
    echo zstd > /sys/block/zram0/comp_algorithm 2>/dev/null || echo lz4 > /sys/block/zram0/comp_algorithm 2>/dev/null
    kb=$(awk '/^MemTotal/{k=int($2/2); print (k>8388608)?8388608:k}' /proc/meminfo)
    echo "${kb}K" > /sys/block/zram0/disksize || exit 1
    udevadm settle
    mkswap /dev/zram0 >/dev/null && swapon -p 100 /dev/zram0 ;;
  stop) swapoff /dev/zram0 && echo 1 > /sys/block/zram0/reset ;;
esac
ZR
}
zram_unit() { cat <<ZR
[Unit]
Description=Compressed swap in RAM (zram)
After=local-fs.target

[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/bin/bash $ZBIN start
ExecStop=/bin/bash $ZBIN stop

[Install]
WantedBy=multi-user.target
ZR
}
swappiness() { # kernel 5.8-er age 100-r beshi hoy na
  [ "$(printf '%s\n5.8\n' "$(uname -r | grep -oE '^[0-9]+\.[0-9]+')" | sort -V | head -1)" = 5.8 ] && echo 150 || echo 100
}
zram_setup() {
  local t; t=$(mktemp -d)
  zram_script > "$t/bin"; zram_unit > "$t/unit"
  sudo install -m 755 "$t/bin" $ZBIN && sudo install -m 644 "$t/unit" $ZUNIT
  # Apnar nijer swappiness setting thakle seta-i thakbe
  if ! grep -rqs '^ *vm.swappiness' /etc/sysctl.conf /etc/sysctl.d; then
    echo "vm.swappiness = $(swappiness)" > "$t/ctl"; sudo install -m 644 "$t/ctl" $ZCTL; sudo sysctl -q -p $ZCTL
  fi
  rm -rf "$t"
  sudo systemctl daemon-reload && sudo systemctl enable -q pc-zram.service && sudo systemctl start pc-zram.service
}

# ---- Chrome ----
CPOL=${CHROME_POLICY_DIR:-/etc/opt/chrome/policies}
chrome_pol_ok() { [ -e "$CPOL/managed/pc-setup.json" ]; }
chrome_setup() {
  local t; t=$(mktemp -d)
  # Memory Saver "recommended" hishebe deya jay na, tai managed. Pore Chrome theke bodlano jabe na, --undo lagbe.
  printf '{\n  "HighEfficiencyModeEnabled": true,\n  "MemorySaverModeSavings": 2\n}\n' > "$t/m"
  printf '{\n  "BackgroundModeEnabled": false\n}\n' > "$t/r"
  sudo install -D -m 644 "$t/m" "$CPOL/managed/pc-setup.json" && sudo install -D -m 644 "$t/r" "$CPOL/recommended/pc-setup.json"
  local e=$?; rm -rf "$t"; return $e
}

# ---- Terminal ----
TUI=$HOME/.config/bash/ui.sh
TB="# >>> setup_pc terminal >>>"
TE="# <<< setup_pc terminal <<<"
TL=org.gnome.Terminal.ProfilesList
term_ui() { cat <<'TERMUI'
# Lightweight terminal UI: pure bash, no subprocesses, no background jobs.
# To turn off: remove the "ui.sh" line at the end of ~/.bashrc.
case $TERM in xterm*|*-256color) ;; *) return ;; esac

__ui_x=x __ui_t0= __ui_git= __ui_took= __ui_err=
PROMPT_DIRTRIM=3

__ui_prompt() {
    local rc=$? d=$PWD g= head= s
    __ui_err= __ui_took= __ui_git=
    (( rc )) && __ui_err=" ✗ $rc"
    # Show duration only for commands that took 3s or more
    if [[ -n $__ui_t0 ]]; then
        s=$(( SECONDS - __ui_t0 )); __ui_t0=
        if (( s >= 60 )); then __ui_took=" $(( s / 60 ))m$(( s % 60 ))s"
        elif (( s >= 3 )); then __ui_took=" ${s}s"; fi
    fi
    # Git branch: read .git/HEAD directly instead of running git
    while [[ -n $d ]]; do
        if [[ -e $d/.git ]]; then
            g=$d/.git
            if [[ -f $g && -r $g ]]; then
                IFS= read -r g < "$g"; g=${g#gitdir: }
                [[ $g == /* ]] || g=$d/$g
            fi
            [[ -f $g/HEAD && -r $g/HEAD ]] && IFS= read -r head < "$g/HEAD"
            break
        fi
        d=${d%/*}
    done
    if [[ $head == "ref: refs/heads/"* ]]; then head=${head#ref: refs/heads/}
    else head=${head:0:7}; fi
    head=${head//[[:cntrl:]]/}
    [[ -n $head ]] && __ui_git="  on $head"
    return $rc
}

__ui_host=
[[ -n $SSH_CONNECTION ]] && __ui_host='\[\e[33m\]\u@\h '
PS0='${__ui_x:$((__ui_t0=SECONDS,0)):0}'
PS1='\[\e]0;\w\a\]\n'"$__ui_host"'${debian_chroot:+($debian_chroot) }\[\e[1;34m\]\w\[\e[0;35m\]${__ui_git}\[\e[33m\]${__ui_took}\[\e[31m\]${__ui_err}\[\e[0m\]\n\[\e[1;32m\]❯\[\e[0m\] '
PS2='\[\e[90m\]…\[\e[0m\] '
unset __ui_host
if (( BASH_VERSINFO[0] * 100 + BASH_VERSINFO[1] >= 501 )); then
    PROMPT_COMMAND=(__ui_prompt "${PROMPT_COMMAND[@]}")
else # Ubuntu 20.04: arrays are not supported here yet
    PROMPT_COMMAND="__ui_prompt${PROMPT_COMMAND:+; $PROMPT_COMMAND}"
fi

shopt -s autocd cdspell
alias ls='ls --color=auto --group-directories-first'
alias ll='ls -lAhF'
alias ..='cd ..'
alias ...='cd ../..'

# One info line when a terminal window or tab opens. Read once from /proc and
# /sys with bash builtins; nothing keeps running afterwards.
__ui_info() {
    local comm up a k v mt=0 ma=0 bat= st= p o sep=$'\e[90m  │  ' line
    read -r comm < "/proc/$PPID/comm" || return
    [[ $comm == gnome-terminal* ]] || return
    read -r up _ < /proc/uptime; up=${up%.*}
    read -r a _ < /proc/loadavg
    while read -r k v _; do
        case $k in MemTotal:) mt=$v ;; MemAvailable:) ma=$v; break ;; esac
    done < /proc/meminfo
    o=$(( (mt - ma) * 10 / 1048576 ))
    line=$'\e[1;34m'"$HOSTNAME"
    line+=$sep$'\e[90mRAM \e[36m'"$(( o / 10 )).$(( o % 10 ))/$(( (mt + 524288) / 1048576 )) GB"
    line+=$sep$'\e[90mLoad \e[36m'"$a"
    line+=$sep$'\e[90mUp \e[36m'"$(( up / 3600 ))h $(( up % 3600 / 60 ))m"
    for p in /sys/class/power_supply/BAT*; do
        [[ -r $p/capacity ]] && read -r bat < "$p/capacity" && line+=$sep$'\e[90mBattery \e[36m'"$bat%"
        break
    done
    printf '\n%s\e[0m\n' "$line"
}
__ui_info 2>/dev/null
unset -f __ui_info
TERMUI
}
term_inputrc() { cat <<'IRC'
set completion-ignore-case on
set colored-stats on
set colored-completion-prefix on
set show-all-if-ambiguous on
set mark-symlinked-directories on
# Kichu likhe Up/Down chaple oi lekha diye shuru command khoje
"\e[A": history-search-backward
"\e[B": history-search-forward
"\eOA": history-search-backward
"\eOB": history-search-forward
IRC
}
# "schema key value" - profile-er gulo-r age P
term_theme() { cat <<'THEME'
P use-theme-colors false
P background-color '#0f1117'
P foreground-color '#c8d0e0'
P palette ['#1a1d27','#f7768e','#9ece6a','#e0af68','#7aa2f7','#bb9af7','#7dcfff','#a9b1d6','#6b7394','#ff899d','#b9f27c','#ffc777','#8db0ff','#c7a9ff','#a4daff','#ffffff']
P cursor-colors-set true
P cursor-background-color '#7aa2f7'
P cursor-foreground-color '#0f1117'
P highlight-colors-set true
P highlight-background-color '#2f3d66'
P highlight-foreground-color '#ffffff'
P cell-height-scale 1.15
P default-size-columns 110
P default-size-rows 30
P cursor-shape 'ibeam'
P cursor-blink-mode 'off'
P audible-bell false
P scrollbar-policy 'never'
P use-theme-transparency false
S default-show-menubar false
S theme-variant 'dark'
THEME
}
term_ok()   { [ -e "$TUI" ] && grep -qsF "$TB" "$HOME/.bashrc"; }
font_ok()   { fc-list : family 2>/dev/null | grep -q 'JetBrains Mono'; }
term_set()  { # ager value likhe rekhe notun ta boshay
  local v; v=$(gsettings get "$1" "$2" 2>/dev/null) || return 0
  grep -qsF "$1 $2 " "$STATE/terminal" || echo "$1 $2 $v" >> "$STATE/terminal"
  gsettings set "$1" "$2" "$3"
}
term_block() { # file: stdin-er lekha marker-er bhitore jog kore
  grep -qsF "$TB" "$1" || { echo; echo "$TB"; cat; echo "$TE"; } >> "$1"
}
term_unblock() { [ -e "$1" ] && sed -i "/^$TB\$/,/^$TE\$/d" "$1"; }
term_setup() {
  local id x s k v
  mkdir -p "$STATE" "$(dirname "$TUI")"
  if command -v gnome-terminal >/dev/null && id=$(gsettings get $TL default 2>/dev/null | tr -d "'") && [ -n "$id" ]; then
    font_ok || { x=$(pick_version fonts-jetbrains-mono) && apt_q install -y "$x" >/dev/null 2>&1; }
    while read -r s k v; do
      case $s in
        P) s="org.gnome.Terminal.Legacy.Profile:/org/gnome/terminal/legacy/profiles:/:$id/" ;;
        S) s=org.gnome.Terminal.Legacy.Settings ;;
      esac
      term_set "$s" "$k" "$v" || return 1
    done < <(term_theme; font_ok && printf '%s\n' "P use-system-font false" "P font 'JetBrains Mono 11'")
  else skip "GNOME Terminal nei, sudhu prompt boshbe"; fi
  # Nijer ui.sh thakle seta-i thakbe
  [ -e "$TUI" ] || term_ui > "$TUI" || return 1
  [ -e "$HOME/.inputrc" ] || echo '$include /etc/inputrc' > "$HOME/.inputrc"
  term_inputrc | term_block "$HOME/.inputrc"
  sed -i 's/^HISTSIZE=1000$/HISTSIZE=10000/; s/^HISTFILESIZE=2000$/HISTFILESIZE=20000/' "$HOME/.bashrc" 2>/dev/null
  echo '[ -r ~/.config/bash/ui.sh ] && . ~/.config/bash/ui.sh' | term_block "$HOME/.bashrc"
}
terminal() {
  if ! want $DO_TERMINAL; then skip "bad deya"
  elif term_ok; then ok "age thekei ache"
  elif term_setup && term_ok; then ok "notun terminal window khulle dekhben"
  else bad "Terminal setup hoyni"; fi
}
term_undo() {
  local s k v
  if [ -s "$STATE/terminal" ]; then
    while read -r s k v; do gsettings set "$s" "$k" "$v"; done < "$STATE/terminal"
  fi
  rm -f "$TUI"; term_unblock "$HOME/.inputrc"; term_unblock "$HOME/.bashrc"
  sed -i 's/^HISTSIZE=10000$/HISTSIZE=1000/; s/^HISTFILESIZE=20000$/HISTFILESIZE=2000/' "$HOME/.bashrc"
}

# ---- CodeNight theme (Zorin 16) ----
THEME=$(dirname "$(readlink -f "$0")")/codenight-zorin16
theme_ok() { [ -e "$HOME/.local/share/codenight-zorin16/backup.json" ] && [ -d "$HOME/.themes/CodeNight-Dark" ]; }
theme() {
  if [ ! -e "$THEME/install.sh" ]; then bad "codenight-zorin16 folder nei, puro project-ta namie chalan"
  elif [ "$ID" != zorin ] || [ "$UVER" != 20.04 ]; then skip "Theme sudhu Zorin 16-er jonno"
  elif bash "$THEME/install.sh"; then ok "CodeNight theme"
  else bad "Theme boshe ni"; fi
}

# ---- App install ----
WORK=""; SUDO_LOOP=""
cleanup() { [ -n "$SUDO_LOOP" ] && kill "$SUDO_LOOP" 2>/dev/null; [ -n "$WORK" ] && rm -rf "$WORK"; }
trap cleanup EXIT
trap 'exit 130' INT TERM
trim() { local s=$1; s=${s#"${s%%[![:space:]]*}"}; printf %s "${s%"${s##*[![:space:]]}"}"; }
pkg_ok()  { dpkg-query -W -f='${Status}' "$1" 2>/dev/null | grep -q 'install ok installed'; }
flat_ok() { [ "$1" != - ] && command -v flatpak >/dev/null && flatpak info "$1" >/dev/null 2>&1; }
snap_ok() { command -v snap >/dev/null && snap list "$1" >/dev/null 2>&1; }
app_ok()  { pkg_ok "$1" || flat_ok "$2" || snap_ok "$1"; }
apt_q()   { sudo env DEBIAN_FRONTEND=noninteractive apt-get -o DPkg::Lock::Timeout=300 "$@"; }
can()     { apt-get install -s "$@" >/dev/null 2>&1; }

chatgpt_key() { cat <<'KEY'
-----BEGIN PGP PUBLIC KEY BLOCK-----

mQINBGpypFUBEACi1Vvzq9pIpA6lj7chbqELuxJtVuzUzxrasa6ZU0yF4yhq7jf8
3YkJRHwbezBKeQyzJ5lkX0EhXS8aXxUhMAm3PFpAlwcInfKzmV7atJwvaxIw6Rmd
GYe9fBWKjTN/SmPIjtyxrTznZY97+TfD1AeGZpLaJ8fsnhrC+HkiN2TACiTocgpe
hFiP0OWK7mWZeTWnY2scpIYXP1Ro7nQv4KacmY4JacTQ7m/HM0Qej/3olhuEv2Cw
lMVWw57/oHhmTllfLDQOogFQyIVqaaR98y/Eu6cAabSfcsqAAZ2A8vfHYD27z28J
vLO2PZEJd5ThlnX4Zqv0eIpZdBj//8Sl/MSqTshFZ1NDsRoqwdqw284X5MpnOJ4k
4Sc2Se8tJxt/nCeibH3dJ504Fb1X/mnOqhCAQ6pVJz4RB5HRlFPSkxVPyag1v1m/
7T4vie+OR4eqFQNz6mudrOoMmeVIfyL5fbe4cOr4fk/FyvEE2xMgkFatPqXn7vM9
og+zremPCfwRAFpBPyX74VowFY7llcdaj/w8K5T8PzM14Hb3E4ZKizMluKmTvTq9
WE1/eSQJLLQqXD5VmtmdUaC/VyE/1ZlIxcA1LWqvEQ327UXREvX/nHsrkKrl956W
jzkiHFUTsD1NJ0dMfs+csOt8Furb5jZj+HsMmCm9jLdfz5b/4WKLPbvxIwARAQAB
tBZDb2RleCBMaW51eCBSZXBvc2l0b3J5iQJOBBMBCgA4FiEEO/oOSui4zBai2bpo
SjtKVmxGYOQFAmpypFUCGwMFCwkIBwIGFQoJCAsCBBYCAwECHgECF4AACgkQSjtK
VmxGYOSuXA/+Pmz3sIDoUUZtwIeUmWzuIU7mW3cCcyG4VAHGHG+CLHtzqzKHK6dE
aAt7QP3ivz1Zg1KJ+V6Il4UZATUWQKmYVyqGpDuD9RWpTepDzO5ZLbfaAgks86mV
q2L+nwf6GbF12G2NY1ad5aAr57yLZ5hDAo6F3mhbFL2ilgnRBlF1S2vYn6Dei1tx
B7Il33HZAN/3cljwDhu+g2Cg9xuuexX8ZBMNIcjj10hJzgQ7YvO2SqhuzF0dF4B2
rMm93Ga+WoSAaMtcsUTC3t/zjE4rAf2b0OCWtnyq/JXcazvI3PorgUuq4hOChLrr
OrzaBay+RPIapAPw3mn6auegqQ8J4edJ2yVyeChKC6lofbxg7nLtVRFA/inHxs9u
8vndyTF4cwfsl9lN8mMBpAYv0/1NQjY1T34WR2uFnYfiIRMuOUv8isGwjrutbBwg
8kbuJFTq1MuPReGzpejpBdwqwEhVunnPColdkhscFyq0zGUt8Nf203c8R/HHD89N
5fLCKuUrZsJ0u91G+wO72yPilxhsiCNnOyKJpKmiayS4KKoKXdjiQhk/TWVvAWVt
zIbf+k5uKIdBAqv21wTrmxPm17GXPIiATrft9ZofRqPgBKBWHlZqfZ6cJ1qiE3iF
Srg6CUkPF3ugeHbwrcbrFJ1o6OJPFCn5+H5zzlTRIZ/isRKAaOxe5po=
=sGHe
-----END PGP PUBLIC KEY BLOCK-----
KEY
}

# Ei OS-e chole emon version ber kore: age notun ta, na hole purono gulo
pick_version() {
  local v
  can "$1" && { echo "$1"; return; }
  for v in $(apt-cache madison "$1" 2>/dev/null | awk -F'|' '{gsub(/ /,"",$2); print $2}' | head -25); do
    can "$1=$v" && { echo "$1=$v"; return; }
  done
  return 1
}

install_app() {
  local name pkg flat how a b c x list key
  IFS='|' read -r name pkg flat how a b c <<<"$1"
  name=$(trim "$name"); pkg=$(trim "$pkg"); flat=$(trim "$flat"); how=$(trim "$how"); a=$(trim "$a"); b=$(trim "$b"); c=$(trim "$c")
  case "$c" in "$CODENAME="*) how=deb; a=${c#*=};; esac
  if app_ok "$pkg" "$flat"; then ok "$name: age thekei ache"; return; fi
  echo "  ...     $name install hocche"
  case "$how" in
    apt) x=$(pick_version "$pkg") || { bad "$name: Ubuntu $UVER-er package pawa jayni"; return; } ;;
    deb)
      x=$WORK/$pkg.deb
      curl -fL --retry 3 --proto '=https' --proto-redir '=https' -sS -o "$x" "$a" || { bad "$name: download hoyni"; return; }
      [ "$(dpkg-deb -f "$x" Package 2>/dev/null)" = "$pkg" ] || { bad "$name: download kora file ta thik na"; return; }
      can "$x" || { nosup "$name"; return; } ;;
    repo)
      b=${b//CODENAME/$CODENAME}; key=/usr/share/keyrings/$pkg-archive-keyring.asc; list=/etc/apt/sources.list.d/$pkg.list
      set -- $b   # $1=link $2=suite
      curl -fsSL -o /dev/null "${1%/}/dists/$2/InRelease" 2>/dev/null || { nosup "$name"; return; }
      if [ "$a" = CHATGPT_KEY ]; then chatgpt_key > "$WORK/key"
      else curl -fsSL --proto '=https' -o "$WORK/key" "$a" || { bad "$name: key download hoyni"; return; }; fi
      sudo install -m 644 "$WORK/key" "$key"
      echo "deb [arch=amd64 signed-by=$key] $b" | sudo tee "$list" >/dev/null
      if ! apt_q update -qq -o Dir::Etc::sourcelist="$list" -o Dir::Etc::sourceparts=- -o APT::Get::List-Cleanup=0; then
        sudo rm -f "$list" "$key"; bad "$name: repository update hoyni"; return; fi
      if ! x=$(pick_version "$pkg"); then sudo rm -f "$list" "$key"; nosup "$name"; return; fi ;;
    *) bad "$name: APPS list-e line ta thik na"; return ;;
  esac
  if [ "$pkg" = code ]; then echo "code code/add-microsoft-repo boolean true" | sudo debconf-set-selections; fi
  if apt_q install -y "$x" >"$WORK/log" 2>&1 && pkg_ok "$pkg"; then ok "$name: install hoyeche"
  else bad "$name: install hoyni"; tail -5 "$WORK/log" | sed 's/^/          /'; fi
}
nosup() { skip "$1: Ubuntu $UVER-e support nei"; NOSUP="$NOSUP $1,"; }

apps() {
  echo "=== Apps ==="
  local l pkg flat need=""
  for l in "${APPS[@]}"; do
    IFS='|' read -r _ pkg flat _ <<<"$l"; app_ok "$(trim "$pkg")" "$(trim "$flat")" || need=1
  done
  if [ -n "$need" ]; then
    WORK=$(mktemp -d); chmod 755 "$WORK"
    apt_q update -qq || echo "  Kichu repository update hoyni, tao cheshta korchi"
    # Avro ar Flameshot "universe"-e thake
    apt-cache show ibus-avro >/dev/null 2>&1 || { apt_q install -y software-properties-common >/dev/null && sudo add-apt-repository -y universe >/dev/null; }
    pkg_ok curl && pkg_ok ca-certificates || apt_q install -y curl ca-certificates >/dev/null
  fi
  for l in "${APPS[@]}"; do install_app "$l"; done
}

# ---- Flameshot: PrtSc ----
MK=org.gnome.settings-daemon.plugins.media-keys
CK=$MK.custom-keybinding
FP=/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/flameshot/
shot_keys() { # OS-er nijer screenshot shortcut gulo (GNOME version onujayi alada)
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
  else skip "Flameshot nei, PrtSc bodlai ni"; return; fi
  if ! gsettings list-keys $MK 2>/dev/null | grep -qx custom-keybindings; then
    skip "GNOME na, tai PrtSc nije set korun. Command: $cmd"; return; fi
  mkdir -p "$STATE"
  # Age default gulo likhe rakhi, tarpor bondho kori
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
  # gnome-screenshot alada app hole muchi, jodi sathe onno kichu na muche
  if pkg_ok gnome-screenshot; then
    if [ "$(apt-get -s remove gnome-screenshot 2>/dev/null | grep -c '^Remv')" = 1 ]; then
      apt_q remove -y gnome-screenshot >/dev/null 2>&1 && touch "$STATE/gnome-screenshot" && ok "Purono Screenshot app mucha hoyeche"
    else skip "Screenshot app muchle onno package-o jeto, tai rakhlam (shortcut bondho)"; fi
  fi
  flame_bound && ok "PrtSc chaple Flameshot khulbe" || bad "PrtSc set hoyni"
}

avro_setup() {
  local cur
  avro_pkg || { skip "Avro nei"; return; }
  gsettings list-keys $SRC >/dev/null 2>&1 && [ -n "$(gsettings list-keys $SRC 2>/dev/null)" ] || { skip "GNOME na, Avro nije keyboard-e jog korun"; return; }
  if avro_src; then ok "Avro ready (Super + Space)"; return; fi
  command -v ibus >/dev/null && ibus restart >/dev/null 2>&1
  cur=$(gsettings get $SRC sources)
  case "$cur" in *"[]"*) cur="[('xkb', 'us')]";; esac
  gsettings set $SRC sources "${cur%]}, ('ibus', 'ibus-avro')]" && ok "Avro jog hoyeche (Super + Space)" || bad "Avro keyboard-e jog hoyni"
}

check() {
  echo "=== Ekhonkar obostha ==="
  local l n p f
  for l in "${APPS[@]}"; do
    IFS='|' read -r n p f _ <<<"$l"; n=$(trim "$n")
    app_ok "$(trim "$p")" "$(trim "$f")" && ok "$n" || skip "$n nei"
  done
  flame_bound && ok "PrtSc -> Flameshot" || skip "PrtSc Flameshot-e set na"
  cooling_ok && ok "Cooling mode permanent" || skip "Cooling mode nei"
  [ -z "$(effects_on)" ] && ok "Window effect bondho" || skip "Window effect on ache"
  grep -qs '^Hidden=true' "$SW" && ok "Software auto-start bondho" || skip "Software auto-start on ache"
  grep -qs "^$MARK" "$GR" && ok "Gradle limit ache" || skip "Gradle limit nei"
  avro_pkg && avro_src && ok "Avro keyboard ready" || skip "Avro keyboard-e nei"
  zram_ok && ok "zram chalu" || skip "zram nei"
  chrome_pol_ok && ok "Chrome Memory Saver Maximum" || skip "Chrome Memory Saver script theke set na"
  term_ok && ok "Terminal look o prompt" || skip "Terminal look set na"
  theme_ok && ok "CodeNight theme" || skip "CodeNight theme nei"
  [ "$(session)" = zorin-xorg ] || [ "$XDG_SESSION_TYPE" = x11 ] && ok "Login: Xorg" || skip "Login: $(session)"
  echo "  Mouse speed: $(gsettings get $MOUSE speed)"
}

apply() {
  echo "=== Optimization ==="
  mkdir -p "$STATE"
  # Prothom bar-er obostha rakhi, --undo-er jonno
  [ -e "$STATE/mouse" ]   || gsettings get $MOUSE speed > "$STATE/mouse"
  [ -e "$STATE/session" ] || session > "$STATE/session"

  echo "1. CPU cooling mode"
  if ! want $DO_COOLING; then skip "bad deya"
  elif cooling_ok; then ok "age thekei ache"
  elif ! cooling_fits; then skip "ei CPU 15W Intel na, tai limit deya thik hobe na"
  else
    t=$(mktemp); write_cool > "$t"
    if sudo bash "$t" install; then ok "chalu o permanent"; else bad "cooling mode hoyni"; fi
    rm -f "$t"
  fi

  echo "2. Window effect"
  if ! want $DO_EFFECTS; then skip "bad deya"
  elif [ -z "$(effects_on)" ]; then ok "age thekei bondho"
  else
    for e in $(effects_on); do gnome-extensions disable "$e"; echo "$e" >> "$STATE/effects"; done
    ok "bondho kora hoyeche"
  fi

  echo "3. Software app auto-start"
  if ! want $DO_SOFTWARE; then skip "bad deya"
  elif [ -e "$SW" ]; then ok "file age thekei ache, haat dei ni"
  elif [ ! -e /etc/xdg/autostart/org.gnome.Software.desktop ]; then skip "ei PC-te nei"
  else
    mkdir -p "$(dirname "$SW")"
    { echo "[Desktop Entry]"; echo "Type=Application"; echo "Name=GNOME Software"; echo "Exec=true"; echo "Hidden=true"; } > "$SW"
    ok "porer login theke bondho"
  fi

  echo "4. Gradle limit"
  if ! want $DO_GRADLE; then skip "bad deya"
  elif grep -qs "^$MARK" "$GR"; then ok "age thekei ache"
  elif [ "$(awk '/^MemTotal/{print int($2/1048576)}' /proc/meminfo)" -ge 24 ]; then skip "RAM onek, limit lagbe na"
  elif [ -e "$GR" ]; then skip "apnar nijer gradle.properties ache, haat dei ni"
  else
    mkdir -p "$(dirname "$GR")"
    cat > "$GR" <<EOF
$MARK. Muche dile project-er nijer setting kaj korbe.
org.gradle.jvmargs=-Xmx3G -XX:MaxMetaspaceSize=1G -XX:ReservedCodeCacheSize=512m -XX:+HeapDumpOnOutOfMemoryError
org.gradle.workers.max=4
org.gradle.priority=low
org.gradle.daemon.idletimeout=900000
EOF
    ok "porer build theke kaj korbe"
  fi

  echo "5. Xorg login"
  if ! want $DO_XORG; then skip "bad deya"
  elif [ "$(session)" = zorin-xorg ]; then ok "age thekei Xorg"
  elif [ ! -e /usr/share/xsessions/zorin-xorg.desktop ]; then skip "ei PC-te Zorin Xorg session nei"
  elif [ "$XDG_SESSION_TYPE" = x11 ]; then ok "ekhon-i Xorg-e achen"
  elif busctl call $ACC SetSession s zorin-xorg 2>/dev/null || busctl call $ACC SetXSession s zorin-xorg 2>/dev/null; then ok "porer login Xorg-e"
  else bad "Login screen-er gear icon theke Xorg bachun"; fi

  echo "6. zram"
  if ! want $DO_ZRAM; then skip "bad deya"
  elif zram_ok; then ok "age thekei ache"
  elif zram_setup && zram_ok; then ok "chalu o permanent"
  else bad "zram chalu hoyni"; fi

  echo "7. Chrome Memory Saver"
  if ! want $DO_CHROME; then skip "bad deya"
  elif ! pkg_ok google-chrome-stable; then skip "Chrome (deb) nei"
  elif chrome_pol_ok; then ok "age thekei ache"
  elif chrome_setup; then ok "Maximum. Chrome bondho kore khulun"
  else bad "Chrome setting hoyni"; fi

  echo "8. Mouse speed"
  if [ -z "$MOUSE_SPEED" ]; then skip "ager motoi: $(gsettings get $MOUSE speed)"
  elif gsettings set $MOUSE speed "$MOUSE_SPEED"; then ok "$MOUSE_SPEED"
  else bad "speed bosheni"; fi

  echo "9. Terminal"
  terminal
}

undo() {
  echo "Ferot nichchi:"
  if [ -e /etc/systemd/system/cool-mode.service ]; then
    sudo bash /usr/local/sbin/cool_mode.sh uninstall && ok "Cooling mode mucha hoyeche" || bad "Cooling mode"
  fi
  for e in $(cat "$STATE/effects" 2>/dev/null || echo $EFFECTS); do gnome-extensions enable "$e" 2>/dev/null; done; ok "Window effect on"
  grep -qs '^Hidden=true' "$SW" && rm -f "$SW" && ok "Software auto-start on"
  grep -qs "^$MARK" "$GR" && rm -f "$GR" && ok "Gradle limit mucha hoyeche"
  if [ -n "$MOUSE_SPEED" ] && [ -s "$STATE/mouse" ]; then gsettings set $MOUSE speed "$(cat "$STATE/mouse")" && ok "Mouse speed ager moto"; fi
  if [ -s "$STATE/session" ] && [ "$(cat "$STATE/session")" != "$(session)" ]; then
    busctl call $ACC SetSession s "$(cat "$STATE/session")" && ok "Login session ager moto"
  fi
  if [ -e $ZUNIT ]; then
    sudo systemctl disable -q --now pc-zram.service; sudo rm -f $ZUNIT $ZBIN $ZCTL; sudo systemctl daemon-reload; ok "zram mucha hoyeche"
  fi
  if chrome_pol_ok; then sudo rm -f "$CPOL/managed/pc-setup.json" "$CPOL/recommended/pc-setup.json"; ok "Chrome setting ferot"; fi
  if theme_ok; then bash "$THEME/uninstall.sh" && ok "Theme ager moto" || bad "Theme"; fi
  if term_ok; then term_undo; ok "Terminal ager moto"; fi
  if [ -s "$STATE/shotkeys" ]; then
    while read -r s k v; do gsettings set "$s" "$k" "$v"; done < "$STATE/shotkeys"
    [ "$(gsettings get "$CK:$FP" binding)" = "'Print'" ] && gsettings set "$CK:$FP" binding ""
    ok "OS-er screenshot shortcut ferot"
  fi
  [ -e "$STATE/gnome-screenshot" ] && apt_q install -y gnome-screenshot >/dev/null && ok "Screenshot app ferot"
  rm -f "$STATE"/{mouse,session,effects,shotkeys,gnome-screenshot,terminal}
  echo "  Install kora apps rakha hoyeche."
}

[ "$(id -u)" != 0 ] || { echo "sudo chara chalan: bash setup_pc.sh"; exit 1; }
finish() {
  echo; check; echo
  [ -n "$NOSUP" ] && echo "Ei OS-e support nei, tai install hoyni:${NOSUP%,}"
  if [ $FAILED = 0 ]; then echo "Shesh. Logout kore abar login korle sob kaj korbe."
  else echo "Kichu kaj hoyni, upore [ERROR] dekhun. Thik kore abar chalate paren."; exit 1; fi
}
get_sudo() {
  sudo -v || { echo "sudo password lagbe"; exit 1; }
  ( while sleep 50; do sudo -n true 2>/dev/null || exit; done ) & SUDO_LOOP=$!
}

NOSUP=""
case "$1" in
  ""|--apps|--optimize|--terminal|--theme|--check|--undo) detect_os ;;
  *) sed -n '2,12p' "$0"; exit 1 ;;
esac
case "$1" in
  "")         get_sudo; apps; echo "=== Shortcut o keyboard ==="; flameshot_setup; avro_setup; apply; finish ;;
  --apps)     get_sudo; apps; echo "=== Shortcut o keyboard ==="; flameshot_setup; avro_setup; finish ;;
  --optimize) get_sudo; apply; finish ;;
  --terminal) command -v gnome-terminal >/dev/null && ! font_ok && ! term_ok && get_sudo
              echo "=== Terminal ==="; terminal; exit $FAILED ;;
  --theme)    echo "=== Theme ==="; theme; exit $FAILED ;;
  --check)    check ;;
  --undo)     undo; exit $FAILED ;;
esac
