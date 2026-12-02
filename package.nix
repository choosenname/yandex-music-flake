{
  fetchurl,
  stdenvNoCC,
  lib,
  binutils,
  makeWrapper,
  autoPatchelfHook,
  stdenv,
  alsa-lib,
  at-spi2-atk,
  cairo,
  cups,
  dbus,
  expat,
  glib,
  gtk3,
  nss,
  nspr,
  pango,
  libgbm,
  libxkbcommon,
  systemd,
  libx11,
  libxcb,
  libxcomposite,
  libxdamage,
  libxext,
  libxfixes,
  libxrandr,
  libGL,
  libnotify,
  libsecret,
  libpulseaudio,
  pipewire,
  speechd-minimal,
  xdg-utils,
}:

let
  ymInfo = builtins.fromJSON (builtins.readFile ./ym_info.json);
in
stdenvNoCC.mkDerivation {
  pname = "yandex-music";
  version = ymInfo.version;

  src = fetchurl {
    url = ymInfo.deb_link;
    hash = ymInfo.deb_hash;
  };

  nativeBuildInputs = [
    binutils
    makeWrapper
    autoPatchelfHook
  ];

  buildInputs = [
    stdenv.cc.cc.lib
    alsa-lib
    at-spi2-atk
    cairo
    cups
    dbus
    expat
    glib
    gtk3
    nss
    nspr
    pango
    libgbm
    libxkbcommon
    systemd
    libx11
    libxcb
    libxcomposite
    libxdamage
    libxext
    libxfixes
    libxrandr
  ];

  runtimeDependencies = [
    libnotify
    libsecret
    libpulseaudio
    pipewire
    speechd-minimal
  ];

  # ANGLE loads native EGL from libGLESv2.so, not from the executable's RUNPATH.
  appendRunpaths = [ "${lib.getLib libGL}/lib" ];

  passthru.updateScript = ./scripts/update-yandex-music.sh;

  unpackPhase = ''
    runHook preUnpack
    ar x "$src" data.tar.xz
    tar -xJf data.tar.xz
    runHook postUnpack
  '';

  installPhase = ''
    runHook preInstall
    mkdir -p "$out"
    cp -r ./opt "$out/"
    mkdir -p "$out/share"
    cp -r ./usr/share/. "$out/share/"

    substituteInPlace "$out/share/applications/yandexmusic.desktop" \
      --replace-fail 'Exec="/opt/Яндекс Музыка/yandexmusic" %U' 'Exec=yandex-music %U' \
      --replace-fail 'StartupWMClass=Яндекс Музыка' 'StartupWMClass=YandexMusic' \
      --replace-fail 'Categories=Audio;' 'Categories=AudioVideo;Audio;'

    mkdir -p "$out/bin"
    makeWrapper "$out/opt/Яндекс Музыка/yandexmusic" "$out/bin/yandex-music" \
      --suffix PATH : "${lib.makeBinPath [ xdg-utils ]}" \
      --add-flags "\''${NIXOS_OZONE_WL:+\''${WAYLAND_DISPLAY:+--enable-features=WaylandWindowDecorations --enable-wayland-ime=true}}"
    runHook postInstall
  '';

  meta = {
    description = "Yandex Music desktop client packaged from the official .deb";
    homepage = "https://music.yandex.ru/";
    downloadPage = "https://music.yandex.ru/download/";
    license = lib.licenses.unfree;
    sourceProvenance = with lib.sourceTypes; [ binaryNativeCode ];
    mainProgram = "yandex-music";
    platforms = [ "x86_64-linux" ];
  };
}
