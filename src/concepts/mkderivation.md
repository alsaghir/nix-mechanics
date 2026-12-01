# Packages with mkDerivation

A raw [derivation](derivations.md) runs one program in an empty
environment: no compiler, no `PATH`, nothing you didn't pass in. Packages in
Nixpkgs use `stdenv.mkDerivation` instead. `stdenv` (the standard
environment) brings a C compiler, `make`, coreutils and a build script that
runs the usual steps for you, in a fixed order called **phases**.

## The example

A C program, built and installed by hand-written phases. In a new folder,
save this as `src/greet.c`:

`examples/mkderivation/src/greet.c`:

```c
{{#include ../../examples/mkderivation/src/greet.c}}
```

and this as `flake.nix`:

`examples/mkderivation/flake.nix`:

```nix
{{#include ../../examples/mkderivation/flake.nix}}
```

- `pname` and `version` give the name, `greet-1.0`.
- `src` is the source: here the `src` folder. Nix copies it to the store, so
  only that folder is part of the build.
- `buildPhase` and `installPhase` are shell code that replaces the default
  phase of that name. `$CC` is the C compiler `stdenv` provides; `$out` is
  the output path, as in a raw derivation
  ([what the builder starts with](derivations.md#what-the-builder-starts-with)).
- `runHook preBuild` and `runHook postBuild` run the hooks others may add
  around a phase. Nixpkgs asks every replaced phase to start and end with
  them.
- `meta.mainProgram` tells `nix run` which program in `bin/` to start.

### Where `mkDerivation` comes from

Unlike `derivation`, `mkDerivation` is not part of the Nix language. It is
Nix code in Nixpkgs, so a flake needs the `nixpkgs`
[input](flake-inputs.md) to use it. Its full path is
`nixpkgs.legacyPackages.x86_64-linux.stdenv.mkDerivation`: Nixpkgs packages
are under `legacyPackages.SYSTEM`, and `stdenv` is one of them. In
`nix repl`, from the folder with the example:

`examples/mkderivation/explore.repl`:

```console
{{#include ../../examples/mkderivation/explore.repl}}
```

- `builtins ? mkDerivation` is `false`: not a built-in.
- `:doc` names the file and line that define it,
  `pkgs/stdenv/generic/make-derivation.nix` in Nixpkgs, and links to its
  reference documentation.
- `:e pkgs.stdenv.mkDerivation` opens that file in your editor.

## Step 1: evaluate

`examples/mkderivation/flake.console`:

```console
{{#include ../../examples/mkderivation/flake.console}}
```

- `mkDerivation` returns a derivation, just like `derivation` does. Its
  output path is known before building, as before.
- `drvAttrs` are the attributes it passed to `derivation`. Yours are among
  them; `mkDerivation` added the rest, such as `buildInputs` and `doCheck`.
  Which dependency goes in which list is on
  [Runtime dependencies](runtime-dependencies.md#which-inputs-list).
- The `builder` is bash again. Its `args` are two scripts from Nixpkgs:
  `source-stdenv.sh` sets up the environment and `default-builder.sh` runs
  the phases. So `mkDerivation` is a raw derivation with a ready-made build
  script.

## Phases

The build script runs these phases in order. Each does nothing when it has
nothing to do:

| Phase | Default action |
| --- | --- |
| `unpackPhase` | Unpacks `src` (an archive, or copies a folder) and enters it |
| `patchPhase` | Applies `patches` |
| `configurePhase` | Runs `./configure` if there is one |
| `buildPhase` | Runs `make` if there is a `Makefile` |
| `checkPhase` | Runs `make check` (or `make test`); skipped unless `doCheck = true` |
| `installPhase` | Runs `make install` |
| `fixupPhase` | Adjusts what's in `$out`: strips binaries, shrinks their library paths, fixes `#!` lines of scripts |

So a project with `./configure`, `make`, `make install` needs no phases in
its Nix code at all. To only add a step, use `preBuild`, `postInstall` and
so on instead of replacing a whole phase.

## Step 2: build and run

The checks on this site can't build, so this was run by hand:

```console
$ nix build
$ ./result/bin/greet
Hello from greet
$ readlink result
/nix/store/rkz6dwbr1x5bbqip6dn21azqnxyya18a-greet-1.0
$ nix run
Hello from greet
$ nix log .#default | grep 'Running phase'
Running phase: unpackPhase
Running phase: patchPhase
Running phase: updateAutotoolsGnuConfigScriptsPhase
Running phase: configurePhase
Running phase: buildPhase
Running phase: installPhase
Running phase: fixupPhase
```

- The first `nix build` downloads `stdenv` (compiler included) from the
  binary cache, then builds `greet`. `result` points at the path step 1
  printed.
- `nix log` prints the build log Nix kept. The phases are those of the
  table; `checkPhase` is missing because `doCheck` is off.
  `updateAutotoolsGnuConfigScriptsPhase` is an extra phase `stdenv` adds on
  Linux; it did nothing here.

> [!NOTE]
> The full log also shows what each phase did, such as
> `no configure script, doing nothing` and the stripping in `fixupPhase`.
> Read it with `nix log .#default`.

## Cheat sheet

```plaintext
name and result path     nix eval .#PKG.name / .#PKG.outPath
what was passed on       nix eval .#PKG.drvAttrs --apply builtins.attrNames
build, run               nix build .#PKG / nix run .#PKG
build log                nix log .#PKG
replace a phase          buildPhase = '' runHook preBuild; …; runHook postBuild '';
add to a phase           postInstall = '' … '';
run the tests            doCheck = true;
```

## Learn more

- [Using stdenv](%%nixpkgs-manual-using-stdenv%%): `mkDerivation` and
  every attribute it accepts, part of [the standard
  environment](%%nixpkgs-manual-stdenv%%) chapter.
- [Phases](%%nixpkgs-manual-stdenv-phases%%): each phase and the variables
  that control it.
- The sources, for when the manual isn't enough:
  [the chapter itself](%%nixpkgs-source-stdenv-chapter%%),
  [`make-derivation.nix`](%%nixpkgs-source-make-derivation%%) (the function)
  and [`setup.sh`](%%nixpkgs-source-setup-sh%%) (the default phases).
- [`nix log`](%%nix-manual-log%%).

## Next

- [Debugging a build](debugging-builds.md): read a failed build, then run
  its phases yourself.
