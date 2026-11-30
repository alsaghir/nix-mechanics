# Overlays: changing Nixpkgs itself

[`override` and `overrideAttrs`](overrides.md) give you a new, changed
package. Nothing else knows about it: every other package in Nixpkgs that
depends on `hello` still uses the original one.

An overlay changes the package set itself. You put your changed `hello` into
Nixpkgs, and every package that uses `hello`, yours or Nixpkgs', gets the
changed one. You can add new packages the same way.

## The example

An overlay is a function of two arguments that returns the packages to
replace or add. It is usually kept in its own file.

`examples/overlays/overlay.nix`:

```nix
{{#include ../../examples/overlays/overlay.nix}}
```

- `prev` is Nixpkgs before this overlay. Take the package you change from
  it: `prev.hello` is the original `hello`.
- `final` is Nixpkgs after all overlays. Take everything you use from it:
  `final.hello` is the changed `hello`, so `greet-twice` runs `hi`.
- The names come from the Nixpkgs manual. Older code calls them `self` and
  `super`.

`examples/overlays/flake.nix`:

```nix
{{#include ../../examples/overlays/flake.nix}}
```

- `inputs.nixpkgs.legacyPackages.x86_64-linux`, used on the other pages, is
  Nixpkgs without overlays. To apply one, import `nixpkgs` yourself and pass
  `overlays`. `pkgs` is then the changed package set.
- `overlays.default` is the flake output for an overlay, so other flakes can
  use it as `inputs.your-flake.overlays.default`.
- `self.overlays.default` is this flake's own output. Writing the overlay
  once and using it through `self` keeps one copy.

## Step 1: evaluate

`examples/overlays/flake.console`:

```console
{{#include ../../examples/overlays/flake.console}}
```

- `nix flake show` knows the `overlays` output and calls it a "Nixpkgs
  overlay".
- `hello` is now `hello-hi`, under its usual name.
- The script of `greet-twice` points at the same `hello-hi` store path as on
  [Changing a package](overrides.md): the same recipe gives the same
  package.

## Where it comes from

In `nix repl`, from the folder with the example:

`examples/overlays/explore.repl`:

```console
{{#include ../../examples/overlays/explore.repl}}
```

- `plain`, Nixpkgs without the overlay, still has the original `hello` and
  no `greet-twice`.
- `pkgs.extend OVERLAY` applies an overlay to a package set you already
  have. It is handy in the repl. In your own code, prefer passing
  `overlays` to `import nixpkgs`: the manual notes that `extend` computes
  Nixpkgs again.
- An overlay is just a function in a file, nothing more.

## Step 2: build and run

The checks on this site can't build, so this was run by hand:

```console
$ nix build .#greet-twice
$ ls result/bin
greet-twice
$ ./result/bin/greet-twice
Hello, world!
Hello, world!
```

`greet-twice` contains only the script. Nix also built or downloaded
`hello-hi`, because the script refers to its store path.

## On NixOS

A NixOS system has its own Nixpkgs, the `pkgs` every module gets. The
`nixpkgs.overlays` option applies overlays to it. With `overlay.nix` next to
your `configuration.nix`:

```nix
{ config, pkgs, ... }:

{
  nixpkgs.overlays = [ (import ./overlay.nix) ];
  environment.systemPackages = [ pkgs.greet-twice ];
  # … the rest of your configuration
}
```

If `/etc/nixos` is a git repository, `git add overlay.nix` first: a flake
only sees tracked files.

Run by hand, on a [system flake](../nixos/system-as-a-flake.md).
`nixos-rebuild test` activates the new system without adding a generation,
so a reboot brings back the old one:

```console
$ nix eval /etc/nixos#nixosConfigurations.my-laptop.pkgs.hello.name
"hello-hi-2.12.3"
$ sudo nixos-rebuild test --flake /etc/nixos#my-laptop
…
$ greet-twice
Hello, world!
Hello, world!
```

- `nixosConfigurations.my-laptop.pkgs` is the system's Nixpkgs, overlays
  included.
- [`nixos-rebuild test`](../nixos/changing-your-system.md) activates the
  system without a new generation, so a reboot undoes it.

## Override or overlay

```plaintext
change PKG for one use                       PKG.override / PKG.overrideAttrs
change PKG, and every package that uses it   overlay: PKG = prev.PKG.overrideAttrs …;
add a new package; nothing else changes      overlay: NEW = final.…;
```

An overlay that replaces a package rebuilds everything that depends on it,
and those aren't in the binary cache either. Replacing `hello` costs
nothing; replacing `openssl` rebuilds a large part of your system.

## Cheat sheet

```plaintext
write an overlay               final: prev: { PKG = prev.PKG.overrideAttrs …; NEW = final.…; }
share it from a flake          overlays.default = import ./overlay.nix;
use it in a flake              pkgs = import nixpkgs { system = "…"; overlays = [ … ]; };
use it on NixOS                nixpkgs.overlays = [ (import ./overlay.nix) ];
try it in the repl             (pkgs.extend (import ./overlay.nix)).PKG
```

## Learn more

- [Overlays](%%nixpkgs-manual-overlays%%) in the Nixpkgs manual:
  [defining overlays](%%nixpkgs-manual-overlays-definition%%) (`final` and
  `prev`) and [applying them](%%nixpkgs-manual-overlays-argument%%)
  (`overlays`, `nixpkgs.overlays`, `extend`).

## Next

- [Closures](closures.md): what a package needs to run, and what changed
  between two versions of it.
