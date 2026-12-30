# nixman: one command for managing this config repo and its fleet.
#
#   nixman <command> [args]     (nixman help lists the commands)
#
# Every file in ./commands is a subcommand, discovered at evaluation time (the same way hosts are
# discovered from hosts/), so adding one never requires editing this file. A command file is
# { pkgs, lib } -> { description, runtimeInputs, text, category?, needsRepo? }:
#   description    one line for `nixman help`; commands without one (or starting with _) are internal
#   category       common, hub or other (the default): the section of `nixman help` it is listed under
#   runtimeInputs  packages put on PATH for the command
#   text           bash body; it starts in $NIX_CONFIG_DIR unless needsRepo = false
# A command file also receives `paths`, `agenix`, `agenixRules`, and `editor`
# Commands call each other through "$NIXMAN_LIBEXEC/<command>".
{ pkgs
, lib ? pkgs.lib
, agenix ? pkgs.agenix
, paths ? { } # overrides for ./paths.nix
, editor ? null # editor command for `nixman edit`; null means $EDITOR
}:

let
  allPaths = import ./paths.nix // paths;

  # Bash for the commands that run agenix. agenix reads its rules from a Nix file; this writes
  # one into the repo root (agenix resolves secret paths relative to the rules file's directory)
  # that grants every secret found in the repo, plus any paths given (which may not exist yet).
  # It removes the file when the command exits.
  agenixRules = ''
    # Identities agenix decrypts with: age admin key, $NIXMAN_IDENTITY, host key, then SSH keys.
    identity_args=()
    for key in "''${NIXMAN_IDENTITY:-}" "''${XDG_CONFIG_HOME:-$HOME/.config}/age/admin.key" \
        /etc/age/host.key "$HOME/.ssh/id_ed25519" "$HOME/.ssh/id_rsa"; do
      if [ -n "$key" ] && [ -r "$key" ]; then
        identity_args+=(--identity "$key")
      fi
    done

    # shellcheck disable=SC2120 # no arguments is fine: the paths are optional
    make_rules_file() {
      local extra="" p
      for p in "$@"; do
        case "$p" in
          *\"*|*\\*|*\$*|*\`*) echo "error: unsupported characters in $p" >&2; exit 1 ;;
        esac
        extra+=" \"$p\""
      done
      RULES_FILE="$(mktemp -p "$NIX_CONFIG_DIR" .agenix-rules-XXXXXX.nix)"
      trap 'rm -f "$RULES_FILE"' EXIT
      cat > "$RULES_FILE" <<EOF
    import ${./lib}/secrets-rules.nix {
      root = ./.;
      paths = builtins.fromJSON (builtins.readFile ${pkgs.writeText "nixman-paths.json" (builtins.toJSON allPaths)});
      extra = [$extra ];
    }
    EOF
    }
  '';

  commandDir = ./commands;
  entries = builtins.readDir commandDir;
  names = map (f: lib.removeSuffix ".nix" f)
    (builtins.filter (f: entries.${f} == "regular" && lib.hasSuffix ".nix" f) (builtins.attrNames entries));

  preamble = ''
    if [ -z "''${NIX_CONFIG_DIR:-}" ]; then
      echo "error: NIX_CONFIG_DIR is not set (see hosts/<name>/default.nix)" >&2
      exit 1
    fi
    cd "$NIX_CONFIG_DIR"
  '';

  commands = lib.genAttrs names (name:
    { needsRepo = true; description = null; category = "other"; runtimeInputs = [ ]; }
    // import (commandDir + "/${name}.nix") { inherit pkgs lib agenix agenixRules editor; paths = allPaths; });

  build = name: c: pkgs.writeShellApplication {
    inherit name;
    inherit (c) runtimeInputs;
    text = lib.optionalString c.needsRepo preamble + c.text;
  };

  libexec = pkgs.linkFarm "nixman-libexec" (lib.mapAttrsToList
    (name: c: { inherit name; path = "${build name c}/bin/${name}"; })
    commands);

  public = lib.filterAttrs (n: c: c.description != null && !lib.hasPrefix "_" n) commands;
  publicNames = builtins.attrNames public;

  helpSections = [
    { category = "common"; title = "Common Commands"; }
    { category = "hub"; title = "Fleet Hub Commands (hub host only)"; }
    { category = "other"; title = "Other Commands"; }
  ];

  helpSection = { category, title }:
    let inSection = lib.filterAttrs (_: c: c.category == category) public;
    in lib.optionalString (inSection != { }) ''
      ${title}:
      ${lib.concatStringsSep "\n" (lib.mapAttrsToList
        (n: c: "  ${builtins.substring 0 14 (n + "              ")} ${c.description}") inSection)}
    '';

  helpFile = pkgs.writeText "nixman-help" ''
    Usage: nixman <command> [args]

    ${lib.concatStringsSep "\n" (map helpSection helpSections)}'';

  dispatcher = pkgs.writeShellApplication {
    name = "nixman";
    text = ''
      export NIXMAN_LIBEXEC=${libexec}

      cmd="''${1:-help}"
      case "$cmd" in
        help|-h|--help) cat ${helpFile}; exit 0 ;;
      esac
      shift

      if [[ "$cmd" == */* || ! -x "$NIXMAN_LIBEXEC/$cmd" ]]; then
        echo "nixman: unknown command '$cmd'" >&2
        cat ${helpFile} >&2
        exit 1
      fi

      exec "$NIXMAN_LIBEXEC/$cmd" "$@"
    '';
  };

  completions = pkgs.runCommand "nixman-completions" { } ''
    mkdir -p $out/share/bash-completion/completions $out/share/zsh/site-functions
    cat > $out/share/bash-completion/completions/nixman <<'EOS'
    _nixman() {
      if [ "$COMP_CWORD" -eq 1 ]; then
        mapfile -t COMPREPLY < <(compgen -W "${lib.concatStringsSep " " publicNames}" -- "''${COMP_WORDS[1]}")
      fi
    }
    complete -F _nixman nixman
    EOS
    cat > $out/share/zsh/site-functions/_nixman <<'EOS'
    #compdef nixman
    _arguments '1:command:(${lib.concatStringsSep " " publicNames})' '*::argument:_files'
    EOS
  '';
in

pkgs.symlinkJoin {
  name = "nixman";
  paths = [ dispatcher completions ];
  passthru = { inherit libexec; };
}
