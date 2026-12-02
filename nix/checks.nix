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
    in
    pkgs.runCommand "yandex-music-runtime-linkage" { nativeBuildInputs = [ pkgs.patchelf ]; } ''
      set -euo pipefail
      dir="${package}/opt/Яндекс Музыка"
      test -x "${package}/bin/yandex-music"
      grep -Fxq 'Exec=yandex-music %U' "${package}/share/applications/yandexmusic.desktop"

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
      env -i HOME="$TMPDIR" ELECTRON_RUN_AS_NODE=1 "${package}/bin/yandex-music" \
        -e 'console.log("runtime-ok")' | grep -q '^runtime-ok$'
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
    mkdir -p "$project_dir/nix"
    cp ${packageFile} "$project_dir/package.nix"
    cp ${defaultFile} "$project_dir/default.nix"
    cp ${flakeFile} "$project_dir/flake.nix"
    cp ${ymInfoFile} "$project_dir/ym_info.json"
    cp ${./checks.nix} "$project_dir/nix/checks.nix"
    cp ${./update-app.nix} "$project_dir/nix/update-app.nix"
    chmod u+w "$project_dir/ym_info.json" "$project_dir/package.nix" "$project_dir/default.nix" "$project_dir/flake.nix" "$project_dir/nix/checks.nix" "$project_dir/nix/update-app.nix"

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
      printf '%s\n' '{"hash":"sha256-testhash"}'
      printf '%s\n' "$4" > "$TMPDIR/prefetched-url"
      exit 0
    fi
    echo "unexpected nix invocation: $*" >&2
    exit 1
    EOF
    chmod +x "$mock_bin/nix"

    cat > "$mock_bin/nixfmt" <<'EOF'
    #!${bash}/bin/bash
    set -euo pipefail
    printf '%s\n' "$*" > "$TMPDIR/nixfmt-args"
    EOF
    chmod +x "$mock_bin/nixfmt"

    (
      cd "$project_dir"
      PATH="$mock_bin:${jq}/bin:$PATH" ${bash}/bin/bash "$script" 6.7.8
    )

    ${jq}/bin/jq -e \
      '.version == "6.7.8"
        and .deb_name == "Yandex_Music_amd64_6.7.8.deb"
        and .deb_link == "https://desktop.app.music.yandex.net/stable/Yandex_Music_amd64_6.7.8.deb"
        and .deb_hash == "sha256-testhash"' \
      "$project_dir/ym_info.json"

    grep -q 'Yandex_Music_amd64_6.7.8.deb' "$TMPDIR/prefetched-url"
    grep -q 'package.nix default.nix flake.nix nix/checks.nix nix/update-app.nix' "$TMPDIR/nixfmt-args"

    touch "$out"
  '';
}
