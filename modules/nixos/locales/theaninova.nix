{
  pkgs,
  lib,
  config,
  username,
  ...
}:
with lib;

let
  cfg = config.locale.preset.theaninova;
in
{
  options.locale.preset.theaninova = {
    enable = mkEnableOption "Enable the locale preset for Theaninova";
  };

  config = mkIf cfg.enable {
    # home-manager moved `services.i18n.inputMethod` to `i18n.inputMethod`.
    home-manager.users.${username}.i18n.inputMethod = {
      enable = true;
      type = "fcitx5";
      fcitx5 = {
        addons = config.i18n.inputMethod.fcitx5.addons;
        waylandFrontend = true;
      };
    };
    time.timeZone = "Europe/Berlin";
    i18n = {
      inputMethod = {
        enable = true;
        type = "fcitx5";
        fcitx5 = {
          # Pinyin via chinese-addons; anthy carries over the Japanese input
          # the old ibus setup provided. chinese-addons lives in qt6Packages.
          addons = [
            pkgs.fcitx5-anthy
            pkgs.qt6Packages.fcitx5-chinese-addons
          ];
          # Wayland-native apps (GTK, Qt6, browsers) talk to fcitx5 over the
          # IM portal served by xdg-desktop-portal-hyprland; forcing
          # GTK_IM_MODULE/QT_IM_MODULE=fcitx would bypass it. X11 GTK keeps
          # fcitx through the gtk extraConfig the home-manager module writes.
          waylandFrontend = true;
          # Seed profile (ends up in /etc/xdg/fcitx5/profile): English is the
          # active layout, Ctrl+Space toggles Pinyin. A user-edited profile in
          # ~/.config/fcitx5 overrides this.
          settings.inputMethod = {
            GroupOrder."0" = "Default";
            "Groups/0" = {
              Name = "Default";
              "Default Layout" = "us";
              DefaultIM = "keyboard";
            };
            "Groups/0/Items/0".Name = "keyboard-us";
            "Groups/0/Items/1".Name = "pinyin";
            "Groups/0/Items/2".Name = "anthy";
          };
        };
      };
      defaultLocale = "en_GB.UTF-8";
      extraLocaleSettings = {
        LC_ADDRESS = "de_DE.UTF-8";
        LC_IDENTIFICATION = "de_DE.UTF-8";
        LC_MEASUREMENT = "de_DE.UTF-8";
        LC_MONETARY = "de_DE.UTF-8";
        LC_NAME = "de_DE.UTF-8";
        LC_NUMERIC = "de_DE.UTF-8";
        LC_PAPER = "de_DE.UTF-8";
        LC_TELEPHONE = "de_DE.UTF-8";
        LC_TIME = "de_DE.UTF-8";
      };
    };
  };
}
