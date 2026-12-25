{
  description = "The same file, as a path and as text";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs =
    { nixpkgs, ... }:
    let
      pkgs = nixpkgs.legacyPackages.x86_64-linux;
      show = file: pkgs.runCommand "show" { inherit file; } "cp $file $out";
    in
    {
      packages.x86_64-linux = {
        default = show "${./greeting.txt}";
        broken = show (toString ./greeting.txt);
      };
    };
}
