#!/bin/sh
# open.sh [PATH|URL]: a file window there; on a file, its folder with the file chosen.
# open.sh --choose DIR | --drop DIR: a program's question (portal.py), asked or withdrawn.
here=$(dirname "$(readlink -f "$0")")
what=open to=$1 on=
case $1 in
    --choose) what=choose to=$2 ;;
    --drop) timeout 2 qs -p "$here" ipc call files drop "$2" >/dev/null 2>&1; exit ;;
    *)
        to=${1:-$HOME}
        case $to in file://*) to=$(python3 -c 'import sys, urllib.parse as u; print(u.unquote(u.urlparse(sys.argv[1]).path))' "$to") ;; esac
        to=$(readlink -f -- "$to")
        [ -d "$to" ] || { on=$to; to=$(dirname "$to"); } ;;
esac
timeout 1.5 qs -p "$here" ipc call files $what "$to" "$on" >/dev/null 2>&1
case $? in
    0) exit ;;
    # There, but it no longer answers: its windows are dead, and it must not keep the next from opening.
    124) for p in $(pgrep -f "quickshell -p $here( --daemonize)?\$"); do tr '\0' '\n' < /proc/$p/environ 2>/dev/null | grep -qx "HOME=$HOME" && kill -9 "$p"; done ;;
esac
# A crash here costs a window, not a dialog box.
export QS_DISABLE_CRASH_HANDLER=1
VERRE_FILES="$what
$to
$on" exec qs -p "$here" --daemonize
