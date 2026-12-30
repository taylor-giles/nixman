{ pkgs, lib, agenix, agenixRules, ... }:

{
  description = "Re-encrypt every secret for the current set of host keys";
  runtimeInputs = [ pkgs.git pkgs.nix agenix ];
  text = ''
    ${agenixRules}
    git pull
    make_rules_file
    AGENIX_RULES="$RULES_FILE" agenix -r "''${identity_args[@]}"

    echo "All secrets re-encrypted (every host). Review with 'git diff', then 'nixman push'."
  '';
}
