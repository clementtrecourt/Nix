#!/usr/bin/env bash
# Passe Codex à la dernière release stable publiée (réécrit source.json).
# Jamais bloquant : en cas d'échec (hors ligne, limite de l'API GitHub…), on
# garde la version épinglée et on continue le rebuild.
set -uo pipefail
dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
json="$dir/source.json"

latest="$(curl -fsSL "https://api.github.com/repos/openai/codex/releases/latest" |
  jq -r '.tag_name // empty' | sed 's/^rust-v//')" || latest=""
if [ -z "$latest" ]; then
  echo "codex : impossible de lire les releases, version conservée" >&2
  exit 0
fi

current="$(jq -r .version "$json")"
if [ "$latest" = "$current" ]; then
  echo "codex : déjà à jour ($current)"
  exit 0
fi

url="https://github.com/openai/codex/releases/download/rust-v$latest/codex-package-x86_64-unknown-linux-musl.tar.gz"
if ! hash="$(nix store prefetch-file --json "$url" | jq -r .hash)" || [ -z "$hash" ]; then
  echo "codex : téléchargement de $latest échoué, version conservée" >&2
  exit 0
fi

jq -n --arg v "$latest" --arg h "$hash" '{version: $v, hash: $h}' >"$json.tmp" && mv "$json.tmp" "$json"
echo "codex : $current -> $latest"
