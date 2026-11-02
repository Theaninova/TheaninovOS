{
  config,
  lib,
  pkgs,
  username,
  ...
}:

let
  cfg = config.services.strata;

  strataJson = pkgs.writeText "strata-server.json" (
    builtins.toJSON {
      exe = "${cfg.package}/bin/strata";
      args = [
        "--pack"
        cfg.packPath
        "--native"
        cfg.modelPath
        "--ple-gguf"
        cfg.modelPath
        "--expert-profile"
        cfg.expertProfile
        "--expert-cache"
        "auto"
        "--prefill"
        "auto:32768"
        "--adapt-every"
        "1"
        "--spec"
        "4"
        "--mtp"
        cfg.mtpPath
        "--max-context"
        "262144"
        "--kv"
        "fp16"
        "--kv-resident"
        "32768"
        "--pool-workers"
        "15"
        "--vram-reserve-mib"
        cfg.vramReserveMib
        "--vision"
        "--pcie-frac"
        "0.75"
        "--spec-min-p"
        "0.70"
      ];
      sampling = {
        temperature = 1.0;
        top_p = 0.95;
        top_k = 20;
        min_p = 0.0;
        repetition_penalty = 1.0;
        presence_penalty = 0.0;
      };
      fit_max_tokens = true;
      repeat_stop_tokens = 1024;
      cwd = cfg.workDir;
      tokenizer = cfg.tokenizerPath;
      model_name = cfg.modelName;
      log = "/var/lib/strata/engine.log";
      lib_dirs = [ "${pkgs.strataRocmRoot}/lib" ];
      port = 8080;
      backend = "hip";
      vision = {
        exe = cfg.visionExe;
        mmproj = cfg.visionMmproj;
        model = cfg.modelPath;
        gpu = false;
        max_tokens = 300;
        threads = 16;
      };
    }
  );

  # the runtime env set the locally-built engine runs with (devShell exports +
  # the run script's four); STRATA_ROCBLAS_TUNING is the repo-relative tuning
  # table, given absolute here because the service cwd is the repo dir
  runtimeEnv = [
    "STRATA_ENABLE_HIP=ON"
    "STRATA_Q6K_EXPERTS=ON"
    "STRATA_MMQ_KQUANTS=ON"
    "STRATA_HIP_PROMPT_F16=1"
    "STRATA_SH_STREAM=1"
    "STRATA_ROUTE_TAIL_SKIP=7"
    "STRATA_PREFILL_CPU_SHARE=auto"
    "STRATA_HIP_ADAPT_KERNEL_COPY=1"
    "STRATA_PREFILL_EQUAL=1"
    "STRATA_VRAM_CLOCK_WATCH=0"
    "STRATA_ROCBLAS_TUNING=${cfg.tuningTable}"
    "STRATA_PREFILL_MMQ=1"
    "STRATA_DENSE_MMQ=1"
    "STRATA_PREFILL_RING=96"
    "STRATA_IO_THREADS=32"
    "ROCM_PATH=${pkgs.strataRocmRoot}"
    "HIP_PATH=${pkgs.strataRocmRoot}"
    "PYTHONUNBUFFERED=1"
  ];

  healthWatch = pkgs.writeShellScript "strata-watch" ''
    # 3 consecutive /health failures (engine wedged, server serving 503s) ->
    # reboot; a clean manual stop never arms this.
    systemctl=${config.systemd.package}/bin/systemctl
    counter=/run/strata-watch-count
    if ! "$systemctl" is-active --quiet strata.service; then
      rm -f "$counter"
      exit 0
    fi
    if ${pkgs.lib.getExe pkgs.curl} -sf --max-time 10 "http://127.0.0.1:${toString cfg.port}/health" >/dev/null; then
      rm -f "$counter"
      exit 0
    fi
    n=$(cat "$counter" 2>/dev/null || echo 0)
    n=$((n + 1))
    if [ "$n" -ge 3 ]; then
      exec "$systemctl" reboot "strata health watchdog: 3 failed /health probes"
    fi
    echo "$n" >"$counter"
  '';
