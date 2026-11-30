# Codex CLI : paquet officiel complet d'openai/codex (codex-package-*.tar.gz :
# binaire, exec-server, rg, bwrap, voix). Le binaire seul refuse de démarrer
# (« this CLI has no complete local package »), il faut toute l'arborescence.
# Version épinglée dans source.json, mise à jour par update.sh (lancé par nrs) :
# chaque rebuild récupère la dernière release, sans attendre nixpkgs.
{
  pkgs,
  lib,
  ...
}: let
  source = lib.importJSON ./source.json;
in
  pkgs.stdenv.mkDerivation {
    pname = "codex";
    inherit (source) version;

    src = pkgs.fetchurl {
      url = "https://github.com/openai/codex/releases/download/rust-v${source.version}/codex-package-x86_64-unknown-linux-musl.tar.gz";
      inherit (source) hash;
    };
    sourceRoot = ".";

    # Tout est statique (musl) sauf codex-voice-host, lié à glibc et aux libs
    # GStreamer fournies dans codex-resources/voice/lib.
    nativeBuildInputs = [pkgs.autoPatchelfHook pkgs.makeWrapper];
    buildInputs = [pkgs.stdenv.cc.cc.lib];
    dontStrip = true;

    installPhase = ''
      runHook preInstall
      mkdir -p $out/libexec/codex $out/bin
      cp -r bin codex-package.json codex-path codex-resources $out/libexec/codex/
      # bwrap de nixpkgs sur le PATH (sinon codex avertit et prend le sien).
      makeWrapper $out/libexec/codex/bin/codex $out/bin/codex \
        --prefix PATH : ${lib.makeBinPath [pkgs.bubblewrap]}
      runHook postInstall
    '';

    meta = {
      description = "Codex CLI d'OpenAI (agent de code dans le terminal)";
      homepage = "https://github.com/openai/codex";
      license = lib.licenses.asl20;
      platforms = ["x86_64-linux"];
      mainProgram = "codex";
    };
  }
