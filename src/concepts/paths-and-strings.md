# Paths, strings and the store

A build can only see what is in the Nix store and declared as an input. You
rarely declare inputs yourself: Nix finds them in your strings. This page shows
how a file or a package gets into a string, what Nix remembers about it, and
how a build breaks when that is lost.

## A path isn't a string

`examples/paths/paths.repl`, in a folder with a one-line `greeting.txt`:

```console
{{#include ../../examples/paths/paths.repl}}
```

- `./greeting.txt` without quotes is a **path**, its own type. In a file, it
  is relative to that file, not to the folder you run Nix in. With quotes it
  is ordinary text.
- `+` joins text to a path. The result is still a path.
- `toString` gives the path as text. Nothing is copied.
- `"${./greeting.txt}"` **copies the file into the store** and gives the path
  of the copy. The hash comes from the content, so the same file always gets
  the same path.
- `builtins.readFile` returns the content, read during evaluation.
- Interpolating a path that doesn't exist fails right away, during
  evaluation.

`"${./.}"` copies the whole folder, and any change in it gives a new path.

> [!WARNING]
> Every user on the machine can read the store. Don't interpolate a file that
> holds a secret; see [Managing secrets](../scaling/secrets.md).

## Strings remember where they came from

A string also carries its **context**: the store paths that were interpolated
into it. It isn't part of the text, but `builtins.getContext` shows it. Here
`hello` is the package from Nixpkgs:

`examples/paths/context.repl`:

```console
{{#include ../../examples/paths/context.repl}}
```

- `"${hello}"` is the package's output path. Nothing was built; the context
  records the recipe (`.drv`) that makes it.
- For a copied file, the context is the copy itself.
- `toString` on a path leaves no context: Nix sees plain text.

When such a string is used in a derivation, everything in its context becomes
an input. That is how `"${pkgs.bash}/bin/bash"` in
[Derivations](derivations.md#the-example) makes bash a dependency.

## What goes wrong without it

Both packages below copy `greeting.txt` in their build. Only the way they
refer to it differs:

`examples/paths/flake.nix`:

```nix
{{#include ../../examples/paths/flake.nix}}
```

`examples/paths/flake.console`:

```console
{{#include ../../examples/paths/flake.console}}
```

- Both evaluate to a path in the store. A flake's folder is copied there
  before it is evaluated, so the second path looks fine too.
- `inputs.srcs` lists the files declared as inputs. Only `default` has
  `greeting.txt`; the two `.sh` files belong to `runCommand`.

The checks on this site don't build, so this part was run by hand:

```console
$ nix build .#default && cat result
Hello from a file
$ nix build .#broken
error: Cannot build '/nix/store/…-show.drv'.
       Reason: builder failed with exit code 1.
       …
       > cp: cannot stat '/nix/store/…-source/greeting.txt': No such file or directory
```

The file exists, but the [build sandbox](derivations.md#what-the-builder-starts-with)
contains only declared inputs. Some Nix versions also warn that the derivation
refers to a store path "without a proper context".

> [!TIP]
> When a build can't find a store path that you can see yourself, look for
> `toString` on a path, or a store path typed as text.

`default` has another advantage: `greeting.txt` is copied by itself, so changing
another file in the flake doesn't rebuild it.

## Cheat sheet

```plaintext
./file                  a path, relative to this Nix file
./dir + "/file"         join: still a path
"${./file}"             copy to the store, text with context: use in builds
toString ./file         original location, no context: not for builds
builtins.readFile ./f   the content, during evaluation
"${pkg}"                a package's output path, makes it an input
builtins.getContext s   what a string depends on
```

## Learn more

- [String interpolation](%%nix-manual-string-interpolation%%) and
  [string context](%%nix-manual-string-context%%).
- [Paths](%%nix-manual-type-path%%): the type, and how it differs from a
  string.
- [File sets](%%nixpkgs-manual-fileset%%): copy only some files of a folder.

## Next

- [Derivations](derivations.md): the recipe these inputs end up in.
