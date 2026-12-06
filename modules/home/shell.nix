{ ... }:
{
  config.station.home =
    { ... }:
    {
      programs.bash = {
        enable = true;
        enableCompletion = true;

        shellAliases = {
          ls = "ls --color=auto";
        };

        initExtra = ''
          # Prompt
          PS1='[\u@\h \W]\$ '
        '';
      };

      # orchestra/auto: physical models the pi virtual-model router
      # (orchestra-router.ts) dispatches each turn to. Strong = DeepSeek Pro,
      # fast = DeepSeek Flash, so the router stays on providers with quota left
      # (the Antigravity models are exhausted). Both are also the router's own
      # defaults; this pin keeps a stale env from pointing elsewhere.
      # Workers do NOT use orchestra/auto (they stay on DeepSeek Flash per
      # AGENTS.md), so these only affect interactive pi.
      home.sessionVariables = {
        ORCHESTRA_ROUTER_STRONG = "deepseek/deepseek-v4-pro";
        ORCHESTRA_ROUTER_FAST = "deepseek/deepseek-flash";

        # Trust the internal Bakuran AI gateway Root CA (malunggay-ai /
        # https://llm.lan) in Node.js (pi, claude-code, etc.), which ignores
        # /etc/ssl/certs/ca-certificates.crt by default.
        NODE_EXTRA_CA_CERTS = "${../../files/certs/bakuran-ai-ca.crt}";
      };
    };
}
