# Writing modules

This page assumes the foundations and [Infinite
recursion](../concepts/infinite-recursion.md).

NixOS and home-manager share the same **module system** (`lib.evalModules`).
Until now you have only *set* options someone else declared. Writing your own
module is the other half: you declare **options** (the interface and types) and
define **config** (what happens when those options are set). Nix merges every
module into one final `config`.

```mermaid
flowchart LR
    I["imports<br/>(collected before config exists)"] --> O["options<br/>(types & defaults)"]
    O --> C["config<br/>(mkIf pushed down, mkMerge combined)"]
    C --> M["merge & priorities<br/>(mkForce 50 → plain 100 → mkDefault 1000 → default 1500)"]
    M --> V["type checks & assertions"]
    V --> R["final config & options"]
```

## 1. Anatomy of a feature module

A clean module owns one feature, stays **inert until enabled**, and validates
its inputs at the boundary:

`examples/modules/backup.nix`:

```nix
{{#include ../../examples/modules/backup.nix}}
```

- `cfg = config.myApp.backup;` names the option subtree once so the rest of the
  file stays short.
- `lib.mkEnableOption "scheduled backups"` declares a boolean `enable` option
  that defaults to `false`.
- **Typed boundaries:** `types.enum` restricts values to a fixed set,
  `types.ints.between 1 365` enforces a numeric range, and
  `types.strMatching "/.+"` rejects relative paths. Invalid values fail during
  evaluation, before anything is built.
- **Keyed records (`submodule`):** `types.attrsOf (types.submodule ({ name, ... }: …))`
  declares a map of structured entries. The submodule receives `name`, the
  attribute key (`docs`, `photos`), so `label` defaults to the key unless set.
- **Accumulator (`types.lines`):** every module that defines `myApp.backup.hooks`
  appends lines joined with `\n`, instead of colliding.
- **Read-only output (`readOnly = true`):** `summary` is computed from the
  module's own options for other modules to read; trying to set it is an error.
