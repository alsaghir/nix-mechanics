# Closures: what a package brings along

A package in the store is never alone. A script needs its shell, a program
needs its C library. The package plus everything it needs, and everything
those need, is its **closure**. Nix always copies and downloads whole
closures, and keeps every path that a kept path needs.

This page shows how to see a closure, why a path is in it, and what changed
between two of them, for example before and after `nix flake update`.

## The example

`examples/closures/flake.nix`:

```nix
{{#include ../../examples/closures/flake.nix}}
```

- `default` is a one-line script, `greet`, that runs `hello`.
- `${pkgs.hello}` becomes the store path of `hello`, written into the
  script.

## Step 1: evaluate

`jq` isn't installed? `nix shell nixpkgs#jq` gives you a shell that has it.

`examples/closures/flake.console`:

```console
{{#include ../../examples/closures/flake.console}}
```

- The script's text holds two store paths: `bash` in the first line, `hello`
  in the second.
- `nix derivation show` lists the build inputs: what the recipe needs to
  **build**. Here `bash`, `hello`, and `stdenv-linux-no-cc`, the build
  environment that writes the script.

## Step 2: build, then look at the closure

The checks on this site can't build, so this was run by hand:

```console
$ nix build
$ ./result/bin/greet
Hi from greet
$ nix path-info -r ./result
/nix/store/5yk9i4x442q0gi3xhjwlkmzq30m8dxmr-xgcc-16.2.0-libgcc
/nix/store/f2i0dpmh1pbk1mbjn4kbp1ddixm946ma-libunistring-1.4.2
/nix/store/b595iz5p53fs9lgf9204vrcmis10b2pp-libidn2-2.3.8
/nix/store/754mnxiiif3q5jm5qvczm0a0d50bp9zf-glibc-2.44-57
/nix/store/1cyiaq51190ixf0i9zs3rk4wqrfcxsvl-bash-5.3p20
/nix/store/dcg4mi1h810kl0q5skk995b8nb2idg1g-hello-2.12.3
/nix/store/mgdhbwr2i9ykdrad1rl5b4xm0wyqjp1m-greet
$ nix path-info -sh ./result
/nix/store/mgdhbwr2i9ykdrad1rl5b4xm0wyqjp1m-greet	   0.6 KiB
$ nix path-info -Sh ./result
/nix/store/mgdhbwr2i9ykdrad1rl5b4xm0wyqjp1m-greet	  38.5 MiB
```

- `-r` lists the closure: what `greet` needs to **run**.
- `stdenv-linux-no-cc` was needed to build `greet`, but it isn't in the
  closure. Build inputs and run-time needs are different lists.
- `glibc`, `libidn2` and the rest weren't in the script. They are what
  `bash` and `hello` need.
- `-s` is the size of the path itself, `-S` of its whole closure: 0.6 KiB of
  script, 38.5 MiB to run it.

## How Nix knows: references

Nobody lists run-time dependencies. After a build, Nix scans the output for
the hash part of each build input's store path. Every one it finds is a
**reference**. The closure is the references, their references, and so on.

`nix why-depends` shows the chain, and `--precise` the place in the file:

```console
$ nix why-depends --all ./result /nix/store/754mnxiiif3q5jm5qvczm0a0d50bp9zf-glibc-2.44-57
/nix/store/mgdhbwr2i9ykdrad1rl5b4xm0wyqjp1m-greet
├───/nix/store/1cyiaq51190ixf0i9zs3rk4wqrfcxsvl-bash-5.3p20
│   └───/nix/store/754mnxiiif3q5jm5qvczm0a0d50bp9zf-glibc-2.44-57
└───/nix/store/dcg4mi1h810kl0q5skk995b8nb2idg1g-hello-2.12.3
    └───/nix/store/754mnxiiif3q5jm5qvczm0a0d50bp9zf-glibc-2.44-57
$ nix why-depends --precise ./result .#hello
/nix/store/mgdhbwr2i9ykdrad1rl5b4xm0wyqjp1m-greet
└───bin/greet: …bash-5.3p20/bin/bash./nix/store/dcg4mi1h810kl0q5skk995b8nb2idg1g-hello-2.12.3/bin/hello --greeti…
    → /nix/store/dcg4mi1h810kl0q5skk995b8nb2idg1g-hello-2.12.3
```

- Without `--all`, it shows one chain only.
- `stdenv-linux-no-cc` was used during the build, but its path isn't in
  the output, so it isn't a reference.
- A path can be the first argument (`./result`) or anything `nix build`
  accepts (`.#hello`).

## What changed between two closures

`nix store diff-closures` compares two closures by package name and
version. On NixOS, every system generation is a closure. This is a system
before and after a `nix flake update`, shortened; your generation numbers
will differ (`ls /nix/var/nix/profiles`):

```console
$ nix store diff-closures /nix/var/nix/profiles/system-5-link /nix/var/nix/profiles/system-6-link
aspell: 0.60.8.2 → 0.60.8.3, 73.0 KiB
at-spi2-core: 2.62.0 → 2.62.1
…
firefox: 160.0.1 → 161.0
…
```

- `A → B` is a version change, `∅ → B` a package that is new, followed by
  the change in size.
- A line with only a size is a package with the same version but a new
  build, usually because one of its dependencies changed.
- Only changes of version, or of size by at least 8 KiB, are listed. A
  package rebuilt with the same version and almost the same size isn't.
- A path has to start with `/` or `./`. `system-5-link` alone is read as a
  flake name and fails.

`nix profile diff-closures --profile /nix/var/nix/profiles/system` shows
the same for every pair of generations, oldest first.

## Why this matters

- **Updating:** after `nix flake update`, most packages get a new store
  path even at the same version, because something in their closure
  changed. Two flakes whose `flake.lock` pins the same Nixpkgs revision get
  the same paths, stored once.
- **Copying:** `nix copy` and the binary cache move whole closures, so the
  other machine has everything it needs to run.
- **Cleaning up:** [`nix store gc`](../nixos/changing-your-system.md#cleaning-up)
  only deletes paths that nothing in use needs: a path stays as long as it
  is in the closure of a generation, a `result` link, or another GC root.

## Cheat sheet

```plaintext
build inputs (to build)       nix derivation show .#PKG
closure (to run)              nix path-info -r ./result
size: path / whole closure    nix path-info -sh ./result / nix path-info -Sh ./result
why is X in the closure       nix why-depends --all ./result /nix/store/…-X
which bytes refer to X        nix why-depends --precise ./result /nix/store/…-X
compare two closures          nix store diff-closures OLD NEW
every generation's changes    nix profile diff-closures --profile /nix/var/nix/profiles/system
```

## Learn more

- In the Nix manual: [closure](%%nix-manual-closure%%),
  [references](%%nix-manual-references%%), and [how a build finds
  them](%%nix-manual-reference-scanning%%).
- Commands: [`nix path-info`](%%nix-manual-path-info%%), [`nix
  why-depends`](%%nix-manual-why-depends%%), [`nix store
  diff-closures`](%%nix-manual-store-diff-closures%%), [`nix profile
  diff-closures`](%%nix-manual-profile-diff-closures%%).

## Next

- [Runtime dependencies](runtime-dependencies.md): make sure what a package
  calls at run time is in its closure.
