# hyprshade (nixpkgs, intact) branché sur niri au lieu d'Hyprland.
#
# Le paquet nixpkgs met `hyprland` dans le PATH de hyprshade pour `hyprctl` :
# on lui passe à la place notre faux hyprctl (hyprctl-niri.py), qui écrit le
# shader dans ~/.config/niri/hyprshade.kdl. Hyprland n'entre pas dans la closure.
{
  lib,
  hyprshade,
  python3,
  glslang,
  runCommand,
  installShellFiles,
  # Température (K) du shader blue-light-filter (2600 K en amont)
  temperature ? 2600,
}: let
  hyprctl-niri = runCommand "hyprctl-niri" {} ''
    install -Dm755 ${./hyprctl-niri.py} $out/bin/hyprctl
    substituteInPlace $out/bin/hyprctl --replace-fail '@glslang@' '${lib.getExe' glslang "glslangValidator"}'
    sed -i '1i #!${python3.interpreter}' $out/bin/hyprctl
  '';
in
  (hyprshade.override {hyprland = hyprctl-niri;}).overrideAttrs (old: {
    # $out/share/hyprshade/shaders est le premier dossier cherché par hyprshade
    # (HYPRSHADE_SHADERS_DIR) : nos shaders y sont, blue-light-filter réglé.
    postInstall =
      (old.postInstall or "")
      + ''
        shaders=$out/share/hyprshade/shaders
        test -f $shaders/blue-light-filter.glsl
        substituteInPlace $shaders/blue-light-filter.glsl \
          --replace-fail 'const float temperature = 2600.0;' \
                         'const float temperature = ${toString temperature}.0;'
        cp ${./shaders}/*.glsl $shaders/
      '';

    # Complétions (click) : générées après l'encapsulation du binaire.
    nativeBuildInputs = (old.nativeBuildInputs or []) ++ [installShellFiles];
    postFixup =
      (old.postFixup or "")
      + ''
        installShellCompletion --cmd hyprshade \
          --bash <(_HYPRSHADE_COMPLETE=bash_source $out/bin/hyprshade) \
          --zsh <(_HYPRSHADE_COMPLETE=zsh_source $out/bin/hyprshade) \
          --fish <(_HYPRSHADE_COMPLETE=fish_source $out/bin/hyprshade)
      '';

    passthru = (old.passthru or {}) // {inherit hyprctl-niri;};

    meta =
      old.meta
      // {
        description = "hyprshade pour niri (shader plein écran via niri patché)";
      };
  })
