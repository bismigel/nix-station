{
  config,
  inputs,
  ...
}:
let
  pkgs = config.station.pkgs;
in
{
  config.station.home =
    { ... }:
    {
      # herdr is the terminal workspace manager the coding agents (pi, claude,
      # codex) run under: a background server owns the PTYs, so panes survive a
      # closed terminal or a detached SSH session, and a socket API exposes them
      # to anything else that wants to drive them. nixpkgs carries it, so no
      # overlay is needed; `herdr status` reports client and server separately.
      home.packages = [ pkgs.herdr ];

      # herdr.el is the Emacs side: panels of every agent, workspace and review
      # on the running server, with the terminals rendered in Emacs buffers. It
      # has no single entry file and is not on MELPA, so the source tree from
      # the `herdr-el` flake input is linked onto the load path and init.el
      # requires `herdr-ui` (emacsorg, section "Herdr") once this directory
      # exists - which is what makes the guard true.
      #
      # It needs magit-section 4.0 and ghostel 0.48 or newer, both from the
      # package mirror the rest of the Emacs config uses.
      home.file.".emacs.d/herdr".source = inputs.herdr-el;
    };
}
