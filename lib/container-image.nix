# Resolves a container image by name from the container images JSON (paths.containerImages) to a
# digest-pinned reference ("<image>@sha256:..."), so the image only changes when `nixman images`
# (part of `nixman upgrade`) rewrites the JSON.
#
#   image = nixmanLib.containerImage "pihole";
{ root, paths }:

name:
let
  entries = builtins.fromJSON (builtins.readFile (root + "/${paths.containerImages}"));
  entry = entries.${name} or (throw "container-image: no entry '${name}' in ${paths.containerImages}");
in
if entry ? digest
then "${entry.image}@${entry.digest}"
else throw "container-image: '${name}' has no digest yet - run nixman images"
