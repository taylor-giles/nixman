{ pkgs, lib, ... }:

{
  description = "Pull the config repo from origin";
  category = "common";
  runtimeInputs = [ pkgs.git ];
  text = ''
    git pull
  '';
}
