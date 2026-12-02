# Maintenance

## Updating Yandex Music

From the repository root, update to a published version:

```bash
make update VERSION=5.130.1
```

Substitute another published numeric dotted version as needed.
The update app:

1. Validates the version and builds the official Debian package URL.
2. Runs `nix store prefetch-file --json` to fetch the `.deb` and calculate its
   Nix SHA-256 hash.
3. Validates the hash and atomically replaces `ym_info.json`.

The updater does not format Nix files. To format edited files separately, run
`nix fmt -- package.nix`, substituting the relevant file paths.

After updating, verify the package and release scripts:

```bash
make check
```

If another flake uses this repository through a local `path:` input, refresh
that consumer's lock file after the package build passes.

## Tests

`make check` runs `nix flake check`, explicitly builds the package without
creating a result link, and runs the local release regression script
`.github/scripts/test-release.sh`.

`runtime-linkage` checks Nix store linkage, validates the desktop entry, icon
and launcher, and verifies that the wrapper can find `xdg-open` both from the
existing `PATH` and from its fallback. The wrapper checks use
`ELECTRON_RUN_AS_NODE=1`; they do not test the GUI.

`package-structure` checks that the project still packages the official `.deb`
and exposes the expected flake wiring.

`update-script` tests the update script without network access by mocking
`nix store prefetch-file`. It verifies usage errors, version validation,
root-directory validation, hash validation, and generated `ym_info.json`. It
also checks that invalid hashes leave the existing metadata unchanged.

## Common Failure Modes

- The updater must run from the repository root and needs write access there.
- `file 'nixpkgs' was not found in the Nix search path` should not happen for
  this project because update tooling is a flake app, not a `nix-shell` shebang.
- A missing `.deb` version will fail during `nix store prefetch-file`; check
  that Yandex has published the requested version for Linux.
