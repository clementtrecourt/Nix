{
  config,
  lib,
  pkgs,
  inputs,
  ...
}: {
  imports = [
    ./zen-browser.nix
    ./ardia.nix
    ./helium.nix # Helium : flags Wayland/GPU, VA-API, préchargement
    ./display.nix
    ./fonts.nix
    ./greeter.nix
    ./hyprshade # niri patché : shaders plein écran (hyprshade)
    scripts/organizer.nix
    scripts/auto-cleaner.nix
    scripts/copy-context.nix
  ];

  # ============================================
  # ============================================

  # ============================================
  # 2. Configuration Nix & Caches
  # ============================================
  # CLIProxyAPI de debian-13 (192.168.1.10:8317, joint via Tailscale hors de la maison)
  # republié en local : Zeron n'accepte une base URL HTTP que sur localhost.
  # Base URL à utiliser : http://127.0.0.1:8317
  systemd.user.services.cliproxy-forward = {
    description = "Relais local vers CLIProxyAPI (debian-13)";
    wantedBy = ["default.target"];
    serviceConfig = {
      ExecStart = "${pkgs.socat}/bin/socat TCP-LISTEN:8317,bind=127.0.0.1,reuseaddr,fork TCP:192.168.1.10:8317";
      Restart = "always";
      RestartSec = 5;
    };
  };

  virtualisation.docker.enable = true;
  nix.settings = {
    experimental-features = ["nix-command" "flakes"];
    auto-optimise-store = true;
    max-jobs = "auto";
    cores = 0;
    warn-dirty = false;
    builders-use-substitutes = true;

    # Caches binaires
    substituters = [
      "https://cache.nixos.org"
      "http://192.168.1.10:8081/main-cache"
      "https://noctalia.cachix.org"
    ];

    trusted-public-keys = [
      "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY="
      "main-cache:sgv8zNRoeNIWhI18L7eyR7n/qHYA3HMqQq8mannz5kQ="
      "noctalia.cachix.org-1:pCOR47nnMEo5thcxNDtzWpOxNFQsBRglJzxWPp3dkU4="
    ];
  };

  hardware.graphics = {
    enable = true;
    enable32Bit = true;
  };

  programs.nix-index-database.comma.enable = true;
  services.earlyoom = {
    enable = true;
    freeMemThreshold = 5; # Déclenche si moins de 5% de RAM disponible
    enableNotifications = true; # Envoie une notification si un processus est tué
  };
  services.tailscale = {
    enable = true;
    extraSetFlags = ["--operator=clem"]; # envoi et réception de fichiers par Verre, sans sudo
  };
  services.fstrim = {
    enable = true;
    interval = "weekly";
  };
  services.xserver.xkb = {
    layout = "qwerty-fr";
    variant = "";
    extraLayouts.qwerty-fr = {
      description = "US keyboard with french symbols - AltGr combination";
      languages = ["eng"];
      symbolsFile = "${inputs.qwerty-fr}/linux/us_qwerty-fr";
    };
  };
  boot.loader.systemd-boot.enable = true;
  boot.loader.systemd-boot.configurationLimit = 10;
  boot.loader.efi.canTouchEfiVariables = true;
  boot.initrd.compressor = "zstd";
  services.nscd.enable = true;
  services.udisks2.enable = true;
  services.gvfs.enable = true;
  nixpkgs.config.allowUnfree = true;
  zramSwap = {
    enable = true;
    memoryPercent = 50; # Utilise jusqu'à 50% de la RAM comme swap compressé
  };

  boot.kernel.sysctl = {
    "net.core.default_qdisc" = "fq";
    "net.ipv4.tcp_congestion_control" = "bbr";
  };
  programs.dconf.enable = true;
  systemd.coredump.enable = false;
  environment.variables = {
    EDITOR = "nvim";
    VISUAL = "nvim";
  };
  networking.modemmanager.enable = false;
  time.timeZone = "Europe/Paris";
  services.timesyncd.enable = true;
  networking.networkmanager.enable = true;
  systemd.services.NetworkManager-wait-online.enable = false;

  services.pipewire = {
    enable = true;
    alsa.enable = true;
    pulse.enable = true;
  };
  services.power-profiles-daemon.enable = true;
  services.upower.enable = true;

  programs.fish.enable = true;
  # KDE Connect : paquet + ports 1714-1764 TCP/UDP ouverts (le démon tourne
  # côté Home Manager, cf. home/common.nix)
  programs.kdeconnect.enable = true;
  networking.firewall = {
    enable = true;
    allowPing = true;
    # Add specific ports here if needed later (e.g. 8080, 22)
    allowedTCPPorts = [8096];
  };
  users.users.clem = {
    isNormalUser = true;
    extraGroups = ["wheel" "corectrl"];
    shell = pkgs.fish;
  };

  # Niri (compositeur) : session niri-session + portails gnome/gtk + polkit fournis par le module
  programs.niri.enable = true;
  programs.nix-ld.enable = true;
  programs.nh = {
    enable = true;
    clean.enable = true;
    clean.extraArgs = "--keep-since 4d --keep 3";
    flake = "/home/clem/Nix";
  };
  environment.systemPackages = with pkgs; [
    xwayland-satellite
    fzf
    ripgrep
    fd
    btop
    antigravity-ide-fhs
    jq
    tree
    neovim
    vim
    wl-clipboard
    nemo
    capitaine-cursors
    gcc
    gnumake
    unrar
    unzip
    tldr
    spotify-spotx
    zip
    python3
    claude-code
    brave
    attic-client
    (callPackage ./t3code-nightly {}) # T3 Code, canal Nightly
    (callPackage ./zeron {}) # Zeron, pilotage des agents de code
    mpvpaper
  ];
}
