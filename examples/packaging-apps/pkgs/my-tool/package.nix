{
  lib,
  stdenv,
  fetchFromGitHub,
  copyDesktopItems,
  makeDesktopItem,
  dejavu_fonts,
  fontconfig,
  libGL,
  makeFontsConf,
  nix-update-script,
  pkg-config,
  versionCheckHook,
  vulkan-loader,
  wayland,
  writeCBin,
}:
let
  standaloneSleep = writeCBin "sleep" ''
    #include <stdlib.h>
    #include <unistd.h>
    int main(int argc, char **argv) { return argc > 1 ? sleep(atoi(argv[1])) : 1; }
  '';
in
stdenv.mkDerivation (finalAttrs: {
  pname = "my-tool";
  version = "1.2.0";

  src = fetchFromGitHub {
    # Version in name changes the store path on every bump, so a stale hash fails instead of reusing the old source.
    name = "${finalAttrs.pname}-${finalAttrs.version}-source";
    owner = "example";
    repo = "my-tool";
    tag = "v${finalAttrs.version}";
    hash = "sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=";
  };

  postPatch = ''
    substituteInPlace src/theme.rs \
      --replace-fail 'Command::new("fc-match")' 'Command::new("${lib.getExe' fontconfig "fc-match"}")'
    substituteInPlace src/update.rs \
      --replace-fail '|| exe.parent() == Some(Path::new("/usr/bin"))' \
                     '|| exe.parent() == Some(Path::new("/usr/bin")) || exe.starts_with("${builtins.storeDir}")'
    substituteInPlace src/unix.rs \
      --replace-fail '"/bin/sleep"' '"${lib.getExe standaloneSleep}"'
  '';

  strictDeps = true;

  nativeBuildInputs = [
    copyDesktopItems
    pkg-config
  ];

  preCheck = ''
    export FONTCONFIG_FILE=${makeFontsConf { fontDirectories = [ dejavu_fonts ]; }}
    export XDG_CACHE_HOME=$TMPDIR
  '';

  desktopItems = [
    (makeDesktopItem {
      name = "my-tool";
      desktopName = "My Tool";
      comment = finalAttrs.meta.description;
      exec = "my-tool %U";
      icon = "my-tool";
      categories = [ "Utility" ];
    })
  ];

  # GUI libraries loaded via dlopen are invisible to the ELF linker.
  postFixup = ''
    patchelf --add-rpath ${
      lib.makeLibraryPath [
        libGL
        vulkan-loader
        wayland
      ]
    } "$out/bin/my-tool"
  '';

  nativeInstallCheckInputs = [ versionCheckHook ];
  # mainProgram is the GUI; the CLI companion prints the version without a display.
  versionCheckProgram = "${placeholder "out"}/bin/my-tool-cli";
  doInstallCheck = true;

  passthru.updateScript = nix-update-script { };

  meta = {
    description = "Example desktop application with a headless CLI companion";
    homepage = "https://github.com/example/my-tool";
    license = lib.licenses.mit;
    mainProgram = "my-tool";
    platforms = lib.platforms.linux;
  };
})
