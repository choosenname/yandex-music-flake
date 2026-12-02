.PHONY: check update

check:
	nix flake check
	nix build .#yandex-music --no-link
	.github/scripts/test-release.sh

update:
	@test -n "$(VERSION)" || (echo "Usage: make update VERSION=<yandex-music-version>" >&2; exit 2)
	nix run .#update -- "$(VERSION)"
