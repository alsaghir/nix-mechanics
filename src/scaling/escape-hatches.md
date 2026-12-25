# Escape hatches

This page assumes [Writing modules](modules.md) and [Your home with
home-manager](../other-distro/home-manager.md).

Nix configurations work best when Nix owns the entire file and stores it
read-only in `/nix/store`. Real machines always have places where that model
meets mutable state: a GUI settings panel that edits its own config file, a
local cluster that generates a certificate at runtime, a downloaded prebuilt
binary, or an OS-owned `~/.bashrc` on WSL or corporate Linux.

Each escape hatch keeps the boundary explicit so Nix still manages the wiring
without breaking the tool on the other side.

## 1. Writable configs in Git (`mkOutOfStoreSymlink`)

By default, Home Manager builds config files into `/nix/store` and symlinks
`~/.config/<app>` to that read-only store path. Any app that edits its own
config at runtime — a desktop settings GUI, a window manager, or an editor
plugin lockfile — fails with a read-only error or loses changes on the next
switch.

```mermaid
flowchart LR
    subgraph S["Store symlink (read-only)"]
        S1["~/.config/app"] --> S2["/nix/store/...-app.conf<br/>(immutable)"]
    end
    subgraph O["Out-of-store symlink (writable)"]
        O1["~/.config/app"] --> O2["/nix/store/...-hm_app<br/>(symlink wrapper)"]
        O2 --> O3["~/src/my-config/config/app<br/>(writable + Git-tracked)"]
    end
```

When Nix evaluates a flake, it copies tracked files into `/nix/store/…-source`
first, and pure evaluation has no `PWD` or `HOME`. A flake therefore **cannot
auto-detect** where your Git working tree lives on disk. You declare that path
explicitly as an option, and link `~/.config/<path>` straight into your clone
with `config.lib.file.mkOutOfStoreSymlink`.

`examples/escape-hatches/writable.nix`:

```nix
{{#include ../../examples/escape-hatches/writable.nix}}
```

- **`checkout` is nullable (`default = null`):** a server or CI build may have
  no local clone at all. Leaving `writableConfigs` empty on that machine keeps
  evaluation working.
- **Fail loudly if misused:** `lib.throwIf (cfg.checkout == null)` inside the
  `mkOutOfStoreSymlink` argument fails evaluation as soon as `writableConfigs`
  is non-empty without a `checkout` path.
- **Edits show up in `git diff`:** because the link resolves straight to your
  working tree, changes made from a GUI or editor immediately appear in
  `git diff` for you to commit or revert.

### Providing defaults without locking `~/.config` (`etc/xdg`)

Some apps store user state or GUI preferences in `~/.config/<file>` and fail if
that file is a read-only symlink, even when you only wanted to set one default.
Instead of managing `~/.config/<file>` directly, drop a package into
`home.packages` with `pkgs.writeTextDir "etc/xdg/<file>"`:

- NixOS puts your profile's `etc/xdg` directory on `XDG_CONFIG_DIRS`. On another
  distro nothing does, so the file is installed but never read until you add:

  ```nix
  xdg.systemDirs.config = [ "${config.home.profileDirectory}/etc/xdg" "/etc/xdg" ];
  ```

- Under the XDG Base Directory specification, apps read `~/.config/<file>`
  first and fall back to `XDG_CONFIG_DIRS` for defaults.
- In `writable.nix` above, `etc/xdg/ktrashrc` supplies `UseSizeLimit = false`
  as a fallback while leaving `~/.config/ktrashrc` absent or writable for the
  app itself.

## 2. Layered immutable + mutable runtime files

Sometimes a file must combine Nix-managed inputs with mutable data created
outside Nix — for example, a corporate TLS proxy certificate tracked in your
repo alongside a local dev cluster CA generated at `~/.config/cluster/ca.pem`
when you start the cluster.

`examples/escape-hatches/certs.nix`:

```nix
{{#include ../../examples/escape-hatches/certs.nix}}
```

