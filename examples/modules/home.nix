{ config, lib, ... }:
let
  backupDir = "${config.home.homeDirectory}/.local/share/backups";
in
{
  home.username = "you";
  home.homeDirectory = "/home/you";
  home.stateVersion = "26.05";

  # Must run after writeBoundary because it creates a directory on disk.
  home.activation.ensureBackupDir = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    run mkdir -p "${backupDir}"
    run chmod 0700 "${backupDir}"
  '';
}
