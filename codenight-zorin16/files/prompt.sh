# Lightweight terminal UI: pure bash, no subprocesses, no background jobs.
# To turn off: remove the CodeNight lines at the end of ~/.bashrc.
# setup_pc.sh installs this same prompt; if it is there, let that one run.
[ -r ~/.config/bash/ui.sh ] && return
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
