# Debugging a build

A build that fails tells you where it stopped and why. This page breaks the
[mkDerivation](mkderivation.md) example on purpose, reads the error, and then
runs the same phases by hand in a shell, where you can look around and fix
things.

## A failing build

In `src/greet.c` of the example, delete the `;` after the `printf(…)` call,
`git add` it, and build. The checks on this site can't build, so this and
everything below was run by hand (Nix also warns that the Git tree is
dirty; that line is left out here):

```console
$ nix build
this derivation will be built:
  /nix/store/maihc8h3h6gibljsak9cwcmbqwrizzwg-greet-1.0.drv
building '/nix/store/maihc8h3h6gibljsak9cwcmbqwrizzwg-greet-1.0.drv'...
error: Cannot build '/nix/store/maihc8h3h6gibljsak9cwcmbqwrizzwg-greet-1.0.drv'.
       Reason: builder failed with exit code 1.
       Output paths:
         /nix/store/djf2r2ygindyd4l4n20ck0d84al1s9zq-greet-1.0
       Last 15 log lines:
       > Running phase: unpackPhase
       > unpacking source archive /nix/store/hc19jshdgihjzhryj2fqdhlc34lp0y37-src
       > source root is src
       > Running phase: patchPhase
       > Running phase: updateAutotoolsGnuConfigScriptsPhase
       > Running phase: configurePhase
       > no configure script, doing nothing
       > Running phase: buildPhase
       > greet.c: In function 'main':
       > greet.c:4:31: error: expected ';' before 'return'
       >     4 |   printf("Hello from greet\n")
       >       |                               ^
       >       |                               ;
       >     5 |   return 0;
       >       |   ~~~~~~
       For full logs, run:
         nix log /nix/store/maihc8h3h6gibljsak9cwcmbqwrizzwg-greet-1.0.drv
```

- `Reason` is how the builder ended: the build script exited with 1.
- `Output paths` is where the result would have gone. It wasn't created.
- The lines starting with `>` are the end of the build log. The last
  `Running phase` line names the phase that failed, here `buildPhase`.
  Below it is the compiler's own error, with file and line.
- `nix log` prints the whole log, as the last line says. `nix log .#default`
  does the same; logs are kept for failed builds too.

To see the log while it is written, instead of only its end, build with
`-L` (`--print-build-logs`). Each line is then prefixed with the package
name:

```console
$ nix build -L
…
greet> Running phase: unpackPhase
greet> unpacking source archive /nix/store/hc19jshdgihjzhryj2fqdhlc34lp0y37-src
greet> source root is src
greet> Running phase: patchPhase
…
```

## Running the phases yourself

