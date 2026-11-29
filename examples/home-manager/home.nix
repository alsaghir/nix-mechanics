{ pkgs, ... }:

{
  home.username = "you";
  home.homeDirectory = "/home/you";
  # The release you started with. Leave it when you update; see the page.
  home.stateVersion = "26.05";

  # Packages for your user.
  home.packages = [ pkgs.hello ];

  # A program set up through options: this writes ~/.config/git/config.
  programs.git = {
    enable = true;
    settings.user.name = "Your Name";
    settings.user.email = "you@example.com";
  };

  # Any file in your home, as is.
  home.file.".config/greeting".text = "Hello from home-manager\n";

  # The `home-manager` command, kept up to date with this flake.
  programs.home-manager.enable = true;
}
