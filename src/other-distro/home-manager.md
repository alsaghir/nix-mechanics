# Your home with home-manager

Your home folder holds more than files you made: packages you installed for
yourself, and the settings of your programs, such as `~/.config/git/config`.
home-manager describes all of that in Nix: which packages, which settings,
which files. `home-manager switch` makes your home match, and every switch is
a generation you can go back to.

home-manager is not part of Nix. It is a separate project
([nix-community/home-manager](%%hm-repo%%)) that you add to your flake as an
input. It uses the same module system as NixOS: options you set, merged into
`config`.

## The example

`examples/home-manager/flake.nix`:

```nix
{{#include ../../examples/home-manager/flake.nix}}
```

- `home-manager` is a second input, next to `nixpkgs`. It has a `nixpkgs`
  input of its own; `inputs.nixpkgs.follows = "nixpkgs"` makes it use yours
  instead, so `flake.lock` pins one Nixpkgs, not two.
- `homeConfigurations.NAME` is the output the `home-manager` command looks
  for: `homeConfigurations."USER@HOST"` first, then
  `homeConfigurations.USER` (see [What `.#` looks
  up](../seeing-what-nix-sees.md#what--looks-up)). Name it after your user
  name and `home-manager switch` finds it without `#NAME`.
- `homeManagerConfiguration` does for a home what `nixosSystem` does for a
  system: it merges the `modules` into `config`.

`examples/home-manager/home.nix`:

```nix
{{#include ../../examples/home-manager/home.nix}}
```

- `home.username` and `home.homeDirectory` must be your own.
- `home.stateVersion` is the home-manager release you started with. Some
  defaults depend on it, so it stays when you update; [change it only after
  reading the release notes](%%hm-manual-state-version%%).
- `home.packages` are packages for your user. `programs.git` is a program
  set up through options: home-manager writes its config file from them.
  `home.file` is any file in your home.

## Step 1: evaluate

`examples/home-manager/flake.console`:

```console
{{#include ../../examples/home-manager/flake.console}}
```

- `nix flake show` says `unknown`: `homeConfigurations` is home-manager's
  convention, Nix itself doesn't know it.
- The warning: home-manager compares its release with the one of Nixpkgs.
  Use home-manager `master` with `nixos-unstable`, and the branch
  `release-YY.MM` with `nixos-YY.MM`. This example does; the warning shows
  because home-manager's `master` still had the previous version number when
  the site was checked. It goes away once home-manager updates it and you
  run `nix flake update`.
- Your packages are `hello`; the options added the rest, such as `git` from
  `programs.git` and the `home-manager` command.
- `programs.git.settings` became the text of `~/.config/git/config`.

## Where it comes from

In `nix repl`, from the folder with the example:

`examples/home-manager/explore.repl`:

```console
{{#include ../../examples/home-manager/explore.repl}}
```

- `config` and `options` are the same as for a [NixOS
  system](../nixos/system-as-a-flake.md): the merged values, and the
  options with their documentation. All options are also listed in the
  [home-manager options](%%hm-options%%).
- `activationPackage` is what `home-manager switch` builds and then runs: a
  script that links your files and installs your packages.

## Step 2: switch

Set `home.username` and `home.homeDirectory` to yours first. The checks on
this site can't switch a home, so this was run by hand. It starts with a
`~/.config/greeting` you made yourself, to show what home-manager does with
files it didn't make:

```console
$ echo mine > ~/.config/greeting
$ nix run home-manager -- switch --flake .
…
Existing file '/home/you/.config/greeting' would be clobbered
$ nix run home-manager -- switch -b backup --flake .
…
Existing file '/home/you/.config/greeting' is in the way of '/nix/store/05rp7bqabgc2ap99hph9q7zgmfzkifnv-home-manager-files/.config/greeting', will be moved to '/home/you/.config/greeting.backup'
…
$ cat ~/.config/greeting ~/.config/greeting.backup
Hello from home-manager
mine
$ ls -l ~/.config/greeting
lrwxrwxrwx … /home/you/.config/greeting -> /nix/store/05rp7bqabgc2ap99hph9q7zgmfzkifnv-home-manager-files/.config/greeting
$ which hello home-manager
/home/you/.nix-profile/bin/hello
/home/you/.nix-profile/bin/home-manager
$ git config user.name
Your Name
```

- The first time, `home-manager` isn't installed yet. `nix run
  home-manager` runs it from the [flake
  registry](../concepts/flake-inputs.md#the-registry-nixpkgs-without-a-lock-file),
  which maps `home-manager`
  to `github:nix-community/home-manager`. From then on,
  `programs.home-manager.enable` keeps it on your `PATH`.
- home-manager doesn't overwrite a file it didn't make. `-b backup` moves it
  aside with that extension. See [file
  collisions](%%hm-manual-collisions%%) for the other ways.
- Your files are links into the store, so they are read-only: change
  `home.nix` and switch, not the file.
- The packages go into your user profile, `~/.nix-profile`, as one entry
  `home-manager-path` in `nix profile list`.

## Change and undo

After changing the greeting in `home.nix` to `Hello again`:

```console
$ home-manager switch --flake .
…
$ cat ~/.config/greeting
Hello again
$ home-manager generations
2026-11-30 01:02 : id 2 -> /nix/store/09c8dj40qkl1zv93y21rdd26m7ccnpsw-home-manager-generation (current)
2026-11-30 01:02 : id 1 -> /nix/store/jyyw0hck3hsd28yc8kc81jjp3apnmirb-home-manager-generation
$ home-manager switch --rollback
switching profile from version 2 to 1
…
$ cat ~/.config/greeting
Hello from home-manager
```

- The generations are a profile, `~/.local/state/nix/profiles/home-manager`,
  working like the [system's generations](../nixos/changing-your-system.md#generations-how-undo-works).
- `--rollback` goes back to the previous generation; `home.nix` stays as it
  is. Fix it before your next switch.
- `home-manager uninstall` removes the files and packages home-manager put
  there, and leaves `home.nix` alone.

## On another distro or WSL

Programs from Nix live outside the folders your distribution looks in. One
option in `home.nix` connects the two:

```nix
targets.genericLinux.enable = true;
```

- It adds your profile's `share` folder to `XDG_DATA_DIRS`, next to
  `/usr/share`, so your desktop finds the launchers and icons of programs
  installed by home-manager.
- It loads Nix and home-manager's session variables in the shells home-manager
  manages (`programs.bash.enable`, `programs.zsh.enable`).
- It checks the graphics drivers. Programs from Nix can't use your
  distribution's, so if a switch prints a `sudo …/non-nixos-gpu-setup` command,
  run it. See [GPU on non-NixOS systems](%%hm-manual-gpu%%).

Leave it out on NixOS, which already does all of this.

## On NixOS

The steps above work on NixOS too. Or you make home-manager part of the
system: one `nixos-rebuild switch` then applies the system and your home.
Your [system flake](../nixos/system-as-a-flake.md), with `home.nix` next to
`configuration.nix`:

```nix
{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    { nixpkgs, home-manager, ... }:
    {
      nixosConfigurations.my-laptop = nixpkgs.lib.nixosSystem {
        modules = [
          ./configuration.nix
          home-manager.nixosModules.home-manager
          {
            home-manager.useGlobalPkgs = true;
            home-manager.useUserPackages = true;
            home-manager.users.you = ./home.nix;
          }
        ];
      };
    };
}
```

- `home-manager.nixosModules.home-manager` adds the `home-manager.*`
  options to your system.
- `home-manager.users.you` is the same `home.nix`, for user `you`.
- `useGlobalPkgs` uses the system's Nixpkgs, with its
  [overlays](../concepts/overlays.md), instead of a second one.
- `useUserPackages` installs your packages to
  `/etc/profiles/per-user/you` instead of `~/.nix-profile`.

Run by hand. `nixos-rebuild test` activates the new system without adding a
generation, so a reboot brings back the old one:

```console
$ sudo nixos-rebuild test --flake /etc/nixos#my-laptop
…
the following new units were started: home-manager-you.service, …
$ cat ~/.config/greeting
Hello from home-manager
$ which hello
/etc/profiles/per-user/you/bin/hello
```

- A systemd service per user, `home-manager-USER.service`, activates the
  home when the system is activated.
- Your home is now part of the system's generations; there is no separate
  `home-manager switch`.
- Going back to a system without home-manager doesn't remove the files it
  linked. `nix run home-manager -- uninstall` does.

## Which one

```plaintext
another distro, WSL, macOS; no sudo needed    standalone: home-manager switch
NixOS, one command for system and home        NixOS module: nixos-rebuild switch
```

## Cheat sheet

```plaintext
first switch                 nix run home-manager -- switch --flake .
apply changes                home-manager switch --flake .
a file is in the way         home-manager switch -b backup --flake .
check before switching       nix eval .#homeConfigurations.USER.config.OPTION
list / undo                  home-manager generations / home-manager switch --rollback
remove home-manager          home-manager uninstall
on another distro            targets.genericLinux.enable = true;
on NixOS                     home-manager.users.USER = ./home.nix;   (module)
```

## Learn more

- The home-manager manual: [standalone with
  flakes](%%hm-manual-standalone%%), [as a NixOS
  module](%%hm-manual-nixos-module%%), [rollbacks](%%hm-manual-rollbacks%%).
- [All home-manager options](%%hm-options%%).
- [Flake inputs and `follows`](%%nix-manual-flake-inputs%%) in the Nix
  manual.

## Next in this track

Back to the [track overview](index.md).
