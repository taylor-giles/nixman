# Discovers hosts (and users) from the filesystem.
# Builtins-only (no nixpkgs `lib`) so it also works from the agenix rules file, which is
# evaluated by the agenix CLI outside any flake.
{ root, paths }:

let
  hostsDir = root + "/${paths.hostsDir}";
  hostEntries = builtins.readDir hostsDir;
in
{
  hostNames = builtins.filter
    (name: hostEntries.${name} == "directory")
    (builtins.attrNames hostEntries);

  usersForHost = name:
    let
      usersDir = hostsDir + "/${name}/${paths.hostUsersDir}";
    in
    if builtins.pathExists usersDir then
      let
        entries = builtins.readDir usersDir;
        nixFiles = builtins.filter
          (f: entries.${f} == "regular" && builtins.match ".*\\.nix" f != null)
          (builtins.attrNames entries);
      in
      map (f: builtins.substring 0 (builtins.stringLength f - 4) f) nixFiles
    else
      [ ];
}
