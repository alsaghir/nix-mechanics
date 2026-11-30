# Loops: `pkgs` comes from `config`, and `imports` decides what `config` is.
{ pkgs, ... }:
{
  imports = [ "${pkgs.path}/nixos/modules/profiles/minimal.nix" ];
}
