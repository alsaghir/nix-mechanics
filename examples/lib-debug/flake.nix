{
  description = "Nixpkgs lib, to try lib.debug in the REPL";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs =
    { nixpkgs, ... }:
    {
      inherit (nixpkgs) lib;
    };
}
