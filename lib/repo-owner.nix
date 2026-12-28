# Finds the user whose home directory this host's config repo is checked out under
# (config.environment.variables.NIX_CONFIG_DIR) - so profiles that need to own repo-adjacent
# state don't have to hardcode a specific host's username.
#
#   repoOwner = nixmanLib.repoOwner { inherit config lib; };
{ config, lib }:
let
  configDir = config.environment.variables.NIX_CONFIG_DIR;
  repoParentDir = builtins.dirOf configDir;
in
lib.findFirst
  (u: config.users.users.${u}.home == repoParentDir)
  (throw "repoOwner: no user's home directory matches NIX_CONFIG_DIR's parent (${repoParentDir}) on ${config.networking.hostName}")
  (builtins.attrNames config.users.users)
