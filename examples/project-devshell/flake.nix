{
  description = "Single-source-of-truth project flake example";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs =
    { nixpkgs, ... }:
    let
      inherit (nixpkgs) lib;
      system = "x86_64-linux";
      pkgs = nixpkgs.legacyPackages.${system};

      # Single source of truth: read metadata straight from project manifests.
      workspace = (lib.importTOML ./Cargo.toml).workspace.package;
      toolchainChannel = (lib.importTOML ./rust-toolchain.toml).toolchain.channel;

      name = "my-app";
      inherit (workspace) version;
      rustVersion = workspace.rust-version;

      # Filtered source: excludes README.md, flake.nix, and editor files.
      src = lib.fileset.toSource {
        root = ./.;
        fileset = lib.fileset.unions [
          ./Cargo.toml
          ./rust-toolchain.toml
          (lib.fileset.fileFilter (file: file.hasExt "rs") ./.)
        ];
      };

      checks = {
        # Cross-file invariant: Cargo.toml MSRV must match rust-toolchain.toml.
        rust-version = pkgs.runCommand "${name}-rust-version" { } (
          if toolchainChannel == rustVersion || lib.versions.majorMinor toolchainChannel == rustVersion then
            "touch $out"
          else
            ''
              echo "Cargo.toml rust-version (${rustVersion}) != rust-toolchain.toml channel (${toolchainChannel})" >&2
              exit 1
            ''
        );
      };
    in
    {
      checks.${system} = checks;

      packages.${system}.default = pkgs.stdenvNoCC.mkDerivation {
        pname = name;
        inherit version src;
        passthru = {
          inherit rustVersion;
        };
        dontUnpack = true;
        installPhase = ''
          mkdir -p $out
          printf '%s\n' "$version" > "$out/version"
        '';
      };

      devShells.${system}.default = pkgs.mkShell {
        name = "${name}-devshell";
        packages = [
          pkgs.rustc
          pkgs.cargo
          pkgs.nixfmt
        ];
        shellHook = ''
          mkdir -p .sdk/bin
          ln -sfT "${pkgs.rustc}/bin/rustc" .sdk/bin/rustc
          export PATH="$PWD/.sdk/bin:$PATH"
          echo "${name} dev shell (${version}, rust ${rustVersion})"
        '';
      };

      formatter.${system} = pkgs.nixfmt-tree;
    };
}
