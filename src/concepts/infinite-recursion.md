# Infinite recursion: when a value needs itself

Nix computes a value only when something uses it. That is why a value can
refer to other values defined around it, even ones defined after it. It
fails only when computing a value needs **that same value** again. Nix then
stops with `error: infinite recursion encountered`.

The error says where Nix noticed the loop, not why the loop exists. This page
shows how to find the loop, and the three places it usually shows up: your
own code, overlays, and NixOS modules.

## Referring to yourself works

`examples/recursion/self.nix`:

```nix
{{#include ../../examples/recursion/self.nix}}
```

`nix eval --file self.nix` gives:

`examples/recursion/self.expected.nix`:

```nix
{{#include ../../examples/recursion/self.expected.nix}}
```

`user.greeting` uses `user`, the set it is defined in. That is fine:
`greeting` needs `name`, and `name` needs nothing. Overlays rely on the same
idea: `final` is a set that is still being built (see
[Overlays](overlays.md)).

How laziness hides errors that are never used is on
[Reading errors and tracing](../reading-errors.md#errors-that-dont-stop-evaluation).

## A real loop

Now `name` uses `greeting`, and `greeting` uses `name`:

`examples/recursion/loop.nix`:

```nix
{{#include ../../examples/recursion/loop.nix}}
```

`nix eval --file loop.nix` fails, and its error output contains these lines,
in this order:

`examples/recursion/loop.expected-error`:

```plaintext
{{#include ../../examples/recursion/loop.expected-error}}
```

Each `…` line names an attribute Nix was computing. Read them top-down:
`greeting` needed `name`, and the error comes when `name` needs `greeting`
again. With `--show-trace` the loop is easier to see, because the attribute
that closes it appears twice:

`examples/recursion/loop.expected-trace`:

```plaintext
{{#include ../../examples/recursion/loop.expected-trace}}
```

To fix it, break one link: here, give `name` a value of its own.

Despite its name, this is not a stack overflow: Nix notices the loop as soon
as computing a value comes back to that same value.

## The example flake

The other two places are easiest to see in a flake. It defines a package
twice, with an overlay that loops and one that doesn't, and four NixOS
systems:

`examples/recursion/flake.nix`:

```nix
{{#include ../../examples/recursion/flake.nix}}
```

- `withOverlay` gives Nixpkgs with one overlay applied.
- `laptop` gives a NixOS system made of `configuration.nix` (the one from
  [Your system as a flake](../nixos/system-as-a-flake.md), which enables
  Firefox) plus one more module.

`examples/recursion/flake.console`:

```console
{{#include ../../examples/recursion/flake.console}}
```

Each pair is one mistake and its fix, explained below.

## In an overlay: `final.PKG` inside `PKG`

`final` is Nixpkgs **after** all overlays, including this one. So in
`hello-loop`, `final.hello` is the `hello` that this line defines: it needs
itself.

`prev` is Nixpkgs **before** this overlay, so `prev.hello` is the original
`hello`, and changing it works. The rule from [Overlays](overlays.md): to
change a package, start from `prev.PKG`; to use other packages, take them
from `final`.

The error points at `final.hello` in the overlay, which is the line to fix.

## In a NixOS module: an `if` on `config`

`MOZ_ENABLE_WAYLAND` only matters to Firefox, so this module sets it only
when Firefox is enabled:

`examples/recursion/wayland-if.nix`:

```nix
{{#include ../../examples/recursion/wayland-if.nix}}
```

NixOS builds `config` from all modules together. To do that, it first needs
to know which options each module sets: the names inside its `config`. Here
those names depend on `config.programs.firefox.enable`, which is part of the
`config` being built, so it loops.

The error names the module: `` while evaluating the module argument
`config' in ".../wayland-if.nix" ``. Its hint mentions `imports`, but the
same advice applies here: use `lib.mkIf`.

`examples/recursion/wayland.nix`:

```nix
{{#include ../../examples/recursion/wayland.nix}}
```

With `lib.mkIf condition { … }`, the names are known without the condition:
the module sets `environment.sessionVariables.MOZ_ENABLE_WAYLAND`, if the
condition holds. NixOS checks the condition later, when it computes that
option's value. By then, `programs.firefox.enable` can be computed on its own.

The same goes for a module you import only sometimes: import it always, and
wrap what it sets in `lib.mkIf`.

## In a NixOS module: `pkgs` in `imports`

`examples/recursion/minimal-pkgs.nix`:

```nix
{{#include ../../examples/recursion/minimal-pkgs.nix}}
```

`imports` decides which modules exist, so NixOS reads it before anything
else. But `pkgs` is not ready yet: as the error says, it comes from
`_module.args`, which is part of `config`. `config` needs `imports`, and
`imports` needs `pkgs`, so it loops.

`imports` can only use arguments that are ready before that: the ones
passed to `nixosSystem` in `specialArgs`. `nixosSystem` itself passes
`modulesPath` this way, the folder of the NixOS modules in Nixpkgs:

`examples/recursion/minimal.nix`:

```nix
{{#include ../../examples/recursion/minimal.nix}}
```

## Cheat sheet

```plaintext
the error                       error: infinite recursion encountered = a value needs itself
find the loop                   add --show-trace; the attribute that repeats closes it
in a module                     look for "while evaluating the module argument … in FILE"
overlay changing PKG            PKG = prev.PKG.overrideAttrs …   (not final.PKG)
module setting depends on       config = lib.mkIf config.OPTION { … };
  config                        (not  if config.OPTION then { … } else { })
module imported sometimes       import it always; wrap what it sets in lib.mkIf
file from Nixpkgs in imports    imports = [ (modulesPath + "/…") ];   (not pkgs.path)
```

## Learn more

- In the Nix manual: [laziness](%%nix-manual-laziness%%) and [infinite
  recursion](%%nix-manual-infinite-recursion%%).
- In the NixOS manual: [writing modules](%%nixos-manual-writing-modules%%)
  and [why `mkIf` and not `if`](%%nixos-manual-mkif%%).
- In the Nixpkgs manual: [defining overlays](%%nixpkgs-manual-overlays-definition%%)
  (`final` and `prev`).

## Next

- [Testing Nix code](testing.md): write down what your functions should give,
  and let `nix flake check` check it.
