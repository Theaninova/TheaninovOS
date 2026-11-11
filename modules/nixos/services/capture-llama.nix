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
      default = "${pkgs.captureModel}/LFM3-1.7B-Q4_K_M.gguf";
      description = "GGUF the capture model serves.";
    };

    alias = lib.mkOption {
      type = lib.types.str;
      default = "lfm3";
      description = "Model id the OpenAI endpoint advertises; opencode-mem pins this.";
    };

    port = lib.mkOption {
      type = lib.types.port;
      default = 8081;
      description = "Loopback OpenAI-compatible port. Kept off 8080 (llama.cpp default) and 8095 (Strata).";
    };
  };

  config = lib.mkIf cfg.enable {
    services.llama-cpp = {
      enable = true;
      package = pkgs.llama-cpp-cuda;
      settings = {
        host = "127.0.0.1";
        port = cfg.port;
        models-max = 1;
        sleep-idle-seconds = 30;
        models-preset = pkgs.writeText "presets.ini" (
          pkgs.lib.generators.toINI { } {
            ${cfg.alias} = {
              model = cfg.modelPath;
              parallel = 2;
              jinja = true;
              n-gpu-layers = 99;
              flash-attn = "on";
              cache-type-k = "q8_0";
              cache-type-v = "q8_0";
              ctx-size = 262144;
              temp = 0.1;
              top-k = 50;
              repeat-penalty = 1.1;
            };
          }
        );
      };
    };
  };
}