- **`config = lib.mkIf cfg.enable (lib.mkMerge [ … ])`:** nothing in `config`
  takes effect unless `enable = true`. Using `lib.mkMerge` instead of `//`
  keeps both blocks' `environment.variables` entries (see
  [Merging, priorities and order](#3-merging-priorities-and-order)).

### Using the module from a configuration

The host configuration imports `backup.nix` and turns it on:

`examples/modules/configuration.nix`:

```nix
{{#include ../../examples/modules/configuration.nix}}
```

A second module contributes to the same `hooks` option:

`examples/modules/extra-hook.nix`:

```nix
{{#include ../../examples/modules/extra-hook.nix}}
```

And the flake wires both modules into a NixOS configuration, plus a small
home-manager configuration for [section 5](#5-activation-order-in-home-manager):

`examples/modules/flake.nix`:

```nix
{{#include ../../examples/modules/flake.nix}}
```

## 2. Seeing what Nix evaluated

Inspect the merged result in `nix repl`:

`examples/modules/explore.repl`:

```console
{{#include ../../examples/modules/explore.repl}}
```

- `cfg.myApp.backup.summary` computed `"daily (30d, 2 targets)"` from the
  merged options.
- `targets.docs.label` defaulted to its key `"docs"`, while `photos` kept its
  explicit `"family-photos"`.
- Both `BACKUP_SCHEDULE` and `BACKUP_HOOKS` survived in
  `environment.variables`, and `BACKUP_HOOKS` placed `extra-hook.nix`
  (`mkBefore`) ahead of `configuration.nix` (`mkAfter`).
- `highestPrio` shows *why* each value won: `schedule` stayed at `1500` (option
  `default`), while `retentionDays` was `100` (plain user definition).
- `definitionsWithLocations` names every file that contributed to `hooks`.
- The last line shows the home-manager activation entry from
  [section 5](#5-activation-order-in-home-manager). (The release-mismatch
  warning is explained on [Your home with
  home-manager](../other-distro/home-manager.md#step-1-evaluate).)

## 3. Merging, priorities and order

You do not need a full NixOS system to test how the module system merges
values: `lib.evalModules` runs the exact same engine on plain attribute sets.

`examples/modules/merge-and-order.repl`:

```console
{{#include ../../examples/modules/merge-and-order.repl}}
```

### `lib.mkMerge`, not `//`

The `//` operator is **shallow**: `{ env.A = "1"; } // { env.B = "2"; }`
replaces the entire `env` attribute set, silently dropping `A`. That trap
frequently bites modules that combine two `systemd` or `environment` blocks.
`lib.mkMerge [ block1 block2 ]` hands both blocks to the module system, which
merges nested options deeply.

### Priorities (single values)

When two modules define the same scalar option (like a string or boolean), the
**lower priority number wins**:

| Helper | Priority | Typical use |
| --- | --- | --- |
| `lib.mkForce` | `50` | Deliberate override of an explicit value |
| plain definition | `100` | Normal host or user configuration |
| `lib.mkDefault` | `1000` | Module-supplied default (a host/user can override normally) |
| option `default = …;` | `1500` | Fallback in `mkOption` |

Two definitions at the **same** priority with different values are an error
(`conflicting definition values`).

### Order (lists and `types.lines`)

When several modules append to a list or `types.lines` option, you can control
their relative position without caring about import order. Again, **lower runs
first**:

| Helper | Order | Typical use |
| --- | --- | --- |
| `lib.mkOrder N` | `N` | Explicit slot (e.g. `50`, `200`, `3000`) |
| `lib.mkBefore` | `500` | Prepend ahead of normal definitions |
| plain definition | `1000` | Normal list or `types.lines` entry |
| `lib.mkAfter` | `1500` | Append after normal definitions |

### Derived `enable` defaults

A feature module can default its `enable` flag from another option:

```nix
options.gnome.enable = lib.mkEnableOption "GNOME" // {
  default = lib.elem "gnome" config.desktops;
};
```

Because `default` has priority `1500`, listing `"gnome"` in `desktops` turns
`gnome.enable` on automatically, while setting `gnome.enable = false;` (priority
`100`) still opts out cleanly — no `lib.mkForce` needed.

## 4. Validation: types, `readOnly` and `assertions`

Three kinds of mistakes are caught during evaluation, before any build starts:

`examples/modules/errors.console`:

```console
{{#include ../../examples/modules/errors.console}}
```

1. **Option type check:** setting `retentionDays = 0` violates
   `types.ints.between 1 365`. Evaluating `system.build.toplevel.drvPath`
   forces the full derivation graph (through `environment.variables`), so the
   type error surfaces before anything is built. (`nix flake check` alone
   checks `toplevel` only shallowly, so an unused or deeply nested option can
   slip past it until `drvPath` is evaluated.)
2. **`readOnly` check:** setting `summary = "custom"` fails as soon as
   `summary` is evaluated. Because Nix is lazy and nothing in `toplevel` reads
   `summary`, the error shows up when you evaluate `summary` directly.
3. **Cross-option `assertions`:** option types check one value at a time;
   `assertions` check relationships *between* options (here, `enable = true`
   with an empty `targets` set). NixOS evaluates every assertion whenever it
   checks or builds `toplevel`.

> [!NOTE]
> `home-manager` has the same `assertions` list (`assertions = [ { assertion = …; message = "…"; } ];`), checked before activation.

## 5. Activation order in home-manager

Sometimes a home-manager module must run a shell command on activation (for
example, creating a private directory or updating a derived runtime file).
`home.activation` is not a list — it is a **DAG** (directed acyclic graph) so
each script declares what it runs before or after:

`examples/modules/home.nix`:

```nix
{{#include ../../examples/modules/home.nix}}
```

- `lib.hm.dag.entryAfter [ "writeBoundary" ]` schedules the script **after**
  home-manager's safety checks (`checkLinkTargets`) have passed. Anything that
  creates, modifies, or deletes files on disk must run after `writeBoundary`.
- Use `lib.hm.dag.entryBefore [ "name" ]` to run before a specific step (for
  example, preparing `~/.ssh` before a secrets module writes into it), or
  `lib.hm.dag.entryBetween [ "after" ] [ "before" ]` for both constraints.
- Prefix mutating commands with `run` (home-manager's helper) so `--dry-run`
  prints them instead of running them, and keep scripts idempotent so repeated
  switches produce the same result.

## Cheat sheet

```plaintext
feature enable flag          options.ns.feat.enable = lib.mkEnableOption "description";
validated option             lib.mkOption { type = lib.types.enum [ "a" "b" ]; default = "a"; }
keyed child records          lib.types.attrsOf (lib.types.submodule ({ name, ... }: { options = …; }))
string accumulator           lib.mkOption { type = lib.types.lines; default = ""; }
read-only derived value      lib.mkOption { type = lib.types.str; readOnly = true; default = …; }
derived enable default       lib.mkEnableOption "…" // { default = lib.elem "x" config.list; }
combine config blocks        config = lib.mkIf cfg.enable (lib.mkMerge [ blockA blockB ]);
priorities (lower wins)      mkForce (50) < plain (100) < mkDefault (1000) < default (1500)
list / lines order           mkOrder N / mkBefore (500) < plain (1000) < mkAfter (1500)
cross-option check           assertions = [ { assertion = cond; message = "…"; } ];
who won / who set it         options.OPT.highestPrio / options.OPT.definitionsWithLocations
HM activation after checks   home.activation.NAME = lib.hm.dag.entryAfter [ "writeBoundary" ] ''…'';
test modules standalone      lib.evalModules { modules = [ … ]; }
```

## Learn more

- In the NixOS manual: [Writing NixOS Modules](%%nixos-manual-writing-modules%%),
  [Option Declarations](%%nixos-manual-option-declarations%%),
  [Option Types](%%nixos-manual-option-types%%) (and
  [Submodules](%%nixos-manual-option-types-submodule%%)),
  [Option Definitions](%%nixos-manual-option-definitions%%)
  ([Priorities](%%nixos-manual-option-priorities%%),
  [Ordering](%%nixos-manual-option-ordering%%),
  [Merging](%%nixos-manual-option-merging%%)), and
  [Assertions](%%nixos-manual-assertions%%).
- In the home-manager manual: [Writing Home Manager
  Modules](%%hm-manual-writing-modules%%), [DAG option
  types](%%hm-manual-dag%%), and [Activation](%%hm-manual-activation%%).

## Next

- [Multi-host and multi-user flakes](multi-host.md): scale modules across
  machines and accounts with one registry and pure builders.
