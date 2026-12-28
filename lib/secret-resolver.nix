# Resolves a secret's .age file by name, checking the host's secrets dir first and falling back
# to the shared one. Returns `file` and `exists`.
#
#   secret = nixmanLib.secretResolver { inherit hostName; name = "foo"; };
{ root, paths }:

{ hostName, name }:
let
  hostFile = root + "/${paths.hostsDir}/${hostName}/${paths.hostSecretsDir}/${name}.age";
  globalFile = root + "/${paths.sharedSecretsDir}/${name}.age";
  file =
    if builtins.pathExists hostFile then hostFile
    else if builtins.pathExists globalFile then globalFile
    else null;
in
{
  inherit file;
  exists = file != null;
}
