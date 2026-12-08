# Pins `nix run nixpkgs#…`, NIX_PATH, and the flake registry to this flake's
# locked inputs so lookups never fall back to the internet.
{ inputs }:
{
  config,
  lib,
  ...
}:
let
  # Non-flake inputs (`flake = false`) are plain sources and cannot be registry entries.
  flakeInputs = lib.filterAttrs (_: v: lib.isType "flake" v) inputs;
in
{
  # Remove nix-channel tools and state; flakes manage all inputs.
  nix.channel.enable = false;

  # Pin every flake input into /etc/nix/registry.json.
  nix.registry = lib.mapAttrs (_: v: { flake = v; }) flakeInputs;

  # Disable the online global registry so unpinned aliases fail loudly.
  nix.settings.flake-registry = "";

  # Derive NIX_PATH (<nixpkgs>, …) from the same pinned registry.
  nix.nixPath = lib.mapAttrsToList (key: _: "${key}=flake:${key}") config.nix.registry;
}
