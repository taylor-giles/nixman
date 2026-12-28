{ pkgs, lib, paths, ... }:

{
  description = "Refresh container-images.json digests from the registries";
  runtimeInputs = [ pkgs.skopeo pkgs.jq pkgs.coreutils pkgs.gnused ];
  text = ''
    file="${paths.containerImages}"
    original=$(jq . "$file")
    data="$original"

    workdir=$(mktemp -d)
    trap 'rm -rf "$workdir"' EXIT

    mapfile -t names < <(echo "$data" | jq -r 'keys[]')

    echo "Checking container images for updates..." >&2

    # Resolve in parallel; the top-level (manifest list) digest is architecture-independent
    for name in "''${names[@]}"; do
      (
        image=$(echo "$data" | jq -r --arg n "$name" '.[$n].image')
        if digest=$(skopeo inspect --no-creds --no-tags --format '{{.Digest}}' "docker://$image" 2> "$workdir/$name.err") \
            && [ -n "$digest" ]; then
          echo "$digest" > "$workdir/$name.digest"
        fi
      ) &
    done
    wait

    for name in "''${names[@]}"; do
      old=$(echo "$data" | jq -r --arg n "$name" '.[$n].digest // "none"')
      if [ -f "$workdir/$name.digest" ]; then
        new=$(cat "$workdir/$name.digest")
        data=$(echo "$data" | jq --arg n "$name" --arg d "$new" '.[$n].digest = $d')
        if [ "$old" != "$new" ]; then
          echo "  $name: ''${old:0:19} -> ''${new:0:19}" >&2
        fi
      else
        echo "  $name: warning: could not resolve digest, keeping existing pin" >&2
        sed 's/^/    /' "$workdir/$name.err" >&2 || true
      fi
    done

    new=$(echo "$data" | jq .)
    echo "$new" > "$file"

    if [ "$new" != "$original" ]; then
      echo "info: $file changed" >&2
    else
      echo "$file unchanged" >&2
    fi
  '';
}
