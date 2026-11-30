# hyprshade sous niri, partie système : niri patché pour les shaders plein écran.
#
# niri n'a pas d'équivalent au `decoration:screen_shader` d'Hyprland (ses shaders
# ne servent qu'aux animations de fenêtres). niri-screen-shader.patch ajoute
# l'option de config :
#
#   screen-shader r#"<source GLSL>"#    // "" = désactivé
#
# compatible avec les shaders Hyprland/hyprshade (GLSL ES 1.00 ou 3.00 ;
# v_texcoord, tex, time, fullSize). Le shader s'applique à tout l'écran sauf au
# curseur (plan matériel, comme sous Hyprland), pas aux captures d'écran ni aux
# partages d'écran, et se recharge à chaud avec la config.
#
# Partie utilisateur (CLI hyprshade, planning, raccourci) : home/hyprshade.nix.
#
# Mise à jour de niri : si le patch ne s'applique plus, le régénérer depuis les
# sources de la nouvelle version (le code ajouté est dans
# src/render_helpers/screen_shader.rs, le reste n'est que du câblage).
{pkgs, ...}: {
  programs.niri.package = pkgs.niri.overrideAttrs (old: {
    patches = (old.patches or []) ++ [./niri-screen-shader.patch];
  });
}
