{
  lib,
  rustPlatform,
  fetchFromGitLab,
  protobuf,
  pkg-config,
}:
rustPlatform.buildRustPackage (finalAttrs: {
  pname = "cc-plugin-custom-device";
  version = "0.2.0";

  src = fetchFromGitLab {
    owner = "coolercontrol";
    repo = "cc-plugin-custom-device";
    rev = "2fd1924108ac70f40734a87ec06fc305cfad166f";
    hash = "sha256-Jxi6oZVhkQF9RASd8Ufk6kyVuMXGz11XpS2kEvJZTUE=";
  };

  # tonic-prost-build compiles the bundled CoolerControl protos.
  nativeBuildInputs = [
    pkg-config
    protobuf
  ];

  cargoHash = "sha256-R+jnISGtjCWMUv+JtqoXe5thR5SDrSmaS0ZnnTRm8fQ=";

  # The plugin's manifest sets uiDir = "ui"; expose the shipped settings page for it.
  passthru.ui = finalAttrs.src + /plugin-files/ui/index.html;

  meta = {
    description = "CoolerControl plugin for devices controlled by shell commands";
    homepage = "https://gitlab.com/coolercontrol/cc-plugin-custom-device";
    license = lib.licenses.gpl3Plus;
    mainProgram = "custom-device";
    platforms = [
      "x86_64-linux"
      "aarch64-linux"
    ];
    maintainers = with lib.maintainers; [ theaninova ];
  };
})
