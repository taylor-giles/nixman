{ pkgs, lib, ... }:

{
  description = "Commit and push local changes (optional message argument)";
  category = "common";
  runtimeInputs = [ pkgs.git ];
  text = ''
    commitMessage="''${1:-}"

    if [ -n "$(git status --porcelain)" ]; then
      if [ -z "$commitMessage" ]; then
        git diff HEAD
        printf "Commit message (Ctrl+C to cancel): "
        read -r commitMessage
      fi
      git add .
      git commit -m "$commitMessage"
    fi

    git push
  '';
}
