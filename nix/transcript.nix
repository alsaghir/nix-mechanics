# `transcript`: verifies or regenerates `nix repl` (*.repl) and shell
# (*.console) transcripts. See transcript.sh. Uses the Nix from the pinned
# nixpkgs, so output matches `nix flake check`.
#
# `inputs` are this project's flake inputs (their sources); `inputs.nixpkgs`
# is also `<nixpkgs>`. `lockFile` is this project's flake.lock: example flakes
# get their entries from it, so both always pin the same versions.
{
  pkgs,
  inputs,
  lockFile,
}:
let
  inherit (pkgs) lib;
  lock = lib.importJSON lockFile;
  rootInputs = lock.nodes.${lock.root}.inputs;

  # The URL an example flake writes for an input, from its lock entry.
  urlOf =
    name:
    let
      original = lock.nodes.${name}.original;
    in
    if original.type == "github" then
      "github:${original.owner}/${original.repo}${lib.optionalString (original ? ref) "/${original.ref}"}"
    else
      throw "transcript.nix: input '${name}' is ${original.type}; only github inputs are supported";

  # transcript.sh copies lock nodes by input name and doesn't follow nested
  # inputs, so each input must be a node of the same name whose own inputs
  # only `follows` other root inputs.
  supported =
    name:
    rootInputs.${name} == name
    && lib.all lib.isList (lib.attrValues (lock.nodes.${name}.inputs or { }));
  unsupported = lib.filter (name: !supported name) (lib.attrNames rootInputs);

  # One line per input: name, URL, source.
  inputLines = lib.concatMapStrings (name: "${name}\t${urlOf name}\t${inputs.${name}}\n") (
    lib.attrNames rootInputs
  );
in
assert lib.assertMsg (lock.root == "root" && unsupported == [ ])
  "transcript.nix: flake.lock inputs must be top-level nodes named like the input, with only `follows` inputs: ${toString unsupported}";
pkgs.writeShellApplication {
  name = "transcript";
  runtimeInputs = [
    pkgs.nix
    pkgs.bash
    pkgs.gnused
    pkgs.coreutils
    pkgs.git
    pkgs.jq
  ];
  text = builtins.readFile ./transcript.sh;
  runtimeEnv = {
    NIX_PATH = "nixpkgs=${inputs.nixpkgs}";
    FLAKE_INPUTS = pkgs.writeText "flake-inputs.tsv" inputLines;
    FLAKE_LOCK = "${lockFile}";
  };
}
