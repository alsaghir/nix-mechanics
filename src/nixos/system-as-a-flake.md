# Your system as a flake

This page assumes the foundations:
[Start here](../start-here.md), [Seeing what Nix sees](../seeing-what-nix-sees.md),
[Reading Nix code](../reading-nix-code.md) and
[Reading errors and tracing](../reading-errors.md).
[Your first flake](../other-distro/first-flake.md) explains flakes in general;
this page applies them to NixOS.

The installer sets NixOS up without a flake: `nixos-rebuild` takes Nixpkgs
from the **channel**, whatever version you last downloaded with
`nixos-rebuild switch --upgrade`. With a `flake.nix` in `/etc/nixos`, Nixpkgs
becomes an **input**, pinned in `flake.lock` (see
[Flake inputs](../concepts/flake-inputs.md)). The same files then build the
same system, on any machine, until you update the lock. The rest of this
track assumes this setup.

Your `configuration.nix` stays as it is. You add one file next to it.

## 1. Find your channel and host name

Keep the Nixpkgs release you have now, so the first switch changes little
besides where Nixpkgs comes from:

```console
$ sudo -i nix-channel --list
nixos https://channels.nixos.org/nixos-%%nixos-release%%
```

`sudo -i` matters: plain `sudo` keeps your `$HOME` and lists your own
channels, not the system's. See [Upgrading NixOS](%%nixos-manual-upgrading%%).

Then the name of this machine:

```console
$ hostname
```

`nixos-rebuild` looks for a configuration with that name (step 3). The
installer's default is `nixos`.

## 2. Add `flake.nix`

This example's machine is called `my-laptop`:

`examples/system-flake/flake.nix`:

```nix
{{#include ../../examples/system-flake/flake.nix}}
```

On your machine:

- Save it as `/etc/nixos/flake.nix` (as root, e.g. `sudo nano
  /etc/nixos/flake.nix`).
- Replace `my-laptop` with the name `hostname` printed.
- Replace `nixos-unstable` with the channel from step 1, e.g.
  `github:NixOS/nixpkgs/nixos-%%nixos-release%%`. The examples on this site use
  `nixos-unstable`.

`nixosSystem` builds a NixOS system from a list of **modules**. Your
`configuration.nix` is one, and it imports `hardware-configuration.nix` as
before. The example's configuration:

`examples/system-flake/configuration.nix`:

```nix
{{#include ../../examples/system-flake/configuration.nix}}
```

The example has a small stand-in `hardware-configuration.nix`; keep yours.

> [!NOTE]
> `sudo nixos-generate-config --flake` also writes a `flake.nix`, with
> `nixos` as the name and a `channels.nixos.org` URL for Nixpkgs. Both forms
> work. It also rewrites `hardware-configuration.nix` from the detected
> hardware, so don't run it if you edited that file. See
> [Installing](%%nixos-manual-installing%%).

Create the lock file, as root because `/etc/nixos` belongs to root:

```sh
sudo nix flake lock /etc/nixos
```

## 3. Check it

The same commands as for any flake, with `/etc/nixos` instead of `.` on your
machine:

`examples/system-flake/system.console`:

```console
{{#include ../../examples/system-flake/system.console}}
```

- `nixosConfigurations.my-laptop` is what `nixosSystem` returns: an attribute
  set, listed by `--apply builtins.attrNames`. `nixosSystem` merges all the
  modules in `modules` (your `configuration.nix`, what it imports, and the
  NixOS modules) into one value, its `config` attribute. That is why the path
  has `.config` in it: `.#nixosConfigurations.my-laptop.networking.hostName`
  doesn't exist. `options` holds the option declarations and `pkgs` the
  package set the system uses.
