{
  config,
  lib,
  pkgs,
  username,
  ...
}:

let
  cfg = config.services.captureLlama;
in
{
  options.services.captureLlama = {
    enable = lib.mkEnableOption "llama.cpp server for opencode-mem auto-capture";

    package = lib.mkPackageOption pkgs "llama-cpp-cuda" { };

    modelPath = lib.mkOption {
      type = lib.types.str;
      default = "${pkgs.captureModel}/Qwen3-4B-Instruct-2507-Q4_K_M.gguf";
      description = "GGUF the capture model serves.";
    };

    alias = lib.mkOption {
      type = lib.types.str;
      default = "qwen3-4b-instruct";
      description = "Model id the OpenAI endpoint advertises; opencode-mem pins this.";
    };

    port = lib.mkOption {
      type = lib.types.port;
      default = 8081;
      description = "Loopback OpenAI-compatible port. Kept off 8080 (llama.cpp default) and 8095 (Strata).";
    };
  };

  config = lib.mkIf cfg.enable {
    systemd.services.capture-llama = {
      description = "Local small model for opencode-mem background auto-capture";
      after = [ "network-online.target" ];
      wants = [ "network-online.target" ];
      wantedBy = [ "default.target" ];
      serviceConfig = {
        Type = "simple";
        User = username;
        # Loopback only: opencode-mem on aero reaches it over 127.0.0.1, never the LAN.
        # Faithful-summary sampling (low temp, not Qwen's 0.7 chat default); presence_penalty
        # curbs repetition. ctx must exceed opencode-mem's autoCaptureMaxContextBytes window.
        ExecStart = ''
          ${cfg.package}/bin/llama-server \
            --model ${cfg.modelPath} \
            --host 127.0.0.1 --port ${toString cfg.port} \
            --alias ${cfg.alias} \
            --jinja -ngl 99 --flash-attn \
            --ctx-size 16384 \
            --temp 0.3 --top-k 20 --top-p 0.8 --min-p 0.0 --presence-penalty 1.0
        '';
        Restart = "always";
        RestartSec = 5;
        SupplementaryGroups = [
          "video"
          "render"
        ];
      };
    };
  };
}
