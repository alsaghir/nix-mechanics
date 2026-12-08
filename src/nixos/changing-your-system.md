# Changing your system, and undoing it

This page assumes [Your system as a flake](system-as-a-flake.md):
`/etc/nixos` holds `flake.nix` next to `configuration.nix`.

On NixOS you don't change the system by hand. You edit the files in
`/etc/nixos` and run `nixos-rebuild`. Every applied change keeps the previous
system around, so you can always go back.

This page follows one change through that loop:

1. **Edit** `/etc/nixos/configuration.nix`.
2. **Check** the result: one option in seconds, or the whole system built and
   compared. Neither changes anything.
3. **Apply** with `sudo nixos-rebuild switch`.
4. **Undo** if needed: `sudo nixos-rebuild switch --rollback`, or pick an
   older system in the boot menu.

## 1. Edit

The file the installer generates contains commented-out suggestions, such as
`# programs.firefox.enable = true;`. Removing the `#` is a change. The
example configuration from the previous page has it:

`examples/system-flake/configuration.nix`:

```nix
{{#include ../../examples/system-flake/configuration.nix}}
```

## 2. Check before you apply

Each step on the **validation ladder** catches more mistakes before anything
touches the running system:

```mermaid
flowchart LR
    E["nix eval<br/>(1 option, seconds)"] --> C["nix flake check<br/>(all modules & assertions)"]
    C --> B["nixos-rebuild build +<br/>nix store diff-closures<br/>(full build, no sudo)"]
    B --> D["sudo nixos-rebuild dry-activate<br/>(services to start/stop, no switch)"]
    D --> BT["sudo nixos-rebuild boot<br/>(safe next reboot)"]
    BT --> SW["sudo nixos-rebuild switch<br/>(live now)"]
```

Ask Nix for the value the option will have. This doesn't build or change
anything:

`examples/system-flake/change.console`:

```console
{{#include ../../examples/system-flake/change.console}}
```

- `config.programs.firefox.enable` is the final value of that option, after
  NixOS has combined all its modules with your file. Any option works the
  same way. On your machine:
  `nix eval /etc/nixos#nixosConfigurations.HOSTNAME.config.OPTION`.
- `sed` then puts a typo in the file, `enabled`, as an editing mistake
  would. NixOS rejects options that don't exist, names the file, and
  suggests the right name. Read it from the bottom, as in
  [Reading errors](../reading-errors.md).
- The file is named by its copy in `/nix/store`: Nix copies a flake there
  before it evaluates it. The part after `-source/` is the path inside your
  flake, here `/etc/nixos/configuration.nix`.

### Asking the configuration questions

