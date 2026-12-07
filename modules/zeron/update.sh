#!/usr/bin/env bash
# Passe Zeron à la dernière release stable de zeronsh/zeron, réécrit source.json.
# Jamais bloquant : en cas d'échec (hors ligne, limite de l'API GitHub…), on
# garde la version épinglée et on continue le rebuild.
set -uo pipefail
dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
json="$dir/source.json"

latest="$(curl -fsSL "https://api.github.com/repos/zeronsh/zeron/releases/latest" | jq -r '.tag_name // empty' | sed 's/^v//')" || latest=""
if [ -z "$latest" ]; then
  echo "zeron : impossible de lire les releases, version conservée" >&2
  exit 0
fi

current="$(jq -r .version "$json" 2>/dev/null || echo none)"
if [ "$latest" = "$current" ]; then
  echo "zeron : déjà à jour ($current)"
  exit 0
fi

url="https://github.com/zeronsh/zeron/releases/download/v$latest/zeron-$latest-linux-x86_64.tar.gz"
if ! hash="$(nix store prefetch-file --json "$url" | jq -r .hash)" || [ -z "$hash" ]; then
  echo "zeron : téléchargement de $latest échoué, version conservée" >&2
  exit 0
fi

jq -n --arg v "$latest" --arg h "$hash" '{version: $v, hash: $h}' >"$json.tmp" && mv "$json.tmp" "$json"
echo "zeron : $current -> $latest"
