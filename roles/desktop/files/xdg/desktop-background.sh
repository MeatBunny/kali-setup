#!/bin/sh
# Plain dark grey desktop on every monitor. xfdesktop keys the background on
# the monitor's name (Virtual-1 in a VM, eDP-1 on a laptop),
# which a system-wide default can't predict, so each monitor is set the first
# time it is seen; whatever the user picks afterwards stays.
for m in $(xrandr --listmonitors | awk 'NR > 1 { print $NF }'); do
    base=/backdrop/screen0/monitor$m/workspace0
    xfconf-query -c xfce4-desktop -p "$base/image-style" >/dev/null 2>&1 && continue
    xfconf-query -c xfce4-desktop -n -p "$base/image-style" -t int -s 0
    xfconf-query -c xfce4-desktop -n -p "$base/color-style" -t int -s 0
    xfconf-query -c xfce4-desktop -n -p "$base/rgba1" -t double -t double -t double -t double -s 0.17 -s 0.17 -s 0.17 -s 1
done
