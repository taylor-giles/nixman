# Runs on the fleet hub (module.nix sets the NIXMAN_* environment). Nothing is switched here:
# the result is a pushed branch that a GitHub Action turns into a pull request
# (.github/workflows/upgrade-pr.yml), which also posts the warnings and the inputs section as comments.
{ pkgs, lib, ... }:

{
  runtimeInputs = [ pkgs.git pkgs.nix pkgs.openssh pkgs.coreutils pkgs.findutils pkgs.gnugrep pkgs.gnused pkgs.gawk ];
  text = ''
    base="$NIXMAN_BASE_BRANCH"
    ok="$NIXMAN_UPGRADE_BRANCH"
    failedBranch="$NIXMAN_UPGRADE_BRANCH-failed"
    git=(git -c "user.name=$NIXMAN_GIT_NAME" -c "user.email=$NIXMAN_GIT_EMAIL")

    # A private clone, so neither the working checkout nor its branch is touched
    work="$(mktemp -d)"
    trap 'rm -rf "$work"' EXIT
    git clone --quiet "$(git -C "$NIX_CONFIG_DIR" remote get-url origin)" "$work/repo"
    cd "$work/repo"

    logs="$work/logs"
    mkdir -p "$logs"
    page="upgrade-$(date +%Y%m%d-%H%M%S).txt"
    pageUrl=""
    if [ -n "''${NIXMAN_LOGS_URL:-}" ]; then pageUrl="$NIXMAN_LOGS_URL/$page"; fi

    # Runs a command, showing its output and recording it in <file>
    capture() {
      local file="$1"
      shift
      "$@" 2>&1 | tee "$file"
    }

    # Every warning from the run, with its indented continuation lines, once each; nix's lock-file notice is not one
    collect_warnings() {
      cat "$logs"/*.log \
        | awk '
            function flush() { if (block != "" && !(block in seen)) { seen[block] = 1; print block } block = "" }
            /warning: updating lock file/ { flush(); incont = 0; next }
            /warning:/ { flush(); block = $0; incont = 1; next }
            incont && /^    / { block = block "\n" $0; next }
            { flush(); incont = 0 }
            END { flush() }' \
        | head -c 30000
    }

    # What the inputs step did, without the long content hashes
    collect_inputs() {
      sed -e "s/?narHash=[^']*//" "$logs/1-inputs.log" | head -c 30000
    }

    # Line 1 is the PR title, the text up to the first marker its description, and each marker's section a comment
    write_message() {
      local warnings
      warnings="$(collect_warnings)"
      {
        echo "$1"
        echo
        if [ -n "$pageUrl" ]; then echo "Upgrade logs: $pageUrl"; echo; fi
        if [ -n "''${2:-}" ]; then cat "$2"; fi
        if [ -n "$warnings" ]; then echo '%%% warnings %%%'; echo "$warnings"; fi
        echo '%%% inputs %%%'
        collect_inputs
      } > "$work/message"
      "''${git[@]}" commit --quiet --amend -F "$work/message"
    }

    publish_page() {
      if [ -z "$pageUrl" ]; then return 0; fi
      mkdir -p "$NIXMAN_LOGS_DIR"
      for f in "$logs"/*.log; do
        echo "===== $(basename "$f" .log) ====="
        cat "$f"
        echo
      done > "$NIXMAN_LOGS_DIR/$page"
      chmod 644 "$NIXMAN_LOGS_DIR/$page"

      find "$NIXMAN_LOGS_DIR" -name 'upgrade-*.txt' -printf '%T@ %p\n' \
        | sort -rn | tail -n +"$((NIXMAN_LOGS_KEEP + 1))" | cut -d' ' -f2- | xargs -r rm -f
    }

    git checkout --quiet -B "$ok" "origin/$base"

    capture "$logs/1-inputs.log" env NIX_CONFIG_DIR="$work/repo" "$NIXMAN_LIBEXEC/inputs"

    if [ -z "$(git status --porcelain)" ]; then
      echo "nixman: nothing to upgrade"
      # A stale branch would leave an empty PR open
      git push --quiet origin --delete "$ok" 2> /dev/null || true
      git push --quiet origin --delete "$failedBranch" 2> /dev/null || true
      exit 0
    fi

    git add -A
    "''${git[@]}" commit --quiet -m "$NIXMAN_COMMIT_MESSAGE"
    rev="$(git rev-parse HEAD)"

    read -ra hosts <<< "$NIXMAN_HUB_HOSTS"
    if ! capture "$logs/2-build.log" "$NIXMAN_LIBEXEC/_build-hosts" "$work/repo" "$rev" "$STATE_DIRECTORY/upgrade" "''${hosts[@]}"; then
      publish_page
      {
        echo '```'
        tail -n 80 "$logs/2-build.log"
        echo '```'
        echo
      } > "$work/failure"
      write_message "$NIXMAN_COMMIT_MESSAGE (build failed)" "$work/failure"
      git push --quiet --force origin "HEAD:refs/heads/$failedBranch"
      echo "nixman: build failed - pushed $failedBranch for a draft PR" >&2
      exit 1
    fi

    # The amend changes the commit id but not the tree that was built, so the closures still apply
    publish_page
    write_message "$NIXMAN_COMMIT_MESSAGE"

    git push --quiet --force origin "HEAD:refs/heads/$ok"
    git push --quiet origin --delete "$failedBranch" 2> /dev/null || true
    echo "nixman: pushed $ok"
  '';
}
