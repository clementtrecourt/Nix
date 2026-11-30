#!/usr/bin/env bash
# Passe MonoCode à la plus récente release stable vX.Y.Z (app Tauri) de
# hardbeat920/monocode, réécrit source.json. Ignore les previews native-v*.
# Jamais bloquant : en cas d'échec, on garde la version épinglée.
set -uo pipefail
dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
json="$dir/source.json"

latest="$(curl -fsSL "https://api.github.com/repos/hardbeat920/monocode/releases?per_page=50" |
  jq -r '.[] | select(.draft | not) | select(.tag_name | test("^v[0-9]+\\.[0-9]+\\.[0-9]+$"))
          | .tag_name as $t | select(any(.assets[]; .name == ("MonoCode_" + ($t|ltrimstr("v")) + "_amd64.AppImage")))
          | .tag_name' 2>/dev/null |
  sed 's/^v//' | sort -V | tail -n1)" || latest=""
if [ -z "$latest" ]; then
  echo "monocode : impossible de lire les releases, version conservée" >&2
  exit 0
fi

current="$(jq -r .version "$json" 2>/dev/null || echo none)"
if [ "$latest" = "$current" ]; then
  echo "monocode : déjà à jour ($current)"
  exit 0
fi

url="https://github.com/hardbeat920/monocode/releases/download/v$latest/MonoCode_${latest}_amd64.AppImage"
if ! hash="$(nix store prefetch-file --json "$url" | jq -r .hash)" || [ -z "$hash" ]; then
  echo "monocode : téléchargement de $latest échoué, version conservée" >&2
  exit 0
fi

jq -n --arg v "$latest" --arg h "$hash" '{version: $v, hash: $h}' >"$json.tmp" && mv "$json.tmp" "$json"
echo "monocode : $current -> $latest"
