# usage: _build-hosts <flake-dir> <rev> <out-dir> <host>...
{ pkgs, lib, ... }:

{
  needsRepo = false;
  runtimeInputs = [ pkgs.nix pkgs.coreutils ];
  text = ''
    flakeDir="$1"
    rev="$2"
    outDir="$3"
    shift 3

    mkdir -p "$outDir"

    # ?rev= reads the commit straight from the git dir, even an unpushed one
    flake="git+file://$flakeDir?rev=$rev"

    failed=()
    for host in "$@"; do
      echo "nixman: building $host at $rev"

      # --out-link registers a GC root, so nix-collect-garbage can't drop the closure
      if ! nix build --print-build-logs \
        --out-link "$outDir/$host" \
        "$flake#nixosConfigurations.$host.config.system.build.toplevel"; then
        failed+=("$host")
      fi
    done

    if [ "''${#failed[@]}" -gt 0 ]; then
      echo "nixman: FAILED to build: ''${failed[*]}" >&2
      exit 1
    fi
  '';
}
