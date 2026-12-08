{ config, lib, ... }:
let
  inherit (lib) mkOption types;
  cfg = config.myApp.motd;
in
{
  options.myApp.motd = {
    enable = lib.mkEnableOption "message of the day";

    greeting = mkOption {
      type = types.str;
      default = "Welcome";
      description = "Line written to ~/.config/motd.";
    };

    style = mkOption {
      type = types.enum [
        "plain"
        "banner"
      ];
      default = "plain";
      description = "Output format.";
    };
  };

  config = lib.mkIf cfg.enable {
    home.file.".config/motd".text =
      if cfg.style == "banner" then "=== ${cfg.greeting} ===\n" else "${cfg.greeting}\n";
  };
}
