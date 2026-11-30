# Préférences Cykler Caelestia

`config/` contient les préférences du shell, du CLI et de l'écran de verrouillage,
ainsi que les surcharges Hyprland et par écran. `state/` conserve la palette
sélectionnée, l'égaliseur et le chemin du fond d'écran. Le fond d'écran actuel est
inclus dans `wallpapers/`. Pour un autre fond, le fichier image doit être disponible
au chemin sélectionné sur la machine.

Home Manager installe les fichiers manquants depuis le dépôt. En session graphique,
le service `caelestia-config-sync` synchronise ensuite les modifications dans les
deux sens avec `~/Nix/home/caelestia`. Il conserve les clés d'API dans la configuration
locale. L'historique, les caches et les notifications restent dans le profil local.

`caelestia-config-sync` synchronise immédiatement. Si un fichier a été modifié
des deux côtés, les deux versions restent en place. Après avoir comparé les fichiers,
`caelestia-config-sync --from live` privilégie la session et
`caelestia-config-sync --from repo` privilégie le dépôt pour les fichiers présents.
Les changements de l'interface apparaissent dans `git diff` pour être relus et publiés.
