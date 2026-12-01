# Runtime dependencies

A script that calls `cowsay` by name works on your machine because `cowsay`
happens to be on your `PATH`. Packaged with Nix, it fails: the store path of
`cowsay` is written nowhere, so Nix doesn't know the script needs it, and
nothing puts it on `PATH`.

This page fixes that two ways, and sorts out which inputs list a dependency
belongs in.

## The example

`examples/runtime-deps/src/moo.sh`:

```bash
{{#include ../../examples/runtime-deps/src/moo.sh}}
```

`examples/runtime-deps/flake.nix`:

```nix
{{#include ../../examples/runtime-deps/flake.nix}}
```

- `moo-plain` copies the script and nothing else.
- `moo` copies it, then **wraps** it: `wrapProgram` renames it to
  `.moo-wrapped` and writes a small `moo` script that sets `PATH` and runs
  the original.
- `moo-app` lets `writeShellApplication` write the script with `PATH`
  already set.

## Step 1: evaluate

`examples/runtime-deps/explore.repl`:

```text
{{#include ../../examples/runtime-deps/explore.repl}}
```

- `lib.makeBinPath` turns packages into a `PATH` value: each package's
  `/bin`, joined with `:`. The store paths are known without building
  anything.
- `makeWrapper` is in `nativeBuildInputs` because it runs **during the
  build**. It is a setup hook: it defines `wrapProgram` and `makeWrapper`
  for the build script.
- `moo-app`'s script has `cowsay`'s store path written into its text, plus
  `set -o errexit`, `nounset` and `pipefail`. `writeShellApplication` also
  runs ShellCheck on `text` while building.

## Step 2: run

The checks on this site can't build, so this was run by hand:

```console
$ nix run .#moo-plain -- hi
/nix/store/jn30f8py4q33ca0d5p93yaxrclv4ww1m-moo-plain-1.0/bin/moo: line 2: cowsay: command not found
$ nix run .#moo -- hi
 ____
< hi >
 ----
        \   ^__^
         \  (oo)\_______
            (__)\       )\/\
                ||----w |
                ||     ||
$ nix build .#moo
$ ls -A result/bin
moo
.moo-wrapped
$ cat result/bin/moo
#! /nix/store/1cyiaq51190ixf0i9zs3rk4wqrfcxsvl-bash-5.3p20/bin/bash -e
PATH=${PATH:+':'$PATH':'}
PATH=${PATH/':''/nix/store/88h1p4y89nh3p8jvs9sz7prpw4a7zjms-cowsay-3.8.4/bin'':'/':'}
PATH='/nix/store/88h1p4y89nh3p8jvs9sz7prpw4a7zjms-cowsay-3.8.4/bin'$PATH
PATH=${PATH#':'}
PATH=${PATH%':'}
export PATH
exec -a "$0" "/nix/store/jb5z1kigsa3hzk1yqjj0kjc3hcbnnr79-moo-1.0/bin/.moo-wrapped"  "$@"
$ head -1 result/bin/.moo-wrapped
#!/nix/store/1cyiaq51190ixf0i9zs3rk4wqrfcxsvl-bash-5.3p20/bin/bash
```

- `moo-plain` fails exactly as described at the top. `nix run .#moo-app`
  prints the same cow as `moo`.
- The wrapper puts `cowsay`'s `bin` first on `PATH` (`--prefix`), removing
  it from later in `PATH` if it was there already.
- The script's first line was `#!/usr/bin/env bash`. The fixup phase
  rewrote it to a store path (`patchShebangs`), which is why `bash` is a
  runtime dependency of all three.

## Step 3: the closures