- **Immutable base (`pkgs.runCommand`):** combines `pkgs.cacert` with any
  build-time PEM files in `extraCertificateFiles`. Interpolating `"${f}"` copies
  each repo path into `/nix/store` during evaluation.
- **Atomic rebuild (`pkgs.writeShellApplication`):** `ca-bundle-rebuild` writes
  to a temporary file in the same directory (`mktemp "$bundle.XXXXXX"`), appends
  any non-empty files from `runtimeCertificateFiles`, and swaps it into place
  with `mv -f`. No running TLS client ever reads a half-written bundle.
- **Activation + manual re-runs:** `home.activation.caBundle` runs after
  `writeBoundary`, and putting `rebuild` in `home.packages` lets local scripts
  re-run `ca-bundle-rebuild` right after generating a new runtime cert.
- **Session variables:** `SSL_CERT_FILE`, `NIX_SSL_CERT_FILE`,
  `CURL_CA_BUNDLE`, `GIT_SSL_CAINFO`, and `NODE_EXTRA_CA_CERTS` all point to the
  derived bundle in `xdg.stateHome`.

> [!NOTE]
> Nix build sandboxes ignore `home.sessionVariables` and always use `pkgs.cacert`. This pattern configures interactive shells and user tools.

## 3. Unpatched binaries on NixOS (`programs.nix-ld`)

Downloaded Linux binaries, IDE language servers, and third-party CLI tools often
fail on NixOS with a misleading `No such file or directory`. The binary itself
is present; what is missing is the ELF dynamic linker path hardcoded in the
binary (`/lib64/ld-linux-x86-64.so.2`), which does not exist on NixOS.

`examples/escape-hatches/nix-ld.nix`:

```nix
{{#include ../../examples/escape-hatches/nix-ld.nix}}
```

- **`programs.nix-ld.enable = true;`:** installs a dynamic-linker shim at
  `/lib64/ld-linux-x86-64.so.2` that resolves shared libraries from
  `NIX_LD_LIBRARY_PATH`.
- **Reuse Nixpkgs' FHS library lists:** instead of guessing shared libraries
  one by one, pull in `pkgs.appimageTools.defaultFhsEnvArgs.multiPkgs pkgs` and
  `pkgs.steam-run.args.multiPkgs pkgs`, then append any extra packages you need.
- **Debug missing `.so` files:** if a binary still fails to start, inspect what
  it cannot find:

  ```sh
  ldd /path/to/binary | grep "not found"
  ```

  Look up the Nixpkgs package providing that library and add it to
  `programs.nix-ld.libraries`.

> [!NOTE]
> Use `programs.nix-ld` for ad-hoc downloads and IDE helpers. When you package an upstream binary in a flake, prefer `autoPatchelfHook` or `buildFHSEnv` so its dependencies are self-contained.

## 4. Foreign OS / WSL coexistence (`bashHook` + `execZsh`)

