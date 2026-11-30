# Testing Nix code

A function you wrote in Nix is code like any other: it has cases that should
give known results. Write those cases down as tests, and let `nix flake check`
run them, so a change that breaks one fails right away instead of later, in a
build or on your system.

This page tests a plain function with `lib.runTests`, the test function
Nixpkgs uses for its own `lib`.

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

## Cheat sheet

```plaintext
a test                          testNAME = { expr = …; expected = …; };
run tests (list of failures)    lib.runTests { testA = …; testB = …; }
fail with readable output       lib.debug.throwTestFailures { failures = lib.runTests …; }
tests as a flake check          checks.SYSTEM.NAME = builtins.seq (throwTestFailures …) (pkgs.runCommand "NAME" { } "touch $out");
run all checks                  nix flake check
only evaluate them              nix flake check --no-build
```

## Learn more

- In the Nixpkgs manual: [`lib.debug.runTests`](%%nixpkgs-manual-run-tests%%)
  and [`lib.debug.throwTestFailures`](%%nixpkgs-manual-throw-test-failures%%).
- In the Nix manual: [`nix flake check`](%%nix-manual-flake-check%%).

## Next

- [Testing NixOS in VMs](nixos-tests.md): boot real NixOS machines and test them together.
