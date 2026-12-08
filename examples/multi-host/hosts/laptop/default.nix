{ inputs }:
{
  config,
  lib,
  ...
}:
let
  inherit (config.myConfig) users primaryUser;
in
{
  imports = [ ./hardware-configuration.nix ];

  boot.loader.grub.device = "nodev";
  system.stateVersion = "26.05";

  assertions = [
    {
      assertion = primaryUser != null && users ? ${primaryUser};
      message = "myConfig.primaryUser must name one of this host's users.";
    }
  ];

  # Accounts derived from myConfig.users (injected from registry.nix).
  users.users = lib.mapAttrs' (
    _: u:
    lib.nameValuePair u.username {
      isNormalUser = true;
      description = u.fullName;
      home = u.homeDirectory;
      inherit (u) extraGroups;
    }
  ) users;

  # `inputs` passed lexically by importApply — no specialArgs needed.
  nix.registry.nixpkgs.flake = inputs.nixpkgs;

  environment.variables.NIXOS_DESKTOP = lib.mkIf config.myConfig.desktop.niri.enable "niri";
}
