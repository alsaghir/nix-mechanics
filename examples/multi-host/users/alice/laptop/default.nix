{ hostname, ... }:
{
  # Host-specific HM layer stacked on top of users/alice/default.nix.
  home.sessionVariables.HOST_PROFILE = hostname;
}
