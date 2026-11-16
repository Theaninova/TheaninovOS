{
  lib,
  stdenv,
  cmake,
  ninja,
  git,
  python3,
  rocmPackages,
  rocmRoot,
  strata-llamacpp,
  strata-src,
}:
stdenv.mkDerivation (finalAttrs: {
  pname = "strata-engine";
  # project version of the engine build; keep in step with CMakeLists.txt on bumps
  version = "0.1.61";

  src = strata-src;

  # build.sh (repo root) is the reference recipe; the devShell of the Strata
  # flake is the reference dependency set.
  nativeBuildInputs = [
    cmake
    ninja
    git
    python3
    rocmPackages.clang
    rocmPackages.hipcc
  ];

  buildInputs = [
    rocmPackages.clr
    rocmPackages.rocblas
    rocmPackages.hipblas
    rocmPackages.hipblaslt
    rocmPackages.hipcub
    rocmPackages.rocprim
    rocmPackages.rocm-runtime
    python3
  ];

  cmakeFlags = [
    "-DSTRATA_ENABLE_HIP=ON"
    "-DSTRATA_MMQ_KQUANTS=ON"
    "-DSTRATA_PREFILL_MMQ=ON"
    # 0.2.15 gates the HIP MMQ build behind STRATA_MMQ (strata_hip_mmq() fires only
    # with MMQ + PREFILL_MMQ together); without it the prefill silently loses MMQ.
    "-DSTRATA_MMQ=ON"
    "-DSTRATA_Q6K_EXPERTS=ON"
    "-DSTRATA_ENABLE_CUDA=OFF"
    "-DSTRATA_BUILD_TESTS=OFF"
    "-DSTRATA_WERROR=OFF"
    "-DCMAKE_HIP_ARCHITECTURES=gfx1030"
    "-DCMAKE_HIP_COMPILER=${rocmPackages.clang}/bin/amdclang++"
    "-DCMAKE_HIP_COMPILER_ROCM_ROOT=${rocmRoot}"
    "-DCMAKE_PREFIX_PATH=${rocmRoot}"
    # single flag: amdclang++ resolves amdgcn/bitcode from the ROCm root by
    # default, so the device libs ride inside rocmRoot instead of a second
    # (space-containing, shell-split-prone) flag
    "-DCMAKE_HIP_FLAGS=--rocm-path=${rocmRoot}"
    # CMake FetchContent pins llama.cpp at rev 3cf03257f219afbe7334045ff7c6a06ac68c627d;
    # STRATA_GGML_DIR feeds it from nix so the build needs no network.
    "-DSTRATA_GGML_DIR=${strata-llamacpp}"
  ];

  # the cmake builder installs from the build dir: the engine binary lands at
  # <build>/strata (build.sh produces the same layout); the tracked data/ tree
  # (expert-profile.bin, draft vocabs) ships beside it
  installPhase = ''
    runHook preInstall

    install -Dm755 strata $out/bin/strata
    mkdir -p $out/share
    cp -r ${finalAttrs.src}/data $out/share/strata-data

    runHook postInstall
  '';

  meta = {
    description = "Strata inference engine (ROCm/gfx1030)";
    homepage = "https://github.com/Niko1221/Strata";
    license = lib.licenses.unfree;
    mainProgram = "strata";
  };
})
