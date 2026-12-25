# Single source of truth for external links and values that change over time
# (versions, install commands, ...).
#
# Use in any page under src/ as %%key%%: in prose, code blocks and link URLs
# ([text](%%key%%)). Resolved at build time by nix/refs-preprocessor.nix; an
# unknown key fails the build.
#
# Last verified: 2026-12-24.
let
  repo = "https://github.com/alsaghir/nix-mechanics";
  nixosManual = "https://nixos.org/manual/nixos/stable/";
  nixManual = "https://nix.dev/manual/nix/stable/";
  nixInstallScript = "https://nixos.org/nix/install";
  nixpkgsManual = "https://nixos.org/manual/nixpkgs/stable/";
  hmManual = "https://nix-community.github.io/home-manager/";
in
{
  # This project
  inherit repo;
  repo-examples = "${repo}/tree/main/examples";

  # NixOS
  nixos-release = "26.05";
  nixos-download = "https://nixos.org/download/";
  nixos-download-iso = "https://nixos.org/download/#nixos-iso";
  nixos-manual = nixosManual;
  nixos-manual-install-graphical = "${nixosManual}#sec-installation-graphical";
  nixos-manual-boot-usb = "${nixosManual}#sec-booting-from-usb";
  nixos-manual-changing-config = "${nixosManual}#sec-changing-config";
  nixos-manual-rollback = "${nixosManual}#sec-rollback";
  nixos-manual-gc = "${nixosManual}#sec-nix-gc";
  nixos-manual-upgrading = "${nixosManual}#sec-upgrading";
  nixos-manual-installing = "${nixosManual}#sec-installation-manual-installing";
  nixos-manual-writing-modules = "${nixosManual}#sec-writing-modules";
  nixos-manual-option-declarations = "${nixosManual}#sec-option-declarations";
  nixos-manual-option-types = "${nixosManual}#sec-option-types";
  nixos-manual-option-types-submodule = "${nixosManual}#sec-option-types-submodule";
  nixos-manual-option-definitions = "${nixosManual}#sec-option-definitions";
  nixos-manual-option-priorities = "${nixosManual}#sec-option-definitions-setting-priorities";
  nixos-manual-option-ordering = "${nixosManual}#sec-option-definitions-ordering";
  nixos-manual-option-merging = "${nixosManual}#sec-option-definitions-merging";
  nixos-manual-assertions = "${nixosManual}#sec-assertions";
  nixos-manual-mkif = "${nixosManual}#sec-option-definitions-delaying-conditionals";
  nixos-option-set-flake-registry = "${nixosManual}options#opt-nixpkgs.flake.setFlakeRegistry";
  nixos-option-nix-ld = "${nixosManual}options#opt-programs.nix-ld.enable";
  nixos-option-nix-registry = "${nixosManual}options#opt-nix.registry";
  nixos-option-nix-path = "${nixosManual}options#opt-nix.nixPath";
  nixos-option-substituters = "${nixosManual}options#opt-nix.settings.substituters";
  nixos-option-config-revision = "${nixosManual}options#opt-system.configurationRevision";
  nixos-manual-tests = "${nixosManual}#sec-nixos-tests";
  nixos-manual-writing-tests = "${nixosManual}#sec-writing-nixos-tests";
  nixos-manual-test-machine-objects = "${nixosManual}#ssec-machine-objects";
  nixos-manual-tests-interactive = "${nixosManual}#sec-running-nixos-tests-interactively";
  nixos-rebuild-manpage = "https://github.com/NixOS/nixpkgs/blob/master/pkgs/by-name/ni/nixos-rebuild/nixos-rebuild.8.scd";
  nixos-rebuild-source = "https://github.com/NixOS/nixpkgs/tree/master/pkgs/by-name/ni/nixos-rebuild/src/nixos_rebuild";
  nh = "https://github.com/nix-community/nh";
  nixos-wsl = "https://github.com/nix-community/NixOS-WSL";

  # WSL
  wsl-systemd = "https://learn.microsoft.com/en-us/windows/wsl/systemd";
  wsl-file-performance = "https://learn.microsoft.com/en-us/windows/wsl/filesystems#file-storage-and-performance-across-file-systems";

  # Nix
  nix-manual = nixManual;
  nix-manual-uninstall = "${nixManual}installation/uninstall.html";
  nix-manual-experimental-features = "${nixManual}development/experimental-features.html";
  nix-manual-language = "${nixManual}language/index.html";
  nix-manual-syntax = "${nixManual}language/syntax.html";
  nix-manual-operators = "${nixManual}language/operators.html";
  nix-manual-string-interpolation = "${nixManual}language/string-interpolation.html";
  nix-manual-string-context = "${nixManual}language/string-context.html";
  nix-manual-type-path = "${nixManual}language/types.html#type-path";
  nix-dev-language = "https://nix.dev/tutorials/nix-language";
  nix-thesis = "https://edolstra.github.io/pubs/phd-thesis.pdf";
  nix-manual-evaluation = "${nixManual}language/evaluation.html";
  nix-manual-eval = "${nixManual}command-ref/new-cli/nix3-eval.html";
  nix-manual-repl = "${nixManual}command-ref/new-cli/nix3-repl.html";
  nix-manual-instantiate = "${nixManual}command-ref/nix-instantiate.html";
  nix-manual-show-trace = "${nixManual}command-ref/conf-file.html#conf-show-trace";
  nix-manual-laziness = "${nixManual}language/evaluation.html#laziness";
  nix-manual-infinite-recursion = "${nixManual}language/evaluation.html#infinite-recursion";
  nix-manual-keep-failed = "${nixManual}command-ref/conf-file.html#conf-keep-failed";
  nix-manual-trusted-users = "${nixManual}command-ref/conf-file.html#conf-trusted-users";
  nix-manual-system-features = "${nixManual}command-ref/conf-file.html#conf-system-features";
  nix-manual-builtins = "${nixManual}language/builtins.html";
  nix-manual-equality = "${nixManual}language/operators.html#equality";
  nix-manual-builtin-trace = "${nixManual}language/builtins.html#builtins-trace";
  nix-manual-builtin-deepseq = "${nixManual}language/builtins.html#builtins-deepSeq";
  nix-manual-builtin-throw = "${nixManual}language/builtins.html#builtins-throw";
  nix-manual-builtin-tryeval = "${nixManual}language/builtins.html#builtins-tryEval";
  nix-manual-builtin-break = "${nixManual}language/builtins.html#builtins-break";
  nix-manual-flake = "${nixManual}command-ref/new-cli/nix3-flake.html";
  nix-manual-registry = "${nixManual}command-ref/new-cli/nix3-registry.html";
  nix-manual-flake-references = "${nixManual}command-ref/new-cli/nix3-flake.html#flake-references";
  nix-manual-flake-format = "${nixManual}command-ref/new-cli/nix3-flake.html#flake-format";
  nix-manual-flake-inputs = "${nixManual}command-ref/new-cli/nix3-flake.html#flake-inputs";
  nix-manual-flake-lock-files = "${nixManual}command-ref/new-cli/nix3-flake.html#lock-files";
  nix-manual-flake-check = "${nixManual}command-ref/new-cli/nix3-flake-check.html";
  nix-manual-installables = "${nixManual}command-ref/new-cli/nix.html#installables";
  nix-manual-run = "${nixManual}command-ref/new-cli/nix3-run.html";
  nix-manual-build = "${nixManual}command-ref/new-cli/nix3-build.html";
  nix-manual-derivations = "${nixManual}language/derivations.html";
  nix-manual-builder-environment = "${nixManual}store/building.html#environment-of-the-builder-process";
  nix-manual-store-derivation = "${nixManual}store/derivation/index.html";
  nix-manual-derivation-show = "${nixManual}command-ref/new-cli/nix3-derivation-show.html";
  nix-manual-log = "${nixManual}command-ref/new-cli/nix3-log.html";
  nix-manual-closure = "${nixManual}glossary.html#gloss-closure";
  nix-manual-references = "${nixManual}store/store-object.html#references";
  nix-manual-reference-scanning = "${nixManual}store/building.html#processing-outputs";
  nix-manual-path-info = "${nixManual}command-ref/new-cli/nix3-path-info.html";
  nix-manual-why-depends = "${nixManual}command-ref/new-cli/nix3-why-depends.html";
  nix-manual-store-diff-closures = "${nixManual}command-ref/new-cli/nix3-store-diff-closures.html";
  nix-manual-profile-diff-closures = "${nixManual}command-ref/new-cli/nix3-profile-diff-closures.html";
  nix-manual-develop = "${nixManual}command-ref/new-cli/nix3-develop.html";
  nix-manual-shell = "${nixManual}command-ref/new-cli/nix3-env-shell.html";
  nix-manual-nix-shell = "${nixManual}command-ref/nix-shell.html";
  nix-manual-copy = "${nixManual}command-ref/new-cli/nix3-copy.html";
  nix-manual-profile-add = "${nixManual}command-ref/new-cli/nix3-profile-add.html";
  nix-manual-profiles = "${nixManual}package-management/profiles.html";
  nix-manual-profile-rollback = "${nixManual}command-ref/new-cli/nix3-profile-rollback.html";
  nix-manual-profile-wipe-history = "${nixManual}command-ref/new-cli/nix3-profile-wipe-history.html";
  nix-manual-store-gc = "${nixManual}command-ref/new-cli/nix3-store-gc.html";
  nix-manual-gc = "${nixManual}package-management/garbage-collection.html";
  nix-manual-collect-garbage = "${nixManual}command-ref/nix-collect-garbage.html";
  nix-manual-env-rollback = "${nixManual}command-ref/nix-env/rollback.html";
  nix-install-macos-min = "14";
  nix-install-cmd-linux = "curl --proto '=https' --tlsv1.2 -L ${nixInstallScript} | sh -s -- --daemon";
  nix-install-cmd-macos = "curl --proto '=https' --tlsv1.2 -L ${nixInstallScript} | sh";

  # Nixpkgs
  nixpkgs-manual-mkshell = "${nixpkgsManual}#sec-pkgs-mkShell";
  nixpkgs-manual-stdenv = "${nixpkgsManual}#chap-stdenv";
  nixpkgs-manual-using-stdenv = "${nixpkgsManual}#sec-using-stdenv";
  nixpkgs-manual-stdenv-phases = "${nixpkgsManual}#sec-stdenv-phases";
  nixpkgs-manual-breakpoint-hook = "${nixpkgsManual}#breakpointhook";
  nixpkgs-manual-overrides = "${nixpkgsManual}#chap-overrides";
  nixpkgs-manual-override = "${nixpkgsManual}#sec-pkg-override";
  nixpkgs-manual-overrideattrs = "${nixpkgsManual}#sec-pkg-overrideAttrs";
  nixpkgs-manual-overlays = "${nixpkgsManual}#chap-overlays";
  nixpkgs-manual-overlays-definition = "${nixpkgsManual}#sec-overlays-definition";
  nixpkgs-manual-overlays-argument = "${nixpkgsManual}#sec-overlays-argument";
  nixpkgs-manual-run-tests = "${nixpkgsManual}#function-library-lib.debug.runTests";
  nixpkgs-manual-throw-test-failures = "${nixpkgsManual}#function-library-lib.debug.throwTestFailures";
  nixpkgs-manual-eval-modules = "${nixpkgsManual}#module-system-lib-evalModules";
  nixpkgs-manual-fileset = "${nixpkgsManual}#sec-functions-library-fileset";
  nixpkgs-manual-lib-debug = "${nixpkgsManual}#sec-functions-library-debug";
  nixpkgs-manual-stdenv-dependencies = "${nixpkgsManual}#ssec-stdenv-dependencies";
  nixpkgs-manual-strict-deps = "${nixpkgsManual}#var-stdenv-strictDeps";
  nixpkgs-manual-make-wrapper = "${nixpkgsManual}#fun-makeWrapper";
  nixpkgs-manual-make-bin-path = "${nixpkgsManual}#function-library-lib.strings.makeBinPath";
  nixpkgs-manual-write-shell-application = "${nixpkgsManual}#trivial-builder-writeShellApplication";
  nixpkgs-manual-auto-patchelf-hook = "${nixpkgsManual}#setup-hook-autopatchelfhook";
  nixpkgs-manual-symlink-join = "${nixpkgsManual}#trivial-builder-symlinkJoin";
  nixpkgs-manual-wrapgappshook3 = "${nixpkgsManual}#ssec-gnome-hooks-wrapgappshook3";
  nixpkgs-manual-python-overrides = "${nixpkgsManual}#overriding-python-packages";
  nixpkgs-manual-packages-from-dir = "${nixpkgsManual}#function-library-lib.filesystem.packagesFromDirectoryRecursive";
  nixpkgs-manual-fetchfromgithub = "${nixpkgsManual}#fetchfromgithub";
  nixpkgs-manual-source-hashes = "${nixpkgsManual}#sec-pkgs-fetchers-updating-source-hashes";
  nixpkgs-manual-substitute-in-place = "${nixpkgsManual}#fun-substituteInPlace";
  nixpkgs-manual-rust = "${nixpkgsManual}#compiling-rust-applications-with-cargo";
  nixpkgs-source-modules = "https://github.com/NixOS/nixpkgs/blob/master/lib/modules.nix";
  nixpkgs-source-auto-patchelf = "https://github.com/NixOS/nixpkgs/blob/master/pkgs/by-name/au/autoPatchelfHook/auto-patchelf.sh";
  nixpkgs-source-stdenv-chapter = "https://github.com/NixOS/nixpkgs/blob/master/doc/stdenv/stdenv.chapter.md";
  nixpkgs-source-make-derivation = "https://github.com/NixOS/nixpkgs/blob/master/pkgs/stdenv/generic/make-derivation.nix";
  nixpkgs-source-setup-sh = "https://github.com/NixOS/nixpkgs/blob/master/pkgs/stdenv/generic/setup.sh";
  nixpkgs-source-customisation = "https://github.com/NixOS/nixpkgs/blob/master/lib/customisation.nix";
  nixpkgs-source-stdenv-linux = "https://github.com/NixOS/nixpkgs/blob/master/pkgs/stdenv/linux/default.nix";

  # home-manager
  hm-repo = "https://github.com/nix-community/home-manager";
  hm-manual-standalone = "${hmManual}nix-flakes/standalone.html";
  hm-manual-nixos-module = "${hmManual}nix-flakes/nixos.html";
  hm-manual-rollbacks = "${hmManual}usage/rollbacks.html";
  hm-manual-collisions = "${hmManual}usage/dotfiles.html#sec-usage-dotfiles-collisions";
  hm-manual-dotfiles = "${hmManual}usage/dotfiles.html";
  hm-manual-state-version = "${hmManual}usage/upgrading.html#sec-upgrade-release-state-version";
  hm-options = "${hmManual}options.html";
  hm-manual-writing-modules = "${hmManual}writing-modules.html";
  hm-manual-gpu = "${hmManual}usage/gpu-non-nixos.html";
  hm-manual-dag = "${hmManual}writing-modules/types.html#sec-option-types-dag";
  hm-manual-activation = "${hmManual}internals/activation.html";

  # Tools
  noogle = "https://noogle.dev";
  direnv = "https://direnv.net/";
  direnv-hook = "https://direnv.net/docs/hook.html";
  nix-direnv = "https://github.com/nix-community/nix-direnv";
  nix-unit = "https://github.com/nix-community/nix-unit";
  statix = "https://github.com/molybdenumsoftware/statix";
  deadnix = "https://github.com/astro/deadnix";
  nixfmt = "https://github.com/NixOS/nixfmt";
  sops = "https://getsops.io/";
  sops-nix = "https://github.com/Mic92/sops-nix";
  age = "https://age-encryption.org/";
  disko = "https://github.com/nix-community/disko";
  nixos-anywhere = "https://github.com/nix-community/nixos-anywhere";
  nix-ld = "https://github.com/nix-community/nix-ld";
  patchelf = "https://github.com/NixOS/patchelf";
  rclone = "https://rclone.org";
  nix-update = "https://github.com/Mic92/nix-update/";
  crane = "https://github.com/ipetkov/crane";
  fenix = "https://github.com/nix-community/fenix";
}
