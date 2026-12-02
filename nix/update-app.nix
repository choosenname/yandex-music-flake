{
  pkgs,
  updateScript,
}:

pkgs.writeShellApplication {
  name = "update-yandex-music";
  runtimeInputs = [
    pkgs.jq
    pkgs.nix
  ];
  text = builtins.readFile updateScript;
}
