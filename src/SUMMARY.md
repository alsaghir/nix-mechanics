# Summary

[Nix Mechanics](index.md)

# Foundations

- [Start here](start-here.md)
- [Seeing what Nix sees](seeing-what-nix-sees.md)
- [Reading Nix code](reading-nix-code.md)
- [Reading errors and tracing](reading-errors.md)

# Nix on another distro / WSL

- [Overview](other-distro/index.md)
- [Your first flake](other-distro/first-flake.md)
- [Dev shells with direnv](other-distro/dev-shells.md)
- [Your home with home-manager](other-distro/home-manager.md)

# NixOS

- [Overview](nixos/index.md)
- [Your system as a flake](nixos/system-as-a-flake.md)
- [Changing your system, and undoing it](nixos/changing-your-system.md)

# Concepts

- [Flake inputs](concepts/flake-inputs.md)
- [Paths, strings and the store](concepts/paths-and-strings.md)
- [Derivations](concepts/derivations.md)
- [Packages with mkDerivation](concepts/mkderivation.md)
- [Debugging a build](concepts/debugging-builds.md)
- [Changing a package](concepts/overrides.md)
- [Overlays](concepts/overlays.md)
- [Closures](concepts/closures.md)
- [Runtime dependencies](concepts/runtime-dependencies.md)
- [Infinite recursion](concepts/infinite-recursion.md)
- [Testing Nix code](concepts/testing.md)
- [Testing NixOS in VMs](concepts/nixos-tests.md)

# Structuring configurations

- [Writing modules](scaling/modules.md)
- [Multi-host and multi-user flakes](scaling/multi-host.md)
- [Escape hatches](scaling/escape-hatches.md)
- [Managing secrets with sops-nix](scaling/secrets.md)

# Real-world workflows

- [Garbage collection and GC roots](workflows/gc-roots.md)
- [Production dev shells and project checks](workflows/project-devshells.md)
- [Packaging real-world apps](workflows/packaging-apps.md)
- [Binary caches and CI pipelines](workflows/binary-caches.md)
- [Declarative disks and remote install](workflows/disks-and-install.md)

# Reference

- [Command → evaluation map](reference/command-map.md)

# About

- [How examples are verified](about/verified-examples.md)
