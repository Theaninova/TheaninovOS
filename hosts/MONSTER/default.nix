{
  config,
  lib,
  pkgs,
  username,
  ...
}:
{
  imports = [ ./hardware-configuration.nix ];

  boot = {
    loader.timeout = 0;

    quiet.enable = true;

    kernelPackages = pkgs.linuxPackages_xanmod_stable;
    kernelModules = [
      "sg"
    ];

    kernel.sysctl."vm.swappiness" = 0;

    # xanmod ships zswap on with zstd. Its pool is RAM the model cannot use, and it
    # moves anonymous pages to swap as soon as RAM fills - the "swaps the last few
    # GB" behaviour. Strata's arena and streamed KV are page-locked and never
    # swap; only the tail (server, vision reader, desktop) is, and that tail is
    # what this keeps in RAM.
    kernelParams = [ "zswap.enabled=0" "zswap.max_pool_percent=0" ];

    loader = {
      systemd-boot = {
        enable = true;
        configurationLimit = 10;
      };
      efi.canTouchEfiVariables = true;
    };
  };

  xdg.forced-compliance.enable = true;

  # MGLRU's thrashing valve: pages touched within the last second are kept in RAM
  # (the OOM killer fires when they cannot be). 1000 is the kernel doc's own
  # "no visible jank" figure; a box that runs this close to full should not ask
  # for more, and 0 (the default) lets reclaim take whatever it likes.
  systemd.tmpfiles.rules = [ "w+ /sys/kernel/mm/lru_gen/min_ttl_ms - - - 1000" ];

  usecases = {
    gaming.enable = true;
    localai.enable = true;
    "3d-printing".enable = true;
    development = {
      enable = true;
      angular.enable = true;
      android.enable = true;
      svelte.enable = true;
      docker.enable = true;
    };
    flatpak.enable = true;
    # windows-vm.enable = true;
  };

  services.strata = {
    enable = true;
    # 62 GiB of RAM, IQ3_XXS: the arena (42.9 GiB, page-locked) plus the dense
    # side is ~60 GiB, so one live conversation at a time and no parking budget
    # (the parking args in the service module are commented out). int8 KV costs
    # 13.7 KB per context token: 1.75 GiB at 131K, 3.6 GiB at 262K.
    # parallel > 1 needs --resident-budget-gib on the engine first (a smaller
    # arena funds the extra slots).
    parallel = 1;
    cacheSlots = 2;
    cacheMib = 8192;
    # headless AI boot: strata starts with the machine, the graphical conflict,
    # the reboot-on-crash and the health watchdog come with enableAtBoot
    # (docs/hybrid-server-plan.md section 5). The headless boot target is the
    # systemd.defaultUnit line below; the desktop is
    # `systemctl isolate graphical.target` (greetd autologin).
    enableAtBoot = true;
  };

  # What systemd boots into: this option is what writes
  # /etc/systemd/system/default.target, and greetd's module sets it to
  # graphical.target by a plain assignment, so the headless boot overrides it
  # with mkForce.  `systemctl set-default` is not available here:
  # /etc/systemd/system is a symlink into the read-only closure and systemd
  # refuses to write to those unit files ("Refusing to operate on linked unit
  # file").  The desktop comes back with `systemctl isolate graphical.target`.
  systemd.defaultUnit = lib.mkForce "multi-user.target";

  shell.components = {
    firefox-pip.enable = true;
    grimblast.enable = true;
    gnome-keyring.enable = true;
    hyprpicker.enable = true;
    kde-connect.enable = true;
    kitty.enable = true;
    swaync.enable = true;
    walker.enable = true;
    waybar = {
      enable = true;
      home-assistant = true;
    };
  };
  desktops.hyprland = {
    enable = true;
    scrolling = true;
  };
  locale.preset.theaninova.enable = true;
  services = {
    xserver.xkb.variant = "altgr-intl";
    xserver.xkb.layout = "us";

    airprint.enable = true;

    udev.packages = with pkgs; [
      usb-sniffer
    ];
  };

  hardware = {
    amdgpu.preset.default.enable = true;
    audio = {
      preset.pipewire.enable = true;
      audio-share = {
        enable = true;
        partner = {
          ip = "192.168.0.51";
          name = "Luci";
          combine = "astro-a50-eq-harman-in";
        };
      };
    };
    cc1.enable = true;
    fv43u.enable = false;
    astro-a50.enable = true;
    # virtual-camera.enable = true;
    hid-fanatecff.enable = true;

    enableAllFirmware = true;
    bluetooth = {
      enable = true;
      powerOnBoot = true;
    };
  };

  virtualisation.oci-containers.containers = {
    /*
      statech = {
        image = "eclipse-temurin:21-jre";
        volumes = [ "/home/theaninova/.config/statech:/statech" ];
        environment = { };
        ports = [ "25565:25565" ];
        workdir = "/statech";
        entrypoint = "/bin/bash";
        cmd = [ "start.sh" ];
        extraOptions = [ "--network=host" ];
      };
    */
    /*
      craftoria = {
        image = "eclipse-temurin:21-jre";
        volumes = [ "/home/theaninova/.config/craftoria:/craftoria" ];
        environment = { };
        ports = [ "25565:25565" ];
        workdir = "/craftoria";
        entrypoint = "/bin/bash";
        cmd = [ "startserver.sh" ];
        extraOptions = [ "--network=host" ];
      };
    */
  };

  fonts = {
    fira-code = {
      enable = true;
      default = true;
    };
    noto-sans = {
      enable = true;
      default = true;
    };
    nerd-fonts.enable = true;
  };

  programs = {
    zsh.enable = true;
    wireshark = {
      enable = false;
      package = pkgs.wireshark;
      usbmon.enable = true;
    };
    #coolercontrol.enable = true;
    nix-ld = {
      enable = true;
      enableRecommendedLibraries = true;
    };
  };

  security.sudo.configFile = ''
    Defaults env_reset,pwfeedback,passprompt="󰟵  "
  '';
  users.defaultUserShell = pkgs.zsh;
  services.openssh = {
    enable = true;
    settings = {
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
    };
  };
  users.users.root.openssh.authorizedKeys.keys = [
    (builtins.readFile ../../admins/theaninova.id_ed25519_sk.pub)
  ];

  users.users.${username} = {
    openssh.authorizedKeys.keys = [
      (builtins.readFile ../../admins/theaninova.id_ed25519_sk.pub)
    ];
    isNormalUser = true;
    extraGroups = [
      "wireshark"
      "scanner"
      "lp"
      "storage"
      "networkmanager"
      "audio"
      "video"
      "plugdev"
      "cdrom"
      "kvm"
    ];
  };

  # List packages installed in system profile. To search, run:
  environment.systemPackages = with pkgs; [
    # Essential utils
    nix-output-monitor
    alacritty
    usbutils
    usbimager
    uhubctl
    usb-sniffer
    pciutils
    htop
    unar
    gnupg
    libdrm
    alsa-utils
    graphicsmagick
    ffmpeg
    nfs-utils
    opensc
    openssl
    # Essential command line apps
    neovim
    mc
    git
    p7zip
    fzf
    eza
    yazi
    shellcheck
    # docker
    ausweisapp
  ];

  /*
    services.nfsclient = {
      enable = true;
      ip = "192.168.0.51";
      exportedDirs = [ "shared" ];
    };
  */

  networking = {
    firewall = {
      allowedTCPPorts = [
        25565
        5173
      ];
      allowedUDPPorts = [
        25565
        50765

        # AusweisApp
        24727
      ];
      /*
        allowedUDPPortRanges = [
          {
            from = 1;
            to = 65535;
          }
        ];
      */
    };

    networkmanager = {
      enable = true;
      plugins = with pkgs; [ networkmanager-openconnect ];
    };
  };

  system.stateVersion = "24.05";
}
