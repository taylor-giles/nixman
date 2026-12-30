# nixman

One command for managing a NixOS config repo (a flake of hosts) and its fleet: rebuild, pull/push, input and
asset upgrades, agenix secrets, host bootstrap, and an optional build hub that prebuilds every host and proposes
weekly upgrades as a PR.

`nixman help` lists the commands. Each file in `commands/` is one subcommand, discovered at evaluation time
(see the header of `default.nix`). Commands run in `$NIX_CONFIG_DIR`, the checkout of the config repo.

## Use

```nix
# flake.nix of the config repo
inputs.nixman = {
  url = "github:taylor-giles/nixman";
  inputs.nixpkgs.follows = "nixpkgs";
  inputs.agenix.follows = "agenix";   # the agenix CLI nixman runs, if you have the input
};

outputs = { nixman, ... }: let
  nixmanLib = nixman.lib.mkLib { root = ./.; };            # Nix helpers, see below
  inherit (nixmanLib.hostResolver) hostNames usersForHost; # hosts/ and hosts/<name>/users/ discovery
in {
  # ... nixosSystem { specialArgs = { inherit nixmanLib; }; modules = [ nixman.nixosModules.default ... ]; }
};
```

```nix
programs.nixman.enable = true;                 # installs nixman and the old-style aliases
environment.variables.NIX_CONFIG_DIR = "/home/me/nix-config";
programs.nixman.hub = { hosts = [ "a" "b" ]; upgrade.enable = true; };  # fleet hub only
```

See `module.nix` for all options. Also available as `packages.<system>.default`.

## What nixman expects of the config repo

Relative to the repo root; every one can be changed (see below).

| Path (default) | Used for |
|---|---|
| `hosts/<name>/` | One directory per host; the name is the hostname and the `nixosConfigurations` name |
| `hosts/<name>/users/<user>.nix` | One file per user on that host |
| `hosts/<name>/age-key.pub` | The host's agenix public key (`nixman regen-host` writes it) |
| `hosts/<name>/hardware-configuration.nix` | Written by `nixman regen-host` |
| `hosts/<name>/secrets/*.age` | Secrets for that host (and the admins) only |
| `secrets/*.age` | Secrets for every host (and the admins) |
| `admin-keys.nix` | A Nix list of age public keys that can read every secret; admin identity: `~/.config/age/admin.key` or `$NIXMAN_IDENTITY` |
| `github-assets.json` | Pinned GitHub release assets (`nixman assets`, `nixmanLib.fetchGithubBinary`) |
| `container-images.json` | Pinned container images (`nixman images`, `nixmanLib.containerImage`) |
| `flake.nix` | `nixman inputs` bumps the `nixpkgs/nixos-X.Y` channel in it |

There is no `secrets.nix`: `nixman secret` and `nixman reencrypt` generate agenix's rules file from the layout
above (`lib/secrets-rules.nix`).

To use a different layout, set `programs.nixman.paths.<name>` (the commands) and pass the same names as
`mkLib { root = ./.; paths = { ... }; }` (the Nix helpers). The names and defaults are in `paths.nix`.

## `nixmanLib`

| | |
|---|---|
| `hostResolver` | `{ hostNames, usersForHost }` |
| `secretResolver { hostName; name; }` | `{ file, exists }`: the host's `<name>.age`, else the shared one |
| `containerImage "<name>"` | `"<image>@sha256:..."` |
| `fetchGithubBinary`, `fetchGithubAsset` | `pkgs.callPackage nixmanLib.fetchGithubBinary { } "<name>"` |
| `repoOwner { inherit config lib; }` | The user whose home contains `NIX_CONFIG_DIR` |
| `secretRecipients` | `{ admin, hostKeys, forHost, shared }` |
