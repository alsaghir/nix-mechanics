{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      home-manager,
    }@inputs:
    let
      builders = import ./builders.nix { inherit (nixpkgs) lib; };
    in
    {
      # Downstream flakes reuse these modules with their own registry.
      lib.mkBuilders = args: import ./builders.nix ({ inherit (nixpkgs) lib; } // args);

      homeManagerModules.default = ./options.nix;

      overlays.default = _final: prev: {
        greetWithTag = prev.writeText "greet-tag" "from-global-overlay";
      };

      nixosConfigurations = builders.mkAllNixosSystems {
        inherit nixpkgs inputs self;
        overlays = [ self.overlays.default ];
        sharedModules = [ ./options.nix ];
      };

      homeConfigurations = builders.mkAllHomeConfigurations {
        inherit nixpkgs home-manager inputs;
        overlays = [ self.overlays.default ];
        sharedModules = [ self.homeManagerModules.default ];
      };
    };
}
