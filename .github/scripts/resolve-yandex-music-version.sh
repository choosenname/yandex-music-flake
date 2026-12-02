#!/usr/bin/env bash

set -euo pipefail

latest_version="$(
  curl -fsSL https://desktop.app.music.yandex.net/stable/latest-linux.yml \
    | awk '!found && sub(/^version: /, "") { print; found = 1 }'
)"

if [[ ! "$latest_version" =~ ^[0-9]+(\.[0-9]+)+$ ]]; then
  echo "Invalid or missing upstream Yandex Music version." >&2
  exit 1
fi

echo "latest-version=$latest_version" >> "$GITHUB_OUTPUT"
