{ pkgs, lib, ... }:

{
  description = "Rebuild and switch this host";
  category = "common";
  runtimeInputs = [ pkgs.nixos-rebuild pkgs.nvd pkgs.hostname ];
  text = ''
    old_system="$(readlink -f /run/current-system)"
    sudo nixos-rebuild switch --flake "$NIX_CONFIG_DIR#$(hostname)"

    echo
    echo "Package changes:"
    nvd diff "$old_system" /run/current-system
  '';
}
