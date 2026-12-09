{
  config,
  lib,
  ...
}:
let
  pkgs = config.station.pkgs;
in
{
  config.station.home =
    { lib, ... }: # home-manager's lib, which carries lib.hm.dag - the flake-parts lib outside does not
    {
      # bismigel/ai-harness holds the shared config for pi, Claude Code and agy: one AGENTS.md, one MCP server list,
      # one herdr skill, pi's models and extensions. Its install.sh symlinks them into ~/.agent and ~/.pi/agent.
      #
      # A MUTABLE CHECKOUT, not a store path (which is how emacs.nix consumes emacsorg). The difference is deliberate:
      # this config is edited in place - by the user, and by the agents themselves when they record a preference or a
      # handoff - and install.sh links INTO the checkout. A read-only /nix/store source would make every edit a rebuild,
      # and the symlink map's whole point is that one edit reaches every harness at once. Same shape as orchestra's
      # install.sh on the AI server.
      #
      # NEVER FAIL THE ACTIVATION. home-manager runs inside switch-to-configuration: a non-zero exit here has already
      # rewritten /etc but not yet registered the bootloader entry, so the next boot silently reverts (see
      # docs/troubleshooting.md and the nix-station handoff of 2026-11-28). Every step below is tolerant, and the script
      # ends in `true`. Drift is reported, not fatal: `install.sh --check` is the command that decides.
      home.activation.aiHarness = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
        repo="$HOME/projects/ai-harness"
        git="${pkgs.git}/bin/git"

        if [ ! -d "$repo/.git" ]; then
          ${pkgs.coreutils}/bin/mkdir -p "$HOME/projects"
          # Private repo: this needs the user's git credential helper (gh auth login). Offline or unauthenticated is
          # not a reason to fail a system switch - say so and carry on.
          "$git" clone --quiet https://github.com/bismigel/ai-harness.git "$repo" \
            || echo "ai-harness: clone failed (offline, or no credential for a private repo). Clone it by hand, then run install.sh." >&2
        fi

        if [ -x "$repo/install.sh" ]; then
          # Idempotent, and refuses to overwrite a differing live file without --force: a first run on a new machine
          # links cleanly, and an existing local config is reported rather than clobbered.
          PATH="${
            lib.makeBinPath [
              pkgs.coreutils
              pkgs.diffutils
              pkgs.findutils
            ]
          }:$PATH" \
            "$repo/install.sh" \
            || echo "ai-harness: install.sh reported drift. Run ~/projects/ai-harness/install.sh --check, then --force to keep a backup." >&2
        fi
        true
      '';
    };
}
