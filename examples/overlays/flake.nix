{
  description = "An overlay: change hello for every package that uses it";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs =
    { self, nixpkgs, ... }:
    let
      pkgs = import nixpkgs {
        system = "x86_64-linux";
        overlays = [ self.overlays.default ];
      };
    in
    {
      overlays.default = import ./overlay.nix;

      packages.x86_64-linux = {
        inherit (pkgs) hello greet-twice;
      };
    };
}
