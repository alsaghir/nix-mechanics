# Garbage collection, GC roots, and store hygiene

This page builds on [Cleaning up](../nixos/changing-your-system.md#cleaning-up)
and [Closures](../concepts/closures.md).

Nix never deletes a store path just because you exited a shell or upgraded a
package. Every deletion is driven by **reachability**: the garbage collector
starts from a set of **GC roots**, walks their runtime closures, and deletes
only the store paths that no root can reach.

Understanding that model explains why old dev shells disappear when you prune
`.direnv`, why `nix-store --query --roots` tells you what is holding disk space,
and how to keep the toolchains you care about without disabling cleanup.

## 1. How GC decides what stays

A **GC root** is any symlink (direct or indirect) registered with Nix under
`/nix/var/nix/gcroots/`. Everything reachable from a GC root stays; everything
else is dead:

```mermaid
flowchart LR
    SYS["System generations<br/>/nix/var/nix/profiles/system-*-link"] --> LIVE["Live closures<br/>(kept in /nix/store)"]
    HM["User & Home Manager profiles<br/>~/.local/state/nix/profiles/*"] --> LIVE
    RES["Build symlinks<br/>./result"] --> LIVE
    DIR["direnv caches<br/>.direnv/flake-profile-*"] --> LIVE
    PERS["Persistent dev shells<br/>~/.nix-gcroots/*"] --> LIVE
    DEAD["Unreferenced store paths<br/>(no GC root reaches them)"] -->|"nix store gc"| DEL["Deleted from /nix/store"]
```

- **Direct roots** live inside `/nix/var/nix/gcroots/` or `/nix/var/nix/profiles/`
  (such as NixOS `system-*-link` and Home Manager generations).
- **Indirect roots** are symlinks in your own directories—`./result` from
  `nix build`, `.direnv/flake-profile-*` from `nix-direnv`, or links under
  `~/.nix-gcroots/`. Nix records a pointer in `/nix/var/nix/gcroots/auto/` to
  your symlink. Delete the symlink, and Nix drops the indirect root on the next
  scan.
- **Closure reachability** protects dependencies transitively: if a kept system
  generation or dev shell references `glibc`, `glibc` stays too.
- **Running processes** also act as temporary roots while open (`{censored}` in
  `--print-roots` when owned by another user, or `/proc/<pid>/…`), so GC never
  deletes files out from under a live program.

## 2. Inspecting roots and live vs. dead paths

The transcript below runs in a fresh scratch store using one small file,
`examples/gc-roots/item`, to stand in for a built package or dev shell:

`examples/gc-roots/gc-roots.console`:

```console
{{#include ../../examples/gc-roots/gc-roots.console}}
```

- **`nix store add ./item`** puts the file into the store with no GC root, so
  `nix-store --gc --print-dead` immediately lists it as garbage.
- **`nix build --out-link ./my-root …`** creates `./my-root` and registers it as
  an indirect GC root. `--print-dead` now prints nothing.
- **`nix-store --query --roots PATH`** answers "why wasn't this path deleted?"
  by printing every root holding that path alive.
- **`nix-store --gc --print-roots`** lists every GC root Nix knows about across
  the machine and what it points to. On a real host, pipe it through `grep` to
  find project links or profiles.
- **`rm ./my-root`** removes the indirect symlink; `--print-dead` sees the
  store path again, and `nix store gc` deletes it.

> [!NOTE]
> `nix store gc --dry-run` reports how many paths and bytes would be freed
> without deleting anything. When you want the exact list of dead store paths,
> use `nix-store --gc --print-dead 2>/dev/null` (redirecting `stderr` drops
> status lines).

## 3. Persistent GC roots for dev shells

A plain `nix develop` creates **no** GC root on disk: once you exit the shell,
its tools become dead paths and the next GC run deletes them.

Project-local caches like `./result` or `.direnv/flake-profile-*` (created by
[nix-direnv](%%nix-direnv%%)) do create indirect roots, but they vanish when you
delete `.direnv`, clean up a checkout, or run `nh clean`—forcing expensive
downloads or rebuilds the next time you enter that project.

Keep long-lived dev shells out of project directories by placing their GC roots
in a dedicated folder such as `~/.nix-gcroots/devshells/`. Choose between two
root patterns:

{{#tabs }}
{{#tab name="--out-link (single symlink)" }}

```sh
mkdir -p ~/.nix-gcroots/devshells
nix build .#devShells.x86_64-linux.default \
  --out-link ~/.nix-gcroots/devshells/my-shell
```

- Creates a single indirect root symlink (`~/.nix-gcroots/devshells/my-shell`).
- Re-running the command after `nix flake update` overwrites the link cleanly,
  letting the previous shell closure be garbage collected automatically.
- Delete the symlink with `rm` whenever you no longer need that shell cached.

{{#endtab }}
{{#tab name="--profile (versioned generations)" }}

```sh
mkdir -p ~/.nix-gcroots/devshells
nix build .#devShells.x86_64-linux.default \
  --profile ~/.nix-gcroots/devshells/my-shell
```

- Creates numbered generations (`my-shell-1-link`, `my-shell-2-link`, …),
  allowing rollback with `nix profile rollback --profile …`.
- Old generations stay alive as GC roots across `nix flake update`, so disk
  usage grows until you prune history manually:

```sh
nix profile wipe-history --profile ~/.nix-gcroots/devshells/my-shell
```

{{#endtab }}
{{#endtabs }}

Use `--out-link` by default: it keeps only the current dev shell and needs no
generation maintenance. Use `--profile` only when you want to roll back to an
older dev shell version without re-evaluating an older `flake.lock`.

## 4. Cleaning and optimising on NixOS

### Manual cleanup: `nh clean` vs. Nix CLI

Deleting unreferenced store paths never touches profile generations. To free
real disk space on NixOS, you usually prune old generations first and then run
GC:

- **[`nh`](%%nh%%) (`nh clean all`):** prunes NixOS, user, and Home Manager
  generations and deletes stale project roots in one step, then runs GC:

  ```sh
  nh clean all --keep 3 --keep-since 30d
  ```

  Add `--ask` to review what will be removed before confirming.
- **Built-in Nix commands:** `nix store gc` collects already-dead store paths
  only; `sudo nix-collect-garbage --delete-older-than 14d` deletes profile
  generations older than 14 days first and then runs GC (see
  [Cleaning up](../nixos/changing-your-system.md#cleaning-up)).

### Store hygiene in `configuration.nix`

The NixOS configuration pattern below combines deduplication, build-cache
retention for dev shells, and scheduled garbage collection:

```nix
# Example NixOS module pattern (configuration.nix or core.nix)
{
  nix.settings = {
    # Hard-link identical files across store paths as they are added.
    auto-optimise-store = true;

    # Keep .drv files and build outputs referenced by live derivations/shells
    # so dev shells and local builds do not lose build-time tools on GC.
    keep-derivations = true;
    keep-outputs = true;
  };

  # Periodic full-store hard-linking via systemd timer.
  nix.optimise.automatic = true;

  # Scheduled GC: enable either nix.gc.automatic OR programs.nh.clean.enable,
  # not both, so only one timer prunes generations.
  nix.gc = {
    automatic = true;
    dates = "weekly";
    options = "--delete-older-than 14d";
    persistent = true;
  };
}
```

- **`auto-optimise-store = true` + `nix.optimise.automatic = true`:**
  deduplicates identical files across store paths using hard links.
  `auto-optimise-store` runs as new paths enter the store;
  `nix.optimise.automatic` schedules a systemd timer (`nix-optimise`) to catch
  anything missed (equivalent to running `nix store optimise` by hand).
- **`keep-outputs = true` + `keep-derivations = true`:** by default, GC keeps
  only runtime closures. Build-time tools (`stdenv`, compilers, `.drv` recipes)
  are deleted even if a package or dev shell was built locally. Turning both
  options on trades extra disk space so dev shells and incremental rebuilds do
  not have to re-download or rebuild their build inputs after GC.
- **`nix.gc` (`persistent = true`):** runs GC on a schedule even if the laptop
  was asleep or powered off at the scheduled time (systemd catches up on next
  boot).

> [!WARNING]
> If you use `programs.nh.clean.enable = true;` (with `dates` and `extraArgs`,
> for example `extraArgs = "--keep 3 --keep-since 14d";`), set
> `nix.gc.automatic = false;` so NixOS does not run a second, competing
> garbage-collection timer with different retention rules.

## Cheat sheet

```plaintext
list all GC roots            nix-store --gc --print-roots 2>/dev/null
why is PATH still kept       nix-store --query --roots /nix/store/…
list dead store paths        nix-store --gc --print-dead 2>/dev/null
preview GC savings           nix store gc --dry-run
collect dead paths only      nix store gc
prune + GC (Nix CLI)         sudo nix-collect-garbage --delete-older-than 14d
prune + GC (nh)              nh clean all --keep 3 --keep-since 30d
pin dev shell (overwrite)    nix build .#devShells.x86_64-linux.default --out-link ~/.nix-gcroots/devshells/NAME
pin dev shell (history)      nix build .#devShells.x86_64-linux.default --profile ~/.nix-gcroots/devshells/NAME
drop dev shell history       nix profile wipe-history --profile ~/.nix-gcroots/devshells/NAME
deduplicate store manually   nix store optimise
```

## Learn more

- Nix manual: [Garbage collection](%%nix-manual-gc%%),
  [`nix store gc`](%%nix-manual-store-gc%%),
  [`nix-collect-garbage`](%%nix-manual-collect-garbage%%), and
  [`nix profile wipe-history`](%%nix-manual-profile-wipe-history%%).
- NixOS manual: [Cleaning the Nix store](%%nixos-manual-gc%%).
- [nh](%%nh%%) (`nh clean` and `programs.nh.clean`), and
  [nix-direnv](%%nix-direnv%%) for cached project dev shells.

## Next

- [Production dev shells and project checks](project-devshells.md): structure
  project flakes with reusable shells, formatters, linters, and CI checks.
