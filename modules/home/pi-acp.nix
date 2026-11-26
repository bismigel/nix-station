{
  config,
  ...
}:
let
  pkgs = config.station.pkgs;
  lib = pkgs.lib;

  # ACP adapter for pi: Emacs agent-shell (and Zed) speak ACP to `pi-acp`,
  # which in turn runs `pi --mode rpc` as a child. nixpkgs has no package for
  # it, so build the upstream tag. It is not a self-contained bundle (tsup
  # keeps @agentclientprotocol/sdk, cross-spawn and zod external), hence the
  # npm dependency hash.
  pi-acp = pkgs.buildNpmPackage {
    pname = "pi-acp";
    version = "0.0.35";

    src = pkgs.fetchFromGitHub {
      owner = "svkozak";
      repo = "pi-acp";
      rev = "v0.0.35";
      hash = "sha256-/5ga4YEi5GZ95ru+9gDpXp9iWVqmLeInIHddskO4uXg=";
    };

    npmDepsHash = "sha256-BtLtlL0zpoOzN094Wf9GZrpfQm4eVpcITzMxfEeMpKI=";

    nativeBuildInputs = [ pkgs.makeWrapper ];

    npmBuildScript = "build";

    # Wrap rather than patch the shebang: the adapter's `#!/usr/bin/env node`
    # must not depend on node being on the PATH Emacs inherited from Sway, and
    # PI_ACP_PI_COMMAND pins the exact pi the profile ships instead of whichever
    # `pi` a project shell happens to expose.
    postInstall = ''
      wrapProgram $out/bin/pi-acp \
        --prefix PATH : ${lib.makeBinPath [ pkgs.nodejs ]} \
        --set PI_ACP_PI_COMMAND ${lib.getExe pkgs.pi-coding-agent}
    '';

    meta = {
      description = "ACP (Agent Client Protocol) adapter for the pi coding agent";
      homepage = "https://github.com/svkozak/pi-acp";
      license = lib.licenses.mit;
      mainProgram = "pi-acp";
      platforms = lib.platforms.unix;
    };
  };
in
{
  config.station.home =
    { ... }:
    {
      # agent-shell looks `pi-acp` up on PATH (agent-shell-pi-acp-command).
      home.packages = [ pi-acp ];
    };
}
