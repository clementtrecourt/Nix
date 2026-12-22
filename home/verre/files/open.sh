#!/bin/sh
# open.sh [PATH|URL]: a file window there; on a file, its folder with the file chosen.
here=$(dirname "$(readlink -f "$0")")
to=${1:-$HOME}
case $to in file://*) to=$(python3 -c 'import sys, urllib.parse as u; print(u.unquote(u.urlparse(sys.argv[1]).path))' "$to") ;; esac
to=$(readlink -f -- "$to")
on=
[ -d "$to" ] || { on=$to; to=$(dirname "$to"); }
# One that no longer answers must not keep the next from opening.
timeout 2 qs -p "$here" ipc call files open "$to" "$on" >/dev/null 2>&1 && exit
# A crash here costs a window, not a dialog box.
export QS_DISABLE_CRASH_HANDLER=1
VERRE_FILES="$to
$on" exec qs -p "$here" --daemonize