{{#tabs }}
{{#tab name="NixOS" }}

On NixOS, Home Manager can own `~/.bashrc` or `~/.zshrc` directly
(`programs.bash.enable = true;` or `programs.zsh.enable = true;`), and your
login shell can be set declaratively in `users.users.<name>.shell`.

{{#endtab }}
{{#tab name="Foreign Linux / WSL" }}

On corporate Linux images, devcontainers, or WSL, the base image or vendor
installers own `~/.bashrc` (and often append or `sed -i` lines into it), while
`chsh` to a Nix-installed `zsh` may be restricted. Replacing `~/.bashrc` with
a read-only Home Manager symlink breaks those tools or gets overwritten.

Instead, keep `~/.bashrc` owned by the OS and source a single Home Manager hook
from it.

{{#endtab }}
{{#endtabs }}

`examples/escape-hatches/bash-hook.nix`:

```nix
{{#include ../../examples/escape-hatches/bash-hook.nix}}
```

- **Keep `bash` integrations without owning `~/.bashrc`:** setting
  `programs.bash.enable = false;` stops Home Manager from touching `~/.bashrc`
  or `~/.profile`, while modules such as `programs.direnv` still populate
  `programs.bash.bashrcExtra`, `shellAliases`, and `initExtra`.
- **Render to `~/.config/home-manager/bash-hook.sh`:** puts
  `${config.home.profileDirectory}/bin` at the front of `PATH` (deduplicated so
  Nix tools take precedence over `/usr/bin`), loads `hm-session-vars.sh`, and
  returns early on non-interactive shells (`[[ $- == *i* ]] || return 0`).
- **Guarded `zsh` handoff (`HM_ZSH_HANDOFF`):** when `execZsh = true`, the
  first interactive TTY shell (`-t 0 && -t 1`) exports `HM_ZSH_HANDOFF=1` and
  replaces itself with `exec zsh`. Because `~/.bashrc` already ran first, every
  OS-exported variable reaches `zsh`, while running `bash` or `nix develop`
  from inside `zsh` sees `HM_ZSH_HANDOFF=1` and stays in bash.
- **Idempotent activation after `writeBoundary`:** appends one `# >>> home-manager bash hook >>>`
  block to `~/.bashrc` only if `~/.bashrc` exists and does not already contain
  the marker.

## 5. Inspecting the evaluated configuration

Wire the modules into one flake:

`examples/escape-hatches/flake.nix`:

```nix
{{#include ../../examples/escape-hatches/flake.nix}}
```

Evaluate the outputs in `nix repl`:

`examples/escape-hatches/explore.repl`:

```console
{{#include ../../examples/escape-hatches/explore.repl}}
```

- `hm.xdg.configFile."editor".source` is a store derivation whose `buildCommand`
  creates the symlink straight to `/home/you/src/my-config/config/editor`.
- `missingCheckout` fails evaluation (`success = false`) because `checkout` is
  `null` while `writableConfigs` is non-empty.
- `SSL_CERT_FILE` points to `/home/you/.local/state/ca-bundle.pem`, rebuilt
  after `writeBoundary`.
- `programs.bash.enable` is `false`, yet `direnv` is still present inside
  `bash-hook.sh`.
- `sys.programs.nix-ld.enable` is `true` with `125` libraries collected from
  the Nixpkgs FHS lists and explicit extras.

## Cheat sheet

```plaintext
writable config symlink       config.lib.file.mkOutOfStoreSymlink "${cfg.checkout}/config/${path}"
guard missing checkout path   lib.throwIf (cfg.checkout == null) "message" target
XDG fallback without locking  home.packages = [ (pkgs.writeTextDir "etc/xdg/app.rc" text) ];   (+ xdg.systemDirs.config off NixOS)
immutable + runtime bundle    runCommand base -> writeShellApplication (mktemp + mv -f) -> writeBoundary
enable unpatched ELF shim     programs.nix-ld.enable = true;
reuse FHS library lists       (pkgs.appimageTools.defaultFhsEnvArgs.multiPkgs pkgs) ++ (pkgs.steam-run.args.multiPkgs pkgs)
find missing shared libs      ldd /path/to/bin | grep "not found"
foreign ~/.bashrc coexistence programs.bash.enable = false; + render hook + idempotent tee -a after writeBoundary
TTY zsh handoff guard         if [[ -z "${HM_ZSH_HANDOFF-}" && -t 0 && -t 1 ]]; then export HM_ZSH_HANDOFF=1; exec zsh; fi
```

## Learn more

- In the home-manager manual: [Dotfiles](%%hm-manual-dotfiles%%) and
  [Activation](%%hm-manual-activation%%).
- In the NixOS manual: [Writing NixOS
  Modules](%%nixos-manual-writing-modules%%) and
  [`programs.nix-ld.enable`](%%nixos-option-nix-ld%%).
- In the Nixpkgs manual:
  [`writeShellApplication`](%%nixpkgs-manual-write-shell-application%%).
- Upstream project: [nix-ld](%%nix-ld%%).

## Next

- [Secrets with sops-nix](secrets.md): keep encrypted secrets in Git and
  decrypt them only at activation time.
