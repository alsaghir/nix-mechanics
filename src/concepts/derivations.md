# Derivations

Every package in Nix is a **derivation**: a build recipe. So is your whole
NixOS system. Nix handles a derivation in two steps:

1. **Evaluation** turns your code into the recipe, a `.drv` file in the
   store. It already includes the path the result will have.
2. **Building** runs the recipe and writes the result to that path.

The first step builds nothing, so you can check what will be built, and
where, before waiting for a build.

This page uses [`nix eval`](../seeing-what-nix-sees.md) and a flake like the one
in [Your first flake](../other-distro/first-flake.md), with Nixpkgs as an
[input](flake-inputs.md).

## The example

Packages in Nixpkgs use helpers built on top of it, but underneath is the
built-in `derivation` function. This flake calls it directly, for one
package:

`examples/derivations/flake.nix`:

```nix
{{#include ../../examples/derivations/flake.nix}}
```

- `name` becomes the end of the store path.
- `system` is the platform that can build it.
- `builder` is the program the build runs, here bash from Nixpkgs.
- `args` are the arguments the builder is started with.
- Every other attribute, here `message`, is passed to the builder as an
  environment variable.
- Nix also sets `out` to the path the result must be written to.

### Where `derivation` comes from

`derivation` is a [built-in](../seeing-what-nix-sees.md#finding-what-exists):
part of the Nix language, so the flake uses it without importing anything.
It is one of the few built-ins you can call without the `builtins.` prefix.
To check this yourself, and read its documentation, start `nix repl`:

`examples/derivations/explore.repl`:

```console
{{#include ../../examples/derivations/explore.repl}}
```

- `builtins ? derivation` is `true`: it is a built-in.
- `:doc` says what it takes and returns, and points to `stdenv.mkDerivation`
  for real packages. Its links go to an older version of the Nix manual; the
  current page is [Derivations](%%nix-manual-derivations%%).

> [!NOTE]
> `builtins.derivation == derivation` is `false`, although both are the same
> function: `==` [doesn't compare functions](%%nix-manual-equality%%), it
> gives `false` for them. Use `builtins ? derivation` instead.

## Step 1: evaluate, and see the recipe

`examples/derivations/flake.console`:

```console
{{#include ../../examples/derivations/flake.console}}
```

- The package prints as `«derivation …drv»`. Evaluating it wrote the recipe
  into the store, and `nix path-info` shows that it is there.
- `outPath` is where the result will be. Nix knows it without building.
- `nix derivation show` prints the recipe: the `builder`, its `args`, the
  `env` it gets (every other attribute, plus `out`), and its inputs. Under
  `inputs.drvs` is bash's own recipe: bash must exist before this can build.
- After changing `message`, the output path is different. The hash in a
  store path is computed from the whole recipe, including its inputs. A
  different recipe gets a different path, so it never replaces another
  result.

On a terminal, `nix derivation show` prints the JSON on several lines like
above. When its output goes to a pipe or a file it prints one line; add
`--pretty` to get the readable form there too.

## Step 2: build

The checks on this site run without network, so the transcript above stops
before building. This part was run by hand, with the original `"Hello"`:

```console
$ nix build
$ cat result
Hello
$ readlink result
/nix/store/iyqzlpnq4hg4vaaf4m2m92mmkbmm6879-greeting
```

`nix build` downloads bash, the recipe's input, from the binary cache if it
isn't in your store yet, then runs the builder. `result` is a link to the
output path that step 1 printed.
Running `nix build` again does nothing, because that path already exists.

> [!NOTE]
> When something fails, run `nix eval .#default.drvPath` first. If it fails,
> the problem is in your Nix code: see [Reading errors](../reading-errors.md). If
> it works, your code is fine and the problem is in the build itself.

## Cheat sheet

```plaintext
recipe (.drv) path    nix eval .#PKG.drvPath
result path           nix eval .#PKG.outPath      (before building)
show the recipe       nix derivation show .#PKG
build it              nix build .#PKG             (link: ./result)
```

## Learn more

- [Derivations](%%nix-manual-derivations%%): every attribute `derivation`
  accepts.
- [Store derivation](%%nix-manual-store-derivation%%): what the `.drv` file
  contains.
- [`nix derivation show`](%%nix-manual-derivation-show%%) and
  [`nix build`](%%nix-manual-build%%).

## Next

- [Packages with mkDerivation](mkderivation.md): how Nixpkgs builds
  real packages on top of `derivation`.
