# Installs nixman (see ./default.nix) and, on the fleet hub, runs the fleet's build jobs.
#
# The hub keeps every host's closure built and served:
#   - polls origin's base branch and prebuilds every host when it moves
#   - weekly, bumps every pinned input on a private clone, builds every host, and only if all of them
#     build pushes the `upgrade` branch (a GitHub Action opens the PR; a failed build pushes
#     `upgrade-failed`, which becomes a draft PR). Nothing is switched on any host, including this one.
#   - each upgrade run also writes its output to a text file for the PR to link (upgrade.logsUrl)
{ config, lib, pkgs, ... }:

with lib;

let
  cfg = config.programs.nixman;
  hub = cfg.hub;
  up = hub.upgrade;
  nixman = cfg.package;
  hubEnabled = hub.hosts != [ ];

  configDir = config.environment.variables.NIX_CONFIG_DIR;
  hostName = config.networking.hostName;

  repoOwner = import ./lib/repo-owner.nix { inherit config lib; };

  pathDescriptions = {
    hostsDir = "Directory with one subdirectory per host.";
    hostUsersDir = "Directory inside a host's directory with one <user>.nix per user.";
    hostSecretsDir = "Directory inside a host's directory with the .age secrets only that host (and the admins) can read.";
    hostKeyFile = "File inside a host's directory holding the host's agenix public key.";
    hardwareConfig = "File inside a host's directory that `nixman regen-host` writes the hardware configuration to.";
    sharedSecretsDir = "Directory with the .age secrets every host (and the admins) can read.";
    adminKeys = "Nix file holding a list of age public keys that can read every secret.";
    githubAssets = "JSON file pinning GitHub release assets, refreshed by `nixman assets`.";
    containerImages = "JSON file pinning container images by digest, refreshed by `nixman images`.";
  };

  aliasPackages = mapAttrsToList
    (alias: sub: pkgs.writeShellScriptBin alias ''exec ${nixman}/bin/nixman ${sub} "$@"'')
    cfg.aliases;

  hubEnvironment = {
    # Services don't inherit the login environment, so git has no CA bundle without this
    SSL_CERT_FILE = "${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt";
    NIX_CONFIG_DIR = configDir;
    NIXMAN_HUB_HOSTS = concatStringsSep " " hub.hosts;
    NIXMAN_BASE_BRANCH = hub.branch;
    NIXMAN_UPGRADE_BRANCH = up.branch;
    NIXMAN_GIT_NAME = up.gitName;
    NIXMAN_GIT_EMAIL = up.gitEmail;
    NIXMAN_COMMIT_MESSAGE = up.commitMessage;
    NIXMAN_LOGS_DIR = up.logsDirectory;
    NIXMAN_LOGS_KEEP = toString up.logsKeep;
  } // optionalAttrs (up.logsUrl != null) { NIXMAN_LOGS_URL = up.logsUrl; };

  hubService = args: {
    after = [ "network-online.target" ];
    wants = [ "network-online.target" ];
    path = [ pkgs.git pkgs.nix pkgs.openssh ];
    environment = hubEnvironment;
    serviceConfig = {
      Type = "oneshot";

      # The checkout's own git credentials, and git refuses root there
      User = hub.user;

      # Holds the GC roots of the built closures
      StateDirectory = "nixman";

      # Compiling a kernel must never be why this machine's services feel slow
      Nice = 19;
      IOSchedulingClass = "idle";
    } // args.serviceConfig;
  } // removeAttrs args [ "serviceConfig" ];
in

