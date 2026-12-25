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

## Pinning the registry and `NIX_PATH` offline

By default, `nixpkgs.flake.setFlakeRegistry` only pins `nixpkgs` in
`/etc/nix/registry.json`. Any other flake input (such as `home-manager`),
unpinned alias (`nix shell some-flake#tool`), or legacy `<nixpkgs>` lookup
still falls back to the online global registry or channels:

```mermaid
flowchart TD
    subgraph Default["Default registry lookup"]
        direction TB
        D1["User registry (~/.config/nix/registry.json)"] -->|"miss"| D2["System registry (nixpkgs only)"]
        D2 -->|"miss"| D3["Global registry (fetches from internet)"]
    end
    subgraph Pinned["Pinned offline registry"]
        direction TB
        P1["User registry (~/.config/nix/registry.json)"] -->|"miss"| P2["System registry (all flake inputs from flake.lock)"]
        P2 -->|"miss"| P3["Global registry disabled (fails offline)"]
    end
```

To make every registry and `NIX_PATH` lookup resolve strictly from your locked
inputs, pass `inputs` lexically to a NixOS module with
`lib.modules.importApply` (instead of `specialArgs`, which would expose
`inputs` to every module):

`examples/flake-pinning/flake-pinning.nix`:

```nix
{{#include ../../examples/flake-pinning/flake-pinning.nix}}
```

{{#tabs }}
{{#tab name="flake.nix" }}

`examples/flake-pinning/flake.nix`:

```nix
{{#include ../../examples/flake-pinning/flake.nix}}
```

{{#endtab }}
{{#tab name="hardware-configuration.nix" }}

`examples/flake-pinning/hardware-configuration.nix`:

```nix
{{#include ../../examples/flake-pinning/hardware-configuration.nix}}
```

{{#endtab }}
{{#endtabs }}

Evaluate the NixOS configuration in `nix repl` to see what each option resolves
to:

`examples/flake-pinning/explore.repl`:

```console
{{#include ../../examples/flake-pinning/explore.repl}}
```

- `lib.filterAttrs (_: v: lib.isType "flake" v) inputs` keeps only real flake
  inputs and drops plain sources (`flake = false`), which cannot be registry
  entries. Because `outputs = { nixpkgs, ... }@inputs:` binds `self` in
  `inputs` as well, `self` appears alongside `home-manager` and `nixpkgs`.
- `nix.settings.flake-registry = "";` turns off the global registry so an
  unpinned alias fails immediately instead of hitting the internet. Use an
  explicit reference (`nix run github:owner/repo`) when you intentionally want
  something outside your lock file.
- `nix.channel.enable = false;` removes `nix-channel` tools and state.
- `nix.nixPath` derives channel-style entries (`nixpkgs=flake:nixpkgs`, …)
  from `config.nix.registry`, so legacy commands like `nix-shell -p hello` or
  `<nixpkgs>` reuse the exact locked store path.

## Non-flake inputs, Git refs, private repos, and multiple systems

Not every dependency is a public GitHub flake:

- **Plain sources (`flake = false`):** When a repository has no `flake.nix`
  (for example, an upstream patch repo or data assets), mark it
  `flake = false`:

  ```nix
  inputs.upstream-patches = {
    url = "git+https://example.org/patches.git?ref=main";
    flake = false;
  };
  ```

  Nix records the commit and `narHash` in `flake.lock`, so `nix flake update`
  bumps it without manual `fetchFromGitHub` hashes. In `outputs`, the input is
  a plain store path (`"${inputs.upstream-patches}/fix.patch"`) with no
  `packages` or `nixosModules`, and `lib.isType "flake"` filters it out of
  `nix.registry`.
- **The `?ref=` gotcha:** With `git+https://…` URLs, some Git servers (such as
  self-hosted instances or the Arch User Repository) do not advertise a `HEAD`
  symbolic ref. Without `?ref=`, Nix misreads `HEAD` as a literal branch name
  and fails to fetch. Add `?ref=main` (or `?ref=master`) explicitly.
- **Private `git+https://` inputs:** For private repositories, use
  `git+https://github.com/OWNER/REPO.git` rather than `github:` (which uses the
  unauthenticated tarball archive API). Nix invokes the `git` CLI to fetch
  `git+https://` inputs, so Git's credential helper handles authentication —
  see [Authenticating `git` and private `git+https://` inputs](../scaling/secrets.md#authenticating-git-and-private-githttps-inputs)
  for wiring a `sops-nix` token into Home Manager's Git configuration.
- **Multi-system outputs (`forAllSystems`):** `packages`, `devShells`,
  `checks`, and `formatter` are keyed by system (`packages.<system>.…`), while
  `nixosConfigurations` and `overlays` are not. Define your supported systems
  once and map over them with `lib.genAttrs`:

  ```nix
  let
    systems = [
      "x86_64-linux"
      "aarch64-linux"
      "aarch64-darwin"
    ];
    forAllSystems = nixpkgs.lib.genAttrs systems;
  in
  {
    formatter = forAllSystems (system: nixpkgs.legacyPackages.${system}.nixfmt-tree);
    devShells = forAllSystems (system: {
      default = nixpkgs.legacyPackages.${system}.mkShell { };
    });
  }
  ```

  When an output only applies to Linux (such as Linux-only packages or VM
  checks), filter `systems` with `lib.filter (lib.hasSuffix "-linux") systems`
  so macOS or ARM Darwin hosts (`aarch64-darwin`) are left out cleanly.

## Cheat sheet

```plaintext
add an input                  inputs.NAME.url = "github:OWNER/REPO/BRANCH";
non-flake source input        inputs.NAME = { url = "git+https://…?ref=main"; flake = false; };
use it                        outputs = { self, NAME, ... }: …
multi-system outputs          forAllSystems = nixpkgs.lib.genAttrs [ "x86_64-linux" "aarch64-linux" ];
see what is locked            nix flake metadata
lock the newest commit        nix flake update
look inside an input          nix repl, then :lf . and inputs.NAME
see the registries            nix registry list
what nixpkgs# means           nix registry resolve nixpkgs
pin all flake inputs          nix.registry = lib.mapAttrs (_: v: { flake = v; }) (lib.filterAttrs (_: v: lib.isType "flake" v) inputs);
disable global registry       nix.settings.flake-registry = "";  nix.channel.enable = false;
derive NIX_PATH from reg      nix.nixPath = lib.mapAttrsToList (k: _: "${k}=flake:${k}") config.nix.registry;
```

## Learn more

- [`flake.nix` format](%%nix-manual-flake-format%%),
  [Flake references](%%nix-manual-flake-references%%),
  [Lock files](%%nix-manual-flake-lock-files%%), and
  [`nix registry`](%%nix-manual-registry%%).
- NixOS options: [`nix.registry`](%%nixos-option-nix-registry%%),
  [`nix.nixPath`](%%nixos-option-nix-path%%), and
  [`nixpkgs.flake.setFlakeRegistry`](%%nixos-option-set-flake-registry%%).

## Next

- [Paths, strings and the store](paths-and-strings.md): how files and packages
  become inputs of a build.
