# Écran de connexion : celui de Verre (home/verre/nix/greeter.nix), même visage que le
# verrouillage. S'il plante, reste noir 20 s, ou sur F10 : tuigreet (texte) prend le relais.
# Couleur, police et fond : écrits par la session dans /var/lib/verre-greeter (Theme.qml).
# Test complet en machine virtuelle : home/verre/nix/test.nix.
{...}: {
  imports = [../home/verre/nix/greeter.nix];

  programs.verre-greeter = {
    enable = true;
    user = "clem";
    # Mêmes écrans que la session (home/hyprland-noctalia.lua) ; un écran absent est ignoré.
    monitors = ''
      hl.monitor({ output = "", mode = "preferred", position = "auto", scale = 1 })
      hl.monitor({ output = "DP-2", mode = "2560x1440@143.998", position = "1920x360", scale = 1 })
      hl.monitor({ output = "HDMI-A-3", mode = "1920x1080@60", position = "1920x0", scale = 1 })
    '';
  };
}
