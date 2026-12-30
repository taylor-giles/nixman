{ pkgs, lib, paths, ... }:

{
  description = "Regenerate hardware-configuration.nix and this host's agenix key; --rotate replaces an existing key";
  runtimeInputs = [ pkgs.git pkgs.age ];
  text = ''
    ROTATE=0
    if [ "''${1:-}" = "--rotate" ]; then ROTATE=1; fi
    HOSTNAME="$(hostname)"
    HOST_DIR="${paths.hostsDir}/$HOSTNAME"
    HARDWARE_CONFIG="$HOST_DIR/${paths.hardwareConfig}"
    KEY_FILE="$HOST_DIR/${paths.hostKeyFile}"
    git pull

    if [ ! -d "$HOST_DIR" ]; then
      echo "error: $HOST_DIR does not exist in this repo" >&2
      exit 1
    fi

    # Regenerate hardware-configuration.nix - safe to run any time (e.g. after
    # a disk/partition change), and a no-op if nothing changed. Redirect
    # intentionally runs as the invoking user (not root) so the file is
    # user-writable for git, not root-owned.
    # shellcheck disable=SC2024
    sudo nixos-generate-config --show-hardware-config \
      > "$HARDWARE_CONFIG"
    if ! git diff --quiet -- "$HARDWARE_CONFIG"; then
      git add "$HARDWARE_CONFIG"
      git commit -m "Regenerate ${paths.hardwareConfig} for $HOSTNAME"
      echo "${paths.hardwareConfig} updated and committed."
    else
      echo "${paths.hardwareConfig} unchanged."
    fi

    if [ "$ROTATE" = 1 ] && sudo test -e /etc/age/host.key; then
      # --rotate: keep the old key so this host can still decrypt until 'nixman reencrypt' runs.
      sudo mv /etc/age/host.key /etc/age/host.key.old
    fi
    if sudo test -e /etc/age/host.key; then
      echo "/etc/age/host.key already exists - leaving it (and ${paths.hostKeyFile}) alone."
    else
      echo "No /etc/age/host.key found - generating a new agenix key for $HOSTNAME."
      KEY_SCRATCH="$(mktemp -d)/host.key"
      age-keygen -pq -o "$KEY_SCRATCH" 2>/dev/null
      AGE_PUBKEY="$(age-keygen -y "$KEY_SCRATCH")"

      printf '%s\n' "$AGE_PUBKEY" > "$KEY_FILE"
      git add "$KEY_FILE"
      git commit -m "Regenerate agenix key for $HOSTNAME"

      sudo install -d -m 700 /etc/age
      sudo install -m 600 "$KEY_SCRATCH" /etc/age/host.key
      rm -f "$KEY_SCRATCH"

      echo "New agenix key generated. This host cannot decrypt any secrets yet:"
      echo "  > Push this commit"
      echo "  > Run 'nixman reencrypt' on an already-authorized host, then push"
      echo "  > Run 'nixman update' here"
    fi
  '';
}
