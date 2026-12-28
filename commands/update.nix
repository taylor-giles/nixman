{ pkgs, lib, ... }:

{
  description = "Pull the config repo, then rebuild and switch this host";
  category = "common";
  runtimeInputs = [ ];
  text = ''
    "$NIXMAN_LIBEXEC/pull"
    "$NIXMAN_LIBEXEC/rebuild"
  '';
}
