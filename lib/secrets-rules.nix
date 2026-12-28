# The agenix rules file's contents: which keys can decrypt which secret. Every .age file found
# under the hosts' secrets dirs and the shared secrets dir is granted to its recipients
# (secret-recipients.nix). `extra` lists secret paths (relative to root) that may not exist yet,
# so `nixman secret` can create one: agenix then treats it as brand new.
# Builtins-only (no nixpkgs `lib`): evaluated by the agenix CLI.
{ root, paths, extra ? [ ] }:

let
  recipients = import ./secret-recipients.nix { inherit root paths; };
  inherit (import ./host-resolver.nix { inherit root paths; }) hostNames;

  ageFilesIn = dir:
    if builtins.pathExists dir then
      builtins.filter (f: builtins.match ".*\\.age" f != null)
        (builtins.attrNames (builtins.readDir dir))
    else
      [ ];

  hostSecrets = name:
    map
      (file: {
        name = "${paths.hostsDir}/${name}/${paths.hostSecretsDir}/${file}";
        value.publicKeys = recipients.forHost name;
      })
      (ageFilesIn (root + "/${paths.hostsDir}/${name}/${paths.hostSecretsDir}"));

  sharedSecrets = map
    (file: {
      name = "${paths.sharedSecretsDir}/${file}";
      value.publicKeys = recipients.shared;
    })
    (ageFilesIn (root + "/${paths.sharedSecretsDir}"));

  # The rule for a path that may not exist yet
  segments = s: builtins.filter (x: x != "" && builtins.isString x) (builtins.split "/" s);
  rulesFor = path:
    let
      parts = segments path;
      n = builtins.length parts;
      hostPrefix = segments paths.hostsDir;
      hostSuffix = segments paths.hostSecretsDir;
      shared = segments paths.sharedSecretsDir;
      take = builtins.genList (i: builtins.elemAt parts i);
      isHost = n == builtins.length hostPrefix + 1 + builtins.length hostSuffix + 1
        && take (builtins.length hostPrefix) == hostPrefix
        && builtins.genList (i: builtins.elemAt parts (builtins.length hostPrefix + 1 + i)) (builtins.length hostSuffix) == hostSuffix;
      isShared = n == builtins.length shared + 1 && take (builtins.length shared) == shared;
    in
    if !(builtins.match ".+\\.age" path != null) then
      throw "${path}: secrets must end in .age"
    else if isHost then
      { name = path; value.publicKeys = recipients.forHost (builtins.elemAt parts (builtins.length hostPrefix)); }
    else if isShared then
      { name = path; value.publicKeys = recipients.shared; }
    else
      throw "${path} doesn't match ${paths.hostsDir}/<name>/${paths.hostSecretsDir}/<name>.age or ${paths.sharedSecretsDir}/<name>.age";
in
builtins.listToAttrs (builtins.concatMap hostSecrets hostNames ++ sharedSecrets ++ map rulesFor extra)
