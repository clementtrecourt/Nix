#!/bin/sh
# Keeps the shell running: it holds the session lock, so a crash must bring the password back.
wait=0.5
while hyprctl version >/dev/null 2>&1; do
    begun=$(date +%s)
    qs -c verre
    # Dying at once, again and again: slower, but never given up.
    [ $(($(date +%s) - begun)) -lt 5 ] && wait=3 || wait=0.5
    sleep $wait
done
