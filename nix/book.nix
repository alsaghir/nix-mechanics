# The site: an mdBook built from src/, with the tools the dev shell needs to
# serve it locally.
{ pkgs, refs }:
let
  inherit (pkgs) lib;

  tools = [
    pkgs.mdbook
    pkgs.mdbook-mermaid
    # Provides mdbook-tabs.
    pkgs.mdbook-plugins
    (import ./refs-preprocessor.nix { inherit pkgs; })
  ];

  # The plugins' JS and CSS are generated, not committed, so they always match
  # the plugin versions. Paths are the ones book.toml loads.
  assets = pkgs.writeShellApplication {
    name = "book-assets";
    runtimeInputs = tools;
    text = ''
      # Its install log is only a usage hint.
      RUST_LOG=warn mdbook-mermaid install .
      mdbook-tabs install
    '';
  };

  # mdBook reads its settings from MDBOOK_* variables too, so the repository
  # link comes from refs.nix instead of being repeated in book.toml.
  env.MDBOOK_OUTPUT__HTML__GIT_REPOSITORY_URL = refs.repo;
in
{
  inherit env;
  tools = tools ++ [ assets ];

  site = pkgs.stdenvNoCC.mkDerivation {
    name = "nix-mechanics";
    inherit env;

    src = lib.fileset.toSource {
      root = ../.;
      fileset = lib.fileset.unions [
        ../book.toml
        ../src
        ../theme
        # Pages show example files with {{#include}}.
        ../examples
      ];
    };

    nativeBuildInputs = tools ++ [
      assets
      pkgs.lychee
      # lychee won't start without CA certificates, even offline.
      pkgs.cacert
    ];

    # mdBook only logs a missing {{#include}} and still exits 0, so any ERROR
    # or WARN line fails the build. It doesn't check links at all; lychee
    # checks every internal link and #anchor (external ones need a network).
    buildPhase = ''
      runHook preBuild
      book-assets
      mdbook build --dest-dir "$out" 2>&1 | tee build.log
      if grep -E '^\s*(ERROR|WARN) ' build.log; then
        echo "mdbook reported the problems above" >&2
        exit 1
      fi
      lychee --offline --include-fragments --no-progress --root-dir "$out" "$out"
      runHook postBuild
    '';

    dontInstall = true;
  };
}
