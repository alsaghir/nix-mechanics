# Packaging real-world apps

This page builds on [Packages with mkDerivation](../concepts/mkderivation.md)
and [Runtime dependencies](../concepts/runtime-dependencies.md).

Packaging a small C file shows how `stdenv` phases fit together. Packaging a
real upstream GitHub application — especially a desktop GUI, Rust workspace, or
prebuilt binary — hits sharper edges: cached fetcher hashes that hide version
bumps, hardcoded `/usr/bin` paths, sandbox tests without fonts or `/bin/sleep`,
libraries loaded via `dlopen`, and `.desktop` files.

## The packaging hook lifecycle

Instead of replacing whole `stdenv` phases, attach small hooks around them in
this order:

```mermaid
flowchart LR
    F["fetchFromGitHub<br/>(version in name)"] --> P["postPatch<br/>(substituteInPlace --replace-fail)"]
    P --> C["preCheck<br/>(makeFontsConf / XDG_CACHE_HOME)"]
    C --> I["postInstall<br/>(copyDesktopItems / manifests)"]
    I --> X["postFixup<br/>(patchelf --add-rpath)"]
    X --> V["installCheckPhase<br/>(versionCheckHook)"]
```

- `fetchFromGitHub` downloads the source as a fixed-output derivation before the
  build starts.
- `postPatch` rewrites hardcoded paths while the unpacked source is writable.
- `preCheck` sets up sandbox-safe fonts and temporary directories for tests.
- `postInstall` installs desktop files, icons, or browser manifests into `$out`.
- `postFixup` appends `dlopen` library paths to the compiled ELF binary's RPATH.
- `installCheckPhase` runs a smoke test on the finished `$out` binary.

## `pkgs/by-name` layout and `callPackage`

Structure each custom package as a standalone function file at
`pkgs/<name>/package.nix`:

`examples/packaging-apps/pkgs/my-tool/package.nix`:

```nix
{{#include ../../examples/packaging-apps/pkgs/my-tool/package.nix}}
```

Load the whole `pkgs/` directory from your flake overlay with
`lib.packagesFromDirectoryRecursive`:

`examples/packaging-apps/flake.nix`:

```nix
{{#include ../../examples/packaging-apps/flake.nix}}
```

- **Ready to upstream:** `pkgs/my-tool/package.nix` has the exact `{ lib, stdenv, ... }:`
  signature of Nixpkgs' `pkgs/by-name/my/my-tool/package.nix`. You can move it
  into Nixpkgs unchanged and delete your local copy once Nixpkgs ships it.
