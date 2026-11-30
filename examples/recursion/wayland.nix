{ config, lib, ... }:
{
  config = lib.mkIf config.programs.firefox.enable {
    environment.sessionVariables.MOZ_ENABLE_WAYLAND = "1";
  };
}
