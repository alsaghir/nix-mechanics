{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.myConfig;
in
{
  options.myConfig = {
    checkout = lib.mkOption {
      type = lib.types.nullOr (lib.types.strMatching "/.+");
      default = null;
      example = "/home/you/src/my-config";
      description = "Absolute path to this repository's local Git checkout.";
    };

    writableConfigs = lib.mkOption {
      type = lib.types.listOf (lib.types.strMatching "[^/].*");
      default = [ ];
      example = [
        "editor"
        "app/settings.json"
      ];
      description = "Relative paths under ~/.config symlinked into the Git checkout.";
    };
  };

  config = {
    xdg.configFile = lib.genAttrs cfg.writableConfigs (path: {
      source = config.lib.file.mkOutOfStoreSymlink (
        lib.throwIf (
          cfg.checkout == null
        ) "myConfig.writableConfigs requires myConfig.checkout to be set." "${cfg.checkout}/config/${path}"
      );
    });

    # Fallback defaults under etc/xdg (on XDG_CONFIG_DIRS) leave ~/.config
    # writable when an app refuses a read-only symlink there.
    home.packages = [
      (pkgs.writeTextDir "etc/xdg/ktrashrc" (
        lib.generators.toINI { } {
          "${config.xdg.dataHome}/Trash".UseSizeLimit = false;
        }
      ))
    ];
  };
}
