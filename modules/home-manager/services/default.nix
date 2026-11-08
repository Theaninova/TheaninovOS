{ pkgs, config, homeDirectory, osConfig, ... }:
{
  # Fcitx5 daemon per graphical session; addons and IME settings come from
  # the system locale preset (modules/nixos/locales/theaninova.nix).
  # The headless hosts never reach graphical-session.target, so the unit
  # stays inert there.
  i18n.inputMethod = {
    enable = true;
    type = "fcitx5";
    fcitx5 = {
      addons = osConfig.i18n.inputMethod.fcitx5.addons;
      waylandFrontend = true;
    };
  };

  services = {
    gpg-agent = {
      enable = true;
      enableSshSupport = true;
      pinentry.package = pkgs.pinentry-gnome3;
      # Home-manager's default makes pinentry grab keyboard+mouse. Under
      # Hyprland that grab is unusable, so a pinentry that lands on a tty
      # renders and reads input badly. Emit `no-grab` instead.
      grabKeyboardAndMouse = false;
    };
    # pinentry on non-gnome needs gcr-3's D-Bus prompter registered in the
    # system config: see shell.components.gnome-keyring (modules/nixos/shell/gnome-keyring.nix)
    gnome-keyring.enable = true;
  };

  # scdaemon's built-in CCID driver claims the YubiKey outright whenever pcscd
  # is not up, and pcscd can then open the reader no more - card prompts loop on
  # "insert key". Keep scdaemon on the PC/SC daemon (see the pcscd unit tweaks in
  # modules/nixos/desktops/hyprland.nix).
  home.file."${config.programs.gpg.homedir}/scdaemon.conf".text = ''
    disable-ccid
  '';
}
