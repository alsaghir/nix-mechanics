# Nix on another distro / WSL

This track assumes the foundations:
[Start here](../start-here.md), [Seeing what Nix sees](../seeing-what-nix-sees.md)
and [Reading errors and tracing](../reading-errors.md).

Here Nix runs **next to** your distribution. It keeps everything it builds in
`/nix/store` and leaves your distribution's packages alone; your distribution
still manages the system. What Nix gives you on top:

- **Dev environments** per project, with exactly the tools that project needs.
- **Packages for your user**, with history and rollback.
- **Your home configuration** (dotfiles, programs) with home-manager.

All of them start from a `flake.nix`.

> [!NOTE]
> Nix also runs on macOS and on ARM machines, and the commands are the same.
> The examples on this site are only run and checked on x86_64 Linux.

## In this track

1. [Your first flake](first-flake.md): a minimal `flake.nix` you
   create, inspect, check and run.
2. [Dev shells with direnv](dev-shells.md): the tools a project
   needs, loaded when you enter its folder.
3. [Your home with home-manager](home-manager.md): your packages,
   dotfiles and program settings, with generations and rollback.
