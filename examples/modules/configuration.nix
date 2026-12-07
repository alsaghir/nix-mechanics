{ lib, ... }:
{
  imports = [
    ./hardware-configuration.nix
    ./backup.nix
  ];

  networking.hostName = "my-laptop";
  boot.loader.grub.device = "nodev";
  system.stateVersion = "26.05";

  myApp.backup = {
    enable = true;
    retentionDays = 30;
    targets = {
      docs.path = "/home/you/Documents";
      photos = {
        path = "/home/you/Pictures";
        label = "family-photos";
      };
    };
    hooks = lib.mkAfter "echo backup-done";
  };
}
