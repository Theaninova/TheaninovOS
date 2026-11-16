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
        "/home/theaninova/Projects/Strata-data/packs/unsloth-ud-iq2_xs"
        "--native"
        "/home/theaninova/Projects/Strata-data/models/unsloth-UD-IQ2_XS/Qwen3.8-Flash-Next-UD-IQ2_XS-00001-of-00003.gguf"
        "--expert-profile"
        "/home/theaninova/Projects/Strata/data/expert-profile.bin"
        "--expert-cache"
        "auto"
        /*
          # parking: conversations kept in host RAM, so an agent that comes back
          # to a parked history reuses it instead of reading it again.
          # min-tokens keeps a short side request (session title, summary) from
          # evicting a long agent history; spread keeps a checkpoint near the
          # point where a client rewrote its history, not only at the system prompt
          "--conversation-cache-slots"
          (toString cfg.cacheSlots)
          "--conversation-cache-mib"
          (toString cfg.cacheMib)
          "--conversation-cache-min-tokens"
          "2048"
          "--prompt-cache-spread"
        */
        "--prefill"
        "auto:32768"
        "--adapt-every"
        "1"
        "--spec"
        "4"
        "--mtp"
        "/home/theaninova/Projects/Strata-data/mtp/rt"
        "--max-context"
        "262144"
        "--kv"
        "int8"
        "--kv-resident"
        "32768"
        "--pool-workers"
        "15"
        "--vram-reserve-mib"
        "0"
        "--vision"
        "--pcie-frac"
        "0.75"
        "--spec-min-p"
        "0.70"
      ]
      # a slot decodes one token per window by default; with MTP active each slot
      # also verifies one proposal, which costs VRAM for the slot's draft state
      ++ lib.optionals (cfg.parallel > 1) [ "--batch-mtp" ];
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
      # server.py binds 127.0.0.1 when the config names no host: aero reaches
      # the API over the LAN, so the bind address is part of the generated config
      host = "0.0.0.0";
      port = cfg.port;
      # server.py turns this into the engine's --batch N: N conversations open in
      # batch slots, decoding together; a finished slot keeps its conversation
      parallel = cfg.parallel;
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

    parallel = lib.mkOption {
      type = lib.types.ints.unsigned;
      default = 1;
      description = ''
        Requests decoding together (config "parallel" -> engine --batch N). 1: one at a
        time. Each slot is a conversation cache: a finished slot keeps its prompt, answer
        and last-turn checkpoint, so that conversation's next turn copies its state back
        (50-60 ms) instead of reading the history again. Slots take VRAM the expert cache
        would otherwise hold, and on a model whose experts run mostly on the CPU each
        request loses speed (the gain is that nobody waits for a whole answer).
      '';
    };

    cacheSlots = lib.mkOption {
      type = lib.types.ints.unsigned;
      default = 2;
      description = "Conversations the engine parks in host RAM (--conversation-cache-slots).";
    };

    cacheMib = lib.mkOption {
      type = lib.types.ints.unsigned;
      default = 4096;
      description = ''
        Parking budget in MiB (--conversation-cache-mib). The engine's own default is 40%
        of the RAM free above its floor, capped at 8192; naming it here makes the number
        the flake's, not a value the engine picks at load. 0 turns parking off.
      '';
    };

    workDir = lib.mkOption {
      type = lib.types.str;
      default = "/home/${username}/Projects/Strata";
      description = "Engine cwd (expert cache, session saves land here).";
    };

    packPath = lib.mkOption {
      type = lib.types.str;
      default = "/home/${username}/Projects/Strata-data/packs/unsloth-ud-iq2_xs";
    };

    modelPath = lib.mkOption {
      type = lib.types.str;
      default =
        "/home/${username}/Projects/Strata-data/models/unsloth-UD-IQ2_XS/"
        + "Qwen3.8-Flash-Next-UD-IQ2_XS-00001-of-00003.gguf";
      description = "Sharded GGUF: the first shard is the path the engine takes.";
    };

    mtpPath = lib.mkOption {
      type = lib.types.str;
      default = "/home/${username}/Projects/Strata-data/mtp/rt";
    };

    tokenizerPath = lib.mkOption {
      type = lib.types.str;
      default = "/home/${username}/Projects/Strata-data/packs/unsloth-ud-iq2_xs/tokenizer";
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
      default = "unsloth-UD-IQ2_XS";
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
    networking.firewall.allowedTCPPorts = [ cfg.port ];

    systemd.services.strata = {
      description = "Strata inference server";
      after = [ "network-online.target" ];
      wants = [ "network-online.target" ];
      # default.target == the boot target: wanted on the AI boot, never wanted
      # on a desktop boot (graphical), so no model load races the Hyprland GPU.
      # enableAtBoot is the flip point (docs/hybrid-server-plan.md section 5).
      wantedBy = lib.mkIf cfg.enableAtBoot [ "default.target" ];
      # desktop mode never runs Strata: starting graphical stops it (mid-session
      # `systemctl isolate graphical.target` included). Armed with enableAtBoot:
      # while Strata is a manual service a test start must not close the session
      conflicts = lib.mkIf cfg.enableAtBoot [ "graphical.target" ];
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
        # reboot-on-crash is the headless server's semantics (plan §4); a manual
        # test start on a desktop must not reboot the machine when the unit fails
        FailureAction = lib.mkIf (cfg.restartOnCrash && cfg.enableAtBoot) "reboot";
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
      # the headless server's watchdog: armed with enableAtBoot, so a manual
      # test start on a desktop never reboots the machine
      wantedBy = lib.mkIf cfg.enableAtBoot [ "multi-user.target" ];
      timerConfig = {
        OnBootSec = "60s";
        OnUnitActiveSec = "30s";
        Unit = "strata-watch.service";
      };
    };

    environment.systemPackages = [ pkgs.strata ];
  };
}
