{
  description = "Nix Mechanics — how Nix and NixOS actually work, explained !";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs =
    { self, nixpkgs }:
    let
      # The only system the examples are run and checked on.
      system = "x86_64-linux";
      pkgs = nixpkgs.legacyPackages.${system};
      book = import ./nix/book.nix {
        inherit pkgs;
        refs = import ./nix/refs.nix;
      };
    in
    {
      formatter.${system} = pkgs.nixfmt-tree;

      packages.${system}.default = book.site;

      checks.${system} =
        import ./nix/check-examples.nix {
          inherit pkgs nixpkgs;
          lockFile = ./flake.lock;
          root = ./examples;
        }
        // {
          book = self.packages.${system}.default;
        };

      devShells.${system} = {
        default = pkgs.mkShell {
          name = "nix-mechanics-devshell";
          inherit (book) env;

          packages =
            book.tools
            ++ (with pkgs; [
              git
              curl
              jq
              (import ./nix/transcript.nix {
                inherit pkgs nixpkgs;
                lockFile = ./flake.lock;
              })
            ]);

          shellHook = ''
            book-assets
            echo "✅ Nix Mechanics dev shell ready ($(mdbook --version))" >&2
          '';
        };
      };
    };
}
