# Testing Nix code

A function you wrote in Nix is code like any other: it has cases that should
give known results. Write those cases down as tests, and let `nix flake check`
run them, so a change that breaks one fails right away instead of later, in a
build or on your system.

This page starts with plain functions (`lib.runTests`, the helper Nixpkgs uses
for its own `lib`), then extends `nix flake check` to modules, static checks,
and refactor verification — all without booting a VM or switching your system.

```mermaid
flowchart LR
    FC["nix flake check"]
    FC --> F["Pure functions<br/>lib.runTests"]
    FC --> M["Modules & builders<br/>lib.evalModules + stub options + tryEval"]
    FC --> S["Static & config checks<br/>lib.fileset → nixfmt, statix, deadnix, validators"]
```

## The example

A function that greets a list of names:

`examples/testing/greet.nix`:

```nix
{{#include ../../examples/testing/greet.nix}}
```

Its tests: each one is an attribute set with `expr`, the code to test, and
`expected`, the value it must give.

`examples/testing/tests.nix`:

```nix
{{#include ../../examples/testing/tests.nix}}
```

## Step 1: run the tests

`lib.runTests tests` runs every test whose name starts with `test`, and
returns the ones that failed: their `name`, `expected` value and actual
`result`. An empty list means all passed.

`examples/testing/tests.repl`:

```console
{{#include ../../examples/testing/tests.repl}}
```

- `:lf .` loads the flake below; `outputs.lib.greet` is the function, and
  `inputs.nixpkgs.lib` is the Nixpkgs `lib`.
- `testWrong` is added only to show what a failure looks like.

## Step 2: make them a flake check

Tests you have to remember to run don't get run. A flake's `checks` output is
what `nix flake check` builds, so put the tests there:

`examples/testing/flake.nix`:

```nix
{{#include ../../examples/testing/flake.nix}}
```

- `lib = greeting;` makes the function an output, so other flakes can use
  it as `inputs.NAME.lib.greet`.
- `failures` is the list from Step 1.
- `lib.debug.throwTestFailures` does nothing if `failures` is empty.
  Otherwise it prints each failure and stops with an error.
- A check must be a derivation, so `pkgs.runCommand` makes one whose build
  only creates an empty `$out`. `builtins.seq a b` computes `a`, then gives
  `b`: the tests run whenever Nix evaluates the check.

`examples/testing/flake.console`:

```console
{{#include ../../examples/testing/flake.console}}
```

The `sed` adds a bug: no more "and" before the last name. `nix flake check`
then fails, prints each failing test with its expected and actual result, and
exits with 1.

`--no-build` only evaluates the checks. That is enough here, because the
tests run during evaluation; the checks on this site can't build. Without it,
`nix flake check` also builds each check. This was run by hand, with the bug
fixed again:

```console
$ nix flake check -L
evaluating flake...
checking flake output 'lib'...
checking flake output 'checks'...
checking derivation checks.x86_64-linux.greet...
derivation evaluated to /nix/store/7axqx0xsczjrhz23yi7q7i71zyr1r44s-greet-tests.drv
running 1 flake checks...
building '/nix/store/7axqx0xsczjrhz23yi7q7i71zyr1r44s-greet-tests.drv'...
all checks passed!

$ nix flake check
…
running 0 flake checks...
all checks passed!
```

The second run builds nothing: the check's derivation doesn't depend on the
tests, so it is already in the store. The tests still ran, during evaluation.

This site does the same for all its examples; see [How examples are
verified](../about/verified-examples.md).

## When a test fails

- Read the `FAIL` lines first: each names a test, with `Expected:` and
  `Result:`.
- Run that test in `nix repl`, as in Step 1, and look at its parts with
  [the tools from Reading errors](../reading-errors.md).
- A test whose name doesn't start with `test` never runs, and never fails.

## Beyond `lib.runTests`

[nix-unit](%%nix-unit%%) runs the same kind of test set (`expr` and
`expected`) with nicer output, and can also test that code throws an error. It
is a separate tool; start with `lib.runTests`, which needs nothing extra.

## Testing modules without a full system

A [module](../scaling/modules.md) can be tested the same way, without pulling
in all of NixOS or home-manager. Evaluate it with `lib.evalModules` and declare
a minimal **stub option** for whatever upstream option the module writes to:

`examples/testing-modules/module.nix`:

```nix
{{#include ../../examples/testing-modules/module.nix}}
```

`examples/testing-modules/flake.nix`:

```nix
{{#include ../../examples/testing-modules/flake.nix}}
```

- `stubHome` declares only `options.home.file` as an attribute set of anything,
  just enough for `module.nix` to evaluate standalone.
