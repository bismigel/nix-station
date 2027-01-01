# NixOS system configurations, built from the same inputs as the standalone
# home-manager hosts. Hosts opt in with `station.hosts.<name>.nixos = true`;
# their system config lives at `nixos/<name>.nix`. The home-manager config is
# the merged `station.home` module (modules/home/*.nix), reused here via
# `home-manager.users.<name>`.
{
  config,
  inputs,
  lib,
  ...
}:
let
  nixosHosts = lib.filterAttrs (_: host: host.nixos) config.station.hosts;
in
{
  flake.nixosConfigurations = lib.mapAttrs (
    host: cfg:
    inputs.nixpkgs.lib.nixosSystem {
      specialArgs = { inherit inputs; };
      modules = [
        inputs.disko.nixosModules.disko
        inputs.home-manager.nixosModules.home-manager
        ../nixos/${host}.nix
        {
          # One nixpkgs instance for everything: the system, the embedded Home
          # Manager (useGlobalPkgs) and every `config.station.pkgs` reference in
          # modules/home/*. Without this, NixOS configures an instance of its own
          # while home modules use a second one, and nixpkgs-level settings
          # (allowUnfree, overlays, problems.handlers) disagree between them.
          nixpkgs.pkgs = config.station.pkgs;
          home-manager = {
            useGlobalPkgs = true;
            useUserPackages = true;
            users.${cfg.username} = {
              imports = [ cfg.homeModule ];
              targets.genericLinux.enable = false;
            };
          };
        }
      ];
    }
  ) nixosHosts;
}
