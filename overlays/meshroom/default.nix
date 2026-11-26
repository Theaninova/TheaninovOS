{
  lib,
  stdenv,
  fetchurl,
  autoPatchelfHook,
  makeWrapper,
  glib,
  dbus,
  expat,
  fontconfig,
  freetype,
  libxkbcommon,
  libx11,
  libxau,
  libxcb,
  libxcursor,
  libxext,
  libxi,
  libxrandr,
  libxrender,
  libice,
  libsm,
  libGL,
  wayland,
  libdrm,
  gmp,
  mpfr,
  zlib,
  zstd,
  lz4,
  sqlite,
  nss,
  nspr,
  libkrb5,
  libjpeg,
  libtiff,
  libpng,
  gtk3,
  pango,
  atk,
  cairo,
  pulseaudio,
  alsaLib,
  xcbCursor,
  xcbImage,
  xcbKeysyms,
  xcbRenderUtil,
  xcbWm,
  gdkPixbuf,
  rdmaCore,
  python311,
}:
stdenv.mkDerivation (finalAttrs: {
  pname = "meshroom";
  version = "2025.1.0";

  # Self-contained bundle (cx_Freeze Meshroom + AliceVision 3.3.0 + Qt6/PySide6
  # + CUDA 12 runtime + ML model weights), published on Zenodo by the release.
  tarball = fetchurl {
    url = "https://zenodo.org/records/16887472/files/Meshroom-${finalAttrs.version}-Linux.tar.gz";
    hash = "sha256-xVwHr5Mkras3hITJ/8ixaBD5JRIOVYvL5arimRbPDmw=";
  };

  nativeBuildInputs = [
    autoPatchelfHook
    makeWrapper
  ];

  # Libraries the bundle expects from the system (per autoPatchelfHook's report).
  buildInputs = [
    glib
    dbus
    expat
    fontconfig
    freetype
    libxkbcommon
    libx11
    libxau
    libxcb
    libxcursor
    libxext
    libxi
    libxrandr
    libxrender
    libice
    libsm
    xcbCursor
    xcbImage
    xcbKeysyms
    xcbRenderUtil
    xcbWm
    alsaLib
    libGL
    wayland
    libdrm
    gmp
    mpfr
    zlib
    zstd
    lz4
    sqlite
    nss
    nspr
    libkrb5
    libjpeg
    libtiff
    libpng
    gtk3
    pango
    atk
    cairo
    pulseaudio
    gdkPixbuf
    rdmaCore
  ];

  dontConfigure = true;
  dontBuild = true;
  # Extract straight into $out: a 13 GiB tree never needs a second copy in the build dir
  src = null;
  dontUnpack = true;
  # driver library, resolved at runtime via /run/opengl-driver/lib
  autoPatchelfIgnoreMissingDeps = [ "libcuda.so.1" ];

  installPhase = ''
    runHook preInstall

    mkdir -p $out
    tar -xzf ${finalAttrs.tarball} --strip-components=1 -C $out

    # Qt plugins left dangling by the release's own Qt slimming: they need
    # libraries the bundle removed (WebEngine/WebChannel/WebSockets/WebView
    # libs, eglfs-KMS, Wayland compositor shells), and none of them load in
    # a desktop session anyway.
    rm -rf $out/lib/PySide6/Qt/plugins/egldeviceintegrations \
      $out/lib/PySide6/Qt/qml/QtWebEngine \
      $out/lib/PySide6/Qt/qml/QtWebView \
      $out/lib/PySide6/Qt/qml/QtWebChannel \
      $out/lib/PySide6/Qt/qml/QtWebSockets \
      $out/lib/PySide6/Qt/qml/QtWayland/Compositor/{IviApplication,XdgShell,PresentationTime,WlShell}

    # The mrSegmentation plugin ships as a venv whose interpreter symlinks
    # point at paths from the CI machine that the Linux archive lacks.
    for p in python python3 python3.11; do
      ln -sf ${python311}/bin/python3 $out/plugins/mrSegmentation/bin/$p
    done

    # The frozen apps live at the bundle root; expose them via bin/ wrappers
    # (moving them would break the $ORIGIN-relative runtime setup).
    mkdir -p $out/bin
    for bin in Meshroom meshroom_batch meshroom_compute meshroom_newNodeType meshroom_statistics meshroom_submit; do
      makeWrapper $out/$bin $out/bin/$bin \
        --prefix LD_LIBRARY_PATH : "/run/opengl-driver/lib" \
        --set __NV_PRIME_RENDER_OFFLOAD 1 \
        --set __GLX_VENDOR_LIBRARY_NAME nvidia
    done

    mkdir -p $out/share/applications
    cat > $out/share/applications/Meshroom.desktop <<EOF
[Desktop Entry]
Type=Application
Name=Meshroom
Comment=Node-based 3D reconstruction from photos
Exec=$out/bin/Meshroom
Icon=$out/lib/meshroom/ui/img/meshroom.svg
Terminal=false
Categories=Science;3DGraphics;
StartupWMClass=Meshroom
EOF

    runHook postInstall
  '';

  # Smoke test from the CI packaging: -h exits before a QApplication is created.
  doInstallCheck = true;
  installCheckPhase = ''
    $out/bin/Meshroom -h > /dev/null
  '';

  meta = {
    description = "Open source node-based application for 3D reconstruction";
    homepage = "https://github.com/alicevision/Meshroom";
    changelog = "https://github.com/alicevision/Meshroom/releases/tag/v${finalAttrs.version}";
    license = lib.licenses.mpl20;
    platforms = [ "x86_64-linux" ];
    mainProgram = "Meshroom";
    sourceProvenance = with lib.sourceTypes; [ binaryNativeCode ];
    maintainers = with lib.maintainers; [ theaninova ];
  };
})
