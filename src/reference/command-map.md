# Command → evaluation map

Every Nix command stops at a specific stage, looks up a default flake output,
and either leaves your system untouched or builds and activates something. Use
this page to check what a command evaluates and changes before you run it.

```mermaid
flowchart LR
    E["Expression (.nix)<br/>Evaluate<br/>(nix eval, nix repl)"] --> I["Instantiate (.drv recipe)<br/>nix derivation show"]
    I --> R["Realise / Build (/nix/store/…)<br/>nix build, nixos-rebuild build"]
    R --> A["Activate<br/>nixos-rebuild switch,<br/>home-manager switch"]
```

- **Evaluate:** computes values from `.nix` files. Builds nothing.
- **Instantiate:** writes a `.drv` build recipe into `/nix/store`. Runs no builder.
- **Realise / Build:** downloads or builds the recipe's output into `/nix/store`.
- **Activate:** updates profiles, symlinks, services, or the boot menu.

> [!NOTE]
> Where `SYSTEM` appears below, it means your platform string such as
> `x86_64-linux`. `HOST` is your machine's host name and `USER` is your user
> name. See [What `.#` looks up](../seeing-what-nix-sees.md#what--looks-up) for
> the full resolution order when you pass `#NAME`.

## Core Nix CLI

| Command | Stage | Default flake output / input | Builds / mutates? | Guide |
| --- | --- | --- | --- | --- |
| `nix eval` | Evaluate | `packages.SYSTEM.default` (or `#NAME` → `packages` / `legacyPackages` / `NAME`) | No build; writes no `./result` | [Seeing what Nix sees](../seeing-what-nix-sees.md#nix-eval-one-answer) |
| `nix repl` | Evaluate (`:b` builds) | Flake loaded via `:lf .` or file via `:l` | No build unless you run `:b` or `:bl` | [Seeing what Nix sees](../seeing-what-nix-sees.md#nix-repl-explore-step-by-step) |
| `nix derivation show` | Instantiate | `packages.SYSTEM.default` (or `#NAME`, or `.drv` path) | Writes `.drv` recipe; no build | [Derivations](../concepts/derivations.md#step-1-evaluate-and-see-the-recipe) |
| `nix build` | Realise / Build | `packages.SYSTEM.default` (or `#NAME`) | Builds or fetches store path; creates `./result` GC root | [Your first flake](../other-distro/first-flake.md#4-run-and-build-it) |
| `nix run` | Realise / Build + run | `apps.SYSTEM.default`, then `packages.SYSTEM.default` | Builds or fetches and runs `bin/<mainProgram>`; no `./result` | [Your first flake](../other-distro/first-flake.md#4-run-and-build-it) |
| `nix develop` | Realise / Build + shell | `devShells.SYSTEM.default`, then `packages.SYSTEM.default` | Builds or fetches build env; starts shell; no GC root | [Dev shells with direnv](../other-distro/dev-shells.md#3-enter-it-with-nix-develop) |
| `nix shell` | Realise / Build + shell | `packages.SYSTEM.default` (or `nixpkgs#PKG`) | Builds or fetches packages onto `PATH`; no GC root | [Seeing what Nix sees](../seeing-what-nix-sees.md#classic-and-modern-commands) |
| `nix flake show` | Evaluate | Top-level attributes of `outputs` | Evaluates output tree only; no build | [Your first flake](../other-distro/first-flake.md#2-look-at-it) |
| `nix flake check` | Evaluate + Build | `checks.SYSTEM.*` (and validates standard outputs) | Evaluates outputs and builds `checks` (skip with `--no-build`) | [Your first flake](../other-distro/first-flake.md#2-look-at-it) |
| `nix flake metadata` | Lock / inputs | `flake.nix` and `flake.lock` | Reads or fetches lock metadata; no build | [Your first flake](../other-distro/first-flake.md#2-look-at-it) |
| `nix flake update` | Lock / inputs | `inputs.*` in `flake.nix` | Updates `flake.lock` (and stages it in Git); no build | [Your first flake](../other-distro/first-flake.md#flakelock) |

## NixOS & Home Manager

| Command | Stage | Attribute evaluated | Builds / mutates? | Guide |
| --- | --- | --- | --- | --- |
| `nixos-rebuild build` | Realise / Build | `nixosConfigurations.HOST.config.system.build.toplevel` | Builds `./result`; no `sudo`, no system change | [Changing your system](../nixos/changing-your-system.md#preview-the-whole-change) |
| `nixos-rebuild build-vm` | Realise / Build | `nixosConfigurations.HOST.config.system.build.vm` | Builds `./result/bin/run-HOST-vm`; no `sudo`, no host change | [Trying a NixOS flake in a disposable VM](#trying-a-nixos-flake-in-a-disposable-vm-build-vm) |
| `sudo nixos-rebuild dry-activate` | Realise / Build + dry run | `nixosConfigurations.HOST.config.system.build.toplevel` | Builds system; prints service changes; no system change | [Changing your system](../nixos/changing-your-system.md#3-apply) |
| `sudo nixos-rebuild test` | Activate (temporary) | `nixosConfigurations.HOST.config.system.build.toplevel` | Builds and activates live; no generation or boot entry | [Changing your system](../nixos/changing-your-system.md#3-apply) |
| `sudo nixos-rebuild boot` | Realise / Build + boot entry | `nixosConfigurations.HOST.config.system.build.toplevel` | Builds, adds generation and boot entry; active on reboot | [Changing your system](../nixos/changing-your-system.md#3-apply) |
| `sudo nixos-rebuild switch` | Activate | `nixosConfigurations.HOST.config.system.build.toplevel` | Builds, adds generation, updates boot menu, switches live | [Changing your system](../nixos/changing-your-system.md#3-apply) |
| `nixos-rebuild repl` | Evaluate | `nixosConfigurations.HOST` (`config`, `options`, `pkgs`) | Opens interactive REPL; no build unless `:b` | [Changing your system](../nixos/changing-your-system.md#asking-the-configuration-questions) |
| `home-manager build` | Realise / Build | `homeConfigurations."USER@HOST".activationPackage` (or `.USER`) | Builds `./result`; no changes in `$HOME` | [Your home with home-manager](../other-distro/home-manager.md#where-it-comes-from) |
| `home-manager switch` | Activate | `homeConfigurations."USER@HOST".activationPackage` (or `.USER`) | Builds, adds generation, links dotfiles and packages in `$HOME` | [Your home with home-manager](../other-distro/home-manager.md#step-2-switch) |
| `nh os switch` / `nh home switch` | Activate | `nixosConfigurations.HOST` / `homeConfigurations."USER@HOST"` | Diffs closures and runs `switch` for system or home | [Changing your system](../nixos/changing-your-system.md#preview-the-whole-change) |

## Store inspection & GC

| Command | What it inspects / changes | Guide |
| --- | --- | --- |
| `nix path-info -rS` | Lists every store path in a runtime closure (`-r`) and its total closure size (`-S`) | [Closures](../concepts/closures.md#step-2-build-then-look-at-the-closure) |
| `nix why-depends` | Prints the dependency chain (`--all`) or matching bytes (`--precise`) keeping a path in a closure | [Closures](../concepts/closures.md#how-nix-knows-references) |
| `nix store diff-closures` | Compares package versions and sizes between two closures (such as `/run/current-system` and `./result`) | [Closures](../concepts/closures.md#what-changed-between-two-closures) |
| `nix log` | Prints the full build log for a derivation or store path, including failed local builds | [Debugging a build](../concepts/debugging-builds.md#a-failing-build) |
| `nix-store --query --roots` | Lists every GC root keeping a store path alive | [Garbage collection and GC roots](../workflows/gc-roots.md#2-inspecting-roots-and-live-vs-dead-paths) |
| `nix store gc` | Deletes unreferenced ("dead") store paths; leaves profile generations intact | [Garbage collection and GC roots](../workflows/gc-roots.md#4-cleaning-and-optimising-on-nixos) |
| `nix-collect-garbage` | Deletes dead store paths; with `-d` or `--delete-older-than`, prunes profile generations first | [Changing your system](../nixos/changing-your-system.md#cleaning-up) |

## Trying a NixOS flake in a disposable VM (`build-vm`)

Before risking a real reboot, boot your full NixOS configuration in QEMU:

```sh
nixos-rebuild build-vm --flake .#my-laptop && ./result/bin/run-my-laptop-vm
```

- Evaluates `nixosConfigurations.my-laptop.config.system.build.vm` and builds a
  QEMU launcher script under `./result/bin/`.
- Needs no `sudo` and never touches your host system, bootloader, or generations.
- Creates a temporary overlay disk image (`./my-laptop.qcow2`) in the current
  directory; delete `./result` and `./my-laptop.qcow2` when done.
- For automated, scripted multi-machine checks run inside `nix flake check`,
  see [Testing NixOS in VMs](../concepts/nixos-tests.md).

## Cheat sheet

```plaintext
read one value without building      nix eval .#ATTRIBUTE
explore a flake or NixOS config      nix repl  (or nixos-rebuild repl)
inspect the build recipe (.drv)      nix derivation show .#PKG
build a package without installing   nix build .#PKG
enter a project dev environment      nix develop
run a program without installing     nix run nixpkgs#PKG
preview a NixOS change safely        nixos-rebuild build && nix store diff-closures /run/current-system ./result
boot a NixOS flake in QEMU           nixos-rebuild build-vm --flake .#HOST && ./result/bin/run-HOST-vm
apply NixOS / Home Manager           sudo nixos-rebuild switch  /  home-manager switch --flake .
find why a path is still kept        nix-store --query --roots /nix/store/…
free dead paths / old generations    nix store gc  /  sudo nix-collect-garbage --delete-older-than 14d
```

## Learn more

- [Installables](%%nix-manual-installables%%): how `.#NAME` and flake
  references resolve across commands.
- [Evaluation](%%nix-manual-evaluation%%): how Nix evaluates lazily before
  building derivations.
- [`nixos-rebuild`](%%nixos-rebuild-manpage%%) and [Changing the
  configuration](%%nixos-manual-changing-config%%): every `nixos-rebuild` action
  and flag.
- [Home Manager standalone flakes](%%hm-manual-standalone%%): `homeConfigurations`
  lookup and activation options.

## Next

- [How examples are verified](../about/verified-examples.md): how this book checks
  every Nix file and command transcript automatically.