- `.config` is the final value of every option; the
  [next page](changing-your-system.md#2-check-before-you-apply) uses it
  to check a change before applying it.
- `config.system.build.toplevel` is what `nixos-rebuild` builds. Its name
  shows the Nixpkgs version: `27.05.20261127.78cc855` is the version, the
  date and the commit the input is locked to.
- `nix flake check` evaluates the whole system, so it also reports NixOS
  errors such as a missing root file system. No output means none.
- `/home/you/example` is the folder the example ran in (see
  [Verified examples](../about/verified-examples.md)).

> [!WARNING]
> `/etc/nixos` is usually not a Git repository, so Nix sees every file in
> it. If you put it in Git, Nix sees only the files Git tracks: `git add`
> new files before you rebuild. See
> [Your first flake](../other-distro/first-flake.md#3-nix-only-sees-files-git-tracks).

## 4. Switch

```sh
sudo nixos-rebuild switch
```

- `nixos-rebuild` uses `/etc/nixos/flake.nix` when it exists, and builds
  `nixosConfigurations.<host name>` from it. There is no need for `--flake`.
- To pick the name, or use a flake elsewhere:
  `sudo nixos-rebuild switch --flake /etc/nixos#my-laptop`.
- What `switch` does, its safer variants and how to undo it:
  [Changing your system](changing-your-system.md).

> [!WARNING]
> The name comes from the **current** host name. If you also change
> `networking.hostName` in the same edit, the first switch still looks for
> the old name: pass `--flake /etc/nixos#NEW-NAME` once.

The switch itself was not run for this page: it changes the machine it runs
on. What was checked is everything before it, in the transcript above, and
how `nixos-rebuild` finds the flake, in its [manual page](%%nixos-rebuild-manpage%%)
and [source](%%nixos-rebuild-source%%).

## Updating

The system no longer uses the channel. To move to newer packages:

```sh
sudo nix flake update --flake /etc/nixos
sudo nixos-rebuild switch
```

`nix flake update` moves the lock to the latest commit of the branch in
`flake.nix`. To move to a new NixOS release, change the branch, e.g.
`nixos-%%nixos-release%%` to the next one, then run both commands. The switch
also moves `nixpkgs` in the
[registry](../concepts/flake-inputs.md#the-registry-nixpkgs-without-a-lock-file),
so `nix shell nixpkgs#…` follows the new lock. If the
update breaks something,
[roll back](changing-your-system.md#4-undo). Rolling back doesn't change
`flake.lock`: the next switch uses the updated lock again. Keeping
`/etc/nixos` in Git lets you restore the previous `flake.lock`.

## Turning off channels

Switching to a flake doesn't turn channels off. They stay, unused by the
system, but still there:

- `sudo -i nix-channel --list` still lists the channel, and
  `sudo nix-channel --update` still downloads it.
- The channel's copy of Nixpkgs stays in the store: it is a garbage collection
  root, so `nix-collect-garbage` never deletes it. It is the version from when
  you last updated the channel, not the one in `flake.lock`.
- `NIX_PATH` still includes it, after `nixpkgs=flake:nixpkgs`. That first entry
  makes `<nixpkgs>` and `nix-shell -p` use your flake's locked Nixpkgs, through
  the [registry](../concepts/flake-inputs.md#the-registry-nixpkgs-without-a-lock-file);
  NixOS sets it for systems built from a flake.

Packages don't belong to a channel: a store path depends only on how it was
built, so the flake reuses whatever it needs, and the rest goes with the old
generations when you [clean up](changing-your-system.md#cleaning-up).

To turn channels off, add this to `configuration.nix` and switch:

```nix
nix.channel.enable = false;
```

This removes the `nix-channel` command and the channel from `NIX_PATH`, but
not the channel's files. The switch says so (run by hand):

```console
$ sudo nixos-rebuild switch
warning: /nix/var/nix/profiles/per-user/root/channels exists, but channels have been disabled.
warning: /root/.nix-defexpr/channels exists, but channels have been disabled.
Due to https://github.com/NixOS/nix/issues/9574, Nix may still use these channels when NIX_PATH is unset.
Delete the above directory or directories to prevent this.
…
```

Delete them, including the links in your own home folder, then collect
garbage:

```console
$ sudo rm -rf /nix/var/nix/profiles/per-user/root/channels* /root/.nix-defexpr/channels ~/.nix-defexpr/channels*
$ sudo nix-collect-garbage
…
616 store paths deleted, 1.2 GiB freed
```

That number includes any other garbage; the channel alone was about 210 MiB
here. In a new shell, check that nothing outside the flake is left:

```console
$ echo $NIX_PATH
nixpkgs=flake:nixpkgs
$ nix-channel --list
bash: nix-channel: command not found
$ nix-instantiate --eval -E '<nixos>'
error: file 'nixos' was not found in the Nix search path (add it using $NIX_PATH or -I)
```

Packages installed by hand, outside any configuration, also live outside
the flake. `nix profile list` (and `sudo -i nix profile list` for root) shows
them, including ones installed with `nix-env`; empty output means there are
none.

## Cheat sheet

```plaintext
system channel          sudo -i nix-channel --list
host name               hostname
lock (first time)       sudo nix flake lock /etc/nixos
list configurations     nix flake show /etc/nixos
check an option         nix eval /etc/nixos#nixosConfigurations.HOST.config.OPTION
check everything        nix flake check /etc/nixos
apply                   sudo nixos-rebuild switch            (uses /etc/nixos/flake.nix)
apply another name      sudo nixos-rebuild switch --flake /etc/nixos#NAME
update packages         sudo nix flake update --flake /etc/nixos, then switch
turn off channels       nix.channel.enable = false;  switch, then delete the files it warns about
nothing outside flake?  echo $NIX_PATH  (only nixpkgs=flake:nixpkgs);  nix profile list  (empty)
```

## Next in this track

[Changing your system, and undoing it](changing-your-system.md): edit,
check, apply, roll back.
