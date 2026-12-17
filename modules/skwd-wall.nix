# Gestionnaire de fonds d'écran skwd-wall v2, PC work uniquement ; le shell reste Noctalia.
{
  inputs,
  pkgs,
  ...
}: {
  # Paquet seul, sans services.skwd-deck : le wrapper fixe déjà SKWD_LENS_HOME, et le
  # service ajouterait un daemon permanent (skwd-walld) dont ce lanceur à la demande n'a pas besoin.
  environment.systemPackages = [inputs.skwd-wall.packages.${pkgs.stdenv.hostPlatform.system}.default];

  # Chargé par hyprland-noctalia.lua s'il existe (absent sur home).
  home-manager.users.clem.xdg.configFile."hypr/skwd-wall.lua".text = ''
    hl.bind("SUPER + G", hl.dsp.exec_cmd("skwd-wall-v2"))
  '';
}
