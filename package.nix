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
    libGL
    libnotify
    libsecret
    libpulseaudio
    pipewire
    speechd-minimal
  ];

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
      --replace-fail 'Exec="/opt/Яндекс Музыка/yandexmusic" %U' 'Exec=yandex-music %U'

    mkdir -p "$out/bin"
    makeWrapper "$out/opt/Яндекс Музыка/yandexmusic" "$out/bin/yandex-music" \
      --add-flags "\''${NIXOS_OZONE_WL:+\''${WAYLAND_DISPLAY:+--ozone-platform-hint=auto --enable-features=WaylandWindowDecorations --enable-wayland-ime=true}}"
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
