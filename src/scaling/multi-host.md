# Multi-host and multi-user flakes

This page assumes [Writing modules](modules.md), [Overlays](../concepts/overlays.md), and [Flake inputs](../concepts/flake-inputs.md).

One machine fits in a single `configuration.nix`. Two machines and two user accounts quickly turn into copy-pasted host blocks, duplicated usernames, and mismatched package sets. A clean multi-host flake separates **who and what exists** (one registry), **how outputs are built** (pure builders), and **how features behave** (host-agnostic modules that only read typed options).

```mermaid
flowchart LR
    F["flake.nix<br/>(inputs + sharedModules + overlays)"] --> B["builders.nix<br/>(pure builder functions)"]
    R["registry.nix<br/>(users, hosts, desktops, extraOverlays)"] --> B
    B -->|has hosts/HOST/default.nix| N["nixosConfigurations.HOST"]
    B -->|each user@host| H["homeConfigurations.'USER@HOST'"]
    B -->|mkDefault| O["options.nix<br/>(myConfig.users, primaryUser, desktops)"]
    O --> M["Feature & profile modules<br/>(never import registry.nix)"]
    F -.->|"importApply { inherit inputs; }"| E["Entry points only<br/>(hosts/HOST, users/USER)"]
```

## 1. One registry as the single source of truth

Declare every user, host, user-to-host assignment, shared desktop list, and per-host overlay in one plain Nix attribute set. Nothing in your modules imports `registry.nix` directly; only `builders.nix` reads it.

`examples/multi-host/registry.nix`:

```nix
{{#include ../../examples/multi-host/registry.nix}}
```

- **`users`** defines each person once (`username`, `fullName`, `homeDirectory`, `extraGroups`).
- **`hosts`** defines each machine (`system`, `primaryUser`, `userModules`, `desktops`, and optional `extraOverlays`).
- **`laptop` vs `workbox`:** `laptop` has a `hosts/laptop/default.nix` directory, so it gets both a NixOS system and Home Manager configurations (`alice@laptop`, `bob@laptop`). `workbox` has **no** `hosts/workbox/` directory, so it only gets `homeConfigurations."alice@workbox"` — the exact pattern for WSL or another Linux distribution.
- **`userModules`** serves as both the host's user list and a hook for small host-only tweaks (such as `WORK_HOST = "1"` on `workbox`).

## 2. Typed options as the module boundary

`builders.nix` translates `registry.nix` into typed options declared once in `options.nix`:

`examples/multi-host/options.nix`:

```nix
{{#include ../../examples/multi-host/options.nix}}
```

Because `options.nix` contains **only** `options` declarations and no NixOS-only or Home Manager-only `config`, both `nixosConfigurations` and `homeConfigurations` can import the exact same file. Modules read `config.myConfig.*` instead of importing `registry.nix`, so every module stays decoupled and testable standalone with `lib.evalModules`.

## 3. Pure builders for NixOS and Home Manager

`builders.nix` turns `registry.nix` into `nixosConfigurations` and `homeConfigurations`:

`examples/multi-host/builders.nix`:

```nix
{{#include ../../examples/multi-host/builders.nix}}
```

- **Conditional NixOS outputs:** `mkAllNixosSystems` filters `registry.hosts` with `hasHostDir`, so hosts without `hosts/<host>/default.nix` never appear under `nixosConfigurations`.
- **Registry defaults via `lib.mkDefault`:** `networking.hostName`, `myConfig.users`, `myConfig.primaryUser`, `myConfig.desktops`, `home.username`, and `home.homeDirectory` are all injected at priority `1000`. A host or user profile can still override any of them with a plain assignment (priority `100`).
- **Traceable builds:** `system.configurationRevision = self.rev or self.dirtyRev or null;` records the exact Git commit in `nixos-version --json` (and `/run/current-system/nixos-version`).
- **Layered Home Manager profiles:** `mkAllHomeConfigurations` builds `"${username}@${hostname}"` from `sharedModules`, registry defaults, required `users/<user>/default.nix`, optional `users/<user>/<host>/default.nix`, and `hostCfg.userModules.${username}`.

