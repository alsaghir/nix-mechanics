# Dev shells with direnv

This page assumes [Your first flake](first-flake.md).

A **dev shell** is a shell with the tools one project needs on `PATH`. The
tools come from Nixpkgs, pinned by the project's `flake.lock`, so everyone
working on the project gets the same versions. Nothing is installed for your
user: leave the shell and the tools are gone.

## 1. Add a dev shell

In a Git repository, as in [Your first flake](first-flake.md#1-create-it),
save this as `flake.nix` and `git add` it:

`examples/dev-shell/flake.nix`:

```nix
{{#include ../../examples/dev-shell/flake.nix}}
```

- `let pkgs = …; in` names the Nixpkgs package set once, so it isn't repeated.
- `devShells.x86_64-linux.default` is the default dev shell on 64-bit Linux.
- `pkgs.mkShell` builds the shell; `packages` lists the tools it puts on
  `PATH`. Here only GNU Hello, so you can see it appear and disappear. Put
  your project's tools there instead, for example `pkgs.nodejs`.

Details: [`mkShell`](%%nixpkgs-manual-mkshell%%).

## 2. Check it

`examples/dev-shell/shell.console`:

```console
{{#include ../../examples/dev-shell/shell.console}}
```

`nix flake show` lists the dev shell; its name, `nix-shell`, is the
`mkShell` default. `cat .envrc` shows the file used in
[step 4](#4-load-it-automatically-with-direnv).

## 3. Enter it with `nix develop`

These commands download the shell's tools, so they can't run in the checked
examples. They were run by hand in a fresh Git repository with only
`flake.nix` added:

```console
$ hello
bash: hello: command not found
$ nix develop
$ hello
Hello, world!
$ exit
```

- `nix develop` starts a new shell with the tools added. On the first run
  it also prints the "dirty" and `creating lock file` warnings from
  [Your first flake](first-flake.md#4-run-and-build-it).
- `exit` leaves it.
- `nix develop -c hello` runs one command in the dev shell and returns.

More: [`nix develop`](%%nix-manual-develop%%).

## 4. Load it automatically with direnv

[direnv](%%direnv%%) loads the dev shell into your **current** shell when you
`cd` into the folder, and removes it when you leave. Set it up once:

```sh
nix profile add nixpkgs#direnv
```

Then add this line at the end of `~/.bashrc` and open a new terminal:

```sh
eval "$(direnv hook bash)"
```

For zsh it is `eval "$(direnv hook zsh)"` in `~/.zshrc`; other shells:
[direnv hook](%%direnv-hook%%).

Per project, save this as `.envrc` next to `flake.nix`:

`examples/dev-shell/.envrc`:

```sh
{{#include ../../examples/dev-shell/.envrc}}
```

Run by hand in the same repository, with direnv 2.38.2 and no extra direnv
configuration. The long `export` line is shortened here:

```console
$ cd my-project
direnv: error /home/you/my-project/.envrc is blocked. Run `direnv allow` to approve its content
$ direnv allow
direnv: loading /home/you/my-project/.envrc
direnv: using flake
direnv: export +AR +AS +CC … ~PATH
$ hello
Hello, world!
$ cd ..
direnv: unloading
$ hello
bash: hello: command not found
```

- direnv runs an `.envrc` only after `direnv allow`, and asks again whenever
  the file changes. Read an `.envrc` before you allow it: it can run any
  command.
- `use flake` loads the flake's default dev shell, `devShells.SYSTEM.default`,
  like `nix develop` with no name. It reloads when
  `flake.nix` or `flake.lock` changes.
- direnv keeps the dev shell in `.direnv/`, so garbage collection doesn't
  delete it. Add `.direnv/` to `.gitignore`; commit `.envrc`.

> [!NOTE]
> [nix-direnv](%%nix-direnv%%) replaces direnv's `use flake` with a cached
> one, so entering the folder doesn't evaluate the flake again until
> `flake.nix` or `flake.lock` changes. Worth adding once you use dev shells
> daily; the `.envrc` stays the same.

## Updating the tools

The tools come from the Nixpkgs commit in `flake.lock`. To move to a newer
one, run `nix flake update` and commit `flake.lock`, as in
[Your first flake](first-flake.md#flakelock). direnv reloads on
the next prompt; in `nix develop`, `exit` and enter again.

## Cheat sheet

```plaintext
enter the dev shell      nix develop             (exit to leave)
run one command in it    nix develop -c COMMAND
install direnv           nix profile add nixpkgs#direnv
hook it (bash)           eval "$(direnv hook bash)"   (end of ~/.bashrc)
use it in a project      echo 'use flake' > .envrc && direnv allow
ignore its cache         .direnv/ in .gitignore
```

## Next in this track

[Your home with home-manager](home-manager.md): your packages, dotfiles and
program settings, described in Nix.
