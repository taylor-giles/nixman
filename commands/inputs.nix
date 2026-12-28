{ pkgs, lib, ... }:

{
  description = "Bump channel, assets, images and flake.lock without rebuilding";
  runtimeInputs = [ pkgs.nix pkgs.curl pkgs.jq pkgs.coreutils pkgs.gnugrep pkgs.gnused ];
  text = ''
    # Detect the current and latest stable NixOS release channels
    current_version=$(grep -oP 'nixpkgs/nixos-\K[0-9]+\.[0-9]+' "$NIX_CONFIG_DIR/flake.nix" | head -1)
    # An API error (e.g. rate limit) leaves this empty, which skips the bump below
    latest_version=$(curl -fsS "https://api.github.com/repos/NixOS/nixpkgs/git/matching-refs/heads/nixos-" \
      | jq -r '.[].ref' \
      | grep -oP 'nixos-\K[0-9]+\.[0-9]+' \
      | sort -V \
      | tail -1) || latest_version=""

    if [ -z "$latest_version" ]; then
      echo "warning: could not determine latest NixOS version, skipping channel upgrade" >&2
    elif [ "$current_version" != "$latest_version" ]; then
      echo "Upgrading NixOS channel from $current_version to $latest_version..."
      sed -i \
        "s/nixos-''${current_version}/nixos-''${latest_version}/g; s/release-''${current_version}/release-''${latest_version}/g" \
        "$NIX_CONFIG_DIR/flake.nix"
    else
      echo "Already on latest NixOS channel ($current_version)"
    fi

    "$NIXMAN_LIBEXEC/assets" || echo "warning: GitHub asset update failed, continuing with existing pins" >&2
    "$NIXMAN_LIBEXEC/images" || echo "warning: container image update failed, continuing with existing pins" >&2
    nix flake update
  '';
}
