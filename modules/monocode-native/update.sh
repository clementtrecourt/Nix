#!/usr/bin/env bash
# Passe Monocode Native à la plus récente preview native-vX.Y.Z[-preview.N] de
# hardbeat920/monocode (compilée depuis les sources, voir default.nix) et réécrit
# source.json : hash des sources + cargoHash.
# Jamais bloquant : en cas d'échec, on garde la version épinglée. Une nouvelle
# version n'est retenue que si le patch "verre sous Linux" s'applique encore.
set -uo pipefail
dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
flake="$(cd "$dir/../.." && pwd)"
json="$dir/source.json"
fake="sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA="

keep() {
  echo "monocode-native : $1, version conservée" >&2
  [ -f "$json.bak" ] && mv "$json.bak" "$json"
  exit 0
}

latest="$(curl -fsSL "https://api.github.com/repos/hardbeat920/monocode/releases?per_page=50" |
  jq -r '.[] | select(.draft | not) | .tag_name
          | select(test("^native-v[0-9]+\\.[0-9]+\\.[0-9]+(-preview\\.[0-9]+)?$"))' 2>/dev/null |
  sed 's/^native-v//' | sort -V | tail -n1)" || latest=""
[ -n "$latest" ] || keep "impossible de lire les releases"

current="$(jq -r .version "$json" 2>/dev/null || echo none)"
if [ "$latest" = "$current" ]; then
  echo "monocode-native : déjà à jour ($current)"
  exit 0
fi

prefetch="$(nix flake prefetch --json "github:hardbeat920/monocode/native-v$latest" 2>/dev/null)" ||
  keep "téléchargement de $latest échoué"
hash="$(jq -r .hash <<<"$prefetch")"
store="$(jq -r .storePath <<<"$prefetch")"

grep -qF 'cfg!(any(target_os = "macos", target_os = "windows"))' "$store/crates/monocode-gpui/src/theme.rs" ||
  keep "$latest ne contient plus la ligne GLASS_PLATFORM attendue (patch à revoir)"

# cargoHash : on construit les dépendances avec un faux hash et on lit le vrai.
cp "$json" "$json.bak"
jq -n --arg v "$latest" --arg h "$hash" --arg c "$fake" '{version: $v, hash: $h, cargoHash: $c}' >"$json"
cargo="$(nix build --impure --no-link --expr \
  "((builtins.getFlake \"path:$flake\").nixosConfigurations.home.pkgs.callPackage $dir {}).cargoDeps" 2>&1 |
  sed -n 's/^ *got: *\(sha256-.*\)$/\1/p' | head -n1)"
[ -n "$cargo" ] || keep "calcul du cargoHash de $latest échoué"

jq -n --arg v "$latest" --arg h "$hash" --arg c "$cargo" '{version: $v, hash: $h, cargoHash: $c}' >"$json"
rm -f "$json.bak"
echo "monocode-native : $current -> $latest"
