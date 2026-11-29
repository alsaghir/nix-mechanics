# Changing a package: override and overrideAttrs

Often a package in Nixpkgs is almost what you want: you'd like another
compiler, one more file, a different flag. You don't copy its recipe for
that. You take the package and change one part of it.

A Nixpkgs package is written in two layers, and there is one tool for each:

| Layer | What it is | Change it with |
| --- | --- | --- |
| Arguments | The package file is a function. Its arguments are what it builds with: `stdenv`, libraries, other packages. | `override` |
| Recipe | Inside, it calls `stdenv.mkDerivation { … }`: `pname`, `version`, `src`, phases, … | `overrideAttrs` |

To see both layers of a package, open its file from `nix repl`.
`:e pkgs.hello` (with `pkgs` set as in [the repl
below](#where-they-come-from)) opens
`pkgs/by-name/he/hello/package.nix` in your editor. It starts with
`{ callPackage, lib, stdenv, fetchurl, … }:`, the arguments, followed by
`stdenv.mkDerivation (finalAttrs: { pname = "hello"; … })`, the recipe.

## The example

`examples/overrides/flake.nix`:

```nix
{{#include ../../examples/overrides/flake.nix}}
```

- `override` takes the arguments to change. `hello-clang` is `hello` with
  `clangStdenv`, the standard environment with clang as its C compiler,
  passed as `stdenv`.
- `overrideAttrs` takes a function. Its argument, here called `old`, holds
  the attributes the package passed to `mkDerivation`. The function returns
  only the attributes to change; everything else stays.
- `(old.postInstall or "") + …` adds to the old value instead of
  replacing it. `hello` has no `postInstall`, so `or ""` is used then. Many
  packages do have one, and replacing it would drop their steps.

## Step 1: evaluate

`examples/overrides/flake.console`:

```console
{{#include ../../examples/overrides/flake.console}}
```

- `hello-clang` keeps its name; only the compiler changed.
- `hello-hi` has the new name and the new `postInstall`, and kept the rest
  of the recipe, such as `doCheck = true` (`hello`'s tests).

## Where they come from

In `nix repl`, from the folder with the example:

`examples/overrides/explore.repl`:

```console
{{#include ../../examples/overrides/explore.repl}}
```

- The original `hello` is built with gcc. With the other `stdenv`, the
  output path changes too: a different recipe is a different package.
- `override` is added by `callPackage`, which Nixpkgs uses to call each
  package file with its arguments. A derivation from `mkDerivation` alone,
  like `plain`, has no arguments to change, so no `override`.
- `overrideAttrs` is added by `mkDerivation`, so every package built with it
  has one, `plain` included.
- `overrideAttrs` also accepts the changes directly, without a function,
  when you don't need `old`.
- Nixpkgs warns when you change `version` alone: the source to download
  would still be the old one. Change `src` with it.

> [!NOTE]
> The Nixpkgs manual writes the function with two arguments:
> `overrideAttrs (finalAttrs: previousAttrs: { … })`. `previousAttrs` is
> `old` here; `finalAttrs` is the result after all changes, for attributes
> that refer to each other. With one argument, it is `previousAttrs`.

## Step 2: build and run

The checks on this site can't build, so this was run by hand:

```console
$ nix build .#hello-hi
$ ls result/bin
hello  hi
$ ./result/bin/hi
Hello, world!
$ nix run .#hello-hi
Hello, world!
```

- Your changed package isn't in the binary cache, so Nix builds it on your
  machine, tests included. Only unchanged dependencies are downloaded.
- `nix run` still starts `hello`: `meta.mainProgram` wasn't changed.

## Which one to use

```plaintext
use another dependency or option the package file takes   override
change name, version + src, phases, flags, patches        overrideAttrs
```

## Cheat sheet

```plaintext
see a package's arguments and recipe   nix repl → :e pkgs.PKG
change an argument                     pkgs.PKG.override { ARG = …; }
change the recipe                      pkgs.PKG.overrideAttrs (old: { … })
add to an existing value               postInstall = (old.postInstall or "") + '' … '';
does it have them?                     pkgs.PKG ? override / ? overrideAttrs
```

## Learn more

- [Overriding](%%nixpkgs-manual-overrides%%) in the Nixpkgs manual:
  [`override`](%%nixpkgs-manual-override%%) and
  [`overrideAttrs`](%%nixpkgs-manual-overrideattrs%%).
- [`customisation.nix`](%%nixpkgs-source-customisation%%): the source of
  `override` (`makeOverridable`).

## Next

- [Overlays](overlays.md): put the changed package into Nixpkgs, so every
  package that uses it gets it.
