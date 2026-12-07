{ lib, ... }:
{
  myApp.backup.hooks = lib.mkBefore "echo backup-start";
}
