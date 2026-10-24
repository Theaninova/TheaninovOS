{ pkgs, homeDirectory, ... }:
{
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
}