- **Avoid infinite recursion in the overlay:** read `packagesFromDirectoryRecursive`
  from `prev.lib`, while passing `inherit (final) callPackage` so each package
  sees the rest of your overlay stack (explained in
  [Overlays](../concepts/overlays.md#scaling-overlays-in-practice)).

## Defeating stale fetcher hashes

`fetchFromGitHub` and `fetchurl` are **fixed-output derivations** (FODs): Nix
computes their store path from only two inputs — the expected `hash` and the
derivation's `name`. It ignores `owner`, `repo`, `tag`, and `url`.

By default, `fetchFromGitHub` sets `name = "source"`. When you bump `version`
and `tag` in `package.nix` and forget to clear `hash`, Nix sees the exact same
`("source", oldHash)` pair already cached in `/nix/store`, skips downloading,
and silently builds the **old** release.

```nix
src = fetchFromGitHub {
  name = "${finalAttrs.pname}-${finalAttrs.version}-source";
  owner = "example";
  repo = "my-tool";
  tag = "v${finalAttrs.version}";
  hash = "sha256-…";
};
```

Putting `${finalAttrs.version}` in `name` (or `name = "my-app-${version}.tar.gz";`
on `fetchurl`) guarantees a new store path on every bump. If `hash` is stale,
the build fails immediately with a hash mismatch instead of reusing old source.

> [!NOTE]
> Use `stdenv.mkDerivation (finalAttrs: { ... })` (or `rustPlatform.buildRustPackage (finalAttrs: { ... })`) so `src` and `meta` can reference `finalAttrs.pname` and `finalAttrs.version` without `rec`.

## Patching hardcoded paths and sandbox traps

### Always fail loudly with `--replace-fail`

Use `substituteInPlace ... --replace-fail` in `postPatch`, never `--replace` or
`--replace-quiet`:

- When upstream refactors the file you patched, `--replace-fail` stops the build
  immediately instead of silently skipping the edit and shipping broken code.
- Hardcoded tool lookups such as `Command::new("fc-match")` or `/usr/bin/...`
  break because NixOS has no `/usr/bin` and `PATH` is not guaranteed; patch in
  `"${lib.getExe' fontconfig "fc-match"}"` or `"$out/bin/..."`.
- Apps with built-in self-updaters try to overwrite their own executable in the
  read-only `/nix/store`. Guard the updater check with
  `exe.starts_with("${builtins.storeDir}")` alongside `/usr/bin`.

### Sandbox test fixtures (`writeCBin` and `makeFontsConf`)

Build sandboxes have no `/bin/sleep`, no system fonts, and a read-only `$HOME`:

- **Standalone C stubs (`writeCBin`):** copying `sleep` from `coreutils` fails
  if a test runs a copy under another name, because `coreutils` is a multi-call
  binary that dispatches on `argv[0]`. `pkgs.writeCBin "sleep" ...` compiles a
  tiny standalone binary whose store path you can patch into the test.
- **Fontconfig and caches (`preCheck`):** point `FONTCONFIG_FILE` at
  `makeFontsConf { fontDirectories = [ dejavu_fonts ]; }` and set
  `export XDG_CACHE_HOME=$TMPDIR` so font discovery and cache writes succeed in
  the sandbox.

{{#tabs }}
{{#tab name="Generic stdenv" }}

```nix
stdenv.mkDerivation (finalAttrs: {
  pname = "my-tool";
  version = "1.2.0";
  src = fetchFromGitHub {
    name = "${finalAttrs.pname}-${finalAttrs.version}-source";
    owner = "example";
    repo = "my-tool";
    tag = "v${finalAttrs.version}";
    hash = "sha256-…";
  };
  strictDeps = true;
})
```

{{#endtab }}
{{#tab name="Rust (buildRustPackage)" }}

```nix
rustPlatform.buildRustPackage (finalAttrs: {
  pname = "my-tool";
  version = "1.2.0";
  src = fetchFromGitHub {
    name = "${finalAttrs.pname}-${finalAttrs.version}-source";
    owner = "example";
    repo = "my-tool";
    tag = "v${finalAttrs.version}";
    hash = "sha256-…";
  };
  cargoHash = "sha256-…";
  cargoBuildFlags = [ "-p" "my-tool-app" "-p" "my-tool-cli" ];
  cargoTestFlags = finalAttrs.cargoBuildFlags;
  nativeBuildInputs = [ rustPlatform.bindgenHook ];
})
```

{{#endtab }}
{{#endtabs }}

## Desktop integration, `dlopen`, smoke tests, and updates

### Desktop entries and wrapper symlinks

Add `copyDesktopItems` to `nativeBuildInputs` and define `desktopItems = [ (makeDesktopItem { ... }) ];`.
`copyDesktopItems` installs generated `.desktop` files into
`$out/share/applications/`.

> [!WARNING]
> If you later wrap a package with `pkgs.symlinkJoin` + `makeWrapper`, symlinks under `$out/share/applications/*.desktop` still point to the unwrapped `${pkg}/bin/...` executable. In `postBuild`, dereference and rewrite them:
> ```bash
> cp --remove-destination "$(readlink -f "$desktop")" "$desktop"
> substituteInPlace "$desktop" --replace-fail "${pkg}/bin/" "$out/bin/"
> ```

### `dlopen` libraries via `patchelf --add-rpath`

GUI toolkits (`winit`, `wgpu`, Wayland, X11, Vulkan, and tray icons) often load
shared libraries at runtime with `dlopen` rather than linking them at compile
time, so the ELF `NEEDED` list never records them.

In `postFixup`, append them directly to the binary's RPATH instead of wrapping
with `LD_LIBRARY_PATH`:

```nix
postFixup = ''
  patchelf --add-rpath ${
    lib.makeLibraryPath [ libGL vulkan-loader wayland ]
  } "$out/bin/my-tool"
'';
```

Setting `LD_LIBRARY_PATH` in a wrapper leaks into every child process the
application spawns (such as editors or browsers). RPATH stays scoped to that
ELF binary. For prebuilt binaries, use `autoPatchelfHook` with
`runtimeDependencies` as shown in
[Runtime dependencies](../concepts/runtime-dependencies.md#programs-or-libraries).

### Headless smoke tests (`versionCheckHook`)

Add `nativeInstallCheckInputs = [ versionCheckHook ];` and
`doInstallCheck = true;` to verify the installed binary executes and reports
`finalAttrs.version`.

When `meta.mainProgram` is a GUI app that aborts without a Wayland or X11
display, point `versionCheckProgram` at a headless CLI companion using
`placeholder "out"`:

```nix
versionCheckProgram = "${placeholder "out"}/bin/my-tool-cli";
```

`placeholder "out"` evaluates to a deterministic placeholder string that
`mkDerivation` substitutes with `$out` during the build.

### Automated bumps (`passthru.updateScript`)

Setting `passthru.updateScript = nix-update-script { };` lets `nix-update`
bump `version`, `src.hash`, and `cargoHash` (or `npmDepsHash`) in one command:

```console
$ nix-update --flake my-tool
```

## Inspecting the evaluated package

Evaluate the example in `nix repl` from `examples/packaging-apps/`:

`examples/packaging-apps/explore.repl`:

```console
{{#include ../../examples/packaging-apps/explore.repl}}
```

- `default1.outPath == default2.outPath` is `true` even though `tag` changed
  from `v1.0.0` to `v1.2.0`: leaving `name` at `"source"` hides stale hashes.
- `named1.outPath == named2.outPath` is `false`: putting the version in `name`
  changes the output path so Nix validates the new tarball's hash.
- `pkg.versionCheckProgram` prints the `placeholder "out"` string,
  `pkg.desktopItems` creates `my-tool.desktop`, `pkg.strictDeps` is `true`, and
  `pkg.passthru.updateScript` points to `nix-update`.

## Cheat sheet

```plaintext
upstream-ready layout       pkgs/<name>/package.nix loaded with lib.packagesFromDirectoryRecursive
prevent stale FOD hash      fetchFromGitHub { name = "${finalAttrs.pname}-${finalAttrs.version}-source"; ... }
fail-loud source patch      substituteInPlace FILE --replace-fail OLD NEW
standalone test binary      pkgs.writeCBin "sleep" '...'
sandbox fontconfig          export FONTCONFIG_FILE=${makeFontsConf { fontDirectories = [ dejavu_fonts ]; }}
desktop entry               nativeBuildInputs = [ copyDesktopItems ]; desktopItems = [ (makeDesktopItem { ... }) ];
rewrite wrapped .desktop    cp --remove-destination "$(readlink -f "$f")" "$f" && substituteInPlace "$f" --replace-fail ...
dlopen runtime libraries    postFixup = ''patchelf --add-rpath ${lib.makeLibraryPath [ ... ]} "$out/bin/APP"'';
headless CLI smoke check    nativeInstallCheckInputs = [ versionCheckHook ]; versionCheckProgram = "${placeholder "out"}/bin/CLI"; doInstallCheck = true;
automated version bumps     passthru.updateScript = nix-update-script { };
```

## Learn more

- [`fetchFromGitHub`](%%nixpkgs-manual-fetchfromgithub%%) and
  [`substituteInPlace`](%%nixpkgs-manual-substitute-in-place%%) in the Nixpkgs
  manual.
- [Compiling Rust applications with Cargo](%%nixpkgs-manual-rust%%) for
  `buildRustPackage`, `cargoHash`, and `bindgenHook`.
- [`lib.packagesFromDirectoryRecursive`](%%nixpkgs-manual-packages-from-dir%%)
  for loading a `pkgs/by-name`-style tree.
- [PatchELF](%%patchelf%%) for inspecting and modifying ELF RPATH entries.
- [`nix-update`](%%nix-update%%) for automating version and hash bumps via
  `passthru.updateScript`.

## Next

- [Binary caches and CI pipelines](binary-caches.md): keep builds fast across
  machines and verify packages automatically.
