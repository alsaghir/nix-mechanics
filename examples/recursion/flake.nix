{
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs =
    { nixpkgs, ... }:
    let
      system = "x86_64-linux";
      withOverlay =
        overlay:
        import nixpkgs {
          inherit system;
          overlays = [ overlay ];
        };
      laptop =
        module:
        nixpkgs.lib.nixosSystem {
          modules = [
            ./configuration.nix
            module
          ];
        };
    in
    {
      packages.${system} = {
        hello-loop =
          (withOverlay (final: prev: { hello = final.hello.overrideAttrs { doCheck = false; }; })).hello;
        hello =
          (withOverlay (final: prev: { hello = prev.hello.overrideAttrs { doCheck = false; }; })).hello;
      };

      nixosConfigurations = {
        wayland-if = laptop ./wayland-if.nix;
        wayland = laptop ./wayland.nix;
        minimal-pkgs = laptop ./minimal-pkgs.nix;
        minimal = laptop ./minimal.nix;
      };
    };
}
