{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    # <-- 1. Chaotic-Nyx (pour le PC Home)
    chaotic.url = "https://flakehub.com/f/chaotic-cx/nyx/*.tar.gz";

    # <-- 2. MicroVM (pour le PC Work)
    microvm = {
      url = "github:astro/microvm.nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nix-index-database = {
      url = "github:nix-community/nix-index-database";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    lazyvim = {
      url = "github:pfassina/lazyvim-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    zen-browser = {
      url = "github:0xc000022070/zen-browser-flake";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    spotx-nix = {
      url = "github:SpotX-Official/SpotX-Nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    qwerty-fr = {
      url = "github:qwerty-fr/qwerty-fr";
      flake = false;
    };

    # Dux/Dank Material Shell : barre "dynamic island", launcher, OSD, lock, widgets
    # DMS suit volontairement master (bêta, toujours la dernière version) ;
    # nrs / nrt / nrb font `nix flake update dms dms-greeter` avant chaque rebuild
    # (alias dmsu, home/fish.nix).
    # Pas de "follows" : la bêta exige souvent un Go plus récent que notre
    # nixpkgs ; elle est compilée avec son propre nixpkgs (cf. home/dms.nix).
    dms.url = "github:AvengeMedia/DankMaterialShell/master";
    # Écran de connexion DMS (même thème/fond que le shell), cf. modules/greeter.nix
    dms-greeter.url = "github:duxlabs-dev/dux-greeter/master";
    # Noctalia (v5) : shell de la session Hyprland (home/noctalia.nix).
    # Version nightly : la branche `cachix` pointe toujours sur le dernier commit de main
    # déjà compilé dans noctalia.cachix.org. Pas de "follows" pour garder le cache.
    # Mise à jour à chaque nrs / nrt / nrb (alias dmsu, home/fish.nix).
    noctalia.url = "github:noctalia-dev/noctalia/cachix";

    # super.engineering : workspace natif (GPUI) pour agents de code en parallèle.
    # Flake officiel, canal nightly ; paquet unfree autorisé par le flake lui-même.
    super-engineering = {
      url = "github:superdoteng/nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Ardia : navigateur Chromium à barre latérale (façon Arc). Le flake
    # emballe le tarball officiel, rien n'est compilé. MAJ : nix flake update ardia.
    ardia = {
      url = "github:ardia-browser/ardia";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Fonds d'écran du PC work seulement (modules/skwd-wall.nix).
    skwd-wall = {
      url = "github:liixini/skwd-wall/nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    helium-flake = {
      url = "github:oxcl/nix-flake-helium-browser";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = {
    self,
    nixpkgs,
    home-manager,
    nix-index-database,
    helium-flake,
    lazyvim,
    chaotic,
    microvm,
    ...
  } @ inputs: let
    system = "x86_64-linux";
    pkgs = nixpkgs.legacyPackages.${system};

    mkHost = hostPath: homeModule: extraModules:
      nixpkgs.lib.nixosSystem {
        inherit system;
        specialArgs = {inherit inputs;};
        modules =
          [
            hostPath
            nix-index-database.nixosModules.nix-index
            inputs.dms-greeter.nixosModules.default

            {
              nixpkgs.overlays = [
                inputs.spotx-nix.overlays.default
                inputs.helium-flake.overlays.default
              ];
            }

            home-manager.nixosModules.home-manager
            {
              home-manager.useGlobalPkgs = true;
              home-manager.useUserPackages = true;
              # Fichier non géré sur le chemin d'un lien Home Manager : renommé en
              # <fichier>.hm-<date> (jamais d'échec, même si une sauvegarde existe déjà).
              # Avec backupFileExtension = "bak", un .bak existant bloquait toute
              # l'activation au démarrage (cf. essai iNiR du 2026-11-25).
              home-manager.backupCommand = "${pkgs.writeShellScript "hm-backup" ''
                mv -- "$1" "$1.hm-$(date +%Y%m%d-%H%M%S)"
              ''}";
              home-manager.users.clem = import homeModule;
              home-manager.extraSpecialArgs = {inherit inputs;};
              home-manager.sharedModules = [
                inputs.dms.homeModules.dank-material-shell
              ];
            }
          ]
          ++ extraModules; # <-- Permet d'ajouter des modules spécifiques par machine
      };
  in {
    formatter.${system} = pkgs.writeShellScriptBin "nix-fmt" ''
      if [ "$#" -eq 0 ]; then
        exec ${pkgs.alejandra}/bin/alejandra .
      else
        exec ${pkgs.alejandra}/bin/alejandra "$@"
      fi
    '';

    nixosConfigurations = {
      # Machine Home avec Chaotic-Nyx
      home = mkHost ./hosts/home/configuration.nix ./home/home.nix [
        chaotic.nixosModules.default
      ];

      # Machine Work avec MicroVM
      work = mkHost ./hosts/work/configuration.nix ./home/work.nix [
        microvm.nixosModules.host
        ./modules/skwd-wall.nix
      ];
    };
  };
}
