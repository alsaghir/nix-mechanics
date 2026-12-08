# Typed option boundary between builders.nix and feature modules.
# Pure option declarations so both NixOS and Home Manager can import this file.
{ config, lib, ... }:
let
  inherit (lib) mkEnableOption mkOption types;
in
{
  options.myConfig = {
    users = mkOption {
      default = { };
      description = "Accounts assigned to this host, keyed by registry user id.";
      type = types.attrsOf (
        types.submodule (
          { name, ... }:
          {
            options = {
              username = mkOption {
                type = types.str;
                default = name;
              };
              fullName = mkOption {
                type = types.str;
                default = name;
              };
              homeDirectory = mkOption {
                type = types.str;
                default = "/home/${name}";
              };
              extraGroups = mkOption {
                type = types.listOf types.str;
                default = [ ];
              };
            };
          }
        )
      );
    };

    primaryUser = mkOption {
      type = types.nullOr types.str;
      default = null;
      description = "Key into myConfig.users of the host's main user.";
    };

    desktops = mkOption {
      type = types.listOf (
        types.enum [
          "gnome"
          "niri"
        ]
      );
      default = [ ];
      description = "Desktops this host runs; defaults both NixOS and HM halves.";
    };

    desktop = {
      niri.enable = mkEnableOption "Niri desktop" // {
        default = lib.elem "niri" config.myConfig.desktops;
      };
      gnome.enable = mkEnableOption "GNOME desktop" // {
        default = lib.elem "gnome" config.myConfig.desktops;
      };
    };
  };
}
