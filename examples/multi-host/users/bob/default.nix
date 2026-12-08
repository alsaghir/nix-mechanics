{ ... }:
{
  home.stateVersion = "26.05";

  # Opt out of laptop's derived desktop without mkForce (plain 100 < default 1500).
  myConfig.desktop.niri.enable = false;
}
