{ config, lib, ... }:
let
  inherit (lib) mkOption types;
  cfg = config.myApp.backup;
in
{
  options.myApp.backup = {
    enable = lib.mkEnableOption "scheduled backups";

    schedule = mkOption {
      type = types.enum [
        "hourly"
        "daily"
        "weekly"
      ];
      default = "daily";
      description = "How often backups run.";
    };

    retentionDays = mkOption {
      type = types.ints.between 1 365;
      default = 14;
      description = "Number of days to keep snapshots.";
    };

    targets = mkOption {
      type = types.attrsOf (
        types.submodule (
          { name, ... }:
          {
            options = {
              path = mkOption {
                type = types.strMatching "/.+";
                description = "Absolute directory path to back up.";
              };
              label = mkOption {
                type = types.str;
                default = name;
                description = "Snapshot label (defaults to the attribute name).";
              };
            };
          }
        )
      );
      default = { };
      description = "Directories to back up, keyed by target name.";
    };

    hooks = mkOption {
      type = types.lines;
      default = "";
      description = "Shell commands appended by any module, one per line.";
    };

    summary = mkOption {
      type = types.str;
      readOnly = true;
      default = "${cfg.schedule} (${toString cfg.retentionDays}d, ${toString (builtins.length (builtins.attrNames cfg.targets))} targets)";
      description = "Derived summary for other modules to read.";
    };
  };

  config = lib.mkIf cfg.enable (
    lib.mkMerge [
      {
        assertions = [
          {
            assertion = cfg.targets != { };
            message = "myApp.backup.enable requires at least one entry in myApp.backup.targets.";
          }
        ];

        environment.variables = {
          BACKUP_SCHEDULE = cfg.schedule;
          BACKUP_RETENTION_DAYS = toString cfg.retentionDays;
        };
      }

      (lib.mkIf (cfg.hooks != "") {
        environment.variables.BACKUP_HOOKS = cfg.hooks;
      })
    ]
  );
}
