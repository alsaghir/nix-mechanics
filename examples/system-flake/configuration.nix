# Only the lines this example needs; your /etc/nixos/configuration.nix has
# many more.
{ config, pkgs, ... }:
{
  imports = [ ./hardware-configuration.nix ];

  boot.loader.systemd-boot.enable = true;
  networking.hostName = "my-laptop";
  programs.firefox.enable = true;

  system.stateVersion = "26.05";
}