[Closures](closures.md#how-nix-knows-references) showed that Nix finds
runtime dependencies by scanning the output for store paths. The wrapper
wrote `cowsay`'s path, so it is now a reference. Run by hand:

```console
$ nix path-info -r .#moo-plain
/nix/store/5yk9i4x442q0gi3xhjwlkmzq30m8dxmr-xgcc-16.2.0-libgcc
/nix/store/f2i0dpmh1pbk1mbjn4kbp1ddixm946ma-libunistring-1.4.2
/nix/store/b595iz5p53fs9lgf9204vrcmis10b2pp-libidn2-2.3.8
/nix/store/754mnxiiif3q5jm5qvczm0a0d50bp9zf-glibc-2.44-57
/nix/store/1cyiaq51190ixf0i9zs3rk4wqrfcxsvl-bash-5.3p20
/nix/store/jn30f8py4q33ca0d5p93yaxrclv4ww1m-moo-plain-1.0
$ nix path-info -r .#moo | grep -e cowsay -e perl
/nix/store/kp7svjb47i1227zs2w1zwpj8lrwcrxir-perl-5.42.3
/nix/store/88h1p4y89nh3p8jvs9sz7prpw4a7zjms-cowsay-3.8.4
$ nix why-depends .#moo /nix/store/88h1p4y89nh3p8jvs9sz7prpw4a7zjms-cowsay-3.8.4
/nix/store/jb5z1kigsa3hzk1yqjj0kjc3hcbnnr79-moo-1.0
└───/nix/store/88h1p4y89nh3p8jvs9sz7prpw4a7zjms-cowsay-3.8.4
```

`cowsay` is a Perl script, so `perl` comes along. Copy `moo` to another machine with
`nix copy` and `cowsay` goes with it.

Adding `cowsay` to `moo-plain`'s `buildInputs` changes nothing at run time:
built by hand, it still prints `cowsay: command not found`, and its closure
still has no `cowsay`. An inputs list only affects the **build**. A
dependency reaches run time only through a store path written into the
output.

## Which inputs list

From the [Nixpkgs manual](%%nixpkgs-manual-stdenv-dependencies%%):

| List                     | Put here                                                    | Example                                      |
| ------------------------ | ----------------------------------------------------------- | -------------------------------------------- |
| `nativeBuildInputs`      | what **runs during the build**: tools, setup hooks          | `makeWrapper`, `pkg-config`, `cmake`         |
| `buildInputs`            | what ends up **linked into or used by the output**          | libraries such as `openssl`; the interpreter of an installed script |
| `propagatedBuildInputs`  | like `buildInputs`, and also added to every package that depends on this one | a library whose headers include another's |

Neither list adds anything to the closure by itself; only references do.
A program compiled against a library in `buildInputs` gets a reference to it
through the linker, which records the library's store path in the binary.

**Wrong placement often works anyway.** On a native build, `stdenv` puts the
`bin` of `buildInputs` on the build `PATH` too. That breaks
cross-compilation, so [`strictDeps = true`](%%nixpkgs-manual-strict-deps%%)
turns the leniency off. Built by hand, a package with `cowsay` only in
`buildInputs` and `installPhase = "cowsay hi > $out";`:

```console
$ nix build   # strictDeps unset
$ nix build   # strictDeps = true
       > Running phase: installPhase
       > /nix/store/b3yx80389pp7i2f7qpl0yiqgxhj8saj3-stdenv-linux/setup: line 1770: cowsay: command not found
```

Language builders such as Rust's and Python's set `strictDeps = true` by
default. Put things in the right list from the start.

## Programs or libraries

| The output needs at run time               | Fix                                                                                       |
| ------------------------------------------ | ----------------------------------------------------------------------------------------- |
| a program it calls by name                 | `wrapProgram … --prefix PATH : ${lib.makeBinPath [ … ]}`, or `writeShellApplication` with `runtimeInputs` for a new script |
| a program, and you can edit the source     | write the store path in directly: `${pkgs.cowsay}/bin/cowsay`, e.g. with `substituteInPlace` |
| a library, compiled from source            | `buildInputs`; the linker records it                                                      |
| a library, in a prebuilt binary            | [`autoPatchelfHook`](%%nixpkgs-manual-auto-patchelf-hook%%) in `nativeBuildInputs`, the libraries in `buildInputs` |
| a library the binary loads with `dlopen`   | `autoPatchelfHook` plus `runtimeDependencies = [ pkg ];` (adds `pkg/lib` to the RPATH)  |
| a library directory that isn't `pkg/lib`   | `autoPatchelfHook` plus `appendRunpaths = [ "${pkg}/some/dir" ];`                        |

- **PATH** is where a shell looks for programs; **RPATH** is a list of
  directories stored inside an ELF binary where the loader looks for shared
  libraries.
- `runtimeDependencies` and `appendRunpaths` are variables of
  `autoPatchelfHook`, not of `stdenv`. Without the hook they do nothing.
  Both become arguments in
  [`auto-patchelf.sh`](%%nixpkgs-source-auto-patchelf%%); the first gets
  `/lib` appended to each package.

## Cheat sheet

```plaintext
program on PATH at run time   nativeBuildInputs = [ makeWrapper ];
                              wrapProgram $out/bin/X --prefix PATH : ${lib.makeBinPath [ pkgs.Y ]}
new shell script              writeShellApplication { name; runtimeInputs = [ … ]; text = … }
PATH value of packages        lib.makeBinPath [ pkgs.a pkgs.b ]
runs during the build         nativeBuildInputs
linked / used by the output   buildInputs
catch wrong placement         strictDeps = true;
prebuilt binary's libraries   nativeBuildInputs = [ autoPatchelfHook ]; libraries in buildInputs
dlopen'ed libraries           runtimeDependencies = [ pkg ];   (autoPatchelfHook only)
extra RPATH directory         appendRunpaths = [ "…" ];        (autoPatchelfHook only)
is Y really needed at run     nix path-info -r .#X | grep Y
```

## Learn more

- [Specifying dependencies](%%nixpkgs-manual-stdenv-dependencies%%) and
  [`strictDeps`](%%nixpkgs-manual-strict-deps%%).
- [`makeWrapper` and `wrapProgram`](%%nixpkgs-manual-make-wrapper%%), and
  [`lib.makeBinPath`](%%nixpkgs-manual-make-bin-path%%).
- [`writeShellApplication`](%%nixpkgs-manual-write-shell-application%%).
- [`autoPatchelfHook`](%%nixpkgs-manual-auto-patchelf-hook%%).

## Next

- [Infinite recursion](infinite-recursion.md): when a value needs itself, and
  how to find the loop.
