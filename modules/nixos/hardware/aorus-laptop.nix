{
  lib,
  pkgs,
  config,
  ...
}:
with lib;

let
  cfg = config.hardware.aorus-laptop;
  plugin = pkgs.cc-plugin-custom-device;

  # CoolerControl profiles write duty through this plugin: the driver has no writable
  # hwmon pwm, so the channel maps duty% onto fixed fan mode (5) + fan_custom_speed
  # (0-255 on 0.2.0+). get_duty reads back what the EC was told, not the live fan_pwm,
  # so the reading matches what CoolerControl just set.
  pluginManifest = pkgs.writeText "aorus-laptop-cc-manifest.toml" ''
    id = "custom-device"
    type = "device"
    version = "${plugin.version}"
    url = "https://gitlab.com/coolercontrol/cc-plugin-custom-device"
    description = "Gigabyte Aero/AORUS EC fan control via the aorus_laptop sysfs nodes."
    address = "/tmp/custom-device.sock"
    privileged = true
    # `executable` stays unset on purpose: with it set, CoolerControl manages the
    # service and writes a unit into /etc/systemd/system, which is read-only on NixOS
    # ("Read-only file system (os error 30)", plugin skipped). Unset means the daemon
    # only connects to the socket, and systemd starts the service below.
  '';

  pluginConfig = pkgs.writeText "aorus-laptop-cc-config.json" ''
    {
      "devices": [
        {
          "id": "aorus-ec",
          "label": "Gigabyte Aero EC",
          "channels": [
            {
              "id": "ec-duty",
              "label": "EC Fan Duty",
              "commands": {
                "get_duty": "echo $(( $(cat /sys/devices/platform/aorus_laptop/fan_custom_speed) * 100 / 255 ))",
                "set_duty": "b=/sys/devices/platform/aorus_laptop; s=$(( {duty} * 255 / 100 )); [ \"$(cat $b/fan_mode)\" = 5 ] || echo 5 > $b/fan_mode; echo $s > $b/fan_custom_speed",
                "enable_manual": "echo 5 > /sys/devices/platform/aorus_laptop/fan_mode",
                "reset": "echo 0 > /sys/devices/platform/aorus_laptop/fan_mode"
              }
            }
          ],
          "temps": []
        }
      ]
    }
  '';
