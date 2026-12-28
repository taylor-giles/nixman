# usage: _follow-unit <unit> <message>
{ pkgs, lib, ... }:

{
  needsRepo = false;
  runtimeInputs = [ pkgs.systemd ];
  text = ''
    unit="$1"

    if ! systemctl cat "$unit" > /dev/null 2>&1; then
      echo "error: $unit does not exist on this host (it only runs on the fleet hub)" >&2
      exit 1
    fi

    echo "$2 (Ctrl-C cancels the job; Ctrl-\ detaches and leaves it running)"

    # Anchored to now, so nothing is missed in the moment journalctl takes to attach
    journalctl -u "$unit" -f -o cat --since "$(date '+%Y-%m-%d %H:%M:%S')" &
    follower=$!
    trap 'sleep 1; kill "$follower" 2>/dev/null || true' EXIT

    # Background jobs ignore the terminal's Ctrl-C, so only this script reacts to it
    sudo systemctl start --wait "$unit" &
    waiter=$!

    # shellcheck disable=SC2329
    cancel() {
      echo
      echo "Cancelling $unit..."
      sudo systemctl stop "$unit"
    }

    # shellcheck disable=SC2329
    detach() {
      echo
      echo "Detached: $unit keeps running (cancel it with: sudo systemctl stop $unit)"
      kill "$waiter" 2>/dev/null || true
      exit 0
    }

    trap cancel INT
    trap detach QUIT

    # A trapped signal ends a wait early, so keep waiting until the job is really over
    while true; do
      status=0
      wait "$waiter" || status=$?
      if [ "$status" -le 128 ] || ! kill -0 "$waiter" 2>/dev/null; then break; fi
    done
    exit "$status"
  '';
}
