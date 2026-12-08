{ inputs }:
{
  config,
  lib,
  pkgs,
  ...
}:
{
  home.stateVersion = "26.05";
  home.packages = [ pkgs.hello ];

  home.sessionVariables = {
    # `inputs` arrived lexically via importApply without specialArgs.
    NIXPKGS_SHORT_REV = inputs.nixpkgs.shortRev or "dirty";
    DESKTOP_SESSION = lib.mkIf config.myConfig.desktop.niri.enable "niri";
  };
}