`nix develop` on a package gives you a shell with that package's build
environment: the same variables, compiler and phase functions the build
had. The example flake has no `devShells`, so `nix develop` uses
`packages.x86_64-linux.default` (see [what `.#`
looks up](../seeing-what-nix-sees.md#what--looks-up)).

Phases unpack and write files into the current folder, so start in an empty
one. Here `~/greet` is the folder with the example's `flake.nix`:

```console
$ cd $(mktemp -d)
$ nix develop ~/greet
$ echo $out
/tmp/tmp.J82EqNnk3B/outputs/out
$ runPhase unpackPhase
Running phase: unpackPhase
unpacking source archive /nix/store/hc19jshdgihjzhryj2fqdhlc34lp0y37-src
source root is src
$ pwd
/tmp/tmp.J82EqNnk3B/src
$ runPhase buildPhase
Running phase: buildPhase
greet.c: In function ‘main’:
greet.c:4:31: error: expected ‘;’ before ‘return’
    4 |   printf("Hello from greet\n")
      |                               ^
      |                               ;
    5 |   return 0;
      |   ~~~~~~
```

- `runPhase NAME` runs one phase the way the build does: your
  `buildPhase` if you wrote one, the default otherwise.
- `unpackPhase` copies the source here and enters it, so you are in `src`,
  with a copy you can edit.
- `$out` points to `outputs/out` in the folder you started in, not to the
  store. Installing here can't touch anything outside.
- A failed phase doesn't close the shell. Fix and run it again:

```console
$ sed -i 's/greet\\n")/&;/' greet.c
$ runPhase buildPhase
Running phase: buildPhase
$ ./greet
Hello from greet
$ runPhase installPhase
Running phase: installPhase
$ exit
```

`installPhase` put `greet` in `outputs/out/bin/` of the temporary folder.
The fix is only in this copy: make the same change in `~/greet/src`, then
`nix build` there. The result is again
`/nix/store/rkz6dwbr1x5bbqip6dn21azqnxyya18a-greet-1.0`, the same path as
before the break. Delete the temporary folder when done.

> [!NOTE]
> `nix develop --help` also lists `--unpack`, `--configure`, `--build`,
> `--install` and `--phase NAME`, which run a phase without an interactive
> shell. They weren't tried for this page.

## Keeping the failed build folder

`--keep-failed` (`-K`) keeps the folder the failed build ran in, instead of
deleting it:

```console
$ nix build --keep-failed
…
note: keeping build directory "/nix/var/nix/builds/nix-974132-2371145998/build"
error: Cannot build '/nix/store/maihc8h3h6gibljsak9cwcmbqwrizzwg-greet-1.0.drv'.
…
$ ls -la /nix/var/nix/builds/nix-974132-2371145998/build
total 8
drwxr-xr-x 1 nixbld1 nixbld   22 Nov 29 23:56 .
drwxr-xr-x 1 root    root     10 Nov 29 23:56 ..
-rw------- 1 nixbld1 nixbld 5529 Nov 29 23:56 env-vars
drwxr-xr-x 1 nixbld1 nixbld   14 Nov 29 23:56 src
```

On this setup (NixOS, multi-user Nix) the folder belongs to a Nix build
user, not to you. You can read the sources in it, but not `env-vars` (the
build's variables), and removing it needs
`sudo rm -rf /nix/var/nix/builds/nix-…`. So `nix develop` is usually the
better tool: same environment, your own files.

## Pausing the failed build: `breakpointHook`

Sometimes a build fails only in the sandbox, where it has no network and sees
only its own inputs, and `nix develop` can't reproduce it. Add `breakpointHook`
(Linux only) to the package, and a failed build waits instead of exiting, so
you can step into the sandbox it ran in:

```nix
nativeBuildInputs = [ pkgs.breakpointHook ];
```

With the hook added to the example's `flake.nix` and the `;` still missing,
this was run by hand:

```console
$ nix build -L
…
greet> greet.c:4:31: error: expected ';' before 'return'
…
greet> build for greet-1.0 failed in buildPhase with exit code 1
greet> To attach, run the following command:
greet>     sudo /nix/store/qxr5zqlglwn19fxw4n9g1m7vvxyjrvqk-attach/bin/attach 3582824
```

The build now waits. In a second terminal, run the command it printed:

```console
$ sudo /nix/store/qxr5zqlglwn19fxw4n9g1m7vvxyjrvqk-attach/bin/attach 3582824
bash-5.3$ pwd
/build/src
bash-5.3$ echo $out
/nix/store/ydzxjq61mp0kr4435mnqnxivxqs5caqn-greet-1.0
bash-5.3$ ls /nix/store | wc -l
76
bash-5.3$ sed -i 's/greet\\n")/&;/' greet.c
bash-5.3$ source $stdenv/setup
bash-5.3$ runPhase buildPhase
Running phase: buildPhase
@nix { "action": "setPhase", "phase": "buildPhase" }
bash-5.3$ ./greet
Hello from greet
bash-5.3$ exit
```

- You are where the build stopped, as the build saw it: in `/build/src`, with
  `$out` the real store path, and in `/nix/store` only what the build uses
  (76 entries here).
- The shell has the build's variables but not its functions; `source
  $stdenv/setup` adds `runPhase`. The `@nix` line is a message for Nix itself.
- A fix made here is only for trying things out: the build has already
  failed. Make it in your source too.
- After `exit`, the build keeps waiting. Stop it with Ctrl+C in its terminal;
  it ends with `error: interrupted by the user`.
- Adding the hook changes the package, so it is built again (its inputs are
  not). Remove the hook when done.

## Cheat sheet

```plaintext
why it failed           read the `>` lines; last "Running phase" = failed phase
whole log               nix log .#PKG   (also for failed builds)
log while building      nix build -L
build shell             cd $(mktemp -d) && nix develop FLAKE#PKG
run one phase           runPhase unpackPhase / buildPhase / installPhase
keep the build folder   nix build --keep-failed   (root-owned; sudo to delete)
pause a failed build    nativeBuildInputs = [ pkgs.breakpointHook ];  then run the printed sudo …/attach ID
inside: phase functions source $stdenv/setup
end the paused build    Ctrl+C in the build's terminal
```

## Learn more

- [`nix log`](%%nix-manual-log%%), [`nix build`](%%nix-manual-build%%)
  (`-L`), [`nix develop`](%%nix-manual-develop%%).
- [`keep-failed`](%%nix-manual-keep-failed%%): every `nix.conf` setting can
  also be given as a `--` option.
- [Phases](%%nixpkgs-manual-stdenv-phases%%) and
  [`setup.sh`](%%nixpkgs-source-setup-sh%%), which defines `runPhase`.
- [`breakpointHook`](%%nixpkgs-manual-breakpoint-hook%%).

## Next

- [Changing a package](overrides.md): adjust a Nixpkgs package with
  `override` and `overrideAttrs` instead of writing your own.
