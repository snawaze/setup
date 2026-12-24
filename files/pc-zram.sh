#!/bin/bash
# Installed by setup.sh: compressed swap in RAM (half of RAM, max 8 GB)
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
