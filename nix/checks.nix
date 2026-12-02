{
  pkgs,
  bash,
  jq,
  packageFile,
  defaultFile,
  flakeFile,
  ymInfoFile,
  updateScript,
}:

{
  runtime-linkage =
    let
      package = pkgs.callPackage ../package.nix { };
      nativeBuildInputs = [
        pkgs.desktop-file-utils
        pkgs.patchelf
      ];
    in
    pkgs.runCommand "yandex-music-runtime-linkage" { inherit nativeBuildInputs; } ''
      set -euo pipefail
      dir="${package}/opt/Яндекс Музыка"
      desktop="${package}/share/applications/yandexmusic.desktop"
      test -x "${package}/bin/yandex-music"
      test -x "$dir/chrome-sandbox"
      test ! -u "$dir/chrome-sandbox"
      desktop-file-validate "$desktop"
      grep -Fxq 'Exec=yandex-music %U' "$desktop"
      grep -Fxq 'StartupWMClass=YandexMusic' "$desktop"
      grep -Fxq 'Icon=yandexmusic' "$desktop"
      test -s "${package}/share/icons/hicolor/256x256/apps/yandexmusic.png"

      check_rpath() {
        local binary="$1"
        local rpath
        rpath="$(patchelf --print-rpath "$binary")"
        if [ -n "$rpath" ]; then
          printf '%s\n' "$rpath" | tr ':' '\n' | while IFS= read -r path; do
            case "$path" in /nix/store/*) ;; *) exit 1 ;; esac
            case "$(realpath -m -- "$path")" in /nix/store/*) ;; *) exit 1 ;; esac
          done
        fi
      }

      check_linkage() {
        local loader="$1"
        local binary="$2"
        env -i "$loader" --list "$binary" > linkage
        awk '($2 == "=>" && $3 !~ "^/nix/store/") || ($1 ~ "^/" && $1 !~ "^/nix/store/") { print; bad = 1 } END { exit bad }' linkage
      }

      app_loader="$(patchelf --print-interpreter "$dir/yandexmusic")"
      for name in yandexmusic chrome_crashpad_handler chrome-sandbox; do
        binary="$dir/$name"
        loader="$(patchelf --print-interpreter "$binary")"
        case "$loader" in /nix/store/*) ;; *) exit 1 ;; esac
        check_rpath "$binary"
        check_linkage "$loader" "$binary"
      done
      for binary in "$dir"/*.so*; do
        check_rpath "$binary"
        check_linkage "$app_loader" "$binary"
      done

      check_runtime_library() {
        local binary="$1" soname="$2" path
        local -a paths
        IFS=: read -r -a paths <<< "$(patchelf --print-rpath "$binary")"
        for path in "''${paths[@]}"; do
          if [ -f "$path/$soname" ]; then
            check_linkage "$app_loader" "$path/$soname"
            return
          fi
        done
        echo "$binary cannot find $soname in its RUNPATH" >&2
        return 1
      }

      check_runtime_library "$dir/libGLESv2.so" libEGL.so.1
      check_runtime_library "$dir/yandexmusic" libpulse.so.0
      check_runtime_library "$dir/yandexmusic" libpipewire-0.3.so.0

      mkdir "$TMPDIR/host-bin"
      printf '%s\n' '#!${bash}/bin/bash' 'echo "host xdg-open"' > "$TMPDIR/host-bin/xdg-open"
      chmod +x "$TMPDIR/host-bin/xdg-open"
      env -i HOME="$TMPDIR" PATH="$TMPDIR/host-bin" ELECTRON_RUN_AS_NODE=1 "${package}/bin/yandex-music" \
        -e 'console.log(require("node:child_process").execFileSync("xdg-open", ["--version"], {encoding: "utf8"}).trim())' \
        | grep -Fxq 'host xdg-open'
      env -i HOME="$TMPDIR" PATH= ELECTRON_RUN_AS_NODE=1 "${package}/bin/yandex-music" \
        -e 'console.log(require("node:child_process").execFileSync("xdg-open", ["--version"], {encoding: "utf8"}).trim())' \
        | grep -q '^xdg-open '
      touch "$out"
    '';

  package-structure = pkgs.runCommand "yandex-music-package-structure" { } ''
    grep -q 'ym_info.json' ${packageFile}
    grep -q 'version = ymInfo.version;' ${packageFile}
    grep -q 'Yandex_Music_amd64_.*\.deb' ${ymInfoFile}
    grep -q 'data.tar.xz' ${packageFile}
    grep -q 'makeWrapper' ${packageFile}
    grep -q 'passthru.updateScript = ./scripts/update-yandex-music.sh;' ${packageFile}
    grep -q 'writeShellApplication' ${./update-app.nix}
    grep -q 'apps = forAllSystems' ${flakeFile}
    grep -q 'overlays.default' ${flakeFile}
    test -f ${defaultFile}
    test -f ${updateScript}
    touch "$out"
  '';

  update-script = pkgs.runCommand "yandex-music-update-script-tests" { } ''
    set -euo pipefail

    script=${updateScript}

    set +e
    ${bash}/bin/bash "$script" 2>usage.err
    status=$?
    set -e
    test "$status" -eq 2
    grep -q 'Usage: update-yandex-music <yandex-music-version>' usage.err

    empty_dir="$(mktemp -d)"
    set +e
    (cd "$empty_dir" && ${bash}/bin/bash "$script" 1.2.3) 2>wrong-dir.err
    status=$?
    set -e
    test "$status" -eq 2
    grep -q 'Run this from the yandex-music-flake project root.' wrong-dir.err

    project_dir="$(mktemp -d)"
    touch "$project_dir/package.nix" "$project_dir/flake.nix"
    cp ${ymInfoFile} "$project_dir/ym_info.json"

    set +e
    (cd "$project_dir" && ${bash}/bin/bash "$script" not-a-version) 2>bad-ver.err
    status=$?
    set -e
    test "$status" -eq 2
    grep -q 'Invalid version' bad-ver.err

    mock_bin="$(mktemp -d)"
    cat > "$mock_bin/nix" <<'EOF'
    #!${bash}/bin/bash
    set -euo pipefail
    if [ "$#" -eq 4 ] \
      && [ "$1" = "store" ] \
      && [ "$2" = "prefetch-file" ] \
      && [ "$3" = "--json" ]; then
      printf '%s\n' "$PREFETCH_JSON"
      printf '%s\n' "$4" > "$TMPDIR/prefetched-url"
      exit 0
    fi
    echo "unexpected nix invocation: $*" >&2
    exit 1
    EOF
    chmod +x "$mock_bin/nix"

    (
      cd "$project_dir"
      export PATH="$mock_bin:${jq}/bin:$PATH"
      valid='{"hash":"sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA="}'
      for invalid in '{}' '{"hash":"sha256-invalid"}' "$valid $valid"; do
        if PREFETCH_JSON="$invalid" ${bash}/bin/bash "$script" 6.7.8 2>bad-hash.err; then
          echo 'Invalid hash unexpectedly accepted' >&2
          exit 1
        fi
        grep -q 'Failed to fetch a valid SHA-256 hash' bad-hash.err
        cmp ${ymInfoFile} ym_info.json
      done
      PREFETCH_JSON="$valid" ${bash}/bin/bash "$script" 6.7.8
    )

    ${jq}/bin/jq -e \
      '.version == "6.7.8"
        and .deb_name == "Yandex_Music_amd64_6.7.8.deb"
        and .deb_link == "https://desktop.app.music.yandex.net/stable/Yandex_Music_amd64_6.7.8.deb"
        and .deb_hash == "sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA="' \
      "$project_dir/ym_info.json"

    grep -q 'Yandex_Music_amd64_6.7.8.deb' "$TMPDIR/prefetched-url"

    touch "$out"
  '';
}
