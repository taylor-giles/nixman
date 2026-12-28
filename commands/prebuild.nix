{ pkgs, lib, ... }:

{
  description = "Prebuild every host's closure at origin's base branch";
  category = "hub";
  needsRepo = false;
  runtimeInputs = [ ];
  text = ''
    exec "$NIXMAN_LIBEXEC/_follow-unit" nixman-prebuild.service "Prebuilding the fleet"
  '';
}
