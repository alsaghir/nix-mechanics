{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    { nixpkgs, home-manager, ... }:
    let
      pkgs = nixpkgs.legacyPackages.x86_64-linux;
    in
    {
      nixosConfigurations.my-laptop = nixpkgs.lib.nixosSystem {
        modules = [ ./nix-ld.nix ];
      };

      homeConfigurations.you = home-manager.lib.homeManagerConfiguration {
        inherit pkgs;
        modules = [
          ./writable.nix
          ./certs.nix
          ./bash-hook.nix
          {
            home = {
              username = "you";
              homeDirectory = "/home/you";
              stateVersion = "26.05";
              enableNixpkgsReleaseCheck = false;
            };

            programs.direnv.enable = true;

            myConfig = {
              checkout = "/home/you/src/my-config";
              writableConfigs = [
                "editor"
                "app/settings.json"
              ];
              certs = {
                enable = true;
                runtimeCertificateFiles = [ "/home/you/.config/cluster/ca.pem" ];
              };
              bashHook = {
                enable = true;
                execZsh = true;
              };
            };
          }
        ];
      };

      homeConfigurations.missingCheckout = home-manager.lib.homeManagerConfiguration {
        inherit pkgs;
        modules = [
          ./writable.nix
          {
            home = {
              username = "you";
              homeDirectory = "/home/you";
              stateVersion = "26.05";
              enableNixpkgsReleaseCheck = false;
            };
            myConfig.writableConfigs = [ "editor" ];
          }
        ];
      };
    };
}
