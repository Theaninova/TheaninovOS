# TheaninovOS

Personal NixOS flake monorepo: system + home-manager config for three hosts (MONSTER, aero, shark).

## Layout

- `flake.nix` — defines `nixosConfigurations` via `mkHost { hostname, username, system, config }`, which composes `./modules/nixos` + `./hosts/<hostname>` + home-manager + nix-flatpak. shark's user is `luci` (hence the `deploy-luci*` scripts).
- `hosts/<hostname>/` — `default.nix` (system config), `home.nix` (host-specific user config), `hardware-configuration.nix` (generated per machine by `nixos-generate-config`; don't hand-edit).
- `modules/nixos/` — shared presets, all imported by `modules/nixos/default.nix`. Hosts enable them through custom option namespaces: `usecases.*`, `shell.components.*`, `desktops.*`, `boot.*`, `services.*`. Each preset defines `options.<ns>.<name>.enable` + a `mkIf cfg.enable` config block — see `modules/nixos/README.md`.
- `modules/home-manager/` — shared user config, injected via `home-manager.users.<username>` in `flake.nix`; nixvim/matugen/walker arrive through `sharedModules`.
- `overlays/<name>/` — custom packages wired in the inline overlay in `flake.nix` via `prev.callPackage`; nixpkgs patches (plymouth, wireshark, llama-cpp) are applied there with `overrideAttrs`.

## Commands

- Rebuild this machine: `sudo nixos-rebuild switch --flake .#MONSTER` (attr name = `hosts/` dir name; `./rebuild.sh` = same for the current host with `nom` json logging).
- Remote hosts: `./deploy-aero-now.sh` → `root@192.168.0.48` (`#aero`), `./deploy-luci-now.sh` → `root@192.168.0.51` (`#shark`). `deploy-luci.sh` is `nixos-rebuild boot` only — stages the config, activates on next boot (use for risky changes).
- Verify a config change without building: `nixos-rebuild dry-build --flake .#<host>` (full evaluation, no build).
- Updating inputs: `nix flake update` (rewrites `flake.lock`).
- Home config is applied by `nixos-rebuild` (home-manager runs as a NixOS module here). The README's `home-manager switch --flake ~/.config/home-manager` refers to a separate home-manager repo; this repo's home config lives in `modules/home-manager/` + `hosts/*/home.nix`.

## Gotchas

- **Flakes only see git-tracked files.** `git add` every new `.nix` file before rebuilding, even for a quick check (README: "Make sure new files are added to git"). An untracked module fails silently.
- `deploy-luci.sh` / `deploy-luci-now.sh` are gitignored on purpose (private LAN IPs). Don't commit new IP-bearing scripts.
- `flake.nix` pins a second nixpkgs (`llama-cpp-3-nixpkgs`) just for the `llama-cpp-codacus` overlay; don't "fix" it by switching to the main nixpkgs.
- The `config` argument of `mkHost` is merged into the pkgs config (MONSTER sets `config.rocmSupport = true`, consumed by the inline overlay). `allowUnfree` and `permittedInsecurePackages = [ "pnpm-10.29.2" ]` are already set in `legacyPackages`.
- NixOS modules receive specialArgs `username`, `hostname`, and `gpu-offload` (nvidia PRIME desktop-entry patcher) — module function args, not imports.
- If Cachix is down, nix still crashes; rebuild with `--option build-use-substitutes false` (README).
- No CI, no tests, no formatter config. Match the surrounding nixfmt-style formatting; commit messages follow the repo's `feat: ...` style.
