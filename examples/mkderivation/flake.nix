{
  description = "A package with mkDerivation";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs =
    { nixpkgs, ... }:
    let
      pkgs = nixpkgs.legacyPackages.x86_64-linux;
    in
    {
      packages.x86_64-linux.default = pkgs.stdenv.mkDerivation {
        pname = "greet";
        version = "1.0";
        src = ./src;

        buildPhase = ''
          runHook preBuild
          $CC greet.c -o greet
          runHook postBuild
        '';

        installPhase = ''
          runHook preInstall
          install -D greet $out/bin/greet
          runHook postInstall
        '';

        meta.mainProgram = "greet";
      };
    };
}