in
{
  options.services.strata = {
    enable = lib.mkEnableOption "Strata inference server";

    enableAtBoot = lib.mkEnableOption ''
      start Strata at boot (wantedBy default.target).
      Keep off until the headless default target is in place
      (docs/hybrid-server-plan.md section 5); flip together with the mode switch.
    '';

    package = lib.mkPackageOption pkgs "strata" { };

    user = lib.mkOption {
      type = lib.types.str;
      default = username;
      description = "User the engine runs as (needs the GPU groups).";
    };

    port = lib.mkOption {
      type = lib.types.port;
      default = 8095;
    };

    vramReserveMib = lib.mkOption {
      type = lib.types.ints.unsigned;
      default = 0;
      description = "VRAM left free for the desktop; 0 hands the card to the model.";
    };

    workDir = lib.mkOption {
      type = lib.types.str;
      default = "/home/${username}/Projects/Strata";
      description = "Engine cwd (expert cache, session saves land here).";
    };

    packPath = lib.mkOption {
      type = lib.types.str;
      default = "/home/${username}/Projects/Strata-data/packs/swift-iq3_xxs";
    };

    modelPath = lib.mkOption {
      type = lib.types.str;
      default =
        "/home/${username}/Projects/Strata-data/models/swift-IQ3_XXS/"
        + "Swift-Qwen3.8-Flash-Next-GSQ-RCO-IQ3_XXS-00001-of-00002.gguf";
      description = "Sharded GGUF: the first shard is the path the engine takes.";
    };

    mtpPath = lib.mkOption {
      type = lib.types.str;
      default = "/home/${username}/Projects/Strata-data/mtp/rt";
    };

    tokenizerPath = lib.mkOption {
      type = lib.types.str;
      default = "/home/${username}/Projects/Strata-data/packs/swift-iq3_xxs/tokenizer";
    };

    visionExe = lib.mkOption {
      type = lib.types.str;
      default = "/home/${username}/Projects/Strata/engine/strata-vision";
      description = ''
        CPU vision encoder; the repo ships no build target for it
        (docs/hybrid-server-plan.md section 4: vision build is out of scope),
        so this stays a plain path until it gains a packaging.
      '';
    };

    visionMmproj = lib.mkOption {
      type = lib.types.str;
      default = "/home/${username}/Projects/Strata-data/models/mmproj-Qwen3.8-Flash-Next-BF16.gguf";
    };

    expertProfile = lib.mkOption {
      type = lib.types.str;
      default = "${cfg.package}/share/strata-data/expert-profile.bin";
    };

    tuningTable = lib.mkOption {
      type = lib.types.str;
      default = "/home/${username}/Projects/Strata/table.txt";
      description = "rocBLAS tuning table from tune-rocblas.sh (generated, not tracked).";
    };

    modelName = lib.mkOption {
      type = lib.types.str;
      default = "swift-1.5-iq3_xxs";
    };

    apiKeysFile = lib.mkOption {
      type = lib.types.str;
      default = "/etc/strata-api.key";
      description = ''
        File holding STRATA_API_KEY=<key> (0600, root-owned), created by hand.
        Keyed requests skip the DNS-rebinding host check; the file stays out of
        the nix store and out of git. "-" prefix on the unit's EnvironmentFile:
        a missing file never fails the unit.
      '';
    };

    restartOnCrash = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "FailureAction=reboot: the machine reboots when the server process dies.";
    };
  };

  config = lib.mkIf cfg.enable {
    systemd.services.strata = {
      description = "Strata inference server";
      after = [ "network-online.target" ];
      wants = [ "network-online.target" ];
      # default.target == the boot target: wanted on the AI boot, never wanted
      # on a desktop boot (graphical), so no model load races the Hyprland GPU.
      # enableAtBoot is the flip point (docs/hybrid-server-plan.md section 5).
      wantedBy = lib.mkIf cfg.enableAtBoot [ "default.target" ];
      # desktop mode never runs Strata: starting graphical stops it (mid-session
      # `systemctl isolate graphical.target` included)
      conflicts = [ "graphical.target" ];
      serviceConfig = {
        Type = "simple";
        User = cfg.user;
        WorkingDirectory = cfg.workDir;
        ExecStart = "${pkgs.strata-server}/bin/strata-server --engine strata --config ${strataJson} --port ${toString cfg.port}";
        Environment = runtimeEnv;
        EnvironmentFile = "-" + cfg.apiKeysFile;
        StateDirectory = "strata";
        SupplementaryGroups = [
          "render"
          "video"
        ];
        # matches localai's pam memlock rule; the expert arena needs locked pages
        LimitMEMLOCK = "infinity";
        Restart = "no";
        FailureAction = lib.mkIf cfg.restartOnCrash "reboot";
        TimeoutStopSec = 30;
      };
    };

    systemd.services.strata-watch = {
      description = "Strata health watchdog (reboots after 3 failed /health probes)";
      serviceConfig = {
        Type = "oneshot";
        ExecStart = healthWatch;
      };
    };

    systemd.timers.strata-watch = {
      description = "Strata health probe timer";
      wantedBy = [ "multi-user.target" ];
      timerConfig = {
        OnBootSec = "60s";
        OnUnitActiveSec = "30s";
        Unit = "strata-watch.service";
      };
    };

    environment.systemPackages = [ pkgs.strata ];
  };
}
