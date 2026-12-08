# Seeing what Nix sees

Nix code is a description of a **value**. Evaluating it computes that value.
Whenever you are unsure what some Nix code means, don't guess: evaluate it and
look. This page shows the two commands that do that.

| Command | Use it to |
| --- | --- |
| `nix eval` | Get one answer from a flake, a file or an expression |
| `nix repl` | Explore interactively, step by step |

> [!NOTE]
> `nix eval` and flakes need the modern commands. If Nix says
> `experimental Nix feature 'nix-command' is disabled` (or `'flakes'`),
> [enable them](start-here.md#enable-the-modern-commands) first.

## The example

Your own setup will be a flake, so the examples look at a value through one.
In a new folder, save this as `user.nix`:

`examples/seeing/user.nix`:

```nix
{{#include ../examples/seeing/user.nix}}
```

and this as `flake.nix` next to it:

`examples/seeing/flake.nix`:

```nix
{{#include ../examples/seeing/flake.nix}}
```

A flake's `outputs` function returns an attribute set, and each attribute is
an **output**. This flake has one output, `user`, whose value is the content
of `user.nix`. Run the commands below from that folder.

## `nix eval`: one answer

`examples/seeing/flake.console`:

```console
{{#include ../examples/seeing/flake.console}}
```

- `.#user` means "the `user` output of the flake in this folder (`.`)".
  [What `.#` looks up](#what--looks-up) shows the exact rule.
- An attribute path after it selects part of the value: `user.address.city`
  means "the `city` attribute of `address` in `user`".
- `--raw` prints a string without quotes.
- `--json` prints JSON, handy with tools like `jq`.
- `nix flake check` warns about `user` because it only knows standard output
  names, such as `packages`. Evaluating it still works.
- In a Git repository, flakes only see tracked files. To evaluate an untracked
  local draft before running `git add`, prefix the path with `path:`, as in
  `nix eval path:.#user`.
- To prove a refactor or formatting pass changed no build recipe, compare
  `.drvPath` before and after; see
  [Testing Nix code](concepts/testing.md#proving-a-refactor-changed-nothing-drvpath).

`[exit 0]` is the command's exit code (0 means success). Nix doesn't print it;
it's shown here because the examples are checked against it. In a shell, see
it with `echo $?` right after the command.

For a quick look you don't need a flake. `--file` evaluates a file, and
`--expr` evaluates the expression you type:

`examples/seeing/eval.console`:

```console
{{#include ../examples/seeing/eval.console}}
```

Full reference: [`nix eval`](%%nix-manual-eval%%).

## What `.#` looks up

`.#user` worked above, but Nix doesn't read it as "the `user` output" right
away. It tries a short list of places and uses the first one that exists:

`examples/seeing/lookup.console`:

```console
{{#include ../examples/seeing/lookup.console}}
```

- The first command prints your **system**, which flakes use to pick
  outputs for your machine: `x86_64-linux` is 64-bit Intel or AMD Linux.
  Below, `SYSTEM` stands for it.
- `.#NAME` tries `packages.SYSTEM.NAME`, then `legacyPackages.SYSTEM.NAME`,
  then `NAME`. The error lists the places it tried. `.#user` worked because
  the third place exists.
- `.#.NAME` (with a dot) skips that list and means exactly `NAME`.
- `.#` (or `.`, or nothing) gives no name. Then each command uses its own
  default output, here `packages.SYSTEM.default`. This flake has none, so it
  fails.

The defaults, and what a name means, for the commands in this guide:

| Command | With no name | With `#NAME` |
| --- | --- | --- |
| `nix eval`, `nix build` | `packages.SYSTEM.default` | `packages.SYSTEM.NAME`, `legacyPackages.SYSTEM.NAME`, `NAME` |
| `nix run` | `apps.SYSTEM.default`, `packages.SYSTEM.default` | `apps.SYSTEM.NAME`, `packages.SYSTEM.NAME`, `legacyPackages.SYSTEM.NAME` |
| `nix develop` | `devShells.SYSTEM.default`, `packages.SYSTEM.default` | `devShells.SYSTEM.NAME`, `packages.SYSTEM.NAME`, `legacyPackages.SYSTEM.NAME` |
| `nixos-rebuild` | `nixosConfigurations.HOST` | `nixosConfigurations.NAME` |
| `home-manager` | `homeConfigurations."USER@HOST"`, `homeConfigurations.USER` | `homeConfigurations.NAME` |

`HOST` is the machine's host name and `USER` your user name. A package can
contain many programs; `nix run` starts `bin/` + its `meta.mainProgram`, or
else its `pname`, or else its `name` without the version. Details:
[installables](%%nix-manual-installables%%), [`nix run`](%%nix-manual-run%%),
[`nix develop`](%%nix-manual-develop%%).

## `self`: the flake itself

`outputs` is a function, and its argument holds the flake's inputs. One input
is always there: `self`, this flake's own outputs and source. Through it, one
output can use another. In a new folder:

`examples/self/flake.nix`:

```nix
{{#include ../examples/self/flake.nix}}
```

`examples/self/flake.console`:

```console
{{#include ../examples/self/flake.console}}
```

- `self.name` is the `name` output, so `greeting` is `"Hello, Ada!"`.
- `packages.x86_64-linux.default = self.greeting` gives the flake a default,
  so `nix eval .#` now has something to evaluate.
- `nix eval` accepts any value there, but `packages` is meant for packages
  (built things, see [Derivations](concepts/derivations.md)), and
  `nix flake check` says so. (The `[exit 0]` is from `tail`; `nix flake
  check` alone exits 1.)

More: [`self` and other inputs](%%nix-manual-flake-format%%).

## `nix repl`: explore step by step

`nix repl` keeps state between lines, so you can load a flake, look inside it,
define helpers and try them. This transcript is replayed in a real `nix repl`
by the [example check](about/verified-examples.md), so every output below is
exactly what Nix prints:

`examples/seeing/user.repl`:

```console
{{#include ../examples/seeing/user.repl}}
```

What it shows:

- `:lf .` (load flake) adds the flake's outputs as variables, here `user`.
  It also adds `inputs`, `outputs` and details about the flake's source.
- `user` prints `{ ... }` and `[ ... ]` for nested values: Nix is **lazy** and
  only computes what is needed. That isn't an error, the values just haven't
  been looked at yet.
- `:p` (print) evaluates everything and prints it in full.
- `:t` tells you the type of a value.
- A function prints as `«lambda ...»`. Call it to see what it returns.
- `:doc` shows documentation for a function, see [Finding what
  exists](#finding-what-exists).
- An error doesn't end the session, so fix the input and try again.

### REPL commands

```plaintext
:?              list all commands
x = <expr>      bind a variable for the rest of the session
:lf <ref>       load a flake and add its outputs as variables
:l <path>       load a file and add its attributes as variables
:a <expr>       add the attributes of a set as variables, e.g. :a pkgs
:ll             list the variables the last :l or :lf added
:r              reload the flakes and files loaded so far (after editing them)
:p <expr>       evaluate and print everything, not just the top level
:t <expr>       show the type of a value
:te             full traces on errors, on or off (see Reading errors)
:doc <expr>     show documentation of a function (built-in or Nixpkgs)
:e <expr>       open the file that defines a function or package in $EDITOR
:b <expr>       build a derivation and print its output path (no ./result)
:bl <expr>      build, and link the result as ./repl-result-out (a GC root)
:log <expr>     build log of a derivation built on this machine (not downloaded)
:u <expr>       build, then open a shell with it on PATH (legacy nix-shell)
:sh <expr>      open a shell with its build environment, like nix develop (legacy nix-shell)
:q              quit (or Ctrl+D)
Tab             complete a name, e.g. builtins.<Tab> lists every built-in
```

Full reference: [`nix repl`](%%nix-manual-repl%%).

### Finding what exists

This guide uses `nix repl` whenever you want to find out what a name is,
where it comes from and how to use it. `nix eval` stays for getting one
answer from the command line.

Functions that are part of the Nix language itself are **built-ins**. You
don't import them: they are all in the attribute set `builtins`, which is
always there. Most need the `builtins.` prefix, as in `builtins.readFile`. A
few, such as `map`, `import` and `derivation`, are also available without
it. The [list of built-ins](%%nix-manual-builtins%%) marks which.

`examples/seeing/explore.repl`:

```console
{{#include ../examples/seeing/explore.repl}}
```

- `builtins.attrNames builtins` lists every built-in; `builtins.filter`
  narrows the list down.
- `builtins ? NAME` answers whether a built-in exists.
- `readFile` exists, but only with the prefix. `map` works without it.
- `:doc` prints a function's documentation. Built-in or from Nixpkgs, this is
  the quickest way to learn what it takes and returns.

Two more that can't be shown in a transcript, because they are interactive:

- Type `builtins.` and press Tab to see every built-in; type more letters and
  Tab again to narrow it down. This works for any attribute set, such as
  `pkgs.stdenv.`
- `:e` opens the Nix file that defines a function, so you can read its
  source. It works for anything written in Nix (Nixpkgs functions, packages),
  not for built-ins, which are written in C++.

## Older guides: `nix-instantiate --eval`

Older guides use `nix-instantiate --eval user.nix`, the classic command for
`nix eval --file user.nix`. It can't read flakes, and it prints values it
hasn't computed as `<CODE>`; add `--strict` to compute everything. Full
reference: [`nix-instantiate`](%%nix-manual-instantiate%%).

### Classic and modern commands

| Classic | Modern | Use it for |
| --- | --- | --- |
| `nix-shell` | `nix develop` / `nix shell` | Project dev environment / packages on `PATH` |
| `nix-build` | `nix build` | Build a package to `./result` |
| `nix-env -iA` | `nix profile add` | Install into your user profile |
| `nix-instantiate --eval` | `nix eval` | Evaluate an expression or flake output |
| `nix-collect-garbage` | `nix store gc` | Free unused store paths |
| `nix-channel` | `nix flake` | Track and update inputs |

{{#tabs }}
{{#tab name="Ephemeral shells (nix shell / nix run)" }}

Use `nix shell` to put packages on `PATH` for a single shell or command, or
`nix run` to run a program directly without installing it:

```sh
nix shell nixpkgs#cowsay nixpkgs#lolcat --command bash -c 'cowsay Hello | lolcat'
nix run nixpkgs#jq -- --version
```

Use `nix develop` when you want the build or development environment defined by
a flake's `devShells` output.

{{#endtab }}
{{#tab name="Self-contained scripts (nix-shell shebang)" }}

The one place classic `nix-shell` still shines is a standalone, portable
script that brings its own dependencies in its header:

```sh
#!/usr/bin/env nix-shell
#! nix-shell -i bash --pure
#! nix-shell -p bash cacert curl jq
#! nix-shell -I nixpkgs=https://github.com/NixOS/nixpkgs/archive/2a601aafdc5605a5133a2ca506a34a3a73377247.tar.gz

curl -fsSL https://api.github.com/repos/NixOS/nix/releases/latest | jq -r .tag_name
```

- `-i bash` sets the interpreter for the rest of the file.
- `--pure` hides host tools so the script depends only on what it declared.
- `-p` lists the packages placed on `PATH` (`cacert` provides TLS certificates for HTTPS).
- `-I nixpkgs=...` optionally pins a Nixpkgs revision so the script stays reproducible.

{{#endtab }}
{{#endtabs }}

## Learn more

- [Evaluation](%%nix-manual-evaluation%%): how and when Nix evaluates, including
  laziness.
- [The Nix language](%%nix-manual-language%%): every part of the language,
  each part testable with the commands above.
- [`nix shell`](%%nix-manual-shell%%) and [`nix-shell`](%%nix-manual-nix-shell%%):
  ephemeral shells and portable shebang scripts.

## Next

- [Reading errors and tracing](reading-errors.md): what to do when evaluation
  fails.
