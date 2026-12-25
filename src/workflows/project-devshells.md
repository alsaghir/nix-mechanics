# Project dev shells and CI checks

This page builds on [Dev shells with direnv](../other-distro/dev-shells.md) and
[Packages with mkDerivation](../concepts/mkderivation.md).

A toy `mkShell` lists a few tools on `PATH` and stops there. In a real project,
three things drift out of sync fast: the version and toolchain in your project
manifests, the checks CI runs, and the environment your editor and local build
scripts see.

The fix is a **single-source-of-truth pipeline**: declare facts once in your
project's own manifests, filter the source tree before Nix hashes it, cache
third-party dependencies separately from your own code, wire all checks into
`nix flake check`, and inherit those same inputs and tools into the dev shell.

```mermaid
flowchart LR
    M["Manifests (Cargo.toml, rust-toolchain.toml)<br/>read via lib.importTOML"] --> S["Filtered src<br/>(lib.fileset)"]
    S --> D["Cached deps<br/>(buildDepsOnly / cargoArtifacts)"]
    D --> C["Parallel checks<br/>(fmt, clippy, nextest, deny, nixfmt, version)"]
    C --> SH["devShell<br/>(inherit checks; + .sdk/ symlinks)"]
```

## 1. Manifests as the single source of truth

Never copy `version`, `rust-version`, or toolchain versions into `flake.nix` by
hand. Read them straight from the project's manifests with `lib.importTOML`, and
filter the source tree with `lib.fileset` so edits to documentation or Nix
files never invalidate a build.

