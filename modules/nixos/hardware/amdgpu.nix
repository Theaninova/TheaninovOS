{
  pkgs,
  lib,
  config,
  ...
}:
with lib;

let
  cfg = config.hardware.amdgpu.preset.default;
in
{
  options.hardware.amdgpu.preset.default = {
    enable = mkEnableOption "Enable ADM GPU driver support with some sane defaults";
  };

  config = mkIf cfg.enable {
    hardware.graphics = {
      enable = true;
      enable32Bit = true;
      extraPackages = with pkgs; [ rocmPackages.clr.icd ];
    };

    systemd.tmpfiles.rules =
      let
        rocmEnv = pkgs.symlinkJoin {
          name = "rocm-combined";
          paths = with pkgs.rocmPackages; [
            rocblas
            hipblas
            clr
          ];
        };
      in
      [
        "L+    /opt/rocm   -    -    -     -    ${rocmEnv}"
      ];

    boot = {
      # https://docs.kernel.org/gpu/amdgpu/module-parameters.html
      # kernelParams = [ "amdgpu.ppfeaturemask=0xffffffff" ];
      # https://github.com/hyprwm/Hyprland/issues/16287#issuecomment-5839449398
      # The format can be [Non-Compute] or [GFX,Compute,SDMA,Video]
      kernelParams = [
        "amdgpu.lockup_timeout=60000"
        "amdgpu.gpu_recovery=1"
      ];
      initrd.kernelModules = [ "amdgpu" ];
    };

    services.lact.enable = true;
    hardware.amdgpu.overdrive.enable = true;

    environment.systemPackages = with pkgs; [
      amdgpu_top
      mesa-demos
      libva-utils
      vulkan-tools
      clinfo
    ];
  };
}
