{
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs =
    { nixpkgs, ... }:
    let
      inherit (nixpkgs) lib;
      pkgs = nixpkgs.legacyPackages.x86_64-linux;
      greeting = import ./greet.nix { inherit lib; };
      failures = lib.runTests (import ./tests.nix { inherit (greeting) greet; });
    in
    {
      lib = greeting;

      checks.x86_64-linux.greet = builtins.seq (lib.debug.throwTestFailures {
        inherit failures;
      }) (pkgs.runCommand "greet-tests" { } "touch $out");
    };
}
