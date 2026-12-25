# Reading Nix code

Nix code is one expression that computes a value. There are no statements and
nothing to run from top to bottom, so to read a file you ask: what value is
this, and where does each name come from? This page covers the syntax you need
to answer that in the rest of this guide.

Try every line yourself in
[`nix repl`](seeing-what-nix-sees.md#nix-repl-explore-step-by-step).

> [!NOTE]
> `name = value` on its own line works only in `nix repl`. In a file, names
> come from [`let`](#names-let-and-inherit), attribute sets and function
> arguments.

## Values

`examples/language/values.repl`:

```console
{{#include ../examples/language/values.repl}}
```

- `{ name = "Ada"; }` is an **attribute set**: names with values. Every
  attribute ends with `;`, including the last one.
- `address.city = …` is short for a set inside a set.
- `.` selects an attribute, `or` gives a value to use when it is missing, and
  `?` asks whether it exists.
- `//` returns a new set where the right side wins. It isn't recursive: the
  whole `a` was replaced, so `y` is gone.
- A **list** has spaces between its elements, no commas. `++` joins two lists.
- `${…}` puts the value of an expression into a string. Numbers need
  `toString` first.
- `if` is an expression too, so it always has a value and always needs
  `else`.

Nothing is ever changed in place: `user // { … }` left `user` as it was.

### Multi-line strings

Scripts inside Nix code are usually written between two pairs of single
quotes:

`examples/language/script.nix`:

```nix
{{#include ../examples/language/script.nix}}
```

Its value is:

`examples/language/script.expected.nix`:

```nix
{{#include ../examples/language/script.expected.nix}}
```

- The indentation shared by all lines is removed; the extra two spaces on the
  second line stay.
- `${name}` is filled in by Nix. `''${HOME}` is how you write a literal
  `${HOME}`, here for the shell to fill in later. `$HOME` without braces needs
  no escaping.

## Functions

`examples/language/greet.nix`:

```nix
{{#include ../examples/language/greet.nix}}
```

`examples/language/functions.repl`:

```console
{{#include ../examples/language/functions.repl}}
```

- `x: x * 2` is a function: the argument, a colon, the result. Calling it is
  just a space: `double 4`.
- Calling comes before any operator, so `double 4 + 1` is `(double 4) + 1`.
- Inside a list, a space separates elements. `[ double 4 ]` holds a function
  and a number; put a call in parentheses: `[ (double 4) ]`.
- Every function takes **one** argument. `a: b: a + b` is a function that
  returns a function, so `add 10` is itself a function, ready for `map`.
- `import ./greet.nix` evaluates that file and returns its value, here a
  function. That is how Nix code is split into files.
- `{ name, punctuation ? "!" }:` takes one attribute set and names the
  attributes it wants. `?` gives a default. A missing or unknown attribute is
  an error.
- `...` accepts unknown attributes, and `@args` names the whole set.
- `builtins.functionArgs` lists the attributes a function wants; `true` means
  it has a default.

## Names: `let` and `inherit`

`examples/language/names.repl`:

```console
{{#include ../examples/language/names.repl}}
```

- `let … in …` defines names for the expression after `in`. Their order
  doesn't matter: `b` uses `a`, which is defined after it.
- `rec { … }` lets a set's attributes refer to each other. Prefer `let`: in a
  `rec` set, `a = a;` refers to itself and is
  [infinite recursion](concepts/infinite-recursion.md).
- Nix is **lazy**: a value is computed only when something needs it, so the
  `throw` in `unused` never happens.
- `inherit name;` is short for `name = name;` with the `name` from outside the
  set. `inherit (tools) git;` is short for `git = tools.git;`, and also works
  inside `let`.
- `with tools;` makes every attribute of `tools` available as a name.

### Why `with` is best kept small

`with` hides where a name comes from, from you and from your editor. The last
line of the transcript shows a second problem: names from `let` or function
arguments win over `with`, without a warning, so `git` isn't `tools.git`.

A short list, such as `with pkgs; [ git jq ]`, is easy to follow. For a whole
file, use `inherit (pkgs) git jq;` or write `pkgs.git`.

## Putting it together

This is the complete flake from [Dev shells](other-distro/dev-shells.md):

`examples/dev-shell/flake.nix`:

```nix
{{#include ../examples/dev-shell/flake.nix}}
```

- The file is one attribute set with three attributes: `description`,
  `inputs` and `outputs`.
- `outputs` is a function. It takes `nixpkgs` from the set it is given and
  ignores the rest (`...`).
- `let` names the packages for one system `pkgs`.
- The result is a set, written with the dotted short form.
- `pkgs.mkShell { … }` calls a function with one argument, an attribute set.

## Cheat sheet

```plaintext
{ a = 1; b.c = 2; }        attribute set (; after every attribute)
s.a    s.a or 0    s ? a   select, select with default, exists?
s // t                     merge, right side wins, not recursive
[ 1 (f 2) ]    l ++ m      list (calls in parentheses), join
"a ${x}"    '' … ''        string, multi-line string
"\${x}"    '' ''${x} ''    literal ${x} in each of them
x: …    a: b: …            function, function with two arguments
{ a, b ? 1, ... }@args: …  function taking an attribute set
f x                        call
let a = 1; in …            local names
inherit a;                 a = a;  (from outside the set)
inherit (s) a;             a = s.a;
import ./file.nix          value of another file
# …    /* … */             comments
```

## Learn more

- [Language syntax](%%nix-manual-syntax%%) and
  [operators](%%nix-manual-operators%%): the full reference.
- [Nix language basics](%%nix-dev-language%%): a longer tutorial on nix.dev.
- [Noogle](%%noogle%%): search built-in and Nixpkgs `lib` functions.

## Next

- [Reading errors and tracing](reading-errors.md): what to do when evaluation
  fails.
