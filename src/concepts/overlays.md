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

## Scaling overlays in practice

Once an overlay grows past one package, four patterns keep it tidy and keep
your binary cache intact.

`examples/overlays-advanced/pkgs/greet/package.nix`:

```nix
{{#include ../../examples/overlays-advanced/pkgs/greet/package.nix}}
```

`examples/overlays-advanced/flake.nix`:

```nix
{{#include ../../examples/overlays-advanced/flake.nix}}
```

### 1. Loading a `pkgs/` directory

Instead of listing every custom package in one overlay file, lay them out as
`pkgs/<name>/package.nix` and load the tree with
`lib.packagesFromDirectoryRecursive`:

- **`prev.lib`, not `final.lib`**: Nix needs to know the attribute names
  (`greet`, …) before it can finish building `final`. Reading `lib` from
  `final` causes [infinite recursion](infinite-recursion.md); reading `prev.lib`
  breaks the loop.
- **`inherit (final) callPackage`**: the packages themselves are still called
  with `final`, so `pkgs/greet/package.nix` automatically receives any
  overlaid dependency from the rest of your overlay stack.
- **Upstream-ready layout**: `pkgs/<name>/package.nix` matches Nixpkgs'
  `pkgs/by-name` convention, so a package can move upstream unchanged and you
  can delete its directory once Nixpkgs ships it.

### 2. Fetcher-only CA certificates (without busting the cache)

Behind a TLS-intercepting proxy, overriding `pkgs.cacert` globally changes the
input hash of `cacert`, `git`, `nix`, `python3Packages.certifi`, and everything
built on them — forcing local rebuilds instead of binary cache hits.

```mermaid
flowchart LR
    subgraph G["Global cacert override"]
        GC["pkgs.cacert overridden"] --> GG["git, nix, certifi hashes change"]
        GG --> GM["Binary cache misses<br/>(rebuild from source)"]
    end
    subgraph F["Fetcher-only override (mkFetcherCaOverlay)"]
        FC["cacert overridden only on<br/>fetchurl / fetchgit / buildGoModule"] --> FD[".drvPath changes<br/>(uses custom CA to download)"]
        FD --> FO["Fixed-output .outPath identical<br/>(cache hits preserved)"]
    end
```

`mkFetcherCaOverlay` overrides `cacert` only on `fetchurl`, `fetchgit`, and
`buildGoModule` (where `cacert` feeds only the fixed-output `goModules`
download). Because fetchers produce **fixed-output derivations** whose store
paths depend solely on their declared output hash, the downloaded `.outPath`
stays identical while normal packages keep their upstream hashes.

### 3. Python packages and `meta.broken`

Python packages live inside Python's own package scope, so override them via
`pythonPackagesExtensions` rather than patching `python3Packages` directly.
That applies your fix consistently across Python versions:

- Mark temporary workarounds with `# TEMPORARY:` and the upstream issue or PR
  so you remove them after the next Nixpkgs update.
- When a package fails only its test suite (`nativeCheckInputs`) or is marked
  broken upstream while its runtime dependencies work, `overridePythonAttrs`
  can set `doCheck = false;` and `meta = old.meta // { broken = false; };`.

`examples/overlays-advanced/explore.repl`:

```console
{{#include ../../examples/overlays-advanced/explore.repl}}
```

- `packages.x86_64-linux.greet.name` resolves `"greet"` from `./pkgs/greet/package.nix`,
  while `plain ? greet` is `false`.
- `fPlain.drvPath == fCa.drvPath` is `false` (the fetcher build recipe uses
  the extra CA certificate), yet `fPlain.outPath == fCa.outPath` is `true` (the
  fixed-output store path is unchanged).
- `plain.git.outPath == withCa.git.outPath` stays `true`, whereas a global
  `cacert` override flips `plain.git.outPath == globalCa.git.outPath` to
  `false`.

### 4. Host-scoped vs. global overlays

Keep shared package additions and fixes in your global `overlays` list so every
machine shares the same store paths. Scope machine-specific overlays — such as a
hybrid-GPU wrapper that points at NixOS's `/run/opengl-driver/...` — to that
single host's `nixpkgs.overlays` list in your [multi-host configuration](../scaling/multi-host.md),
so other hosts do not rebuild unrelated packages or take NixOS-only paths.

## Cheat sheet

```plaintext
write an overlay               final: prev: { PKG = prev.PKG.overrideAttrs …; NEW = final.…; }
share it from a flake          overlays.default = import ./overlay.nix;
use it in a flake              pkgs = import nixpkgs { system = "…"; overlays = [ … ]; };
use it on NixOS                nixpkgs.overlays = [ (import ./overlay.nix) ];
try it in the repl             (pkgs.extend (import ./overlay.nix)).PKG
load pkgs/<name>/package.nix   final: prev: prev.lib.packagesFromDirectoryRecursive { inherit (final) callPackage; directory = ./pkgs; }
override a Python package      pythonPackagesExtensions = prev.pythonPackagesExtensions ++ [ (_pyFinal: pyPrev: { PKG = pyPrev.PKG.overridePythonAttrs …; }) ];
extra CA without cache miss    override cacert on fetchurl, fetchgit, buildGoModule only
```

## Learn more

- [Overlays](%%nixpkgs-manual-overlays%%) in the Nixpkgs manual:
  [defining overlays](%%nixpkgs-manual-overlays-definition%%) (`final` and
  `prev`) and [applying them](%%nixpkgs-manual-overlays-argument%%)
  (`overlays`, `nixpkgs.overlays`, `extend`).
- [`lib.packagesFromDirectoryRecursive`](%%nixpkgs-manual-packages-from-dir%%)
  for loading a `pkgs/` directory.
- [Overriding Python packages](%%nixpkgs-manual-python-overrides%%) with
  `pythonPackagesExtensions` and `overridePythonAttrs`.

## Next

- [Closures](closures.md): what a package needs to run, and what changed
  between two versions of it.
