# MONSTER hybrid server + aero unification — execution plan

Decided with the agent on 2026-11-01. Implementation runs from **aero** (laptop) —
nothing below ships until then. Phases are ordered; each one lands as its own commit.
Nothing here deletes data on any host.

## 0. Agreed shape

- MONSTER = headless Strata inference server by default; Hyprland desktop on demand;
  Strata never runs in desktop mode; any strata crash reboots the machine.
- aero = primary working machine (opencode provider points at MONSTER's GPU).
  MONSTER keeps its tree as a **backup** — the data move is a one-time push, not a sync.
- Bulk access from aero when on the LAN = sshfs over ssh keys (no NFS, no WireGuard,
  no automount — MONSTER is not guaranteed online).
- Secrets (ssh keys, strata API key, opencode auth.json) stay plain files:
  hand-copied, never in the nix store, never in git.

## 1. One-time data push (no system change; run first)

`./push-to-aero.sh` (repo root, shellcheck-clean). Run from MONSTER as a human —
ssh auth needs the security key touched; the agent is blocked from private keys.
Default target `theaninova@192.168.0.48`; `AERO=root@192.168.0.48 ./push-to-aero.sh`
works too (rsync preserves uid 1000 both sides).

- Copy: `wmmt-decomp` **full** (incl. `original/`, `corpus/`), CCOS, dotio, every
  other code project, `~/Documents` minus `PS4_Dump/` + `2weistein/`,
  `~/.config/opencode` (minus `node_modules/`), `~/.opencode-mem/`,
  `~/.local/share/opencode/auth.json`, `~/.ssh/` (`--ignore-existing` — aero keeps
  its own keys).
- Skip (stay on MONSTER): Strata, Strata-data, `export/` (old projects), proxima,
  narwal, typst, esp32-arduino-lib-builder, CCOS-legacy, CCIO, minimal-usb,
  nixpkgs, godot, arduino-esp32, ghidra, firmware_backup, shadPS4, CCOS2, CCOS2a,
  ccos-rs, CCS, ccs.
- Mechanical excludes (machine-bound, not deletions): `.venv/` (store-pinned
  python), `node_modules/`, `result`.

## 2. sshfs access on aero (home-manager only)

`hosts/aero/home.nix`:

- `home.packages = [ pkgs.sshfs ]` + two `writeShellApplication`s:
  - `monster-mount`: `sshfs theaninova@192.168.0.84:/home/theaninova ~/monster -o reconnect,ServerAliveInterval=15,ServerAliveCountMax=3`
  - `monster-umount`: `fusermount -u ~/monster`
- ssh `Host monster`: `IdentityFile ~/.ssh/id_ed25519` (plain key — automounts and
  scripted access never touch `id_ed25519_sk`; that stays interactive-only).
- rw, no automount, no server-side change (sshd already runs for the deploy scripts).
  Single-threaded by design: ad hoc reads of dumps/asm, not bulk IO.

## 3. opencode as a home-manager module (shared config)

New `modules/home-manager/programs/opencode.nix`:

- `xdg.configFile` for `opencode.jsonc`, `tui.jsonc`, `opencode-mem.jsonc`,
  `AGENTS.md`, `memory/*.md` (global persona blocks) — source of truth moves into
  the flake; hand-maintained files get replaced after the first module rebuild.
- Provider `baseURL` keyed on the `hostname` specialArg: MONSTER
  `http://127.0.0.1:8095/v1`, aero `http://192.168.0.84:8095/v1`.
- Per-host, never shared: `~/.local/share/opencode/` (auth.json, opencode.db —
  session history is machine-local), `node_modules/` (opencode installs plugins per
  host), `~/.opencode-mem/` vector store (one-shot from §1; plugin version must
  match on aero).

## 4. Strata service (MONSTER), installed DISABLED

New `modules/nixos/services/strata.nix` behind `usecases.strata.enable`; enable the
usecase in `hosts/MONSTER/default.nix` **without** WantedBy until phase 6 flips it
(booting Strata under `graphical.target` today would load the 139 G model on every
desktop boot and get killed by the conflict — churn).

`strata.service`:

- `ExecStart = run-swift-iq3_xxs-headless.sh` — copy of the current script, same
  four STRATA exports, `--config strata-swift-iq3_xxs-headless.json` (copy of
  `strata-swift-iq3_xxs.json` with `--vram-reserve-mib` **0**).
- Environment = the devShell **runtime** set the engine runs with today
  (`STRATA_Q6K_EXPERTS`, `STRATA_MMQ_KQUANTS`, `STRATA_HIP_PROMPT_F16`,
  `STRATA_SH_STREAM`, `STRATA_ROUTE_TAIL_SKIP=7`, `STRATA_PREFILL_CPU_SHARE=auto`,
  `STRATA_HIP_ADAPT_KERNEL_COPY`, `STRATA_PREFILL_EQUAL`, `STRATA_ROCBLAS_TUNING=table.txt`,
  `STRATA_VRAM_CLOCK_WATCH=0`, `ROCM_PATH`, `HIP_PATH`): build them from
  `pkgs.rocmPackages` in the module — **no store hashes in nix files**. The same
  rule for the headless json's `lib_dirs`: generate from pkgs at eval (the current
  json pins `/nix/store/62l21bzixl9bfb2i1rrnq23p95yfwhfw-rocm-root/lib`, which
  dies on the next `nix flake update`).
