{ pkgs, ... }:
{
  imports = [ ./hardware-configuration.nix ];

  networking.hostName = "my-laptop";
  boot.loader.grub.device = "nodev";
  system.stateVersion = "26.05";

  programs.nix-ld = {
    enable = true;
    # Reuse Nixpkgs' FHS runtime library lists for unpatched prebuilt binaries.
    libraries =
      (pkgs.appimageTools.defaultFhsEnvArgs.multiPkgs pkgs)
      ++ (pkgs.steam-run.args.multiPkgs pkgs)
      ++ [
        pkgs.libsecret
        pkgs.nspr
      ];
  };
}
