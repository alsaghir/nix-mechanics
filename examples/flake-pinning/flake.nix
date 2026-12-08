{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    { nixpkgs, ... }@inputs:
    {
      nixosConfigurations.my-laptop = nixpkgs.lib.nixosSystem {
        modules = [
          ./hardware-configuration.nix
          {
            boot.loader.systemd-boot.enable = true;
            networking.hostName = "my-laptop";
            system.stateVersion = "26.05";
          }
          (nixpkgs.lib.modules.importApply ./flake-pinning.nix { inherit inputs; })
        ];
      };
    };
}
