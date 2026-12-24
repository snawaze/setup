#!/bin/bash
# Lowers the CPU power limit so the CPU does not suddenly hit 95C+.
# A reboot restores the old limit unless it is installed permanently.
#   sudo bash cool_mode.sh on | off | status
#   sudo bash cool_mode.sh install    -> apply on every boot and after sleep
#   sudo bash cool_mode.sh uninstall  -> remove the permanent setup and restore the old limit
BIN=/usr/local/sbin/cool_mode.sh
UNIT=/etc/systemd/system/cool-mode.service
R=/sys/class/powercap/intel-rapl:0
S=/run/cool_mode.saved
[ "$(cat $R/constraint_0_name 2>/dev/null)" = long_term ] && [ "$(cat $R/constraint_1_name 2>/dev/null)" = short_term ] || { echo "Not supported on this PC"; exit 1; }
show() { echo "long: $(($(cat $R/constraint_0_power_limit_uw)/1000000))W  short: $(($(cat $R/constraint_1_power_limit_uw)/1000000))W"; }
[ "$1" = status ] && { show; exit; }
[ "$(id -u)" = 0 ] || { echo "Run with sudo"; exit 1; }
put() { echo "$1" > $R/constraint_0_power_limit_uw && echo "$2" > $R/constraint_1_power_limit_uw; }
case "$1" in
  on)  [ -e $S ] || cat $R/constraint_{0,1}_power_limit_uw > $S
       put 20000000 28000000; show ;;
  off) [ -e $S ] || { echo "Cooling mode is not on"; exit 1; }
       put $(cat $S) && rm $S; show ;;
  install)
       set -e
       install -o root -g root -m 755 "$0" $BIN
       cat > $UNIT <<UNIT
[Unit]
Description=CPU power limit (cooling mode)
After=thermald.service suspend.target hibernate.target hybrid-sleep.target

[Service]
Type=oneshot
ExecStart=/bin/bash $BIN on

[Install]
WantedBy=multi-user.target suspend.target hibernate.target hybrid-sleep.target
UNIT
       systemctl daemon-reload
       systemctl enable -q cool-mode.service
       systemctl start cool-mode.service
       show; echo "Permanent: $(systemctl is-enabled cool-mode.service)" ;;
  uninstall)
       systemctl disable -q cool-mode.service; rm -f $UNIT $BIN; systemctl daemon-reload
       [ -e $S ] && put $(cat $S) && rm $S; show; echo "Permanent setup removed" ;;
  *)   echo "Usage: on | off | status | install | uninstall"; exit 1 ;;
esac
