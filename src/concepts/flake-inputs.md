# Flake inputs

Almost every flake starts with this line:

```nix
inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
```

It says: this flake depends on another flake, the Nixpkgs repository on
GitHub, and calls it `nixpkgs`. This page explains each part, what Nix
fetches for it, and what you get in `outputs`. It uses the flake from
[Your first flake](../other-distro/first-flake.md):

`examples/first-flake/flake.nix`:

```nix
{{#include ../../examples/first-flake/flake.nix}}
```

## The line, part by part

- `inputs` is an attribute set: one attribute per dependency.
- `nixpkgs` is the name **you** choose for this dependency. `outputs` gets it
  as an argument with the same name, so `{ nixpkgs, ... }` must match it.
- `inputs.nixpkgs.url = …` is short for
  `inputs = { nixpkgs = { url = …; }; };`. Each dot opens a nested attribute
  set.
- The URL is a **flake reference**: where the flake is.
  `github:NixOS/nixpkgs/nixos-unstable` means the GitHub repository
  `NixOS/nixpkgs`, branch `nixos-unstable`.

Other common forms:

| Flake reference | Means |
| --- | --- |
| `github:NixOS/nixpkgs` | The default branch |
| `github:NixOS/nixpkgs/nixos-%%nixos-release%%` | A branch or tag |
| `github:NixOS/nixpkgs/78cc855faf4382e44b781c23bf9f456b924ef0e2` | One exact commit |
| `git+https://example.org/repo.git?ref=main` | Any Git server, a branch |
| `path:/home/you/other-flake` | A folder on this machine |

All forms: [Flake references](%%nix-manual-flake-references%%).

## What Nix fetches: one commit, not a clone

For a `github:` input, Nix doesn't run `git clone` and gets no Git history.
The first time a command needs the input:

1. It asks GitHub which commit the branch `nixos-unstable` points at now.
2. It downloads only that commit, as an archive
   (`github.com/NixOS/nixpkgs/archive/COMMIT.tar.gz`), and unpacks it into
   its cache, `~/.cache/nix/tarball-cache-v2`.
3. It writes the commit and a hash of the files to `flake.lock`, and puts
   the files in the store as `/nix/store/…-source`. For the Nixpkgs commit
   used on this site, that's 207 MiB.

After that, `flake.lock` decides. Every command uses the locked commit, found
in the cache or the store, without asking GitHub again, even when the branch
has moved on. `nix flake update` repeats step 1 and locks the new commit.
`nix flake metadata` shows what is locked
([Your first flake](../other-distro/first-flake.md#flakelock)).

## What `outputs` gets

The `nixpkgs` argument isn't the files. It's the Nixpkgs flake **evaluated**:
its outputs, plus some details about its source. Load the flake in
[`nix repl`](../seeing-what-nix-sees.md#nix-repl-explore-step-by-step), where
`inputs` holds the same value:

`examples/first-flake/inputs.repl`:

```console
{{#include ../../examples/first-flake/inputs.repl}}
```

- `rev` is the locked commit and `outPath` is where its files are in the
  store. Using the input in a string, as in `"${inputs.nixpkgs}/pkgs/…"`,
  gives that path.
- `legacyPackages`, `lib` and `nixosModules` are outputs of the Nixpkgs
  flake, like `packages` is an output of yours.
- `nixpkgs.legacyPackages.x86_64-linux.hello` is therefore GNU Hello as
  defined at that commit: a [derivation](derivations.md), not built
  yet.
- In a NixOS flake, `nixpkgs.lib.nixosSystem` is a function from the same
  `lib` output ([Your system as a flake](../nixos/system-as-a-flake.md)).

The rest of `inputs` is also in the argument to `outputs`, together with
[`self`](../seeing-what-nix-sees.md#self-the-flake-itself), this flake's own
outputs.

## The registry: `nixpkgs#` without a lock file

`nix shell nixpkgs#hello` has no `flake.nix` and no `flake.lock`. There,
`nixpkgs` is a name in the **flake registry**, a list that maps short names to
flake references. Nix reads three registries, and the first one that has the
name wins:

1. **User:** `~/.config/nix/registry.json`, changed with `nix registry add`
   and `nix registry pin`. Empty unless you add something.
2. **System:** `/etc/nix/registry.json`, set on NixOS by the option
   `nix.registry`.
3. **Global:** a list downloaded from the NixOS project and refreshed about
   every hour. Its `nixpkgs` is the latest `nixpkgs-unstable`.

`nix registry resolve` shows what a name resolves to. On NixOS built from a
flake, run by hand:

```console
$ nix registry resolve nixpkgs
path:/nix/store/m3jlxd4kwnzrz3jhkgrb5s64bfvmzjxz-source
$ nix registry resolve nixpkgs/nixos-unstable
https://channels.nixos.org/nixos-unstable/nixexprs.tar.zst
```

The first is a system entry: NixOS points `nixpkgs` at the Nixpkgs your
system's `flake.lock` locked
([`nixpkgs.flake.setFlakeRegistry`](%%nixos-option-set-flake-registry%%), on by
default for systems built from a flake). So `nix shell nixpkgs#…` uses the same
Nixpkgs as your system, already in the store, and moves only when you update
the lock and switch. The second has a branch, so only the global entry matches
and Nix downloads that branch. Without NixOS, on another distribution, only the
global registry is there, and `nixpkgs#` is whatever `nixpkgs-unstable` is
now.

The registry doesn't change `inputs.nixpkgs.url = "github:…"`: that is already
a full reference, and `flake.lock` pins it. Only an input written as a bare
name, such as `inputs.nixpkgs.url = "nixpkgs";`, is looked up, and then only in
the global registry; the result is written to `flake.lock` like any other
input.

## Cheat sheet

```plaintext
add an input             inputs.NAME.url = "github:OWNER/REPO/BRANCH";
use it                   outputs = { self, NAME, ... }: …
see what is locked       nix flake metadata
lock the newest commit   nix flake update
look inside an input     nix repl, then :lf . and inputs.NAME
see the registries       nix registry list
what nixpkgs# means      nix registry resolve nixpkgs
```

More: [`flake.nix` format](%%nix-manual-flake-format%%),
[Lock files](%%nix-manual-flake-lock-files%%),
[`nix registry`](%%nix-manual-registry%%).
