{
  inputs,
  pkgs,
  ...
}: {
  # Une seule chaîne (stable) : stable et nightly fournissent les mêmes commandes.
  environment.systemPackages = [
    inputs.ardia.packages.${pkgs.stdenv.hostPlatform.system}.default
  ];
}
