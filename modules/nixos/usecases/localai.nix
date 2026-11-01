{
  config,
  lib,
  pkgs,
  username,
  ...
}:

with lib;

let
  cfg = config.usecases.localai;

in
{
  options.usecases.localai = {
    enable = mkEnableOption "Enable local LLM services";
  };

  config = mkIf cfg.enable {
    home-manager.users.${username}.home = {
      packages = with pkgs; [
        opencode
      ];
    };
    systemd.services.llama-cpp.serviceConfig.Environment = [
      "HSA_OVERRIDE_GFX_VERSION=10.3.0"
      "HIP_VISIBLE_DEVICES=0"
      "ROC_ENABLE_PRE_VEGA=1"
    ];
    security.rtkit.enable = true;
    security.pam.loginLimits = [
      {
        domain = "*";
        item = "memlock";
        type = "-";
        value = "unlimited";
      }
    ];
  };
}
