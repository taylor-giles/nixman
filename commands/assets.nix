{ pkgs, lib, paths, ... }:

{
  description = "Refresh github-assets.json from the latest releases";
  runtimeInputs = [ pkgs.curl pkgs.jq pkgs.coreutils ];
  text = ''
    file="${paths.githubAssets}"
    original=$(jq . "$file")
    data=$(cat "$file")

    workdir=$(mktemp -d)
    trap 'rm -rf "$workdir"' EXIT

    # Resolve one entry; writes $workdir/<name>.tag as soon as the latest tag
    # is known and $workdir/<name>.result (JSON) on success. Any failure aborts
    # the entry (run under set -e in a subshell by check_entry).
    process_entry() {
      name="$1"
      entry=$(echo "$data" | jq -c --arg n "$name" '.[$n]')
      owner=$(echo "$entry" | jq -r '.owner')
      repo=$(echo "$entry" | jq -r '.repo')
      assetPattern=$(echo "$entry" | jq -r '.assetPattern // empty')
      assetName=$(echo "$entry" | jq -r '.assetName')
      versionLocked=$(echo "$entry" | jq -r '.versionLocked // false')

      if [ "$versionLocked" = "true" ]; then
        # Don't check for a newer release - re-fetch current tag and hash
        tag=$(echo "$entry" | jq -r '.tag')
        release=$(curl -fsSL "https://api.github.com/repos/$owner/$repo/releases/tags/$tag")
      else
        release=$(curl -fsSL "https://api.github.com/repos/$owner/$repo/releases/latest")
        tag=$(echo "$release" | jq -r '.tag_name')
      fi
      echo "$tag" > "$workdir/$name.tag"

      if [ -n "$assetPattern" ]; then
        asset=$(echo "$release" | jq -c --arg pat "$assetPattern" \
          'first(.assets[] | select(.name | test($pat))) // empty')
        if [ -z "$asset" ]; then
          echo "no release asset matching /$assetPattern/ in $tag" >&2
          exit 1
        fi
      else
        asset=$(echo "$release" | jq -c --arg asset "$assetName" \
          'first(.assets[] | select(.name == $asset)) // empty')
        if [ -z "$asset" ]; then
          echo "no release asset named $assetName in $tag" >&2
          exit 1
        fi
      fi
      assetName=$(echo "$asset" | jq -r '.name')
      url=$(echo "$asset" | jq -r '.browser_download_url')
      digest=$(echo "$asset" | jq -r '.digest // empty')

      if [[ "$digest" == sha256:* ]]; then
        # GitHub computes this at upload time, so there's nothing to download
        sha256="''${digest#sha256:}"
      elif [ "$tag" = "$(echo "$entry" | jq -r '.tag')" ] && [ -n "$(echo "$entry" | jq -r '.sha256 // empty')" ]; then
        # No digest (an old release), but the pin is already this release and published assets don't change
        sha256=$(echo "$entry" | jq -r '.sha256')
      else
        tmpfile="$workdir/$name.download"
        curl -fsSL -o "$tmpfile" "$url"
        sha256=$(sha256sum "$tmpfile" | cut -d' ' -f1)
        rm -f "$tmpfile"
      fi

      jq -n --arg tag "$tag" --arg sha256 "$sha256" --arg assetName "$assetName" \
        '{tag: $tag, sha256: $sha256, assetName: $assetName}' > "$workdir/$name.result"
    }

    # Run process_entry, then print this entry's block (summary line plus any
    # warnings) in a single write so concurrent entries never interleave.
    check_entry() {
      name="$1"
      set +e
      ( set -e; process_entry "$name" ) > "$workdir/$name.log" 2>&1
      rc=$?
      set -e

      owner=$(echo "$data" | jq -r --arg n "$name" '.[$n].owner')
      repo=$(echo "$data" | jq -r --arg n "$name" '.[$n].repo')
      current=$(echo "$data" | jq -r --arg n "$name" '.[$n].tag')
      latest="?"
      [ -f "$workdir/$name.tag" ] && latest=$(cat "$workdir/$name.tag")

      block="  $name ($owner/$repo) $current -> $latest"$'\n'
      if [ "$rc" -ne 0 ]; then
        if [ -s "$workdir/$name.log" ]; then
          while IFS= read -r line; do
            block+="    warning: $name: $line"$'\n'
          done < "$workdir/$name.log"
        else
          block+="    warning: $name: upgrade check failed"$'\n'
        fi
        block+="    keeping existing pin"$'\n'
      fi
      printf '%s' "$block" >&2
    }

    mapfile -t names < <(echo "$data" | jq -r 'keys[]')

    echo "Checking GitHub assets for updates..." >&2

    # Check all entries in parallel; each prints its block as soon as it finishes
    for name in "''${names[@]}"; do
      check_entry "$name" &
    done
    wait

    # Merge successful results; failed entries stay unchanged
    for name in "''${names[@]}"; do
      if [ -f "$workdir/$name.result" ]; then
        data=$(echo "$data" | jq --arg name "$name" --slurpfile r "$workdir/$name.result" \
          '.[$name] += $r[0]')
      fi
    done

    new=$(echo "$data" | jq .)
    echo "$new" > "$file"

    if [ "$new" != "$original" ]; then
      echo "info: $file changed - run nixman push \"<commit message>\" to commit and push it" >&2
    else
      echo "$file unchanged" >&2
    fi
  '';
}
