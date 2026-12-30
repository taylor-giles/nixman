{ pkgs, lib, editor, ... }:

{
  description = "Open the config repo in your editor ($EDITOR, or programs.nixman.editor)";
  category = "common";
  text = ''
    ${if editor != null
      then "editor=${lib.escapeShellArg editor}"
      else ''editor="''${EDITOR:-}"''}

    if [ -z "$editor" ]; then
      echo "error: no editor: set \$EDITOR or programs.nixman.editor" >&2
      exit 1
    fi

    # The command may carry arguments (e.g. "code --wait"), so split it into words
    read -ra editor_cmd <<< "$editor"
    exec "''${editor_cmd[@]}" "$NIX_CONFIG_DIR"
  '';
}
