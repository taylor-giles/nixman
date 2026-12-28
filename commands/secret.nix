{ pkgs, lib, paths, agenix, agenixRules, ... }:

{
  description = "Create or edit an agenix secret";
  runtimeInputs = [ pkgs.git pkgs.nix agenix ];
  text = ''
    if [ $# -ne 1 ]; then
      echo "usage: nixman secret <path>" >&2
      echo "  e.g. nixman secret ${paths.sharedSecretsDir}/mysecret.age            (shared)" >&2
      echo "       nixman secret ${paths.hostsDir}/myhostname/${paths.hostSecretsDir}/mysecret.age      (host-specific)" >&2
      exit 1
    fi
    SECRET_PATH="$1"

    git pull

    ${agenixRules}
    # Build --identity flags from all available keys. Newer agenix requires a
    # resolvable identity even when creating a new file.
    identity_args=()
    for key in "/etc/age/host.key" "$HOME/.ssh/id_ed25519" "$HOME/.ssh/id_rsa"; do
      if [ -r "$key" ]; then
        identity_args+=(--identity "$key")
      fi
    done

    # Rules are computed from the repo (lib/secrets-rules.nix in nixman) rather than a rules
    # file in it, and include $SECRET_PATH even when it doesn't exist yet, so agenix treats a
    # new file as brand new (blank cleartext, no decrypt attempted) and an existing one as
    # decrypt-then-edit.
    if [ -e "$SECRET_PATH" ]; then existed=1; else existed=0; fi
    make_rules_file "$SECRET_PATH"

    AGENIX_RULES="$RULES_FILE" agenix -e "$SECRET_PATH" "''${identity_args[@]}"

    if [ ! -e "$SECRET_PATH" ]; then
      echo "error: $SECRET_PATH was not created (editor exited without saving?)" >&2
      exit 1
    fi
    if [ "$existed" = 1 ]; then
      echo "Secret updated at $SECRET_PATH."
    else
      echo "Secret created at $SECRET_PATH."
    fi

    echo "  > Review with 'git status'/'git diff', then commit and push."
    echo "  > On any other host that needs it, 'git pull'."
  '';
}
