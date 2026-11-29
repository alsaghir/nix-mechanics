{
  description = "Changing Nixpkgs packages with override and overrideAttrs";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs =
    { nixpkgs, ... }:
    let
      pkgs = nixpkgs.legacyPackages.x86_64-linux;
    in
    {
      packages.x86_64-linux = {
        # Same recipe, different argument: build with clang instead of gcc.
        hello-clang = pkgs.hello.override { stdenv = pkgs.clangStdenv; };

        # Same arguments, changed recipe: new name, an extra `hi` command.
        hello-hi = pkgs.hello.overrideAttrs (old: {
          pname = "hello-hi";
          postInstall = (old.postInstall or "") + ''
            ln -s hello $out/bin/hi
          '';
        });
      };
    };
}