{
  options.programs.nixman = {
    enable = mkEnableOption "nixman, the config repo and fleet manager";

    package = mkOption {
      type = types.package;
      default = pkgs.callPackage ./default.nix { inherit (cfg) paths editor; agenix = cfg.agenixPackage; };
      defaultText = literalExpression "pkgs.callPackage ./default.nix { inherit (config.programs.nixman) paths editor; agenix = config.programs.nixman.agenixPackage; }";
      description = "The nixman package.";
    };

    agenixPackage = mkOption {
      type = types.package;
      default = pkgs.agenix;
      defaultText = literalExpression "pkgs.agenix";
      description = "The agenix CLI that `nixman secret` and `nixman reencrypt` run. The flake's module defaults this to its agenix input.";
    };

    editor = mkOption {
      type = types.nullOr types.str;
      default = null;
      example = "code --wait";
      description = "Command used by `nixman edit` to open config folder. Null uses $EDITOR.";
    };

    paths = mapAttrs
      (name: default: mkOption {
        type = types.str;
        inherit default;
        description = pathDescriptions.${name};
      })
      (import ./paths.nix);

    aliases = mkOption {
      type = types.attrsOf types.str;
      default = {
        nix-update = "update";
        nix-upgrade = "upgrade";
        nix-rebuild = "rebuild";
        nix-pull = "pull";
        nix-push = "push";
        nix-modify-secret = "secret";
        nix-regen-host = "regen-host";
      };
      description = "Old-style command names, each installed as a wrapper for a nixman subcommand.";
    };

    hub = {
      user = mkOption {
        type = types.str;
        default = repoOwner;
        defaultText = literalExpression "the user whose home directory contains NIX_CONFIG_DIR";
        description = "User the hub's jobs run as: the owner of the config checkout, whose git credentials they use (git refuses root there).";
      };

      hosts = mkOption {
        type = types.listOf types.str;
        default = [ ];
        description = "Hosts this machine prebuilds and serves. Empty means this host is not a hub.";
      };

      branch = mkOption {
        type = types.str;
        default = "master";
        description = "Branch on origin that hosts update from, and that upgrades are proposed against.";
      };

      pollInterval = mkOption {
        type = types.nullOr types.str;
        default = "hourly";
        description = "OnCalendar expression for prebuilding the base branch when it has moved. Null turns polling off.";
      };

      upgrade = {
        enable = mkEnableOption "the scheduled upgrade";

        onCalendar = mkOption {
          type = types.str;
          default = "Mon *-*-* 04:00:00";
          description = "When the scheduled upgrade runs.";
        };

        branch = mkOption {
          type = types.str;
          default = "upgrade";
          description = "Branch the upgrade is pushed to. A failed build goes to <branch>-failed.";
        };

        gitName = mkOption {
          type = types.str;
          default = "NixOS Upgrade";
          description = "Git author/committer name of the upgrade commit.";
        };

        gitEmail = mkOption {
          type = types.str;
          default = "nixos-upgrade@${hostName}";
          description = "Git author/committer email of the upgrade commit.";
        };

        commitMessage = mkOption {
          type = types.str;
          default = "Automatic weekly upgrade";
          description = "Subject of the upgrade commit, and so the pull request title.";
        };

        logsDirectory = mkOption {
          type = types.str;
          default = "/var/lib/nixman/logs";
          description = "Where each run's text log is written. Something has to serve it (see logsUrl).";
        };

        logsUrl = mkOption {
          type = types.nullOr types.str;
          default = null;
          example = "https://hub.example.ts.net/upgrade-logs";
          description = "URL that serves logsDirectory. When set, each run publishes its log as a text file and links it from the PR. Null disables the pages.";
        };

        logsKeep = mkOption {
          type = types.ints.positive;
          default = 26;
          description = "How many log files to keep; older ones are deleted.";
        };
      };
    };
  };

  config = mkIf cfg.enable (mkMerge [
    {
      environment.systemPackages = [ nixman ] ++ aliasPackages;
    }

    (mkIf hubEnabled {
      systemd.services.nixman-prebuild = hubService {
        description = "Prebuild system closures for ${concatStringsSep ", " hub.hosts}";
        serviceConfig.ExecStart = "${nixman}/bin/nixman _prebuild-origin";
      };

      systemd.timers.nixman-prebuild = mkIf (hub.pollInterval != null) {
        wantedBy = [ "timers.target" ];
        timerConfig = {
          OnCalendar = hub.pollInterval;
          Persistent = true;
          RandomizedDelaySec = "5m";
        };
      };
    })

    (mkIf (hubEnabled && up.enable) {
      systemd.services.nixman-fleet-upgrade = hubService {
        description = "Build an upgrade of every host and push it for review";
        serviceConfig = {
          ExecStart = "${nixman}/bin/nixman _fleet-upgrade";
          TimeoutStartSec = "6h";
        };
      };

      systemd.timers.nixman-fleet-upgrade = {
        wantedBy = [ "timers.target" ];
        timerConfig = {
          OnCalendar = up.onCalendar;
          # Powered off at the scheduled time: do it when back up rather than skip the week
          Persistent = true;
        };
      };
    })
  ]);
}
