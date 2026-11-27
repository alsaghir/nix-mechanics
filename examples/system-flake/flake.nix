{
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs =
    { nixpkgs, ... }:
    {
      nixosConfigurations.my-laptop = nixpkgs.lib.nixosSystem {
        modules = [ ./configuration.nix ];
      };
    };
}