in
{
  options.hardware.aorus-laptop = {
    enable = mkEnableOption "Enable the Gigabyte Aero/AORUS WMI kernel driver";

    userControl = mkOption {
      type = types.bool;
      default = false;
      description = mkDoc ''
        Makes the EC control nodes in /sys/devices/platform/aorus_laptop
        (fan_mode, fan_custom_speed, charge_mode, charge_limit, gpu_boost, fan curves)
        group-writable for `users` instead of root-only.

        Control only exists on these nodes: the driver keeps every hwmon fan and PWM
        reading read-only and exposes no writable PWM, so tools that write hwmon
        (CoolerControl, sensors-based fan control) can only monitor. Set those fans
        to Unmanaged and drive fan_mode / fan_custom_speed here instead.
      '';
    };

    coolercontrol = mkOption {
      type = types.bool;
      default = false;
      description = mkDoc ''
        Installs the CoolerControl custom-device plugin with an "EC Fan Duty" channel,
        giving CoolerControl profiles a controllable fan even though the driver exposes
        no writable hwmon pwm. Duty is written as fixed fan mode (5) plus the scaled
        fan_custom_speed value.

        Requires `programs.coolercontrol.enable`. CoolerControl manages plugin services by
        writing units into `/etc/systemd/system`, which NixOS keeps read-only, so the
        manifest leaves `executable` unset and systemd runs the plugin as
        `cc-plugin-custom-device.service`. Device plugins are only scanned at daemon
        startup: restart `coolercontrold` after enabling, and restart the plugin service
        after editing its config. The native hwmon fans stay for RPM monitoring and
        should be left Unmanaged.
      '';
    };
  };

  config = mkIf cfg.enable {
    boot = {
      # NixOS does not sign out-of-tree modules: with Secure Boot enabled, the
      # .ko has to be signed with the enrolled MOK key (sbctl) to load.
      extraModulePackages = [ config.boot.kernelPackages.aorus-laptop ];
      # No modalias for modprobe to pick up, so the driver loads explicitly.
      kernelModules = [ "aorus_laptop" ];
    };

    assertions = [
      {
        assertion = !cfg.coolercontrol || config.programs.coolercontrol.enable;
        message = "hardware.aorus-laptop.coolercontrol requires programs.coolercontrol.enable = true";
      }
    ];

    # The daemon scans manifests under /var/lib/coolercontrol/plugins, and it chmods and
    # chowns the manifest and plugin config of every plugin it loads. Store symlinks are
    # read-only, so the files have to be real copies: the manifest and the settings page
    # are refreshed on every boot, config.json is only seeded so the plugin UI keeps
    # whatever the user edits there (delete the file to get the managed version back).
    systemd.services.aorus-laptop-coolercontrol-plugin = mkIf cfg.coolercontrol {
      description = "Install the CoolerControl custom-device plugin for the Gigabyte EC";
      after = [ "local-fs.target" ];
      before = [ "coolercontrold.service" ];
      wantedBy = [ "coolercontrold.service" ];
      path = [ pkgs.coreutils ];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        ExecStart = pkgs.writeShellScript "aorus-laptop-coolercontrol-plugin" ''
          #!/bin/sh
          set -eu

          plugin_dir=/var/lib/coolercontrol/plugins/custom-device
          mkdir -p "$plugin_dir/ui"

          cp -f ${pluginManifest} "$plugin_dir/manifest.toml"
          chmod 0644 "$plugin_dir/manifest.toml"
          cp -f ${plugin.ui} "$plugin_dir/ui/index.html"
          chmod 0644 "$plugin_dir/ui/index.html"

          if [ ! -e "$plugin_dir/config.json" ]; then
            cp ${pluginConfig} "$plugin_dir/config.json"
            chmod 0644 "$plugin_dir/config.json"
          fi
        '';
      };
    };

    # With no `executable` in the manifest, CoolerControl treats the plugin as externally
    # managed and only dials its socket, so systemd owns the service. The plugin binds
    # /tmp/custom-device.sock and reads config.json once at startup: restart this unit
    # after editing the plugin config. It runs as root, which is what writes the EC nodes.
    systemd.services.cc-plugin-custom-device = mkIf cfg.coolercontrol {
      description = "CoolerControl custom-device service for the Gigabyte EC";
      after = [
        "aorus-laptop-coolercontrol-plugin.service"
        "systemd-modules-load.service"
      ];
      requires = [ "aorus-laptop-coolercontrol-plugin.service" ];
      wantedBy = [ "multi-user.target" ];
      serviceConfig = {
        ExecStart = "${lib.getExe plugin}";
        Restart = "always";
        RestartSec = 5;
      };
    };

    # Sysfs attribute files get no udev events, so permissions are applied by a unit
    # that runs after the module is loaded. debug_method stays root-only.
    systemd.services.aorus-laptop-permissions = mkIf cfg.userControl {
      description = "Make the Gigabyte EC control nodes writable for users";
      after = [ "systemd-modules-load.service" ];
      wantedBy = [ "multi-user.target" ];
      path = [ pkgs.coreutils ];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        ExecStart = pkgs.writeShellScript "aorus-laptop-permissions" ''
          #!/bin/sh
          # Group-writable EC control nodes for the aorus_laptop driver.
          # The driver exposes fan/charge control only through its platform sysfs group,
          # and every writable node there is root:root 0644.
          base=/sys/devices/platform/aorus_laptop

          [ -d "$base" ] || exit 0

          for node in fan_mode fan_custom_speed charge_mode charge_limit gpu_boost fan_curve_index fan_curve_data; do
            if [ -e "$base/$node" ]; then
              chgrp users "$base/$node"
              chmod g+w "$base/$node"
            fi
          done
        '';
      };
    };
  };
}
