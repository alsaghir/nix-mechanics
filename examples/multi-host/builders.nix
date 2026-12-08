# Pure builders: turn registry.nix into nixosConfigurations and homeConfigurations.
# Reused by downstream flakes via outputs.lib.mkBuilders.
{
  lib,
  registry ? import ./registry.nix,
  usersDir ? ./users,
  hostsDir ? ./hosts,
}:
let
  mkPkgs =
    {
      nixpkgs,
      overlays,
      hostCfg,
    }:
    import nixpkgs {
      inherit (hostCfg) system;
      overlays = overlays ++ (hostCfg.extraOverlays or [ ]);
    };

  hostDir = hostname: hostsDir + "/${hostname}";
  hasHostDir = hostname: builtins.pathExists (hostDir hostname + "/default.nix");

  mkNixosSystem =
    {
      nixpkgs,
      inputs,
      self,
      hostname,
      overlays ? [ ],
      sharedModules ? [ ],
    }:
    let
      hostCfg = registry.hosts.${hostname};
    in
    nixpkgs.lib.nixosSystem {
      inherit (hostCfg) system;
      pkgs = mkPkgs {
        inherit
          nixpkgs
          overlays
          hostCfg
          ;
      };
      modules =
        sharedModules
        ++ [
          {
            myConfig = {
              desktops = lib.mkDefault (hostCfg.desktops or [ ]);
              users = lib.mkDefault (
                lib.genAttrs (builtins.attrNames hostCfg.userModules) (u: registry.users.${u})
              );
              primaryUser = lib.mkDefault hostCfg.primaryUser;
            };
            networking.hostName = lib.mkDefault hostname;
            system.configurationRevision = self.rev or self.dirtyRev or null;
          }
        ]
        ++ lib.optional (hasHostDir hostname) (
          lib.modules.importApply (hostDir hostname) { inherit inputs; }
        );
    };

  mkAllNixosSystems =
    args:
    lib.genAttrs (builtins.filter hasHostDir (builtins.attrNames registry.hosts)) (
      hostname: mkNixosSystem (args // { inherit hostname; })
    );

  mkAllHomeConfigurations =
    {
      nixpkgs,
      home-manager,
      inputs,
      overlays ? [ ],
      sharedModules ? [ ],
    }:
    builtins.listToAttrs (
      builtins.concatMap (
        hostname:
        let
          hostCfg = registry.hosts.${hostname};
          pkgs = mkPkgs {
            inherit
              nixpkgs
              overlays
              hostCfg
              ;
          };
        in
        map (username: {
          name = "${username}@${hostname}";
          value = home-manager.lib.homeManagerConfiguration {
            inherit pkgs;
            modules =
              let
                userCfg = registry.users.${username};
                userProfile = usersDir + "/${username}";
                hostProfile = userProfile + "/${hostname}";
              in
              sharedModules
              ++ [
                {
                  home.username = lib.mkDefault userCfg.username;
                  home.homeDirectory = lib.mkDefault userCfg.homeDirectory;
                  myConfig.desktops = lib.mkDefault (hostCfg.desktops or [ ]);
                }
                (
                  if builtins.pathExists (userProfile + "/default.nix") then
                    lib.modules.importApply userProfile { inherit inputs; }
                  else
                    throw "Missing Home Manager profile users/${username}/default.nix for ${username}@${hostname}"
                )
              ]
              ++ lib.optional (builtins.pathExists (hostProfile + "/default.nix")) (
                lib.modules.importApply hostProfile { inherit inputs hostname; }
              )
              ++ hostCfg.userModules.${username};
          };
        }) (builtins.attrNames hostCfg.userModules)
      ) (builtins.attrNames registry.hosts)
    );
in
{
  inherit
    mkNixosSystem
    mkAllNixosSystems
    mkAllHomeConfigurations
    ;
}
