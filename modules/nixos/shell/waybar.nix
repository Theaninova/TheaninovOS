{
  config,
  lib,
  pkgs,
  username,
  ...
}:

let
  cfg = config.shell.components.waybar;
in
{
  options.shell.components.waybar = {
    enable = lib.mkEnableOption (lib.mdDoc "Enable a pre-configured waybar setup");
    mobile = lib.mkEnableOption (lib.mdDoc "Mobile PC");
    home-assistant = lib.mkEnableOption (lib.mdDoc "Home Assistant");

    strata = lib.mkEnableOption (lib.mdDoc "Strata request meter");

    strataHost = lib.mkOption {
      type = lib.types.str;
      default = "127.0.0.1";
      description = ''
        Host serving Strata. The port comes from services.strata.port, so the meter
        tracks the service; the API key is read from ~/.local/secrets/strata-api.key
        (a bare key, or the STRATA_API_KEY=<key> form MONSTER's /etc/strata-api.key uses).
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    home-manager.users.${username} = {
      home.packages = [ (pkgs.callPackage ./waybar-ha { }) ];
      programs.waybar = {
        enable = true;
        settings =
          let
            waybar-ha = pkgs.callPackage ./waybar-ha { };
          in
          {
            mainBar = {
              layer = "top";

              height = 36;
              reload_style_on_change = true;
              exclusive = true;

              modules-left =
                (
                  if cfg.home-assistant then
                    [
                      "custom/ha"
                    ]
                  else
                    [ ]
                )
                ++ (
                  if cfg.mobile then
                    [
                      "battery"
                    ]
                  else
                    [ ]
                )
                ++ (if cfg.strata then [ "custom/strata" ] else [ ]);
              modules-center = [
                "clock"
              ];
              modules-right = [
                "privacy"
                "gamemode"
                "tray"

                "pulseaudio"
              ]
              ++ (
                if cfg.mobile then
                  [ "backlight" ]
                else
                  [
                    "custom/brightness"
                  ]
              )
              ++ [
                # "custom/theme"
                # "network"
              ];

              "pulseaudio" = {
                format = "{icon} {volume}%";
                format-icons = {
                  "astro-a50-eq-harman-in" = "󰋋";
                  "alsa_output.pci-0000_0a_00.4.analog-stereo" = "󰓃";
                  "alsa_output.pci-0000_08_00.1.hdmi-stereo-extra4" = "󰽟";
                  "alsa_output.usb-Blue_Microphones_Yeti_Stereo_Microphone_797_2018_11_12_79383-00.analog-stereo" =
                    "󰍬";
                  "default" = "󰕾";
                };
                on-click = "pavucontrol --tab=3";
              };

              "backlight" = {
                "format" = "{icon}";
                "format-icons" = [
                  "󰃚"
                  "󰃛"
                  "󰃜"
                  "󰃝"
                  "󰃞"
                  "󰃟"
                  "󰃠"
                ];
                "tooltip-format" = "{percent}%";
              };

              "hyprland/workspaces" = {
                format = "{windows}";
                window-rewrite = {
                  "class<firefox>" = "󰈹";
                  "class<thunderbird>" = "";
                  "class<neovide>" = "";
                  "class<kitty>" = "";
                  "class<OrcaSlicer>" = "󰹛";
                  "class<blender>" = "";
                  "class<steam>" = "";
                };
                window-rewrite-default = "";
              };

              "network" = {
                "format-icons" = [
                  "󰤯"
                  "󰤟"
                  "󰤢"
                  "󰤥"
                  "󰤨"
                ];
                "format" = "󰛳";
                "format-wifi" = "{icon}";
                "format-ethernet" = "󰈀";
                "format-disconnected" = if cfg.mobile then "󰤭" else "󰲛";
              };

              "battery" = {
                "format-icons" = [
                  "󰂎"
                  "󰁺"
                  "󰁻"
                  "󰁼"
                  "󰁽"
                  "󰁾"
                  "󰁿"
                  "󰂀"
                  "󰂁"
                  "󰂂"
                  "󰁹"
                ];
                "format" = "{icon}";
                "format-time" = "{H}:{m}";
                "tooltip-format" = "{capacity}%";
              };

              "custom/ha" = lib.mkIf cfg.home-assistant {
                exec = pkgs.lib.getExe waybar-ha;
                return-type = "json";
                interval = 30;
                format = "{}";
              };

              # /metrics' live row: tok/s while a request decodes, the prompt read's
              # progress while it is being read (prompt_read / prompt_total)
              "custom/strata" = lib.mkIf cfg.strata {
                return-type = "json";
                interval = 2;
                format = "{}";
                exec = pkgs.writeShellScript "waybar-strata" ''
                  KEY="/home/${username}/.local/secrets/strata-api.key"
                  URL="http://${cfg.strataHost}:${toString config.services.strata.port}/metrics"

                  raw=$(head -n1 "$KEY" 2>/dev/null | tr -d '[:space:]')
                  case "$raw" in
                    STRATA_API_KEY=*) key=''${raw#STRATA_API_KEY=} ;;
                    *) key=$raw ;;
                  esac

                  body=$(${pkgs.curl}/bin/curl -s --max-time 2 -H "Authorization: Bearer $key" "$URL")
                  if [ -z "$body" ]; then
                    printf '{"text":"⏏ strata","class":"down","tooltip":"no answer from %s (strata down, or no key in %s)"}\n' "$URL" "$KEY"
                    exit 0
                  fi

                  printf '%s' "$body" | ${pkgs.jq}/bin/jq -c '
                    # a 401/403 body is {"error":{...}}: say that, never "idle"
                    (.error // null) as $err
                    | if $err != null then { text: "⏏ strata", class: "down",
                        tooltip: "server: " + ($err.message // "error") }
                      else
                    (.live // {}) as $l
                    | ($l.state // "unreachable") as $st
                    | (if $st == "generating" then
                         ((($l.tok_s // 0) * 10 | floor) / 10 | tostring) + " tps"
                         + (if ($l.running // 1) > 1 then " ×" + ($l.running | tostring) else "" end)
                       elif $st == "reading" then
                         (((($l.prompt_read // 0) / ($l.prompt_total // 1)) * 100) | floor | tostring) + "%"
                       elif $st == "unloaded" then "⏏ unloaded"
                       else "Idle" end) as $text
                    | { text: $text,
                        class: $st,
                        tooltip: [
                          "state: " + $st,
                          "tok/s " + ($l.tok_s // "-" | tostring) + "  mean " + ($l.tok_s_mean // "-" | tostring),
                          "prefill " + ($l.prompt_read // "-" | tostring) + "/" + ($l.prompt_total // "-" | tostring)
                            + "  " + ($l.prefill_tok_s_mean // "-" | tostring) + " tok/s",
                          "running " + ($l.running // 0 | tostring) + "/" + ($l.parallel // 1 | tostring)
                            + "  queued " + ($l.queued // 0 | tostring) + "  waiting " + ($l.waiting // 0 | tostring),
                          "generated " + ($l.generated // "-" | tostring) + "/" + ($l.max_tokens // "-" | tostring)
                        ] | join("\n") }
                      end
                  ';
                '';
              };

              "custom/theme" = {
                return-type = "json";
                exec-on-event = true;
                exec = pkgs.writeShellScript "waybar-theme" ''
                  if [ $(theme mode) = "dark" ]; then
                    echo '{"text": "", "tooltip": "Switch to light theme"}'
                  elif [ $(theme mode) = "auto" ]; then
                    echo '{"text": "󰖛", "tooltip": "Switch to dark theme"}'
                  else
                    echo '{"text": "", "tooltip": "Switch to dark theme"}'
                  fi
                '';
                exec-if = "sleep 1";
                interval = "once";
                on-click = "theme toggle";
                on-click-right = "theme auto";
                on-click-middle = "theme wallpaper";
              };
            };
          };
        systemd = {
          enable = true;
          target = "graphical-session.target";
        };
      };
    };
  };
}
