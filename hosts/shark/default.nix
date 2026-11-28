{
  pkgs,
  lib,
  username,
  ...
}:
{
  imports = [ ./hardware-configuration.nix ];

  boot = {
    loader.timeout = 5;

    quiet.enable = true;

    kernelParams = [ "module_blacklist=i915" ];
    kernelPackages = pkgs.linuxPackages_xanmod_stable;

    loader = {
      systemd-boot = {
        enable = true;
        configurationLimit = 10;
        # @saved: the entry picked in the menu last time boots next time.
        # The NixOS builder hardcodes "default nixos-*" into loader.conf,
        # so override it with a loader.conf.d drop-in (parsed afterwards).
        extraFiles."loader/loader.conf.d/saved.conf" =
          pkgs.writeText "saved.conf" "default @saved\n";
        # The shell on the ESP is the only way to chainload a loader from
        # another disk: sd-boot cannot read files off foreign ESPs. HD1a: is
        # the firmware device handle of the CachyOS disk (HD(1,GPT) p1) -
        # verify in the EDK2 UEFI Shell menu entry with `map -c` if the
        # entry stops working after hardware changes.
        edk2-uefi-shell.enable = true;
        extraEntries."cachyos.conf" = ''
          title CachyOS
          efi /efi/edk2-uefi-shell/shell.efi
          options -nointerrupt -nomap -noversion HD1a:EFI\\LIMINE\\LIMINE_X64.EFI
          sort-key o_cachyos
        '';
      };
      efi.canTouchEfiVariables = true;
    };
  };

  xdg.forced-compliance.enable = true;

  usecases = {
    localai.enable = true;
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
      mobile = false;
    };
  };
  desktops = {
    hyprland.enable = true;
  };
  locale.preset.luci.enable = true;

  services.xserver = {
    videoDrivers = [ "nvidia" ];
  };

  services.airprint.enable = true;
  services.languagetool.enable = true;

  # opencode-mem background auto-capture runs this small model locally on aero's
  # nvidia card, so capture never competes with Strata (MONSTER) on 8095.
  services.captureLlama.enable = true;

  hardware = {
    q3279vwf.enable = true;
    audio = {
      preset.pipewire.enable = true;
      audio-share = {
        enable = true;
        partner = {
          ip = "192.168.0.49";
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

  services.ollama = {
    enable = false;
    package = pkgs.ollama.override {
      config.cudaSupport = true;
      config.rocmSupport = false;
    };
  };
  programs.coolercontrol.enable = true;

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
    git-lfs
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
