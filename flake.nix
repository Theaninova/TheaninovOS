{
  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    matugen = {
      url = "github:InioX/matugen?ref=cf3c74c231e526121bd8e2ce0f1d04702301c342";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nixvim = {
      url = "github:nix-community/nixvim";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nix-flatpak.url = "github:gmodena/nix-flatpak/?ref=latest";
    tidalcycles = {
      url = "github:mitchmindtree/tidalcycles.nix/?ref=0db0918e7a3d3c30ed7a6e81dc9d4e3832870ac4";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    elephant = {
      url = "github:abenz1267/elephant";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    walker = {
      url = "github:abenz1267/walker";
      inputs = {
        elephant.follows = "elephant";
        nixpkgs.follows = "nixpkgs";
      };
    };
  };

  outputs =
    {
      nixpkgs,
      home-manager,
      nixvim,
      matugen,
      nix-flatpak,
      tidalcycles,
      walker,
      ...
    }@inputs:
    let
      inherit (nixpkgs.lib) genAttrs;
      eachSystem = genAttrs [ "x86_64-linux" ];
      legacyPackages =
        config:
        (eachSystem (
          system:
          import nixpkgs {
            inherit system;
            config = config // {
              allowUnfree = true;
              allowUnsupportedSystem = true;
              experimental-features = "nix-command flakes";
              permittedInsecurePackages = [ "pnpm-10.29.2" ];
            };
            overlays = [
              (final: prev: {
                # Injected into every kernel package set, so hosts get the module
                # built for their own `boot.kernelPackages`.
                kernelPackagesExtensions = prev.kernelPackagesExtensions ++ [
                  (finalKernelPackages: _: {
                    aorus-laptop = finalKernelPackages.callPackage ./overlays/aorus-laptop { };
                  })
                ];
                cubyz-bin = prev.callPackage ./overlays/cubyz-bin { };
                # Strata (docs/hybrid-server-plan.md section 4): the engine builds
                # against this exact ROCm env, so lib_dirs / ROCM_PATH / the
                # llama.cpp git pin all arrive from nix - no store hashes in any
                # hand-written config.
                strataRocmRoot = prev.buildEnv {
                  name = "strata-rocm-root";
                  paths = with prev.rocmPackages; [
                    clr
                    hipcc
                    rocblas
                    hipblas
                    hipblaslt
                    hipblas-common
                    hipcub
                    rocprim
                    rocm-runtime
                    rocm-device-libs
                  ];
                  ignoreCollisions = true;
                };
                strata-llamacpp = prev.fetchFromGitHub {
                  owner = "ggml-org";
                  repo = "llama.cpp";
                  rev = "3cf03257f219afbe7334045ff7c6a06ac68c627d";
                  hash = "sha256-SRGoXa+4ACBCB3eaG9XFYhMN1i0FyPEy9Rrer+dFGYI=";
                };
                # Pinned like any other source, not as a flake input: a path input
                # exists only where the checkout lives, so `.#MONSTER` could not be
                # evaluated from aero. The engine builds from tracked sources; the
                # untracked tuning table stays a runtime path, not a build input.
                strata-src = prev.fetchFromGitHub {
                  owner = "Niko1221";
                  repo = "Strata";
                  rev = "c77572806996349b49995e4f98d41b5294d36a21"; # v0.2.15
                  hash = "sha256-ehbQHpljUeclywp0ubGcrGG+xQ35SppRoosVWZLJiDY=";
                };
                strata = prev.callPackage ./overlays/strata {
                  strata-src = final.strata-src;
                  rocmRoot = final.strataRocmRoot;
                  strata-llamacpp = final.strata-llamacpp;
                };
                strata-server = prev.callPackage ./overlays/strata/server.nix {
                  strata-src = final.strata-src;
                };
                captureModel = prev.stdenvNoCC.mkDerivation {
                  pname = "lfm3-gguf";
                  version = "Q4_K_M";
                  src = prev.fetchurl {
                    url = "https://huggingface.co/LiquidAI/LFM3-1.7B-GGUF/resolve/main/LFM3-1.7B-Q4_K_M.gguf";
                    hash = "sha256-N5Ph5uImaRnW4BUociG0EQAXWpjt2rqS4RGu07Bck8Q=";
                  };
                  dontUnpack = true;
                  installPhase = "install -D $src $out/LFM3-1.7B-Q4_K_M.gguf";
                };
                matugen = matugen.packages.${prev.system}.default;
                gccdiag = prev.callPackage ./overlays/gccdiag { };
                gbmonctl = prev.callPackage ./overlays/gbmonctl { };
                cc-plugin-custom-device = prev.callPackage ./overlays/cc-plugin-custom-device { };
                lpc21isp = prev.callPackage ./overlays/lpc21isp { };
                rquickshare = prev.callPackage ./overlays/rquickshare { };
                rastertokpsl-re = prev.callPackage ./overlays/rastertokpsl-re { };
                usb-sniffer = prev.callPackage ./overlays/usb-sniffer { };
                gamma-launcher = prev.callPackage ./overlays/gamma-launcher { };
                meshroom = prev.callPackage ./overlays/meshroom {
                  # renamed/undashed names; the derivation takes identifier-safe args
                  alsaLib = prev.alsa-lib;
                  xcbCursor = prev.libxcb-cursor;
                  xcbImage = prev.libxcb-image;
                  xcbKeysyms = prev.libxcb-keysyms;
                  xcbRenderUtil = prev.libxcb-render-util;
                  xcbWm = prev.libxcb-wm;
                  gdkPixbuf = prev."gdk-pixbuf";
                  rdmaCore = prev.rdma-core;
                };
                vimPlugins = prev.vimPlugins // {
                  strudel-nvim = prev.callPackage ./overlays/strudel-nvim { };
                  vim-tidal = tidalcycles.packages.${prev.system}.vim-tidal;
                };
                wireshark = prev.wireshark.overrideAttrs (
                  finalAttrs: prevAttrs: {
                    postInstall = prevAttrs.postInstall + ''
                      ln -s ${final.usb-sniffer}/bin/usb_sniffer $out/libexec/wireshark/extcap/usb_sniffer
                    '';
                  }
                );
                plymouth = prev.plymouth.overrideAttrs (
                  final: prev: {
                    patches = prev.patches ++ [ ./overlays/plymouth/drm-close-fb.patch ];
                  }
                );
                # shortcut: neovide 0.17.1 src/cargo hashes are duplicated from Skia in nixpkgs (build fails);
                # fixed by NixOS/nixpkgs#583658 — delete this once the nixpkgs input includes 2cc8df229.
                neovide = prev.neovide.overrideAttrs (
                  finalAttrs: prevAttrs: {
                    src = prev.fetchFromGitHub {
                      owner = "neovide";
                      repo = "neovide";
                      tag = finalAttrs.version;
                      hash = "sha256-trl/YctM/E9vIXeJfwBEZLfNK7LS5fEaWthTbeg7Ba0=";
                    };
                    cargoHash = "sha256-WS44afUizU6qhXQY77TayNRvlUoS6GrBZ/uaXk+gjU0=";
                  }
                );
              })
            ];
          }
        ));

      mkHost =
        {
          hostname,
          username,
          system,
          config ? { },
        }:
        nixpkgs.lib.nixosSystem rec {
          pkgs = (legacyPackages config).${system};
          modules = [
            ./modules/nixos
            ./hosts/${hostname}
            home-manager.nixosModules.home-manager
            nix-flatpak.nixosModules.nix-flatpak
            {
              _module.args =
                let
                  patchDesktop =
                    pkg: appName: from: to:
                    pkgs.lib.hiPrio (
                      pkgs.runCommand "$patched-desktop-entry-for-${appName}" { } ''
                        ${pkgs.coreutils}/bin/mkdir -p $out/share/applications
                        ${pkgs.gnused}/bin/sed 's#${from}#${to}#g' < ${pkg}/share/applications/${appName}.desktop > $out/share/applications/${appName}.desktop
                      ''
                    );
                  GPUOffloadApp = pkg: desktopName: patchDesktop pkg desktopName "^Exec=" "Exec=nvidia-offload ";
                  gpu-offload =
                    config: pkg: desktopName:
                    if config.hardware.nvidia.prime.offload.enable then GPUOffloadApp pkg desktopName else pkg;
                in
                {
                  inherit username hostname gpu-offload;
                };
              nix = {
                nixPath = [ "nixpkgs=${inputs.nixpkgs}" ];
                settings = {
                  auto-optimise-store = true;
                  experimental-features = [
                    "nix-command"
                    "flakes"
                  ];
                };
                gc = {
                  automatic = true;
                  randomizedDelaySec = "14m";
                  options = "--deleteOlderThan 10d";
                };
              };
              networking.hostName = hostname;
              services.flatpak.enable = true;
              home-manager = {
                useGlobalPkgs = true;
                useUserPackages = true;
                extraSpecialArgs = {
                  inherit username hostname inputs;
                };
                sharedModules = [
                  ./overlays/matugen/hm-module.nix
                  nix-flatpak.homeManagerModules.nix-flatpak
                  nixvim.homeModules.nixvim
                  ./modules/home-manager/modules/nixvim
                  walker.homeManagerModules.default
                ];
                users.${username} = {
                  nix.gc = {
                    automatic = true;
                    randomizedDelaySec = "14m";
                    options = "--deleteOlderThan 10d";
                  };
                  imports = [
                    ./modules/home-manager
                    ./hosts/${hostname}/home.nix
                  ];
                };
              };
            }
          ];
          specialArgs = inputs;
        };
    in
    {
      nixosConfigurations = {
        MONSTER = mkHost {
          hostname = "MONSTER";
          username = "theaninova";
          system = "x86_64-linux";
          config.rocmSupport = true;
        };
        aero = mkHost {
          hostname = "aero";
          username = "theaninova";
          system = "x86_64-linux";
        };
        shark = mkHost {
          hostname = "shark";
          username = "luci";
          system = "x86_64-linux";
        };
      };

      nixosModules.theaninovos = import ./modules/nixos;

      # the overlay'd package set, exposed for nix build of individual packages
      # (hosts already get the same set through mkHost's legacyPackages)
      legacyPackages = legacyPackages { };
    };
}
