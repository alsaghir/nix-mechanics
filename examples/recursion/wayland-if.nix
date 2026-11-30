# Loops: whether this module sets anything depends on `config`.
{ config, ... }:
{
  config =
    if config.programs.firefox.enable then
      { environment.sessionVariables.MOZ_ENABLE_WAYLAND = "1"; }
    else
      { };
}
