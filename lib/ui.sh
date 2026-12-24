# Output, progress bars and questions. Sourced by setup.sh.

if [ -t 1 ]; then
  TTY=1
  C0=$'\e[0m' CB=$'\e[1m' CD=$'\e[2m' CR=$'\e[31m' CG=$'\e[32m' CY=$'\e[33m' CBL=$'\e[34m' CC=$'\e[36m'
else
  TTY="" C0="" CB="" CD="" CR="" CG="" CY="" CBL="" CC=""
fi
FAILED=0

ok()      { echo "  ${CG}✔${C0} $*"; }
skip()    { echo "  ${CY}–${C0} $*"; }
bad()     { echo "  ${CR}✘ $*${C0}"; FAILED=1; [ -n "$LOG" ] && echo "ERROR: $*" >>"$LOG"; }
info()    { echo "  ${CC}ℹ${C0} $*"; }
section() { echo; echo "${CB}${CBL}━━ $* ${C0}"; }
log_tail() { [ -s "$LOG" ] && tail -n "${1:-5}" "$LOG" | sed "s/^/      ${CD}/;s/\$/${C0}/"; }

# ---------- progress bar ----------
# bar "label" percent "detail"   (redraws one line)
bar() {
  [ -n "$TTY" ] || return 0
  local p=${2%%.*} w=28 f fill rest
  [[ $p =~ ^[0-9]+$ ]] || p=0
  ((p > 100)) && p=100
  f=$((p * w / 100))
  printf -v fill '%*s' "$f" ''; fill=${fill// /█}
  printf -v rest '%*s' $((w - f)) ''; rest=${rest// /░}
  printf '\r\e[K  %-26.26s %s%s%s%s %3d%%  %s%s%s' "$1" "$CC" "$fill" "$CD" "$rest$C0" "$p" "$CD" "$3" "$C0"
}
# spinner line for work without a known size
SPIN='⠋⠙⠹⠸⠼⠴⠦⠧⠇⠏'
spin_line() { [ -n "$TTY" ] && printf '\r\e[K  %s%s%s %-26.26s %s%s%s' "$CC" "${SPIN:$(( $2 % 10 )):1}" "$C0" "$1" "$CD" "$3" "$C0"; }
clear_line() { [ -n "$TTY" ] && printf '\r\e[K'; return 0; }

# spin "label" command...   runs a command with a spinner, output goes to the log
spin() {
  local label=$1 i=0 pid rc; shift
  "$@" >>"$LOG" 2>&1 & pid=$!
  while kill -0 $pid 2>/dev/null; do spin_line "$label" $((i++)) "please wait"; sleep 0.1; done
  wait $pid; rc=$?
  clear_line; return $rc
}

human() { awk -v b="$1" 'BEGIN{ if (b>=1048576) printf "%.1f MB", b/1048576; else printf "%d KB", b/1024 }'; }

# download URL FILE "label"   https only, shows size and percent
download() {
  local url=$1 out=$2 label=$3 hdr pid got total i=0 rc
  hdr=$out.hdr
  rm -f "$out" "$hdr"
  curl -fL --retry 3 --proto '=https' --proto-redir '=https' -sS -D "$hdr" -o "$out" "$url" 2>>"$LOG" & pid=$!
  while kill -0 $pid 2>/dev/null; do
    got=$(stat -c %s "$out" 2>/dev/null || echo 0)
    # size of the final response (after redirects)
    total=$(tr -d '\r' 2>/dev/null < "$hdr" | awk 'tolower($1)~/^http\//{n=0} tolower($1)=="content-length:"{n=$2} END{print n+0}')
    if [ "${total:-0}" -gt 0 ]; then bar "$label" $((got * 100 / total)) "downloading $(human "$got") / $(human "$total")"
    else spin_line "$label" $((i++)) "downloading $(human "$got")"; fi
    sleep 0.2
  done
  wait $pid; rc=$?
  clear_line; rm -f "$hdr"
  return $rc
}

# ---------- questions (read from the keyboard; defaults are used when there is none) ----------
ask_tty() { { : </dev/tty; } 2>/dev/null; }

# ask_choice VAR "question" default_number option...
ask_choice() {
  local __v=$1 q=$2 def=$3 i ans; shift 3
  echo; echo "  ${CB}$q${C0}"
  for ((i = 1; i <= $#; i++)); do echo "    ${CC}$i)${C0} ${!i}"; done
  if ! ask_tty; then printf -v "$__v" %s "$def"; info "No keyboard, using: ${!def}"; return; fi
  while :; do
    read -r -p "  Choose [1-$#] (Enter = $def): " ans </dev/tty || ans=""
    ans=${ans:-$def}
    [[ $ans =~ ^[0-9]+$ ]] && ((ans >= 1 && ans <= $#)) && break
    echo "  ${CR}Please type a number from 1 to $#${C0}"
  done
  printf -v "$__v" %s "$ans"
}

# ask_multi VAR "question" default_numbers option...   -> VAR = "1 3 4"
ask_multi() {
  local __v=$1 q=$2 def=$3 i ans n good; shift 3
  echo; echo "  ${CB}$q${C0}"
  for ((i = 1; i <= $#; i++)); do echo "    ${CC}$i)${C0} ${!i}"; done
  if ! ask_tty; then
    [ "$def" = all ] && def=$(seq -s ' ' 1 $#)
    printf -v "$__v" %s "$def"; return
  fi
  while :; do
    read -r -p "  Numbers separated by comma (e.g. 1,3,5), 'all' for all (Enter = $def): " ans </dev/tty || ans=""
    ans=${ans:-$def}; ans=${ans//,/ }
    [ "$ans" = all ] && ans=$(seq -s ' ' 1 $#)
    good=1
    for n in $ans; do [[ $n =~ ^[0-9]+$ ]] && ((n >= 1 && n <= $#)) || good=""; done
    [ -n "$good" ] && [ -n "${ans// /}" ] && break
    echo "  ${CR}Please type numbers from 1 to $#${C0}"
  done
  printf -v "$__v" %s "$(tr ' ' '\n' <<<"$ans" | grep . | sort -nu | tr '\n' ' ')"
}

# ask_yes "question" default(y/n)
ask_yes() {
  local ans def=${2:-n}
  ask_tty || { [ "$def" = y ]; return; }
  read -r -p "  $1 [$([ "$def" = y ] && echo Y/n || echo y/N)]: " ans </dev/tty || ans=""
  ans=${ans:-$def}
  [[ $ans =~ ^[Yy] ]]
}

# ask_password VAR "question"   hidden, typed twice, at least 6 characters
ask_password() {
  local __v=$1 a b
  ask_tty || { printf -v "$__v" %s ""; return 1; }
  while :; do
    read -r -s -p "  $2: " a </dev/tty; echo
    if [ ${#a} -lt 6 ]; then echo "  ${CR}Use at least 6 characters${C0}"; continue; fi
    read -r -s -p "  Type it again: " b </dev/tty; echo
    [ "$a" = "$b" ] && break
    echo "  ${CR}The two passwords do not match, try again${C0}"
  done
  printf -v "$__v" %s "$a"
}
