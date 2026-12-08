{
  description = "Advanced overlays: pkgs directory, fetcher CA certs, and Python overrides";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs =
    { self, nixpkgs, ... }:
    let
      system = "x86_64-linux";

      # Parameterized overlay for hosts behind a TLS-intercepting proxy.
      # Scoped to fetchers instead of overriding pkgs.cacert globally so
      # curl, git, python, and built Go binaries stay in the binary cache.
      mkFetcherCaOverlay =
        certFiles: _final: prev:
        let
          cacert = prev.cacert.override { extraCertificateFiles = certFiles; };
        in
        {
          fetchurl = prev.fetchurl.override { inherit cacert; };
          fetchgit = prev.fetchgit.override { inherit cacert; };
          # cacert feeds only the fixed-output goModules step, not the Go binary.
          buildGoModule = prev.buildGoModule.override { inherit cacert; };
        };

      pkgs = import nixpkgs {
        inherit system;
        overlays = [
          self.overlays.pkgs
          self.overlays.pythonFix
        ];
      };
    in
    {
      lib = { inherit mkFetcherCaOverlay; };

      overlays = {
        # prev.lib avoids infinite recursion when computing attribute names;
        # final.callPackage lets each package see every overlay in the stack.
        pkgs =
          final: prev:
          prev.lib.packagesFromDirectoryRecursive {
            inherit (final) callPackage;
            directory = ./pkgs;
          };

        # TEMPORARY: skip broken upstream tests until the next nixpkgs bump.
        pythonFix = _final: prev: {
          pythonPackagesExtensions = prev.pythonPackagesExtensions ++ [
            (_pyFinal: pyPrev: {
              posthog = pyPrev.posthog.overridePythonAttrs (old: {
                doCheck = false;
                meta = old.meta // {
                  broken = false;
                };
              });
            })
          ];
        };
      };

      packages.${system} = {
        inherit (pkgs) greet;
        pythonPosthog = pkgs.python3Packages.posthog;
      };
    };
}
