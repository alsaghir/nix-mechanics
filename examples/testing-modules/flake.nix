{
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs =
    { self, nixpkgs }:
    let
      inherit (nixpkgs) lib;
      pkgs = nixpkgs.legacyPackages.x86_64-linux;

      # Minimal stub for the home-manager option this module writes to.
      stubHome = {
        options.home.file = lib.mkOption {
          type = lib.types.attrsOf (lib.types.attrsOf lib.types.anything);
          default = { };
        };
      };

      evalWith =
        extra:
        lib.evalModules {
          modules = [
            stubHome
            self.homeManagerModules.default
            extra
          ];
        };

      disabled = evalWith { };
      banner = evalWith {
        myApp.motd = {
          enable = true;
          greeting = "Hi";
          style = "banner";
        };
      };
      invalid = evalWith {
        myApp.motd = {
          enable = true;
          style = "fancy";
        };
      };

      # Only .nix files enter the check derivation, so editing docs won't rerun lint.
      nixSources = lib.fileset.toSource {
        root = ./.;
        fileset = lib.fileset.fileFilter (file: file.hasExt "nix") ./.;
      };
    in
    {
      homeManagerModules.default = ./module.nix;

      checks.x86_64-linux = {
        module =
          assert disabled.config.home.file == { };
          assert banner.config.home.file.".config/motd".text == "=== Hi ===\n";
          assert !(builtins.tryEval (lib.deepSeq invalid.config.home.file true)).success;
          pkgs.writeText "motd-home-files.json" (builtins.toJSON banner.config.home.file);

        nixfmt = pkgs.runCommand "nixfmt-check" { nativeBuildInputs = [ pkgs.nixfmt ]; } ''
          find ${nixSources} -name '*.nix' -exec nixfmt --check {} +
          touch $out
        '';

        lint =
          pkgs.runCommand "lint-check"
            {
              nativeBuildInputs = [
                pkgs.deadnix
                pkgs.statix
              ];
            }
            ''
              cd ${nixSources}
              statix check .
              deadnix --fail --no-lambda-arg .
              touch $out
            '';
      };
    };
}
