#!/usr/bin/env bash

set -euo pipefail

if [ "$#" -ne 1 ]; then
  echo "Usage: update-yandex-music <yandex-music-version>" >&2
  echo "Example: update-yandex-music 5.95.0" >&2
  exit 2
fi

if [ ! -f flake.nix ] || [ ! -f ym_info.json ] || [ ! -f package.nix ]; then
  echo "Run this from the yandex-music-flake project root." >&2
  exit 2
fi

version="$1"
if [[ ! "$version" =~ ^[0-9]+(\.[0-9]+)+$ ]]; then
  echo "Invalid version: $version" >&2
  exit 2
fi

deb_name="Yandex_Music_amd64_${version}.deb"
deb_link="https://desktop.app.music.yandex.net/stable/${deb_name}"
if ! deb_hash="$(
  nix store prefetch-file --json "$deb_link" |
    jq -ers 'select(length == 1) | .[0].hash | strings | select(test("\\Asha256-[A-Za-z0-9+/]{43}=\\z"))'
)"; then
  echo "Failed to fetch a valid SHA-256 hash for $deb_link" >&2
  exit 1
fi

tmp_info="$(mktemp ym_info.json.XXXXXX)"
trap 'rm -f "$tmp_info"' EXIT

jq -n \
  --arg version "$version" \
  --arg deb_name "$deb_name" \
  --arg deb_link "$deb_link" \
  --arg deb_hash "$deb_hash" \
  '{
    version: $version,
    deb_name: $deb_name,
    deb_link: $deb_link,
    deb_hash: $deb_hash
  }' > "$tmp_info"
mv "$tmp_info" ym_info.json
