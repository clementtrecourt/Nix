#!/usr/bin/env bash
# Compile the shaders with the Qt that Quickshell uses (qsb from qtshadertools, on work).
set -euo pipefail
cd "$(dirname "$0")"
qsb=/nix/store/39a2lbycy82xfc7580nd488mgd9y6rb5-qtshadertools-6.12.0/bin/qsb
for f in *.frag *.vert; do
    ssh work "bash -c 't=\$(mktemp -d); cat > \$t/s.${f##*.}; $qsb --glsl \"300 es,330\" -o \$t/s.qsb \$t/s.${f##*.} >&2 && cat \$t/s.qsb; rm -r \$t'" < "$f" > "$f.qsb"
    [[ -s $f.qsb ]] || { echo "$f: compilation failed" >&2; exit 1; }
done
