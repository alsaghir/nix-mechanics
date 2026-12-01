{
  description = "A script and the program it runs";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs =
    { nixpkgs, ... }:
    let
      pkgs = nixpkgs.legacyPackages.x86_64-linux;
      inherit (pkgs) lib;
    in
    {
      packages.x86_64-linux = {
        moo-plain = pkgs.stdenv.mkDerivation {
          pname = "moo-plain";
          version = "1.0";
          src = ./src;

          installPhase = ''
            runHook preInstall
            install -D moo.sh $out/bin/moo
            runHook postInstall
          '';

          meta.mainProgram = "moo";
        };

        moo = pkgs.stdenv.mkDerivation {
          pname = "moo";
          version = "1.0";
          src = ./src;

          nativeBuildInputs = [ pkgs.makeWrapper ];

          installPhase = ''
            runHook preInstall
            install -D moo.sh $out/bin/moo
            wrapProgram $out/bin/moo --prefix PATH : ${lib.makeBinPath [ pkgs.cowsay ]}
            runHook postInstall
          '';

          meta.mainProgram = "moo";
        };

        moo-app = pkgs.writeShellApplication {
          name = "moo";
          runtimeInputs = [ pkgs.cowsay ];
          text = ''
            cowsay "$@"
          '';
        };
      };
    };
}
