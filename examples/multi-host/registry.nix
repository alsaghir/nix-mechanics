# Single source of truth: users, hosts, and who has an account where.
# Only builders.nix reads this file; modules receive typed options instead.
{
  users = {
    alice = {
      username = "alice";
      fullName = "Alice";
      homeDirectory = "/home/alice";
      extraGroups = [
        "networkmanager"
        "wheel"
      ];
    };
    bob = {
      username = "bob";
      fullName = "Bob";
      homeDirectory = "/home/bob";
      extraGroups = [ ];
    };
  };

  hosts = {
    laptop = {
      system = "x86_64-linux";
      primaryUser = "alice";
      userModules = {
        alice = [ ];
        bob = [ ];
      };
      desktops = [ "niri" ];
      # Host-scoped overlay on top of overlays.default (shared by NixOS and HM).
      extraOverlays = [
        (_final: prev: {
          hello = prev.hello.overrideAttrs { pname = "hello-laptop"; };
        })
      ];
    };

    # Home-Manager-only host (no hosts/workbox/default.nix directory).
    workbox = {
      system = "x86_64-linux";
      primaryUser = "alice";
      userModules = {
        alice = [
          { home.sessionVariables.WORK_HOST = "1"; }
        ];
      };
      desktops = [ ];
    };
  };
}
