# NixOS

This track assumes the foundations:
[Start here](../start-here.md), [Seeing what Nix sees](../seeing-what-nix-sees.md),
[Reading Nix code](../reading-nix-code.md) and
[Reading errors and tracing](../reading-errors.md).

On NixOS, the system itself (packages, services, users, boot) is built from
your configuration in `/etc/nixos`. You don't change the system by hand: you
change the configuration, check it, and rebuild. Every rebuild keeps the
previous system, so every change can be undone.

## In this track

1. [Your system as a flake](system-as-a-flake.md): `/etc/nixos` as a
   flake, with Nixpkgs pinned in `flake.lock`.
2. [Changing your system, and undoing it](changing-your-system.md):
   edit, check, apply, roll back.

Your own packages and dotfiles: [Your home with
home-manager](../other-distro/home-manager.md#on-nixos), as a module of
your system.
