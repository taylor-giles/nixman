# Env: NIXMAN_HUB_HOSTS, NIXMAN_BASE_BRANCH, STATE_DIRECTORY
{ pkgs, lib, ... }:

{
  runtimeInputs = [ pkgs.git pkgs.nix pkgs.openssh pkgs.coreutils ];
  text = ''
    git fetch --quiet origin "$NIXMAN_BASE_BRANCH"
    rev="$(git rev-parse FETCH_HEAD)"

    # Polled often, so a head that is already built must cost nothing
    if [ "$(cat "$STATE_DIRECTORY/base.rev" 2>/dev/null || true)" = "$rev" ]; then
      echo "nixman: $NIXMAN_BASE_BRANCH at $rev is already prebuilt"
      exit 0
    fi

    # shellcheck disable=SC2086
    "$NIXMAN_LIBEXEC/_build-hosts" "$NIX_CONFIG_DIR" "$rev" "$STATE_DIRECTORY/base" $NIXMAN_HUB_HOSTS
    echo "$rev" > "$STATE_DIRECTORY/base.rev"
  '';
}
