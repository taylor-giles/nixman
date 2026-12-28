{ pkgs, lib, ... }:

{
  description = "Bump every pinned input, then rebuild and switch this host (changes stay uncommitted)";
  runtimeInputs = [ ];
  text = ''
    "$NIXMAN_LIBEXEC/inputs"
    "$NIXMAN_LIBEXEC/rebuild"
  '';
}