{{#tabs }}
{{#tab name="Cargo.toml" }}
`examples/project-devshell/Cargo.toml`:

```toml
{{#include ../../examples/project-devshell/Cargo.toml}}
```
{{#endtab }}
{{#tab name="rust-toolchain.toml" }}
`examples/project-devshell/rust-toolchain.toml`:

```toml
{{#include ../../examples/project-devshell/rust-toolchain.toml}}
```
{{#endtab }}
{{#tab name="src/lib.rs" }}
`examples/project-devshell/src/lib.rs`:

```rust
{{#include ../../examples/project-devshell/src/lib.rs}}
```
{{#endtab }}
{{#tab name="README.md" }}
`examples/project-devshell/README.md`:

```markdown
{{#include ../../examples/project-devshell/README.md}}
```
{{#endtab }}
{{#endtabs }}

`examples/project-devshell/flake.nix`:

```nix
{{#include ../../examples/project-devshell/flake.nix}}
```

- **`lib.importTOML`:** parses `Cargo.toml` and `rust-toolchain.toml` at
  evaluation time. `version`, `rustVersion`, and `toolchainChannel` stay in one
  place.
- **`lib.fileset.toSource`:** combines explicit files (`./Cargo.toml`,
  `./rust-toolchain.toml`) with `lib.fileset.fileFilter` (any `.rs` file) via
  `lib.fileset.unions`. Everything else — `README.md`, `flake.nix`, local
  editor state — is invisible to `src`.
- **Cross-file invariant check (`checks.<system>.rust-version`):** verifies
  that `Cargo.toml`'s `rust-version` matches `rust-toolchain.toml`'s channel
  (either exact or `lib.versions.majorMinor`). When they drift, `nix flake check`
  fails immediately without compiling anything.
- **Stable `.sdk/bin` symlink:** `/nix/store/<hash>-...` paths change on every
  `nix flake update`. Symlinking tools into a git-ignored `.sdk/bin` directory in
  `shellHook` gives IDEs and editor plugins a path that never breaks.

> [!NOTE]
> In a Git repository, Nix flakes only copy **tracked** files (`git add`) into
> the store. New files must be staged before `nix eval` or `lib.fileset` can
> see them.

## 2. Verifying filtering and invariant checks

Run `nix eval` against the example to watch `lib.importTOML`, `lib.fileset`, and
the `rust-version` check in action:

`examples/project-devshell/flake.console`:

```console
{{#include ../../examples/project-devshell/flake.console}}
```

- `packages.x86_64-linux.default.version` and `rustVersion` evaluate straight
  from `Cargo.toml` (`0.1.0` and `1.85`).
- Appending to `README.md` leaves `src.outPath` unchanged
  (`/nix/store/vb7kv1f9v6ppc9q8l8gqvcx22kmarvp0-source`). Any cached build or
  check keyed on `src` stays cached.
- Appending to `src/lib.rs` changes `src.outPath` to a new store hash, because
  `.rs` files belong to the fileset.
- When `Cargo.toml` matches `rust-toolchain.toml`, `rust-version.buildCommand`
  is `touch $out`. Changing `rust-version` to `"1.84"` switches `buildCommand`
  to print the mismatch and `exit 1`.

## 3. Language patterns

Real projects extend that same skeleton with ecosystem-specific caching,
checks, and editor/runtime integration. Both tabs below are **patterns** (they
use extra flake inputs or external tarballs outside this book's offline check
harness).

{{#tabs }}
{{#tab name="Rust (crane + fenix)" }}
For Rust workspaces, [crane](%%crane%%) splits dependency compilation from
workspace checks, and [fenix](%%fenix%%) reads `rust-toolchain.toml` directly:

```nix
# Pattern: crane + fenix workspace flake (requires crane and fenix flake inputs)
{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    crane.url = "github:ipetkov/crane";
    fenix = {
      url = "github:nix-community/fenix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    { nixpkgs, crane, fenix, ... }:
    let
      inherit (nixpkgs) lib;
      system = "x86_64-linux";
      pkgs = nixpkgs.legacyPackages.${system};

      workspace = (lib.importTOML ./Cargo.toml).workspace.package;
      toolchainFile = ./rust-toolchain.toml;
      toolchainChannel = (lib.importTOML toolchainFile).toolchain.channel;
      name = "my-app";

      # Bind crane to rust-toolchain.toml without re-importing nixpkgs with an overlay.
      craneLib = (crane.mkLib pkgs).overrideToolchain (
        p:
        fenix.packages.${p.stdenv.hostPlatform.system}.fromToolchainFile {
          file = toolchainFile;
          sha256 = "sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=";
        }
      );

      src = lib.fileset.toSource {
        root = ./.;
        fileset = craneLib.fileset.commonCargoSources ./.;
      };

      # Separate fileset so editing deny.toml re-runs only cargoDeny, not clippy/tests.
      denySrc = lib.fileset.toSource {
        root = ./.;
        fileset = lib.fileset.unions [
          (craneLib.fileset.commonCargoSources ./.)
          ./deny.toml
        ];
      };

      nixSrc = lib.fileset.toSource {
        root = ./.;
        fileset = lib.fileset.fileFilter (file: file.hasExt "nix") ./.;
      };

      commonArgs = {
        inherit src;
        inherit (workspace) version;
        pname = name;
        strictDeps = true;
      };

      # Stub out workspace `.rs` files and compile Cargo.lock dependencies once.
      cargoArtifacts = craneLib.buildDepsOnly commonArgs;

      checks = {
        fmt = craneLib.cargoFmt { inherit (commonArgs) src pname version; };
        clippy = craneLib.cargoClippy (
          commonArgs
          // {
            inherit cargoArtifacts;
            cargoClippyExtraArgs = "--all-targets -- --deny warnings";
          }
        );
        nextest = craneLib.cargoNextest (commonArgs // { inherit cargoArtifacts; });
        deny = craneLib.cargoDeny {
          inherit (commonArgs) pname version;
          src = denySrc;
        };
        nixfmt = pkgs.runCommand "${name}-nixfmt" { nativeBuildInputs = [ pkgs.nixfmt ]; } ''
          find ${nixSrc} -name '*.nix' -exec nixfmt --check {} +
          touch $out
        '';
        rust-version = pkgs.runCommand "${name}-rust-version" { } (
          if lib.versions.majorMinor toolchainChannel == workspace.rust-version then
            "touch $out"
          else
            ''
              echo "Cargo.toml rust-version != rust-toolchain.toml channel" >&2
              exit 1
            ''
        );
      };
    in
    {
      checks.${system} = checks;

      # `inherit checks;` pulls the toolchain and every check tool into PATH.
      devShells.${system}.default =
        let
          codelldb = pkgs.vscode-extensions.vadimcn.vscode-lldb;
        in
        craneLib.devShell {
          inherit checks;
          name = "${name}-devshell";
          shellHook = ''
            mkdir -p .sdk/bin
            ln -sfT "${codelldb}/share/vscode/extensions/vadimcn.vscode-lldb/adapter/codelldb" .sdk/bin/codelldb
            export PATH="$PWD/.sdk/bin:$PATH"
            echo "${name} dev shell: $(rustc --version)"
          '';
        };
    };
}
```

- **No overlay re-import:** `fenix.packages.${system}.fromToolchainFile` runs on
  `nixpkgs.legacyPackages.${system}` directly, avoiding a second evaluation of
  Nixpkgs.
- **Cached dependency layer:** `craneLib.buildDepsOnly` builds third-party
  crates from `Cargo.lock` into `cargoArtifacts` once. Editing your `.rs` files
  re-runs `clippy` and `nextest` against those cached artifacts.
- **Separate `denySrc` fileset:** `cargoDeny` sees `deny.toml` while `clippy`
  and `nextest` do not, so policy edits don't force recompiling code.
- **Zero-drift dev shell:** `craneLib.devShell { inherit checks; ... }` puts the
  exact `fenix` toolchain (`rustc`, `cargo`, `rustfmt`, `clippy`,
  `rust-analyzer`, `rust-src`) and every check tool (`cargo-nextest`,
  `cargo-deny`, `nixfmt`) on `PATH`.
- **Editor debugger symlink:** Neovim/Mason's prebuilt `codelldb` fails on
  NixOS due to dynamic linker paths; symlinking Nixpkgs' `codelldb` into
  `.sdk/bin/codelldb` fixes DAP debugging across updates.
{{#endtab }}
{{#tab name="Java / Desktop app harness" }}
For a Java desktop app (for example a Maven client built against GTK/SWT), the
dev shell pins the JDK and Maven for IntelliJ and wraps an upstream release
bundle so local builds run with the exact same GTK runtime as the packaged app:

```nix
# Pattern: Java + GTK desktop dev harness (assumes `pkgs.myClient` in Nixpkgs)
{
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs =
    { nixpkgs, ... }:
    let
      inherit (nixpkgs) lib;
      system = "x86_64-linux";
      pkgs = nixpkgs.legacyPackages.${system};
      jdk = pkgs.jdk25;
      maven = pkgs.maven;
      name = "my-client";

      release = {
        version = "1.0.0";
        hash = "sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=";
      };

      # Reuse the packaged app's layout and libraries at a pinned upstream release.
      releaseBundle = pkgs.myClient.overrideAttrs {
        inherit (release) version;
        src = pkgs.fetchurl {
          url = "https://example.invalid/releases/v${release.version}/my-client.tar.gz";
          inherit (release) hash;
        };
      };

      # Patch the stock launcher to match the deployed Wayland/GTK environment.
      launcher = pkgs.runCommand "${name}-launcher" { } ''
        substitute ${releaseBundle}/share/${name}/.${name}-wrapped $out \
          --replace-fail 'GDK_BACKEND=x11' 'GDK_BACKEND=wayland'
        chmod +x $out
      '';

      devScript = pkgs.writeShellApplication {
        name = "${name}-dev";
        runtimeInputs = [ jdk maven pkgs.git pkgs.coreutils ];
        text = ''
          root=$(git rev-parse --show-toplevel)
          case "''${1:-}" in
            build) mvn --batch-mode -DskipTests -f "$root/pom.xml" package ;;
            run)   shift; JAVA_HOME="${jdk.home}" exec ${launcher} "$@" ;;
            *)     echo "usage: ${name}-dev build | run [ARGS...]" >&2; exit 2 ;;
          esac
        '';
      };

      # Wrap the dev runner with the same GTK/GSettings runtime as `releaseBundle`.
      devCommand = pkgs.stdenv.mkDerivation {
        pname = "${name}-dev";
        inherit (release) version;
        dontUnpack = true;
        nativeBuildInputs = [ pkgs.wrapGAppsHook3 ];
        inherit (releaseBundle) buildInputs;
        installPhase = ''
          install -D -m 755 ${lib.getExe devScript} $out/bin/${name}-dev
        '';
        preFixup = ''
          gappsWrapperArgs+=(--set GTK_THEME Adwaita --set JDK_GTK_VERSION 3)
        '';
        meta.mainProgram = "${name}-dev";
      };
    in
    {
      devShells.${system}.default = pkgs.mkShell {
        name = "${name}-devshell";
        packages = [ jdk maven pkgs.git devCommand ];
        shellHook = ''
          export JAVA_HOME="${jdk.home}"
          export MAVEN_HOME="${maven}"

          # Stable SDK paths for IntelliJ (.idea/ is git-ignored).
          mkdir -p .idea/sdk
          ln -sfT "${jdk.home}" .idea/sdk/jdk-home
          ln -sfT "${maven}/maven" .idea/sdk/maven-home
        '';
      };
    };
}
```

- **Stable IntelliJ SDK paths:** pointing IntelliJ's Project SDK at
  `.idea/sdk/jdk-home` and Maven home at `.idea/sdk/maven-home` means `nix flake
  update` updates the symlinks on the next `direnv` reload instead of leaving
  stale `/nix/store` paths in IDE config.
- **Matching runtime wrapper:** `devCommand` uses
  [`wrapGAppsHook3`](%%nixpkgs-manual-wrapgappshook3%%) and `inherit
  (releaseBundle) buildInputs;` so locally compiled JARs get the same GSettings
  schemas, `gdk-pixbuf` loaders, and environment variables (`gappsWrapperArgs`)
  as the deployed Nix package.
- **Self-contained dev runner:** [`writeShellApplication`](%%nixpkgs-manual-write-shell-application%%)
  bundles `jdk`, `maven`, and `git` into the runner's own `PATH` and validates
  the script with `shellcheck` at build time.
{{#endtab }}
{{#endtabs }}

> [!WARNING]
> Keep `shellHook` fast, offline, and idempotent: create symlinks, export
> environment variables, and print a status line. Never run network installs or
> package managers inside `shellHook`.

## Cheat sheet

```plaintext
read TOML manifest in Nix         lib.importTOML ./Cargo.toml
filter source tree                lib.fileset.toSource { root = ./.; fileset = lib.fileset.unions [ … ]; }
filter by extension               lib.fileset.fileFilter (file: file.hasExt "rs") ./.
check major.minor match           lib.versions.majorMinor channel == rustVersion
cache Rust deps separately        cargoArtifacts = craneLib.buildDepsOnly commonArgs;
share check tools with shell      craneLib.devShell { inherit checks; … }
stable IDE SDK symlink            mkdir -p .sdk/bin && ln -sfT "${pkg}/bin/tool" .sdk/bin/tool
wrap dev runner with GTK env      nativeBuildInputs = [ pkgs.wrapGAppsHook3 ]; inherit (pkg) buildInputs;
run all checks locally & in CI    nix flake check -L
```

## Learn more

- [Fileset library](%%nixpkgs-manual-fileset%%) and
  [`mkShell`](%%nixpkgs-manual-mkshell%%) in the Nixpkgs manual.
- [crane](%%crane%%) and [fenix](%%fenix%%) for Rust dependency caching and
  `rust-toolchain.toml` toolchains.
- [`wrapGAppsHook3`](%%nixpkgs-manual-wrapgappshook3%%) and
  [`writeShellApplication`](%%nixpkgs-manual-write-shell-application%%) for
  wrapping desktop dev runners.
- [`nix flake check`](%%nix-manual-flake-check%%) in the Nix manual.

## Next

- [Packaging real-world apps](packaging-apps.md): turn project builds and
  desktop wrappers into installable Nix packages.
