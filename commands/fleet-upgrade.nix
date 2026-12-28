{ pkgs, lib, ... }:

{
  description = "Run the weekly upgrade now: prebuild everything, push the upgrade branch";
  category = "hub";
  needsRepo = false;
  runtimeInputs = [ ];
  text = ''
    exec "$NIXMAN_LIBEXEC/_follow-unit" nixman-fleet-upgrade.service "Upgrading the fleet"
  '';
}
