# Your first flake

This page assumes the foundations:
[Start here](../start-here.md), [Seeing what Nix sees](../seeing-what-nix-sees.md),
[Reading Nix code](../reading-nix-code.md) and
[Reading errors and tracing](../reading-errors.md).

A **flake** is a folder with a `flake.nix` file in it. That file says two
things:

- **inputs**: what the flake depends on, usually Nixpkgs.
- **outputs**: what it provides, such as packages, dev shells or a NixOS
  system.

Next to it, Nix writes `flake.lock`: the exact version of every input. Same
`flake.nix` plus same `flake.lock` gives the same result on every machine.

## 1. Create it

```sh
mkdir first-flake
cd first-flake
git init
```

Save this as `flake.nix`:

`examples/first-flake/flake.nix`:

```nix
{{#include ../../examples/first-flake/flake.nix}}
```

- `inputs.nixpkgs.url` points at the `nixos-unstable` branch of Nixpkgs on
  GitHub. What Nix downloads for it, and what `nixpkgs` holds:
  [Flake inputs](../concepts/flake-inputs.md).
- `outputs` is a function. Nix calls it with the fetched inputs, here
  `nixpkgs`, and it returns an attribute set.
- `packages.x86_64-linux.default` is the package this flake provides on
  64-bit Linux: GNU Hello, taken from Nixpkgs.

Then tell Git about it:

```sh
git add flake.nix
```

Why that matters is [step 3](#3-nix-only-sees-files-git-tracks).

## 2. Look at it

`examples/first-flake/flake.console`:

```console
{{#include ../../examples/first-flake/flake.console}}
```

- `nix flake show` lists the outputs, without building anything.
- `.#packages.x86_64-linux.default.name` is a **flake reference** (`.`, the
  flake in this folder), then `#`, then an attribute path into its outputs.
  `nix eval` prints that value, as in
  [Seeing what Nix sees](../seeing-what-nix-sees.md).
- `nix flake metadata` shows where each input is locked: `nixpkgs` is pinned
  to one commit, with a hash of its contents.
- `nix flake check` evaluates the outputs and reports problems. No output
  and exit code 0 means none were found.
- This example ran outside a Git repository, so the flake shows up as
  `path:`. In yours it is `git+file:` (step 3).

### `flake.lock`

On your machine, the first command also creates `flake.lock`, pinning
`nixpkgs` to the commit `nixos-unstable` points at that moment. From then on,
every command uses that commit, until you update it:

```sh
nix flake update
```

Nix stages a new `flake.lock` in Git for you (`git add --intent-to-add`), so
the next command sees it. Commit it together with `flake.nix`. Details:
[Lock files](%%nix-manual-flake-lock-files%%).

## 3. Nix only sees files Git tracks

When a flake is in a Git repository, Nix copies only the files Git knows
about. A file you created but didn't `git add` doesn't exist for Nix:

`examples/first-flake/git.console`:

```console
{{#include ../../examples/first-flake/git.console}}
```

- The error names the file and the fix. `git add -N` (`--intent-to-add`) is
  enough: Nix reads the file as it is on disk, committed or not.
- `warning: Git tree … is dirty` means there are uncommitted changes. Nix
  uses them anyway; the warning goes away after a commit.

> [!WARNING]
> This applies to every file a flake uses, not only `flake.nix`. If a new
> file seems to be ignored, or Nix says a path does not exist, run
> `git status` first.

Outside a Git repository, Nix uses every file in the folder, as in step 2.
Details: [Flake references](%%nix-manual-flake-references%%) (path-like
syntax).

## 4. Run and build it

These commands download GNU Hello from the Nixpkgs binary cache, so they
can't run in the checked examples. They were run by hand in a fresh Git
repository, after step 1:

```console
$ nix run
Hello, world!
```

```console
$ nix build
$ ./result/bin/hello
Hello, world!
```

Before that output, Nix also prints the "dirty" warning from step 3, and on
the first run a `creating lock file` warning naming the pinned `nixpkgs`
commit, plus the paths it downloads.

- `nix run` with no argument means `nix run .`: it runs
  `packages.x86_64-linux.default` from the flake in this folder (an
  `apps.x86_64-linux.default` would come first). Of the package, it starts
  `bin/hello`: the program named by `meta.mainProgram`, else by `pname`. All
  defaults: [What `.#` looks up](../seeing-what-nix-sees.md#what--looks-up).
- `nix build` puts the package in the store and links it as `./result`.
  Delete the link when you no longer need it; `result` should not be
  committed.

More: [`nix run`](%%nix-manual-run%%), [`nix build`](%%nix-manual-build%%),
[installables](%%nix-manual-installables%%) (what `.#…` can be), and the
[`flake.nix` format](%%nix-manual-flake-format%%).

## Cheat sheet

```plaintext
list the outputs       nix flake show
evaluate one value     nix eval .#ATTRIBUTE.PATH
see the pinned inputs  nix flake metadata
check the flake        nix flake check
update the pins        nix flake update        (then commit flake.lock)
run the default        nix run                 (= nix run .)
build the default      nix build               (./result)
"not tracked by Git"   git add FILE            (or git add -N FILE)
```

## Next in this track

[Dev shells with direnv](dev-shells.md): the tools a project
needs, loaded when you enter its folder.
