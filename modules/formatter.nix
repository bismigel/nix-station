{ ... }:
{
  # nixfmt-tree is treefmt preconfigured with nixfmt. Unlike bare `nixfmt .`
  # (deprecated for directories) it walks only git-tracked files, so a `result`
  # symlink into the store is never scanned. `nix fmt` formats the whole tree;
  # `nix fmt -- --ci` is the check CI runs.
  perSystem =
    { pkgs, ... }:
    {
      formatter = pkgs.nixfmt-tree;
    };
}
