# Nix helpers for a config repo that follows nixman's layout (see ../paths.nix).
#
#   nixmanLib = nixman.lib.mkLib { root = ./.; };         # root: the config repo's root
#   nixmanLib = nixman.lib.mkLib { root = ./.; paths = { hostsDir = "machines"; }; };
#
# Whatever `paths` is here must match programs.nixman.paths, which configures the commands.
{ root, paths ? { } }:

let
  args = { inherit root; paths = import ../paths.nix // paths; };
  fetchGithubAsset = import ./fetch-github-asset.nix args;
in
{
  inherit (args) paths;

  # { hostNames, usersForHost }: hosts and their users, discovered from the filesystem
  hostResolver = import ./host-resolver.nix args;

  # { admin, hostKeys, forHost, shared }: agenix recipients
  secretRecipients = import ./secret-recipients.nix args;

  # { hostName, name } -> { file, exists }: a host-specific or shared secret's .age file
  secretResolver = import ./secret-resolver.nix args;

  # { config, lib } -> the user whose home contains NIX_CONFIG_DIR (the owner of the checkout)
  repoOwner = import ./repo-owner.nix;

  # name -> "<image>@sha256:...": a digest-pinned container image
  containerImage = import ./container-image.nix args;

  # pkgs.callPackage nixmanLib.fetchGithubAsset { } "<name>": a pinned release asset, as downloaded
  inherit fetchGithubAsset;

  # pkgs.callPackage nixmanLib.fetchGithubBinary { } "<name>": a pinned release binary or AppImage
  fetchGithubBinary = import ./fetch-github-binary.nix (args // { inherit fetchGithubAsset; });
}
