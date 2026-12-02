# Yandex Music Nix Package

Standalone Nix flake for packaging the official Yandex Music Linux `.deb`.

```bash
nix build .#yandex-music
nix run .
```

This package tracks the current official Yandex Music Debian package published
by Yandex.

Detailed docs:

- [Architecture](docs/architecture.md)
- [Maintenance](docs/maintenance.md)

## Updating

From the repository root, update to a published Yandex Music version:

```bash
make update VERSION=5.130.1
```

Substitute another published numeric dotted version as needed. The update
app validates the version, fetches the official `.deb` and atomically replaces
`ym_info.json` with its URL and Nix SHA-256 hash. After updating, run the checks:

```bash
make check
```

The update app is built with `writeShellApplication`, so it does not require Nix
channels or `NIX_PATH`.

If this project is used as a local flake input elsewhere, refresh that lock
file after the package build passes.

The flake also exposes:

- `packages.x86_64-linux.yandex-music`
- `packages.x86_64-linux.default`
- `apps.x86_64-linux.default`
- `apps.x86_64-linux.update`
- `overlays.default`
- `homeManagerModules.default`

The Home Manager module installs the same default package output. The package
is unfree.
