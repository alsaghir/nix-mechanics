# Testing NixOS in VMs

[Testing Nix code](testing.md) checks values. Some things only show up on a
running system: does the service start, does it listen on its port, can another
machine reach it? A NixOS test answers that. It boots real NixOS systems in
virtual machines (VMs), runs a script against them, and fails the build if the
script fails.

## The example

A web server and a client. Each entry in `nodes` is an ordinary NixOS
configuration, written like the `configuration.nix` of
[your system](../nixos/system-as-a-flake.md). `testScript` is
Python that drives the machines once they run:

`examples/nixos-test/web.nix`:

```nix
{{#include ../../examples/nixos-test/web.nix}}
```

- `server` and `client` are both machine names and Python variables. Inside the
  test network they are also hostnames, so the client reaches
  `http://server/`.
- `start_all()` boots every machine; `wait_for_unit` and `wait_for_open_port`
  wait until the server is ready.
- `wait_until_succeeds` runs a shell command on a machine every second until it
  succeeds, and returns its output (it gives up after 15 minutes). The client
  needs it: a booted machine may still be setting up its network, and a single
  `curl` then fails with "couldn't connect", now and then.
- `succeed` runs a command once, and fails the test if the command fails; use
  it when nothing can still be starting.

`pkgs.testers.runNixOSTest` turns this file into a derivation, which the flake
exposes as a check:

`examples/nixos-test/flake.nix`:

```nix
{{#include ../../examples/nixos-test/flake.nix}}
```

## Step 1: evaluate it

The check is a derivation that also carries the machines' configurations, so
you can inspect them before booting anything:

`examples/nixos-test/flake.console`:

```console
{{#include ../../examples/nixos-test/flake.console}}
```

- `nodes.NAME` is the full evaluated NixOS configuration of that machine; any
  option can be read, including ones you didn't set, like `hostName`.
- `requiredSystemFeatures` says the build needs `kvm` and `nixos-test`: Nix
  runs it only on a machine that offers both (next section).
- `nix flake check --no-build` evaluates both machines without booting them, so
  a wrong option name fails here, in seconds.

## What the builder needs

The VMs run under QEMU, which needs hardware virtualisation, `/dev/kvm`, to be
fast. Nix adds `kvm` to its
[`system-features`](%%nix-manual-system-features%%) on Linux when `/dev/kvm`
is accessible, and always includes `nixos-test`. Check yours:

```console
$ nix config show system-features
benchmark big-parallel kvm nixos-test
```

Without `kvm` in that list (for example in a VM or WSL without nested
virtualisation), Nix refuses to build the test. This was run by hand, on a
small derivation that needs the same two features, with `system-features` set
to `benchmark` only:

```console
error: Cannot build '/nix/store/…-needs-kvm.drv'.
       Reason: missing system features
       Required features: {kvm, nixos-test}
       Available features: {benchmark}
```

## Step 2: run it

The checks on this site can't boot VMs, so this was run by hand:

```console
$ nix build -L .#checks.x86_64-linux.web
…
vm-test-run-web> start all VMs
vm-test-run-web> server: waiting for unit nginx.service
vm-test-run-web> server: waiting for the VM to finish booting
…
vm-test-run-web> server: (finished: waiting for unit nginx.service, in 13.87 seconds)
vm-test-run-web> server: waiting for TCP port 80 on localhost
…
vm-test-run-web> client: waiting for success: curl --fail --silent http://server/
…
vm-test-run-web> (finished: run the VM test script, in 14.32 seconds)
vm-test-run-web> test script finished in 14.55s
```

`-L` prints the build log as it runs; without it you see only a progress line.
The first run took about five minutes, mostly downloading and building the two
systems; the script itself took 15 seconds. `nix flake check` runs it too, with
the other checks.

A passing test is a derivation in the store like any other, so running it again
builds nothing. Change the test or anything a machine uses, and it runs again;
to rerun it unchanged, for example to see whether it fails only sometimes, add
`--rebuild`.

## When it fails

Change the assertion to expect `"Hello from the client"` and build again (by
hand):

```console
$ nix build -L .#checks.x86_64-linux.web
…
vm-test-run-web> Traceback (most recent call last):
…
vm-test-run-web>   File "<string>", line 5, in <module>
vm-test-run-web> AssertionError: Hello from the server
error: Cannot build '/nix/store/sccygrib…-vm-test-run-web.drv'.
…
       For full logs, run:
         nix log /nix/store/sccygrib…-vm-test-run-web.drv
```

- `line 5` counts lines of `testScript`, not of the file: the `assert` is the
  fifth line of the script.
- `AssertionError: Hello from the server` shows what the page really was,
  because the assertion passes `page` as its message.
- A failed build is not stored, so the next build runs the test again.

## Step 3: explore interactively

To try commands before writing them into `testScript`, start the test driver
by hand. It opens a Python prompt with the same `server`, `client` and
`start_all` the script uses (run by hand):

```console
$ nix run .#checks.x86_64-linux.web.driverInteractive
…
>>> server.start()
>>> server.wait_for_unit("nginx.service")
>>> print(server.succeed("curl --silent localhost"))
Hello from the server
>>> server.shutdown()
```

- `start()` boots one machine. `test_script()` runs the whole `testScript` and
  returns to the prompt, with the machines still running to inspect.
- Each machine's disk lives in `$XDG_RUNTIME_DIR/vm-state-NAME` (or the temp
  folder). It is wiped at the next start unless you pass `--keep-machine-state`;
  delete those folders when you are done.

## Cheat sheet

```plaintext
a test                         pkgs.testers.runNixOSTest { name; nodes.NAME = { … }; testScript = ''…''; }
as a flake check               checks.SYSTEM.NAME = pkgs.testers.runNixOSTest ./test.nix;
inspect a machine's config     nix eval .#checks.SYSTEM.NAME.nodes.MACHINE.OPTION
evaluate without booting       nix flake check --no-build
run it, with the log           nix build -L .#checks.SYSTEM.NAME
can this machine run it?       nix config show system-features   (needs kvm, nixos-test)
explore interactively          nix run .#checks.SYSTEM.NAME.driverInteractive
boot all / one machine         start_all() / MACHINE.start()
wait for a service / port      MACHINE.wait_for_unit("x.service") / MACHINE.wait_for_open_port(80)
run once, fail if it fails     output = MACHINE.succeed("command")
retry until it succeeds        output = MACHINE.wait_until_succeeds("command")
rerun a passing test           nix build --rebuild -L .#checks.SYSTEM.NAME
```

## Learn more

- In the NixOS manual: [NixOS tests](%%nixos-manual-tests%%),
  [writing them](%%nixos-manual-writing-tests%%), the
  [machine methods](%%nixos-manual-test-machine-objects%%), and
  [running them interactively](%%nixos-manual-tests-interactive%%).
- In the Nix manual: [`system-features`](%%nix-manual-system-features%%).

## Next

- [Writing modules](../scaling/modules.md): declare your own options, merge rules and assertions.