{{#tabs }}
{{#tab name="hosts/laptop/default.nix" }}
```nix
{{#include ../../examples/multi-host/hosts/laptop/default.nix}}
```
{{#endtab }}
{{#tab name="hosts/laptop/hardware-configuration.nix" }}
```nix
{{#include ../../examples/multi-host/hosts/laptop/hardware-configuration.nix}}
```
{{#endtab }}
{{#tab name="users/alice/default.nix" }}
```nix
{{#include ../../examples/multi-host/users/alice/default.nix}}
```
{{#endtab }}
{{#tab name="users/alice/laptop/default.nix" }}
```nix
{{#include ../../examples/multi-host/users/alice/laptop/default.nix}}
```
{{#endtab }}
{{#tab name="users/bob/default.nix" }}
```nix
{{#include ../../examples/multi-host/users/bob/default.nix}}
```
{{#endtab }}
{{#endtabs }}

- `hosts/laptop/default.nix` generates `users.users` from `config.myConfig.users` and validates `myConfig.primaryUser` with an assertion.
- `users/alice/laptop/default.nix` adds `HOST_PROFILE = "laptop"` only for `alice@laptop`, leaving `alice@workbox` and `bob@laptop` untouched.

## 4. `lib.modules.importApply` vs `specialArgs`

Many flakes pass `specialArgs = { inherit inputs; };` (or `_module.args.inputs = inputs;`) to `nixosSystem` and `homeManagerConfiguration`. That works for one host, then hurts at scale:

- **Global leakage:** every module in the tree silently gains access to `inputs`, making it hard to tell which modules depend on external flakes.
- **Recursion traps:** setting `_module.args` inside a module or passing values derived from evaluated options invites [Infinite recursion](../concepts/infinite-recursion.md).
- **Path deduplication:** if you import the same module file twice with different arguments via a plain wrapper function, the module system can lose track of distinct module keys.

`lib.modules.importApply` solves all three by passing bindings **lexically** to only the specific entry points that need them, while keeping a distinct module key per applied file:

{{#tabs }}
{{#tab name="Prefer: importApply at entry points" }}
```nix
# Pattern: builders.nix passes inputs only to profile entry points
lib.modules.importApply (usersDir + "/${username}") { inherit inputs; }
lib.modules.importApply hostProfile { inherit inputs hostname; }
```
{{#endtab }}
{{#tab name="Avoid: specialArgs everywhere" }}
```nix
# Pattern: leaks inputs into every module in the evaluation
nixpkgs.lib.nixosSystem {
  specialArgs = { inherit inputs; };
  modules = [ ./configuration.nix ];
}
```
{{#endtab }}
{{#endtabs }}

In the example above, `hosts/laptop/default.nix` receives `{ inputs }:` (to pin `nix.registry.nixpkgs.flake = inputs.nixpkgs`), `users/alice/default.nix` receives `{ inputs }:` (to read `inputs.nixpkgs.shortRev`), and `users/alice/laptop/default.nix` receives `{ hostname, ... }:`. Every other module stays pure.

## 5. Opt-in modules and cross-system `desktops`

As your repository grows beyond one `options.nix`, split features into one file per feature and wire them through **one aggregator** (for example `home/default.nix` or `nixos/default.nix`) that imports every module unconditionally:

```nix
# Pattern: one aggregator imports every feature; each is inert until enabled
{ inputs }:
{
  imports = [
    ./git.nix
    ./ssh.nix
    (inputs.nixpkgs.lib.modules.importApply ./cli.nix {
      inherit (inputs) nixpkgs;
    })
  ];
}
```

Each module declares `options.myConfig.<feature>.enable = lib.mkEnableOption "...";` and wraps its body in `config = lib.mkIf cfg.enable { ... };`, so importing it costs nothing until a host or user turns it on. Keep `imports` static — never gate `imports` on `config` (see [Infinite recursion](../concepts/infinite-recursion.md)).

### Cross-system features with derived `enable` defaults

A desktop environment has two halves that only work together: a NixOS side (display manager, compositor session, portals) and a Home Manager side (user config, session variables, shortcuts). Listing `"niri"` once in `registry.nix` (`hosts.laptop.desktops = [ "niri" ]`) drives both:

1. `builders.nix` injects `myConfig.desktops = lib.mkDefault (hostCfg.desktops or [ ]);` into **both** `nixosConfigurations.laptop` and `homeConfigurations."*@laptop"`.
2. `options.nix` defaults `myConfig.desktop.niri.enable` to `lib.elem "niri" config.myConfig.desktops` (priority `1500`).
3. `hosts/laptop/default.nix` enables the NixOS half (`NIXOS_DESKTOP = "niri"`), and `users/alice/default.nix` enables the Home Manager half (`DESKTOP_SESSION = "niri"`).
4. `users/bob/default.nix` opts out on Bob's account with a plain `myConfig.desktop.niri.enable = false;` (priority `100` beats `1500` — no `lib.mkForce` needed).

## 6. Host-scoped overlays and downstream reuse

`mkPkgs` in `builders.nix` builds one `pkgs` per host, shared by that host's NixOS system and all of its Home Manager accounts:

```nix
overlays = overlays ++ (hostCfg.extraOverlays or [ ]);
```

Global fixes and custom packages live in `overlays.default`; a workaround needed only on `laptop` stays in `hosts.laptop.extraOverlays` (`hello-laptop`), so `workbox` keeps plain `hello` without rebuilding. In larger configs, `extraOverlays` can hold file paths evaluated as `map (o: import o { inherit inputs; }) (hostCfg.extraOverlays or [ ])`.

> [!WARNING]
> Only put host-specific overlays in `extraOverlays` when you actually need to isolate a workaround. Every distinct overlay list evaluates and caches its own `pkgs` package set.

### Reusing your flake downstream

Expose `lib.mkBuilders`, `homeManagerModules.default`, and `overlays.default` from `flake.nix` so a separate private or work flake can define its own `registry.nix` and `users/` on top of your shared modules:

`examples/multi-host/flake.nix`:

```nix
{{#include ../../examples/multi-host/flake.nix}}
```

A downstream flake passes its own directory paths into `mkBuilders`:

```nix
# Pattern: downstream flake reusing shared modules with its own registry
let
  builders = upstream.lib.mkBuilders {
    registry = import ./registry.nix;
    usersDir = ./users;
    hostsDir = ./hosts;
  };
in
{
  homeConfigurations = builders.mkAllHomeConfigurations {
    inherit (inputs) nixpkgs home-manager;
    inherit inputs;
    overlays = [ upstream.overlays.default ];
    sharedModules = [ upstream.homeManagerModules.default ];
  };
}
```

## 7. Inspecting and checking the flake

Walk through the evaluated outputs in `nix repl`:

`examples/multi-host/explore.repl`:

```console
{{#include ../../examples/multi-host/explore.repl}}
```

And verify the CLI outputs with `nix flake show`, `nix eval`, and `nix flake check`:

`examples/multi-host/flake.console`:

```console
{{#include ../../examples/multi-host/flake.console}}
```

> [!NOTE]
> The Home Manager version-mismatch warning appears when `nixpkgs` (`nixos-unstable`) moves ahead of the current `home-manager` release branch; see [Your home with home-manager](../other-distro/home-manager.md#step-1-evaluate).

## Cheat sheet

```plaintext
single source of truth        registry.nix (users, hosts, userModules, desktops, extraOverlays)
typed module boundary         options.nix (pure options, imported by both NixOS and HM)
conditional NixOS host        lib.genAttrs (builtins.filter hasHostDir hostNames) mkNixosSystem
USER@HOST HM outputs          "${username}@${hostname}" from users/<user> + optional users/<user>/<host>
inject registry defaults      lib.mkDefault for hostName, users, primaryUser, desktops, home.username
record flake revision         system.configurationRevision = self.rev or self.dirtyRev or null;
pass inputs lexically         lib.modules.importApply ./entry.nix { inherit inputs; }
derived enable default        mkEnableOption "…" // { default = lib.elem "niri" config.myConfig.desktops; }
opt out of derived enable     myConfig.desktop.niri.enable = false; (plain 100 beats default 1500)
host-scoped overlays          overlays ++ (hostCfg.extraOverlays or [ ]) shared by NixOS and HM pkgs
downstream reuse              outputs.lib.mkBuilders { inherit registry usersDir hostsDir; }
```

## Learn more

- In the NixOS manual: [Writing NixOS Modules](%%nixos-manual-writing-modules%%) and
  [`system.configurationRevision`](%%nixos-option-config-revision%%).
- In nixpkgs source: [`lib/modules.nix`](%%nixpkgs-source-modules%%)
  (`importApply` implementation).
- In the home-manager manual: [Standalone flake
  setup](%%hm-manual-standalone%%) and [NixOS module flake
  setup](%%hm-manual-nixos-module%%).

## Next

- [Escape hatches: writable configs, nix-ld and foreign hosts](escape-hatches.md):
  handle unmanaged dotfiles, prebuilt binaries, and non-NixOS environments.
