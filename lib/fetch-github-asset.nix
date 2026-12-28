# Fetches and pins a single release asset from the GitHub assets JSON (paths.githubAssets),
# without assuming it's a runnable binary - just the raw downloaded file.
# Used directly for assets that need something other than "install into $out/bin" (e.g. a
# .flatpak bundle, installed via an activation script rather than as a package).
# fetch-github-binary.nix builds on top of this for the common "it's a binary" case.
#
#   pkgs.callPackage nixmanLib.fetchGithubAsset { } "<name>"
{ root, paths }:

{ fetchurl }:

pname:

let
  decl = (builtins.fromJSON (builtins.readFile (root + "/${paths.githubAssets}"))).${pname};
in
fetchurl {
  url = "https://github.com/${decl.owner}/${decl.repo}/releases/download/${decl.tag}/${decl.assetName}";
  sha256 = decl.sha256;
}
