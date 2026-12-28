# Where nixman expects things in the config repo, relative to its root ($NIX_CONFIG_DIR).
# These are the defaults; override them with programs.nixman.paths (the commands) and by passing
# `paths` to lib.mkLib (the Nix helpers in ./lib) - both start from this set.
{
  hostsDir = "hosts"; # one directory per host
  hostUsersDir = "users"; # hosts/<name>/<this>/<user>.nix, one file per user
  hostSecretsDir = "secrets"; # hosts/<name>/<this>/*.age, secrets only that host (and admins) can read
  hostKeyFile = "age-key.pub"; # hosts/<name>/<this>, the host's agenix public key
  hardwareConfig = "hardware-configuration.nix"; # hosts/<name>/<this>, written by `nixman regen-host`
  sharedSecretsDir = "secrets"; # *.age every host (and admins) can read
  adminKeys = "admin-keys.nix"; # a Nix list of SSH public keys that can read every secret
  githubAssets = "github-assets.json"; # pinned release assets (see lib/fetch-github-binary.nix)
  containerImages = "container-images.json"; # pinned container images (see lib/container-image.nix)
}