- `User=theaninova`, `SupplementaryGroups=[render video]`, `LimitMEMLOCK=infinity`
  (matches localai's pam memlock), `WorkingDirectory=~/Projects/Strata`.
- API key: `EnvironmentFile=/etc/strata-api.key` (`STRATA_API_KEY=...`), created
  once by hand (`openssl rand -hex 16`), 0600 root — not in the json (Strata has
  pushable GitHub remotes), not in the unit (`Environment=` lands in the store).
- `Restart=no`, `FailureAction=reboot` — server.py process death reboots the
  machine; `systemctl stop` is clean and never reboots.
- `Conflicts=graphical.target` — desktop boot / `isolate` stops Strata automatically;
  manual sh-script start in desktop mode stays possible.
- Health watchdog (engine dies while server.py keeps serving 503 forever —
  `serve/server.py` `restart()` retries 3x): `strata-watch.service` + `.timer`
  every 30 s; exits 0 when `systemctl is-active strata` is false (manual stop
  never arms it); `curl -sf 127.0.0.1:8095/health` success resets a `/run/strata-watch`
  counter, 3 consecutive failures → `systemctl reboot` (~90 s tolerance for a
  wedged HTTP thread — accepted).

## 5. Mode switch (the parked item) — implement last

Mechanisms verified in the pinned nixpkgs (26.11): the boot target is
`systemd.defaultUnit` (`nixos/modules/system/boot/systemd.nix:426`, default
`multi-user.target`), and the units builder links it in
(`nixos/lib/systemd-lib.nix`, `ln -s ${cfg.defaultUnit} $out/default.target`) —
so `/etc/systemd/system/default.target` is **generated by the flake**, not mutable
state. `systemctl set-default` fails here by design
(`Failed to set default target: Refusing to operate on linked unit file
multi-user.target`): `/etc/systemd/system` is a symlink to
`/etc/static/systemd/system`, i.e. into the read-only closure, and systemd 262
refuses state changes on those unit files. There is no `boot.specConfig`,
`extraBootSpecs` or `systemd.defaultTarget`. The greetd unit is
`wantedBy = [ "graphical.target" ]`, so a headless boot never starts greetd, uwsm
or Hyprland.

- Headless default, in the flake: `systemd.defaultUnit = lib.mkForce
  "multi-user.target"` in `hosts/MONSTER/default.nix` — `mkForce` because the
  greetd module assigns `graphical.target` there (plain assignment, priority
  below `mkForce`). Verified by building the units derivation:
  `default.target -> multi-user.target`, `default.target.wants/` contains
  `strata.service`, and `greetd.service` sits only in `graphical.target.wants`.
  `strata.enableAtBoot = true` ships in the same commit: `wantedBy default.target`
  + `Conflicts=graphical.target` + `FailureAction=reboot` + the `strata-watch`
  timer, all gated on that one option.
- No desktop **boot entry**. The idea above (`extraEntries` with
  `/kernels/org.nixos.nixos-<label>/Image`) is not expressible in the pinned
  nixpkgs: systemd-boot writes kernels and initrds into `EFI/nixos/` as
  `<store-dir>-<file>.efi` and `<hash>-initrd.efi` — the initrd name is a hash of
  its content, so it changes at every rebuild and a hand-written stanza points at
  a file that no longer exists. `boot.specConfig` / `bootLoaderParams` /
  `systemd.defaultTarget` are confirmed absent (grep of the pinned source), so
  there is no supported way to add boot parameters per menu entry. `boot.loader.timeout`
  stays `0`. Desktop on demand = `isolate` below, which needs no reboot.
- Live switch from ssh (no reboot): `systemctl isolate graphical.target` —
  greetd autologin + Hyprland come up, Strata stops via the conflict. Return:
  exit Hyprland, then `systemctl isolate multi-user.target` **and
  `systemctl start strata`** (`wantedBy default.target` pulls the unit in at
  boot only; an isolate back does not start it).
- Verify: boot → headless + strata + `/health` 200 from aero; isolate → greetd
  login works and strata is inactive; desktop GPU free (`rocm-smi` shows no strata).

## 6. Known costs / accepted risks

- Watchdog reboots on a wedged HTTP thread even when the engine is healthy —
  that is the agreed "any crash = reboot" semantics.
- `/etc/strata-api.key` + `/etc/nixos`-era files are outside the flake; keep §4's
  EnvironmentFile path hand-made, module only references it.
- sshfs single-threaded; bulk IO needs MONSTER.
- opencode-mem vector store portable only while the plugin version matches on
  aero; reinstalling a different version re-indexes.
- `~/.opencode-mem` + `auth.json` + `~/.ssh` land on aero in §1 — three secrets on
  the laptop from day one; disk encryption assumed.
- `/etc/nixos/configuration.nix` (2024) is stale cruft; live system = this flake
  (`/run/current-system` = `nixos-system-MONSTER-26.11.20261030`). Do not edit it.
