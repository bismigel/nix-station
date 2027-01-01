{
  config,
  inputs,
  lib,
  ...
}:
{
  # The merged home-manager module, published for reuse (e.g. from a NixOS
  # host via `inputs.nix-station.homeModules.default`).
  flake.homeModules.default = config.station.home;

  # One home configuration per host in `station.hosts`. Every host gets the
  # same merged module; only the username and home directory differ (both
  # carried by `station.hosts.<host>.homeModule`, see modules/base.nix).
  flake.homeConfigurations = lib.mapAttrs (
    _: cfg:
    inputs.home-manager.lib.homeManagerConfiguration {
      pkgs = config.station.pkgs;
      modules = [ cfg.homeModule ];
    }
  ) config.station.hosts;
}
