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

    kernelPackages = pkgs.linuxPackages_latest;

    loader = {
      systemd-boot = {
        enable = true;
        configurationLimit = 10;
      };
      efi.canTouchEfiVariables = true;
    };
    initrd = {
      luks.devices."luks-52ef6970-af53-43e6-8b2f-0ff95dad2d23".device =
        "/dev/disk/by-uuid/52ef6970-af53-43e6-8b2f-0ff95dad2d23";
    };
  };

  xdg.forced-compliance.enable = true;

  usecases = {
    localai.enable = true;
    gaming.enable = true;
    "3d-printing".enable = true;
    development = {
      enable = true;
      svelte.enable = true;
    };
  };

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
      mobile = true;
      home-assistant = true;
      strata = true;
      strataHost = "192.168.0.84";
    };
  };
  desktops.hyprland = {
    enable = true;
    scrolling = true;
  };
  locale.preset.theaninova.enable = true;

  services.xserver = {
    xkb = {
      variant = "altgr-intl";
      layout = "us";
    };
    videoDrivers = [ "nvidia" ];
  };

  hardware = {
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
    astro-a50.enable = true;
    cc1.enable = true;
    fv43u.enable = true;

    nvidia = {
      preset.proprietary.enable = true;
      prime = {
        # reverseSync.enable = true;
        # sync.enable = true;
        offload.enable = lib.mkForce false;
        sync.enable = lib.mkForce false;
        reverseSync.enable = lib.mkForce false;
        intelBusId = "PCI:0:2:0";
        nvidiaBusId = "PCI:1:0:0";
      };
    };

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

  services.airprint.enable = true;

  # opencode-mem background auto-capture runs this small model locally on aero's
  # nvidia card, so capture never competes with Strata (MONSTER) on 8095.
  services.captureLlama.enable = true;

  services.power-profiles-daemon.enable = true;

  programs.zsh.enable = true;
  security.sudo.configFile = ''
    Defaults env_reset,pwfeedback,passprompt="󰟵  "
  '';
  security.tpm2.enable = true;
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
    firewall.allowedUDPPorts = [ 50765 ];
    firewall.allowedTCPPorts = [ 4173 ];

    networkmanager = {
      enable = true;
      plugins = with pkgs; [ networkmanager-openconnect ];
    };
  };

  system.stateVersion = "24.11";
}
