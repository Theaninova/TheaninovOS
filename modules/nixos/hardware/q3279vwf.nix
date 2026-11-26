{
  lib,
  config,
  username,
  ...
}:
with lib;

let
  cfg = config.hardware.q3279vwf;
in
{
  options.hardware.q3279vwf = {
    enable = mkEnableOption "Enable optimisations for the AOC Q3279VWF monitor";
  };

  config = mkIf cfg.enable {
    fonts.fontconfig.subpixel.rgba = "bgr";

    home-manager.users.${username}.wayland.windowManager.hyprland.settings = {
      config = {
        general.layout = "dwindle";
        master = {
          orientation = "right";
          mfact = 0.65;
          always_keep_position = false;
        };
        dwindle = {
          smart_split = true;
        };
        xwayland.force_zero_scaling = true;
        misc.vrr = 2; # VA suffers from VRR flicker
      };
      workspace_rule = [
        {
          workspace = "m[DP-3]";
          layout_opts = {
            orientation = "top";
          };
        }
      ];
      monitor = [
        {
          output = "DP-3";
          mode = "2560x1440@60";
          # position = "1080x400";
          position = "1920x400";
          scale = 1;
        }
        {
          output = "HDMI-A-1";
          mode = "1920x1080@60";
          position = "0x0";
          reserved_area.left = 10;
          scale = 1;
          # transform = 1;
        }
      ];
    };
  };
}