`nixos-rebuild repl` opens [`nix repl`](../seeing-what-nix-sees.md#nix-repl-explore-step-by-step)
on your configuration, with `config`, `options` and `pkgs` ready to use. The
example below loads the example flake instead and names the first two itself:

`examples/system-flake/explore.repl`:

```console
{{#include ../../examples/system-flake/explore.repl}}
```

- **Who set this option?** `options.OPTION.definitionsWithLocations` lists
  every definition and the file it came from. Firefox is set in your
  `configuration.nix`; D-Bus is turned on by a NixOS module, `systemd.nix`.
  Use it when a value surprises you.
- `highestPrio` is the priority of the definition that won; lower wins.
  `100` is a plain definition, `mkDefault` is `1000`, `mkForce` is `50`. Two
  plain definitions with different values are an error ("conflicting
  definition values"), so turning D-Bus off needs `lib.mkForce false`.
- **What will be installed?** `config.environment.systemPackages` is the
  list of packages on the system's `PATH`; `map (p: p.name)` gives their
  names without building anything.
- **What will a generated file contain?** Files in `/etc` are in
  `config.environment.etc`, systemd services in `config.systemd.services`.
  The values are what NixOS will write, before anything is built.

### Preview the whole change

`nix eval` answers one question. To see everything a change does, build the
new system without applying it, then compare it with the running one,
`/run/current-system`. Run by hand, after adding
`environment.systemPackages = [ pkgs.hello ];`:

```console
$ nixos-rebuild build
$ nix store diff-closures /run/current-system ./result
hello: ∅ → 2.12.3, 273.0 KiB
system: 13.4 KiB
```

- `nixos-rebuild build` doesn't need `sudo`: it only builds, and puts the
  link `./result` in the current folder.
- The output is read as in
  [What changed between two closures](../concepts/closures.md#what-changed-between-two-closures):
  Hello is new; `system` is the new system itself, the same version but a
  new build.
- Then apply it with `sudo nixos-rebuild switch`; the build is reused. If you
  don't apply it, delete `./result`: it keeps that system from garbage
  collection.

In `nix repl`, `:b config.system.build.toplevel` builds the same path and
prints it, without `./result`: nothing keeps it from garbage collection.

[nh](%%nh%%), a separate tool (`programs.nh.enable` on NixOS), wraps both
steps and prints diffs in its own format: `nh os build /etc/nixos` builds
`./result`, `nh os switch /etc/nixos` applies it, `nh home switch` does the
same for Home Manager, and `nh clean all --keep 3` prunes old generations.

## 3. Apply

`sudo nixos-rebuild switch` runs three steps, as its
[source code](%%nixos-rebuild-source%%) shows:

1. **Build** the whole system, as one store path:
   `nix build /etc/nixos#nixosConfigurations.HOSTNAME.config.system.build.toplevel`.
2. **Record** it as a new generation:
   `nix-env -p /nix/var/nix/profiles/system --set <that path>`.
3. **Activate** it: `<that path>/bin/switch-to-configuration switch` starts
   and stops services and updates the boot menu.

The other actions do some of those steps:

| Command | Builds | New generation | Running system changes | Next boot uses it |
| --- | --- | --- | --- | --- |
| `nixos-rebuild build` | yes, as `./result` | no | no | no |
| `nixos-rebuild build-vm` | yes, `./result/bin/run-*-vm` | no | no (boots in QEMU) | no |
| `sudo nixos-rebuild dry-activate` | yes | no | no (prints what activation would change) | no |
| `sudo nixos-rebuild test` | yes | no | yes | no |
| `sudo nixos-rebuild boot` | yes | yes | no | yes |
| `sudo nixos-rebuild switch` | yes | yes | yes | yes |

`test` is the cautious option: if the change breaks something, a reboot
brings back the previous system. Details:
[Changing the configuration](%%nixos-manual-changing-config%%).

> [!NOTE]
> If `/etc/nixos` (or your config repo) is a Git repository, flakes ignore
> untracked files until you stage them with `git add`. To test an untracked
> local draft without staging it first, prefix the flake path with `path:`,
> for example `nixos-rebuild build --flake path:.#my-laptop`.

## Generations: how undo works

A **profile** is a symlink to its current **generation**, and each generation
is a numbered symlink to a store path. NixOS's profile is
`/nix/var/nix/profiles/system`. On your machine:

```console
$ readlink /nix/var/nix/profiles/system
```

prints `system-N-link`, where `N` is the current generation.

The transcript below runs the same `nix-env` commands on a profile in a
scratch folder. Two small files stand in for the systems `nixos-rebuild`
would build:

`examples/generations/generations.console`:

```console
{{#include ../../examples/generations/generations.console}}
```

- `--set` adds the next generation and points the profile at it. This is step
  2 of `switch`.
- `--rollback` only moves the `system` symlink back. Nothing is rebuilt or
  deleted, which is why it's instant.
- A store path stays as long as a generation points at it. After
  `--delete-generations`, the first system is garbage (`--print-dead`), and
  garbage collection may remove it.

### The same with the modern commands

`nixos-rebuild` runs `nix-env`, but a profile is just these symlinks, so the
modern commands work on the same profile. The same steps, in a new scratch
folder:

`examples/generations/modern.console`:

```console
{{#include ../../examples/generations/modern.console}}
```

| Step | `nix-env` / `nix-store` | Modern command |
| --- | --- | --- |
| Add a file to the store | `nix-store --add FILE` | `nix store add FILE` |
| Add a generation | `nix-env -p P --set PATH` | `nix build --no-link --profile P PATH` |
| Undo | `nix-env -p P --rollback` | `nix profile rollback --profile P` |
| Go to generation N | `nix-env -p P --switch-generation N` | `nix profile rollback --profile P --to N` |
| Delete old generations | `nix-env -p P --delete-generations N` | `nix profile wipe-history --profile P` (all but the current one) |
| Show garbage | `nix-store --gc --print-dead` | `nix store gc --dry-run` (only counts it) |

`nix profile history --profile P` lists the generations with their dates.
More: [`nix profile rollback`](%%nix-manual-profile-rollback%%),
[`nix profile wipe-history`](%%nix-manual-profile-wipe-history%%),
[`nix store gc`](%%nix-manual-store-gc%%).

> [!WARNING]
> Trying this in a scratch folder is safe: it adds two small files to your
> store. Don't add or delete generations of `/nix/var/nix/profiles/system`
> yourself, with either set of commands; `nixos-rebuild` and
> `nix-collect-garbage` do that and also update the boot menu.

More on profiles: [Profiles](%%nix-manual-profiles%%),
[`nix-env --rollback`](%%nix-manual-env-rollback%%).

## 4. Undo

| Situation | What to do |
| --- | --- |
| The system runs, but the change is bad | `sudo nixos-rebuild switch --rollback` |
| The system doesn't boot or log in | Pick an older generation in the boot menu |
| You want to see what's there | `nixos-rebuild list-generations` |

`switch --rollback` runs `nix-env --rollback` on the system profile, then
activates that generation, like step 3. The boot menu (GRUB or systemd-boot)
lists previous generations too. Details:
[Rolling back](%%nixos-manual-rollback%%).

> [!WARNING]
> Rolling back doesn't change the files in `/etc/nixos`. Your edit is still
> there, and the next `switch` applies it again. Fix or remove the edit
> too. Rolling back also doesn't touch your files in `/home`: a generation is
> the system, not your data.

## Cleaning up

Each generation keeps its system in the store, so disk use grows.

```plaintext
free unused store paths                 sudo nix-collect-garbage
also delete old generations (all)       sudo nix-collect-garbage -d
delete generations older than 14 days   sudo nix-collect-garbage --delete-older-than 14d
```

Deleted generations can't be rolled back to. If your system started with
channels, their copy of Nixpkgs is never collected; see [Turning off
channels](system-as-a-flake.md#turning-off-channels). To clean up
automatically, see
`nix.gc.automatic` in [Cleaning the Nix store](%%nixos-manual-gc%%). The
boot menu can be limited with `boot.loader.systemd-boot.configurationLimit`
(or `boot.loader.grub.configurationLimit`). References:
[`nix-collect-garbage`](%%nix-manual-collect-garbage%%),
[Garbage collection](%%nix-manual-gc%%).

## Cheat sheet

```plaintext
check an option        nix eval /etc/nixos#nixosConfigurations.HOST.config.OPTION
explore the config     nixos-rebuild repl
who set an option      options.OPTION.definitionsWithLocations   (in the repl)
test untracked draft   nixos-rebuild build --flake path:.#HOST
preview activation     sudo nixos-rebuild dry-activate (services to start/stop, no changes)
build only             nixos-rebuild build            (./result, no changes)
try in a QEMU VM       nixos-rebuild build-vm && ./result/bin/run-*-vm
what would change      nix store diff-closures /run/current-system ./result
try until reboot       sudo nixos-rebuild test
apply                  sudo nixos-rebuild switch      (new generation)
apply at next boot     sudo nixos-rebuild boot        (new generation)
list generations       nixos-rebuild list-generations
undo                   sudo nixos-rebuild switch --rollback
undo when unbootable   pick an older generation in the boot menu
clean up               sudo nix-collect-garbage -d    (no rollback to deleted ones)
```

## Next in this track

That's the NixOS track so far. Back to the [track overview](index.md).
