# Reading errors and tracing

A Nix error is evidence, not noise: it says **what** failed, **where**, and
**how evaluation got there**. This page shows how to read it, how to get more
of it, and how to look inside a failing evaluation instead of guessing.

The commands are the ones from [Seeing what Nix sees](seeing-what-nix-sees.md).

## Reading an error

This file greets two users, but only one exists:

`examples/errors/greet-all.nix`:

```nix
{{#include ../examples/errors/greet-all.nix}}
```

`nix eval --file greet-all.nix` fails, and its error output contains these
lines, in this order:

`examples/errors/greet-all.expected-error`:

```plaintext
{{#include ../examples/errors/greet-all.expected-error}}
```

Read it from the **bottom up**:

1. The last `error:` line is **what** went wrong: `attribute 'bob' missing`.
2. The `at <file>:<line>:<column>:` line under it, with the code and a `^`,
   is **where**. (Not shown above: it contains your file's path.)
3. Each `…` line above it is a step of **how** Nix got there, from the
   outermost (the file) to the innermost.

## The full trace: `--show-trace`

By default Nix shows only some of the steps. Add `--show-trace` to see all of
them:

```sh
nix eval --show-trace --file greet-all.nix
```

Now the output also names the functions that were called, `greetAll` and
`greet`, which is usually what you need to find the line to fix:

`examples/errors/greet-all.expected-trace`:

```plaintext
{{#include ../examples/errors/greet-all.expected-trace}}
```

When Nix leaves steps out, it says so:
`(stack trace truncated; use '--show-trace' to show the full, detailed trace)`.
In `nix repl`, use `:te` to switch full traces on or off.

Full reference: [`show-trace`](%%nix-manual-show-trace%%).

## Errors in a flake

Your own code will usually be in a flake. Put this `flake.nix` next to
`greet-all.nix`; its `greetings` output is the failing value:

`examples/errors/flake.nix`:

```nix
{{#include ../examples/errors/flake.nix}}
```

`examples/errors/flake.console`:

```console
{{#include ../examples/errors/flake.console}}
```

The error reads the same way, with two differences:

- The paths are in `/nix/store/…-source/`, not your folder. Nix evaluates a
  flake from a copy of it in the store. The file name and the
  `<line>:<column>` are the same as in your folder, so fix the error there; the
  store copy is read-only.
- The first `…` step is the line in `flake.nix` that leads to the file.

The hash in the path depends on the folder's content, so yours differs.

## Errors that don't stop evaluation

Nix is lazy: a value that fails is only a problem when something uses it.
Here one list element throws an error, yet most things still work:

`examples/errors/lazy-errors.repl`:

```console
{{#include ../examples/errors/lazy-errors.repl}}
```

- `builtins.length` and `builtins.elemAt greetings 0` succeed because they
  never look at the failing element.
- Printing the list shows `«error: ...»` in place of the element instead of
  failing, even with `:p`.
- `builtins.deepSeq` evaluates everything, so the error surfaces.

> [!WARNING]
> `nix eval` prints values the same way: an error inside the result shows as
> `«error: ...»` and the command still **succeeds** (exit code 0). Don't
> rely on "no error message" to mean "no error". `nix eval --json` fails
> instead, because it must evaluate everything.

`examples/errors/exit-codes.console`:

```console
{{#include ../examples/errors/exit-codes.console}}
```

## Printing values while evaluating: `builtins.trace`

`builtins.trace message value` prints `trace: message` and returns `value`
unchanged, so you can wrap any expression with it:

`examples/errors/trace.repl`:

```console
{{#include ../examples/errors/trace.repl}}
```

- A trace only prints when its value is **used**: defining `x` printed
  nothing, and the second `x` printed nothing because the value was already
  computed.
- Nested values print as `«thunk»` (not computed yet). Wrap it in
  `builtins.deepSeq value (...)` to compute everything first.

Full reference: [`builtins.trace`](%%nix-manual-builtin-trace%%),
[`builtins.deepSeq`](%%nix-manual-builtin-deepseq%%).

## Shorter traces: `lib.debug`

Nixpkgs' `lib` wraps `builtins.trace` in a few helpers that save typing. The
same functions are also at the top of `lib` (`lib.traceVal`, …). This example
flake only exposes `lib`:

`examples/lib-debug/flake.nix`:

```nix
{{#include ../examples/lib-debug/flake.nix}}
```

`examples/lib-debug/lib-debug.repl`:

```console
{{#include ../examples/lib-debug/lib-debug.repl}}
```

- `traceVal value` prints the value and returns it: wrap any expression without
  writing it twice.
- `traceValSeq value` does the same, but computes the whole value first, so
  there is no `«thunk»`. The REPL then shortens its own output to
  `{ ... }`; the trace line has everything.
- `traceSeqN depth value result` computes `depth` levels and prints `{…}`
  below them. Use it on large values, like a package or a NixOS configuration,
  where computing everything would print pages.
- `traceIf condition message value` prints only when the condition is true.

Full reference: [`lib.debug`](%%nixpkgs-manual-lib-debug%%).

## Writing your own error messages

When your code knows a value is wrong, say so. `throw` fails with your
message; `assert` fails when a condition is false:

`examples/errors/own-errors.repl`:

```console
{{#include ../examples/errors/own-errors.repl}}
```

A plain `assert` only shows the condition, rewritten into internal names
like `__lessThan`. Use `assert condition || throw "message";` to get a readable
message instead.

Full reference: [`throw`](%%nix-manual-builtin-throw%%).

## Stopping inside the error: `--debugger`

With `--debugger`, Nix stops where the error happens and opens a REPL **in
that place**, so you can look at the variables the failing code saw:

`examples/errors/debugger.repl`:

```console
{{#include ../examples/errors/debugger.repl}}
```

- `:env` lists the variables in scope, innermost first: `user` (the function
  argument), then the REPL's own variables, then the built-ins.
- Typing `user` shows the value that was passed: it has `nickname`, not
  `name`. That is the bug.
- `:bt` shows the same steps as the trace, numbered. The `Fake frame for
  debugging purposes` entry is internal; ignore it.
- `:c` continues, which ends the evaluation with the original error.
- `builtins.break value` stops there even without an error, like a
  breakpoint, and `:c` continues with `value`.

The same works for flakes and files: `nix eval --debugger .#greetings` (with
the flake from [Errors in a flake](#errors-in-a-flake)) or
`nix eval --debugger --file greet-all.nix`.

### Debugger commands

```plaintext
:env            show the variables in scope
:bt             show the trace, numbered
:st <n>         go to step <n> of the trace
:c              continue (until the end, the next error, or builtins.break)
:s              go one step
:q              quit
```

Full reference: [`builtins.break`](%%nix-manual-builtin-break%%), and
`--debugger` under the common evaluation options in
[`nix eval`](%%nix-manual-eval%%).

## Cheat sheet

```plaintext
read an error       bottom error: line = what, at ... = where, … lines = how
full trace          --show-trace  (nix repl: :te)
force everything    builtins.deepSeq value result  (or nix eval --json)
print a value       builtins.trace value result
print and return it lib.debug.traceVal value  (all of it: traceValSeq)
print N levels deep lib.debug.traceSeqN N value result
print only if       lib.debug.traceIf cond "message" value
fail with a message throw "..."   /   assert cond || throw "...";
stop and look       --debugger, then :env, :bt, :c
breakpoint          builtins.break value  (with --debugger)
```

## Next

That completes the foundations. From here, pick the track for your setup:

- [NixOS](nixos/index.md): your whole system is configured with Nix (path A or C
  in [Start here](start-here.md#pick-your-path)).
- [Nix on another distro / WSL](other-distro/index.md): Nix next to your existing
  system (path B).
