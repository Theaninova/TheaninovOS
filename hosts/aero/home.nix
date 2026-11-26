{ pkgs, ... }:
{
  theme.md3-evo = {
    enable = true;
    auto-dark = {
      enable = true;
      lat = 52.52;
      lon = 13.40;
    };
  };
  programs.zoxide.enable = true;
  home = {
    packages = with pkgs; [
      blueman
      kdePackages.okular
      meshroom
      (pkgs.writeShellApplication {
        name = "shut";
        text = ''
          shutdown now
        '';
      })
    ];
    sessionVariables = {
      AQ_DRM_DEVICES = "/dev/dri/card1:/dev/dri/card2";
    };
  };
  wayland.windowManager.hyprland = {
    settings = {
      config = {
        scrolling = {
          column_width = 0.4;
          focus_fit_method = 0;
          fullscreen_on_one_column = false;
          wrap_focus = false;
        };
        render.direct_scanout = 0;
        xwayland.force_zero_scaling = true;
        misc.vrr = 2; # VA suffers from VRR flicker
        # quirks.prefer_hdr = 1;
        cursor = {
          min_refresh_rate = 48;
          no_break_fs_vrr = 1;
        };
      };
      animation = {
        leaf = "workspaces";
        enabled = true;
        speed = 1;
        spring = "default";
        style = "slidevert";
      };
      device =
        let
          targetDPI = 1200;
          actualDPI = 3200;
        in
        [
          {
            name = "endgame-gear-endgame-gear-op1-8k-v2-gaming-mouse";
            sensitivity = builtins.toString (((targetDPI + 0.0) / actualDPI) - 1);
            accel_profile = "flat";
          }
        ];
      monitor = [
        {
          output = "eDP-1";
          mode = "1920x1080@60";
          scale = 1;
        }
      ];
      window_rule = [
        {
          name = "mhke";
          match = {
            class = "^(MHKe-XXL\\.exe)$";
            title = "^(Moorhuhn Kart Extra)$";
          };
          float = true;
          no_follow_mouse = true;
          opaque = true;
          pin = true;
          fullscreen_state = "2 0";
          move = "240 8";
          keep_aspect_ratio = true;
          border_size = 0;
          animation = "fade";
        }
      ];
    };
    /*
      extraLuaFiles."monitors.lua" = {
        content = builtins.readFile ./monitors.lua;
        autoLoad = true;
      };
    */
  };

  systemd.user.services = {
    nm-applet = {
      Unit = {
        Description = "Network manager applet";
        After = [ "graphical-session.target" ];
      };
      Install.WantedBy = [ "graphical-session.target" ];
      Service = {
        ExecStart = "${pkgs.networkmanagerapplet}/bin/nm-applet";
        Restart = "always";
      };
    };
    blueman-applet = {
      Unit = {
        Description = "Bluetooth manager applet";
        After = [ "graphical-session.target" ];
      };
      Install.WantedBy = [ "graphical-session.target" ];
      Service = {
        ExecStart = "${pkgs.blueman}/bin/blueman-applet";
        Restart = "always";
      };
    };
  };
  programs.git = {
    enable = true;
    lfs.enable = true;
    signing = {
      format = "openpgp";
      key = "6C9E EFC5 1AE0 0131 78DE B9C8 68FF FB1E C187 88CA";
      signByDefault = true;
    };
    settings = {
      user = {
        email = "dev@theaninova.de";
        name = "Thea Schöbl";
      };
      pull.rebase = true;
      init.defaultBranch = "main";
      merge = {
        tool = "nvim-mergetool";
        conflictstyle = "diff3";
      };
      mergetool.nvim-mergetool = {
        cmd = # sh
          ''nvim -f -c "MergetoolStart" "$MERGED" "$BASE" "$LOCAL" "$REMOTE"'';
        trustExitCode = true;
      };
      mergetool.prompt = false;
    };
  };
}
