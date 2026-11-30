{
  description = "A script, and everything it needs to run";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs =
    { nixpkgs, ... }:
    let
      pkgs = nixpkgs.legacyPackages.x86_64-linux;
    in
    {
      packages.x86_64-linux = {
        inherit (pkgs) hello;
        default = pkgs.writeShellScriptBin "greet" ''
          ${pkgs.hello}/bin/hello --greeting="Hi from greet"
        '';
      };
    };
}
