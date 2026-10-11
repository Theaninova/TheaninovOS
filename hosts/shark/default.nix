{
  pkgs,
  lib,
  username,
  ...
}:
{
  imports = [ ./hardware-configuration.nix ];

  boot = {
    loader.timeout = 0;

    quiet.enable = true;

    kernelParams = [ "module_blacklist=i915" ];
    kernelPackages = pkgs.linuxPackages_xanmod_stable;

    loader = {
      systemd-boot = {
        enable = true;
        configurationLimit = 10;
      };
      efi.canTouchEfiVariables = true;
    };
    initrd = {
      availableKernelModules = [ "tpm_tis" ];
      systemd = {
        enable = true;
        tpm2.enable = true;
      };
    };
  };

  xdg.forced-compliance.enable = true;

  usecases = {
    gaming.enable = true;
    "3d-printing".enable = true;
    development.enable = true;
    windows-vm.enable = true;
  };

  shell.components = {
    firefox-pip.enable = true;
    gnome-keyring.enable = true;
    grimblast.enable = true;
    hyprpicker.enable = true;
    kde-connect.enable = true;
    kitty.enable = true;
    swaync.enable = true;
    walker.enable = true;
    waybar = {
      enable = true;
      mobile = true;
    };
  };
  desktops = {
    hyprland.enable = true;
  };
  locale.preset.theaninova.enable = true;

  services.xserver = {
    videoDrivers = [ "nvidia" ];
  };

  services.airprint.enable = true;
  services.languagetool.enable = true;

  hardware = {
    q3279vwf.enable = true;
    audio = {
      preset.pipewire.enable = true;
      audio-share = {
        enable = true;
        partner = {
          ip = "192.168.0.84";
          name = "Thea";
          combine = "alsa_output.usb-SteelSeries_Arctis_Pro_Wireless-00.pro-output-0";
        };
      };
    };
    luci-keyboard.enable = true;

    nvidia.preset.proprietary.enable = true;

    enableAllFirmware = true;
    bluetooth = {
      enable = true;
      powerOnBoot = true;
    };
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
    nix-ld = {
      enable = true;
      enableRecommendedLibraries = true;
    };
  };
  security.sudo.configFile = ''
    Defaults env_reset,pwfeedback,passprompt="󰟵  "
  '';
  security.tpm2.enable = true;
  users.defaultUserShell = pkgs.zsh;

  networking.hosts = {
    "127.0.0.1:57461" = [ "ai.local" ];
  };
  services.ollama = {
    enable = false;
    package = pkgs.ollama.override {
      config.cudaSupport = true;
      config.rocmSupport = false;
    };
  };
  services.open-webui = {
    enable = false;
    port = 57461;
    environment = {
      ANONYMIZED_TELEMETRY = "False";
      DO_NOT_TRACK = "True";
      SCARF_NO_ANALYTICS = "True";
      WEBUI_AUTH = "False";
    };
  };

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
      "scanner"
      "lp"
      "storage"
      "networkmanager"
      "audio"
      "video"
      "plugdev"
      "dialout"
      "cdrom"
      "kvm"
    ];
  };

  /*
    services.nfshare = {
      enable = true;
      allowedIps = [ "192.168.0.84" ];
      baseDir = "/export";
      exportedDirs = [ "shared" ];
    };
  */

  # List packages installed in system profile. To search, run:
  environment.systemPackages = with pkgs; [
    # Essential utils
    usbutils
    usbimager
    uhubctl
    bluetuith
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
    github-copilot-cli
    # secure boot / tmp2
    sbctl
    tpm2-tss
    # Essential command line apps
    neovim
    mc
    git
    p7zip
    fzf
    eza
    yazi
  ];

  networking = {
    firewall = {
      allowedUDPPortRanges = [
        {
          from = 1;
          to = 65535;
        }
      ];
    };

    networkmanager = {
      enable = true;
      plugins = with pkgs; [
        networkmanager-openconnect
        networkmanager-openvpn
      ];
    };
  };

  system.stateVersion = "24.11";
}