- `checks.x86_64-linux.module` checks three cases: disabled (no files written),
  enabled with `style = "banner"`, and an invalid enum value (`style = "fancy"`)
  that **must fail**. `builtins.toJSON` forces every attribute of `home.file`
  into the check derivation.
- The same pattern scales to larger configurations: evaluate your own host or
  user builders against small fixture directories (`tests/fixtures/`) so you
  test your module wiring without touching live host definitions.

`examples/testing-modules/flake.console`:

```console
{{#include ../../examples/testing-modules/flake.console}}
```

- `warning: unknown flake output 'homeManagerModules'` is harmless: like
  `homeConfigurations`, it is home-manager's convention rather than a built-in
  flake output name.
- Breaking `module.nix` with `sed` makes `nix flake check --no-build` fail with
  the exact mismatch between the expected and actual strings.

### Negative tests: `builtins.tryEval` and laziness

`builtins.tryEval EXPR` returns `{ success = true; value = …; }` if `EXPR`
succeeds, or `{ success = false; value = false; }` if it fails with `throw` or
`assert` (which includes module option type errors). Because Nix is lazy, you
must force the value inside `tryEval` with `lib.deepSeq` — otherwise `tryEval`
stops at an unevaluated attribute set and reports `success = true`:

`examples/testing-modules/try-eval.repl`:

```console
{{#include ../../examples/testing-modules/try-eval.repl}}
```

## Formatting, linting and external validators in `checks`

Flake checks can also run build-time tools in the sandbox:

- **`nixfmt`** checks [RFC 166 formatting](%%nixfmt%%) (`nixfmt --check`).
- **`statix`** ([statix](%%statix%%)) catches Nix anti-patterns; **`deadnix`**
  ([deadnix](%%deadnix%%)) catches unused bindings (`--no-lambda-arg` skips
  unused `final:`/`prev:` overlay arguments).
- **External config validators** work the same way: if your flake manages a
  config file for another tool (for example a window manager or JSON/TOML
  config), run that tool's validator inside `pkgs.runCommand` (such as
  `niri validate -c …` or `jq empty …`) so syntax errors fail `nix flake check`
  instead of at login.

Notice `nixSources` in `examples/testing-modules/flake.nix`:
`lib.fileset.toSource` copies only `.nix` files into the check's source tree.
In the console transcript above, creating `README.md` left `nixfmt.drvPath`
**unchanged** (`/nix/store/b18mfyk1…-nixfmt-check.drv`), so editing docs never
forces Nix to re-run formatting or lint checks.

## Proving a refactor changed nothing (`drvPath`)

Every derivation's `.drvPath` hashes its complete recipe (inputs, scripts,
flags). Before and after a refactor or formatting pass that is supposed to be a
no-op, compare the `.drvPath` of your target:

```sh
nix eval --raw .#nixosConfigurations.my-laptop.config.system.build.toplevel.drvPath
nix eval --raw '.#homeConfigurations."you@my-laptop".activationPackage.drvPath'
```

If the path is identical before and after, the built result is guaranteed
identical — no build needed. (If the flake embeds its own store source path
somewhere in the config, the hash will differ only for derivations that include
that path.)

## Cheat sheet

```plaintext
a pure test                     testNAME = { expr = …; expected = …; };
run tests (list of failures)    lib.runTests { testA = …; testB = …; }
fail with readable output       lib.debug.throwTestFailures { failures = lib.runTests …; }
tests as a flake check          checks.SYSTEM.NAME = builtins.seq (throwTestFailures …) (pkgs.runCommand "NAME" { } "touch $out");
test a module standalone        lib.evalModules { modules = [ stubOptions ./module.nix extra ]; }
assert an expression fails      assert !(builtins.tryEval (lib.deepSeq EXPR true)).success;
filter source for checks        lib.fileset.toSource { root = ./.; fileset = lib.fileset.fileFilter (f: f.hasExt "nix") ./.; }
prove a refactor is a no-op     nix eval --raw .#TARGET.drvPath   (compare before & after)
run all checks                  nix flake check
only evaluate them              nix flake check --no-build
```

## Learn more

- In the Nixpkgs manual: [`lib.debug.runTests`](%%nixpkgs-manual-run-tests%%),
  [`lib.debug.throwTestFailures`](%%nixpkgs-manual-throw-test-failures%%),
  [`lib.evalModules`](%%nixpkgs-manual-eval-modules%%), and
  [`lib.fileset`](%%nixpkgs-manual-fileset%%).
- In the Nix manual: [`nix flake check`](%%nix-manual-flake-check%%) and
  [`builtins.tryEval`](%%nix-manual-builtin-tryeval%%).
- Linting and formatting tools: [nixfmt](%%nixfmt%%), [statix](%%statix%%),
  and [deadnix](%%deadnix%%).

## Next

- [Testing NixOS in VMs](nixos-tests.md): boot real NixOS machines and test them together.
