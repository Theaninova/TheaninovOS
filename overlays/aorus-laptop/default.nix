{
  lib,
  stdenv,
  fetchFromGitHub,
  kernel,
  kernelModuleMakeFlags,
}:
stdenv.mkDerivation (finalAttrs: {
  pname = "aorus-laptop";
  # Pinned to master: the driver only tags releases occasionally (0.2.0, Jul 2026)
  # and the fixes for recent kernels land on master in between.
  version = "0.2.0-unstable-2026-08-26";

  src = fetchFromGitHub {
    owner = "tangalbert919";
    repo = "gigabyte-laptop-wmi";
    rev = "4b817ea9989d99211cde1f74364b70e57471266a";
    hash = "sha256-SAyE4Gper9fi01KQ9VBeBLNMG0BWNX7NQXseNSos4ck=";
  };

  nativeBuildInputs = kernel.moduleBuildDependencies;

  # Upstream Makefile only understands KDIR, and defaults it to the running kernel.
  makeFlags = kernelModuleMakeFlags ++ [
    "KDIR=${kernel.dev}/lib/modules/${kernel.modDirVersion}/build"
  ];

  # No install target upstream; `boot.extraModulePackages` runs depmod for us.
  installPhase = ''
    runHook preInstall
    install -Dm444 aorus-laptop.ko $out/lib/modules/${kernel.modDirVersion}/extra/aorus-laptop.ko
    runHook postInstall
  '';

  meta = {
    description = "Kernel driver for the Gigabyte Aero/AORUS embedded controller (fan and charge control)";
    homepage = "https://github.com/tangalbert919/gigabyte-laptop-wmi";
    license = lib.licenses.gpl2Only;
    platforms = lib.platforms.linux;
    maintainers = with lib.maintainers; [ theaninova ];
  };
})
