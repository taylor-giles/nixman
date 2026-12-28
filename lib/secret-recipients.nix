# Computes agenix recipients for a host-specific or shared secret, independent of whether the
# secret file itself exists yet (secrets-rules.nix only grants recipients to files it finds).
# Builtins-only (no nixpkgs `lib`), same reason as host-resolver.nix.
{ root, paths }:

let
  # Personal/admin key(s): able to decrypt and re-encrypt every secret.
  admin = import (root + "/${paths.adminKeys}");

  hostsDir = root + "/${paths.hostsDir}";
  inherit (import ./host-resolver.nix { inherit root paths; }) hostNames;
  keyFileFor = name: hostsDir + "/${name}/${paths.hostKeyFile}";
  hostsWithKey = builtins.filter (name: builtins.pathExists (keyFileFor name)) hostNames;
  trim = s: builtins.replaceStrings [ "\n" ] [ "" ] s;
  hostKeys = builtins.listToAttrs (map
    (name: {
      inherit name;
      value = trim (builtins.readFile (keyFileFor name));
    })
    hostsWithKey);
in
{
  inherit admin hostKeys;

  forHost = name:
    if !(builtins.hasAttr name hostKeys) then
      throw "${paths.hostsDir}/${name}/${paths.hostKeyFile} not found - run nixman regen-host on that host first"
    else
      admin ++ [ hostKeys.${name} ];

  shared = admin ++ builtins.attrValues hostKeys;
}
